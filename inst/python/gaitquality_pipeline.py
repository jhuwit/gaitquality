"""
Pipeline used by the R package `gaitquality`: ElderNet gait detection and gait
quality estimation from wrist-worn accelerometry, and the person-level gait
metrics of the Daily-Living Gait Index (DLGI).

Adapted, inference only, from

* https://github.com/yonbrand/gait-quality (ElderNet models, preprocessing,
  gait detection; University of Oxford Academic Use Licence, as the ElderNet
  backbone comes from OxWearables/ssl-wearables), and
* https://github.com/yonbrand/daily-living-gait-aging (bout features and the
  person-level metrics of Brand et al., medRxiv 2026,
  doi:10.64898/2026.12.07.26369816; MIT licence).

Steps, identical for every input type:

    read raw (clock times, x/y/z in g)
      -> quality control (time stamps) -> gravity calibration
      -> non-wear detection -> resample to 30 Hz
      -> wear-time validation -> imputation of short gaps -> edge days
      -> gait detection (10 s windows, 1 s stride) -> bouts
      -> per-window and per-bout gait features -> daily physical activity
      -> person-level metrics

Nothing here imports the training code (hydra, optuna, pingouin, ...).
"""

from __future__ import annotations

import logging
import math
import pathlib
from itertools import combinations
from typing import Any, Dict, Optional, Tuple

import numpy as np
import pandas as pd

logger = logging.getLogger("gaitquality")

TARGET_FS = 30          # fixed by the architecture
WINDOW_SEC = 10         # fixed by the architecture
EPOCH_LEN = 10
BACKBONE_OUTPUT_SIZE = 1024
DEVICE_EXTENSIONS = (".cwa", ".gt3x", ".bin")
TABLE_EXTENSIONS = (".csv", ".pkl", ".pickle", ".parquet")
COMPRESSED_EXTENSIONS = (".gz", ".xz", ".lzma", ".bz2", ".zip")
OPTIONAL_COLUMNS = ("temperature",)

# gait-quality: cap on the Otsu threshold of the static pre-filter, in g^2.
STATIC_VARIANCE_CEILING = 0.013 ** 2

# Settings of the two upstream pipelines.  "dlgi" is the extraction used for
# every recording of Brand et al. (2026) (daily-living-gait-aging,
# src/dlgait/extraction/config.yaml), except for the cadence max_mu: that
# config uses 160, but the cadence model was trained with 150 (gait-quality),
# and 160 makes every cadence 6.7% too high (OxWalk and Mobilise-D TVS;
# daily-living-gait-aging issue #1).  Pass cadence_max_mu=160 to reproduce the
# paper's extraction exactly.  "gaitquality" is pipelines/general.py of
# gait-quality.
PRESETS = {
    "dlgi": {
        "cadence_max_mu": 150.0,
        "static_variance_ceiling": None,
        "detect_nonwear": True,
        "drop_first_last_days": "always",
    },
    "gaitquality": {
        "cadence_max_mu": 150.0,
        "static_variance_ceiling": STATIC_VARIANCE_CEILING,
        "detect_nonwear": "auto",
        "drop_first_last_days": "if_3_days",
    },
}
COMMON_DEFAULTS = {
    "window_overlap_sec": 9,
    "min_bout_duration_sec": 10,
    "merge_gap_sec": 3,
    "batch_size": 512,
    "filter_static_windows": True,
    "min_wear_hours": 72.0,
    "require_all_hours": True,
    "max_gap_minutes": 180.0,
    "nonwear_patience": "120m",
    "nonwear_stdtol": 0.013,
    "entropy_m": 2,
    "entropy_r": 0.15,
    "entropy_max_seconds": 120,
    "psd_nperseg": 256,
}

# Model name -> weight file names (daily-living-gait-aging release v1.0, then
# gait-quality weights/; the files are identical), max_mu, regressor layers and
# batch norm.  max_mu is a hard multiplier on every prediction and is not
# stored in the checkpoint.
MODEL_SPECS = {
    "gait_detection": dict(files=("gait_detection_model.pt",
                                  "gait_detection_weights.pt"),
                           classification=True),
    "step_count": dict(files=("step_count_model.pt", "step_count_weights.pt"),
                       max_mu=25.0, num_layers=1, batch_norm=True),
    "gait_speed": dict(files=("gait_speed_model.pt", "gait_speed_weights.pt"),
                       max_mu=2.0, num_layers=0, batch_norm=False),
    "cadence": dict(files=("cadence_model.pt", "cadence_weights.pt"),
                    max_mu=150.0, num_layers=1, batch_norm=True),
    "gait_length": dict(files=("stride_length_model.pt",
                               "gait_length_weights.pt"),
                        max_mu=2.0, num_layers=1, batch_norm=True),
    "regularity": dict(files=("regularity_model.pt", "regularity_weights.pt"),
                       max_mu=1.0, num_layers=1, batch_norm=False),
}
QUALITY_MODELS = ("step_count", "gait_speed", "cadence", "gait_length",
                  "regularity")


def _say(msg: str, verbose: bool) -> None:
    if verbose:
        print(msg, flush=True)


def settings_for(preset: str = "dlgi", **overrides) -> Dict[str, Any]:
    if preset not in PRESETS:
        raise ValueError(f"preset must be one of {sorted(PRESETS)}")
    s = dict(COMMON_DEFAULTS)
    s.update(PRESETS[preset])
    s["preset"] = preset
    unknown = set(overrides) - set(s)
    if unknown:
        raise ValueError(f"Unknown settings: {sorted(unknown)}")
    s.update({k: v for k, v in overrides.items() if v is not None})
    return s


# ==========================================================================
# Model (ElderNet = ssl-wearables ResNet-18 backbone + three FC layers + head)
# ==========================================================================
def _torch():
    import torch
    return torch


def _build_classes():
    torch = _torch()
    nn = torch.nn
    F = torch.nn.functional

    class Downsample(nn.Module):
        def __init__(self, channels=None, factor=2, order=1):
            super().__init__()
            self.stride = factor
            self.padding = int(order * (factor - 1) / 2)
            box = np.ones(factor)
            kernel = np.ones(factor)
            for _ in range(order):
                kernel = np.convolve(kernel, box)
            kernel /= np.sum(kernel)
            kernel = torch.Tensor(kernel)
            self.register_buffer(
                "kernel", kernel[None, None, :].repeat((channels, 1, 1)))

        def forward(self, x):
            return F.conv1d(x, self.kernel, stride=self.stride,
                            padding=self.padding, groups=x.shape[1])

    class ResBlock(nn.Module):
        def __init__(self, in_channels, out_channels, kernel_size=5, stride=1,
                     padding=2):
            super().__init__()
            self.bn1 = nn.BatchNorm1d(in_channels)
            self.bn2 = nn.BatchNorm1d(out_channels)
            self.conv1 = nn.Conv1d(in_channels, out_channels, kernel_size,
                                   stride, padding, bias=False,
                                   padding_mode="circular")
            self.conv2 = nn.Conv1d(out_channels, out_channels, kernel_size,
                                   stride, padding, bias=False,
                                   padding_mode="circular")
            self.relu = nn.ReLU(inplace=True)

        def forward(self, x):
            identity = x
            x = self.relu(self.bn1(x))
            x = self.conv1(x)
            x = self.relu(self.bn2(x))
            x = self.conv2(x)
            return x + identity

    def make_layer(in_channels, out_channels, conv_kernel_size, n_resblocks,
                   resblock_kernel_size, downfactor, downorder=1):
        conv_padding = int((conv_kernel_size - 1) / 2)
        res_padding = int((resblock_kernel_size - 1) / 2)
        modules = [nn.Conv1d(in_channels, out_channels, conv_kernel_size, 1,
                             conv_padding, bias=False,
                             padding_mode="circular")]
        for _ in range(n_resblocks):
            modules.append(ResBlock(out_channels, out_channels,
                                    resblock_kernel_size, 1, res_padding))
        modules.append(nn.BatchNorm1d(out_channels))
        modules.append(nn.ReLU(True))
        modules.append(Downsample(out_channels, downfactor, downorder))
        return nn.Sequential(*modules)

    def feature_extractor_10s():
        # (filters, kernel, resblocks, resblock kernel, downfactor, downorder)
        cfg = [(64, 5, 2, 5, 2, 2), (128, 5, 2, 5, 2, 2),
               (256, 5, 2, 5, 5, 1), (512, 5, 2, 5, 5, 1),
               (1024, 5, 0, 5, 3, 1)]
        fe = nn.Sequential()
        in_channels = 3
        for i, p in enumerate(cfg):
            fe.add_module(f"layer{i + 1}", make_layer(in_channels, *p))
            in_channels = p[0]
        return fe

    class LinearLayers(nn.Module):
        def __init__(self, input_size=1024, output_size=128):
            super().__init__()
            self.linear1 = nn.Linear(input_size, int(input_size / 2))
            self.linear2 = nn.Linear(int(input_size / 2), int(input_size / 4))
            self.linear3 = nn.Linear(int(input_size / 4), output_size)
            self.relu = nn.ReLU()

        def forward(self, x):
            x = self.linear2(self.relu(self.linear1(x)))
            return self.linear3(self.relu(x))

    class Classifier(nn.Module):
        def __init__(self, input_size, output_size=2):
            super().__init__()
            self.linear1 = nn.Linear(input_size, output_size)

        def forward(self, x):
            return self.linear1(x)

    class Regressor(nn.Module):
        def __init__(self, input_size, max_mu, num_layers=1, batch_norm=False):
            super().__init__()
            self.max_mu = float(max_mu)
            self.bn = batch_norm
            self.linear_layers = nn.ModuleList()
            self.bn_layers = nn.ModuleList()
            hidden = input_size
            for _ in range(num_layers):
                nxt = max(hidden // 2, 32)
                self.linear_layers.append(nn.Linear(hidden, nxt))
                if batch_norm:
                    self.bn_layers.append(nn.BatchNorm1d(nxt))
                hidden = nxt
            self.mu = nn.Linear(hidden, 1)

        def forward(self, x):
            if self.bn:
                for lin, bn in zip(self.linear_layers, self.bn_layers):
                    x = F.relu(bn(lin(x)))
            else:
                for lin in self.linear_layers:
                    x = F.relu(lin(x))
            return self.max_mu * torch.sigmoid(self.mu(x))

    class ElderNet(nn.Module):
        def __init__(self, classification=False, max_mu=None, num_layers=1,
                     batch_norm=False, feature_vector_size=128):
            super().__init__()
            self.feature_extractor = feature_extractor_10s()
            self.fc = LinearLayers(BACKBONE_OUTPUT_SIZE, feature_vector_size)
            self.is_classification = classification
            if classification:
                self.classifier = Classifier(feature_vector_size, 2)
            else:
                self.regressor = Regressor(feature_vector_size, max_mu,
                                           num_layers, batch_norm)

        def forward(self, x):
            rep = self.fc(self.feature_extractor(x).view(x.shape[0], -1))
            if self.is_classification:
                return self.classifier(rep)
            return self.regressor(rep)

    return ElderNet


_ELDERNET = None


def _eldernet_class():
    global _ELDERNET
    if _ELDERNET is None:
        _ELDERNET = _build_classes()
    return _ELDERNET


def default_device(device: Optional[str] = None) -> str:
    if device:
        return device
    torch = _torch()
    return "cuda" if torch.cuda.is_available() else "cpu"


def load_weights(path: str, model, device: str = "cpu") -> None:
    """Load a checkpoint, refusing to do so partially (as gait-quality)."""
    torch = _torch()
    try:
        state = torch.load(path, map_location=device, weights_only=True)
    except TypeError:  # torch < 1.13
        state = torch.load(path, map_location=device)
    if not isinstance(state, dict):
        raise RuntimeError(f"{path} does not contain a state dict")
    own = model.state_dict()
    missing = [k for k in own if k not in state
               and not k.endswith(".num_batches_tracked")]
    mismatched = [k for k in own if k in state
                  and tuple(state[k].shape) != tuple(own[k].shape)]
    if missing or mismatched:
        raise RuntimeError(
            f"{path} does not match the ElderNet architecture: "
            f"{len(missing)} parameters missing, {len(mismatched)} with a "
            f"different shape (e.g. {(missing + mismatched)[:3]}).  Loading "
            "anyway would leave them randomly initialised.")
    own.update({k: state[k] for k in own if k in state})
    model.load_state_dict(own)


def load_models(weights_dir: str, device: Optional[str] = None,
                cadence_max_mu: float = 150.0, models=None,
                verbose: bool = True) -> Dict[str, Any]:
    """Build every ElderNet model and load its weights."""
    torch = _torch()
    ElderNet = _eldernet_class()
    device = default_device(device)
    names = list(models) if models else list(MODEL_SPECS)
    out = {}
    for name in names:
        spec = dict(MODEL_SPECS[name])
        paths = [pathlib.Path(weights_dir) / f for f in spec["files"]]
        path = next((p for p in paths if p.exists()), None)
        if path is None:
            raise FileNotFoundError(
                f"{paths[0]} not found; download it with gq_download_weights()")
        if spec.get("classification"):
            model = ElderNet(classification=True)
        else:
            max_mu = cadence_max_mu if name == "cadence" else spec["max_mu"]
            model = ElderNet(max_mu=max_mu, num_layers=spec["num_layers"],
                             batch_norm=spec["batch_norm"])
        load_weights(str(path), model, device="cpu")
        out[name] = model.to(device, dtype=torch.float).eval()
        _say(f"Loaded {name}", verbose)
    out["_device"] = device
    out["_cadence_max_mu"] = float(cadence_max_mu)
    return out


def _predict(model, windows: np.ndarray, device: str, batch_size: int,
             classification: bool = False) -> np.ndarray:
    """Model outputs for windows of shape (n, 300, 3)."""
    torch = _torch()
    out = []
    with torch.no_grad():
        for i in range(0, len(windows), batch_size):
            x = torch.as_tensor(np.ascontiguousarray(windows[i:i + batch_size]),
                                dtype=torch.float32).to(device)
            x = x.transpose(1, 2)
            y = model(x)
            if classification:
                y = torch.argmax(y, dim=1)
            out.append(y.cpu().numpy().reshape(-1))
    if not out:
        return np.empty(0)
    return np.concatenate(out)


# ==========================================================================
# Reading: raw data only, no processing
# ==========================================================================
def file_type(filepath: str) -> str:
    p = pathlib.Path(filepath)
    ftype = p.suffix.lower()
    if ftype in COMPRESSED_EXTENSIONS:
        ftype = pathlib.Path(p.stem).suffix.lower()
    return ftype


def _standardise(data: pd.DataFrame, use_temperature: bool = True) -> pd.DataFrame:
    if not isinstance(data.index, pd.DatetimeIndex):
        cols = {str(c).lower(): c for c in data.columns}
        tcol = next((cols[c] for c in ("time", "header_timestamp",
                                       "header_time_stamp", "timestamp")
                     if c in cols), None)
        if tcol is None:
            raise ValueError("Data must have a time column (time, "
                             "HEADER_TIMESTAMP, HEADER_TIME_STAMP or timestamp)")
        data = data.set_index(tcol)
        data.index = pd.to_datetime(data.index)
    data.columns = [str(c).lower() for c in data.columns]
    missing = [c for c in ("x", "y", "z") if c not in data.columns]
    if missing:
        raise ValueError(f"Data is missing columns: {missing}")
    index = data.index
    if index.tz is not None:
        index = index.tz_localize(None)
    cols = ["x", "y", "z"]
    if use_temperature:
        cols += [c for c in OPTIONAL_COLUMNS if c in data.columns]
    return pd.DataFrame(
        {c: np.array(data[c].to_numpy(), dtype=np.float64) for c in cols},
        index=pd.DatetimeIndex(index.astype("datetime64[ns]"), name="time"))


def read_csv(filepath: str, csv_txyz: str = "time,x,y,z",
             csv_start_row: int = 0, csv_date_format: Optional[str] = None,
             use_temperature: bool = True) -> pd.DataFrame:
    tcol, xcol, ycol, zcol = [s.strip() for s in str(csv_txyz).split(",")]
    header = pd.read_csv(filepath, nrows=0, skiprows=csv_start_row).columns
    extra = [c for c in header
             if use_temperature and str(c).lower() in OPTIONAL_COLUMNS]
    data = pd.read_csv(filepath, usecols=[tcol, xcol, ycol, zcol] + extra,
                       skiprows=csv_start_row, dtype={tcol: str})
    fmt = csv_date_format or "ISO8601"
    t = pd.to_datetime(data[tcol], format=fmt)
    if getattr(t.dt, "tz", None) is not None:
        t = t.dt.tz_localize(None)
    out = pd.DataFrame({"x": data[xcol].to_numpy(np.float64),
                        "y": data[ycol].to_numpy(np.float64),
                        "z": data[zcol].to_numpy(np.float64)},
                       index=pd.DatetimeIndex(t, name="time"))
    for c in extra:
        out[str(c).lower()] = data[c].to_numpy(np.float64)
    return out


def from_arrays(time_us: Any, x: Any, y: Any, z: Any,
                temperature: Any = None) -> pd.DataFrame:
    """Arrays from R; ``time_us`` is clock time in microseconds since 1970."""
    t = np.asarray(time_us, dtype=np.float64)
    ns = np.rint(t).astype("int64") * 1000
    cols = {"x": np.array(x, dtype=np.float64),
            "y": np.array(y, dtype=np.float64),
            "z": np.array(z, dtype=np.float64)}
    if temperature is not None:
        cols["temperature"] = np.array(temperature, dtype=np.float64)
    return pd.DataFrame(cols, index=pd.DatetimeIndex(
        ns.view("datetime64[ns]"), name="time"))


def read_raw(data: Any, csv_txyz: str = "time,x,y,z", csv_start_row: int = 0,
             csv_date_format: Optional[str] = None,
             use_temperature: bool = True,
             verbose: bool = True) -> Tuple[pd.DataFrame, Dict[str, Any]]:
    info: Dict[str, Any] = {}
    if isinstance(data, dict):
        _say("Using data passed from R...", verbose)
        temp = data.get("temperature") if use_temperature else None
        info.update(Filename="", Device="data.frame")
        return from_arrays(data["time_us"], data["x"], data["y"], data["z"],
                           temperature=temp), info
    if isinstance(data, pd.DataFrame):
        info.update(Filename="", Device="DataFrame")
        return _standardise(data.copy(), use_temperature), info
    filepath = str(data)
    ftype = file_type(filepath)
    info["Filename"] = filepath
    if ftype in DEVICE_EXTENSIONS:
        import actipy
        _say("Reading device file...", verbose)
        raw, dinfo = actipy.read_device(
            filepath, lowpass_hz=None, calibrate_gravity=False,
            detect_nonwear=False, resample_hz=None, verbose=verbose)
        info.update(dinfo)
        return _standardise(raw, use_temperature), info
    if ftype == ".csv":
        _say("Reading CSV file...", verbose)
        info["Device"] = "csv"
        return read_csv(filepath, csv_txyz=csv_txyz,
                        csv_start_row=csv_start_row,
                        csv_date_format=csv_date_format,
                        use_temperature=use_temperature), info
    if ftype in (".pkl", ".pickle"):
        info["Device"] = "pickle"
        return _standardise(pd.read_pickle(filepath), use_temperature), info
    if ftype == ".parquet":
        info["Device"] = "parquet"
        return _standardise(pd.read_parquet(filepath), use_temperature), info
    raise ValueError(f"Unknown file format: {ftype}")


def infer_sample_rate(index: pd.DatetimeIndex) -> float:
    """Samples per second of the time stamps.

    Counts the samples in each whole second, leaving out the first and last
    (partial) seconds, and averages the counts near the median, so gaps do
    not count. Time stamps rounded to whole milliseconds (12 or 13 ms apart
    at 80 Hz) give 80, where the mean of the inter-quartile gaps that actipy
    uses gives 79. A result within 0.01 of a whole number is rounded to it.
    """
    if len(index) < 2:
        raise ValueError("Need at least two time stamps to infer the "
                         "sample rate; give sample_rate")
    seconds = pd.DatetimeIndex(index).as_unit("ns").asi8 // 1_000_000_000
    _, counts = np.unique(seconds, return_counts=True)
    counts = counts[1:-1]
    if len(counts) == 0:
        span = (index[-1] - index[0]).total_seconds()
        return float((len(index) - 1) / span)
    med = np.median(counts)
    rate = float(counts[np.abs(counts - med) <= 1].mean())
    if abs(rate - round(rate)) < 0.01:
        rate = float(round(rate))
    return rate


# ==========================================================================
# Preprocessing (gait-quality / daily-living-gait-aging)
# ==========================================================================
def _runs(mask: np.ndarray):
    if not len(mask):
        return []
    padded = np.concatenate([[False], mask.astype(bool), [False]])
    change = np.diff(padded.astype(np.int8))
    return list(zip(np.where(change == 1)[0], np.where(change == -1)[0]))


def validate_wear_time(df: pd.DataFrame, target_fs: int,
                       min_wear_hours: float = 72.0,
                       require_all_hours: bool = True) -> Tuple[bool, dict]:
    """Before imputation, while non-wear is still NaN."""
    valid = ~df["x"].isna()
    hours = float(valid.sum()) / (target_fs * 3600)
    info = {"WearHours": round(hours, 2), "MinWearHours": float(min_wear_hours)}
    if hours < min_wear_hours:
        info["WearValidation"] = (f"Insufficient wear time: {hours:.1f}h < "
                                  f"{min_wear_hours}h")
        return False, info
    if require_all_hours:
        covered = set(df[valid].index.hour.unique())
        missing = sorted(set(range(24)) - covered)
        info["HoursCovered"] = len(covered)
        if missing:
            info["WearValidation"] = f"Missing data in hours: {missing}"
            return False, info
    info["WearValidation"] = "passed"
    return True, info


def keep_longest_valid_segment(data: pd.DataFrame) -> pd.DataFrame:
    is_valid = ~data["x"].isna().to_numpy()
    if is_valid.all():
        return data
    if not is_valid.any():
        return data.iloc[0:0]
    start, stop = max(_runs(is_valid), key=lambda r: r[1] - r[0])
    return data.iloc[start:stop]


def impute_missing(data: pd.DataFrame, target_fs: int = 30,
                   max_gap_minutes: float = 180.0) -> pd.DataFrame:
    """Fill gaps up to ``max_gap_minutes`` by time-of-day means (same
    weekday, then weekday/weekend, then any day); keep the longest segment
    without longer gaps."""
    # Exact nanosecond grid from a period count. A ``freq`` of 1/target_fs s
    # is truncated to whole microseconds when the index has microsecond
    # resolution (pandas 3), which drifts 0.86 s per day at 30 Hz.
    start = data.index[0].floor("D").as_unit("ns")
    end = data.index[-1].ceil("D").as_unit("ns")
    if end == start:
        end = start + pd.Timedelta(days=1)
    n = int(round((end - start).total_seconds() * target_fs))
    offsets = np.round(np.arange(n, dtype=np.float64) * (1e9 / target_fs))
    full_range = pd.DatetimeIndex(
        start.asm8 + offsets.astype("int64").astype("timedelta64[ns]"),
        name="time")
    data = data.set_axis(data.index.as_unit("ns"))
    data = data.reindex(full_range, method="nearest",
                        tolerance=pd.Timedelta("1m"), limit=1)
    max_gap = int(max_gap_minutes * 60 * target_fs)
    large_gap = np.zeros(len(data), dtype=bool)
    for start, stop in _runs(data["x"].isna().to_numpy()):
        if stop - start > max_gap:
            large_gap[start:stop] = True

    def fill(sub):
        if isinstance(sub, pd.Series):
            values = np.array(sub.to_numpy(), dtype=float, copy=True)
            nan = np.isnan(values)
            if 0 < nan.sum() < len(values):
                values[nan] = np.nanmean(values)
                return values
            return sub

    index = data.index
    imputed = (
        data
        .groupby([index.weekday, index.hour, index.minute]).transform(fill)
        .groupby([index.weekday >= 5, index.hour, index.minute]).transform(fill)
        .groupby([index.hour, index.minute]).transform(fill)
    )
    imputed.loc[large_gap] = np.nan
    return keep_longest_valid_segment(imputed)


def drop_edge_days(df: pd.DataFrame) -> pd.DataFrame:
    if len(df) == 0:
        return df
    dates = df.index.date
    df = df[dates != dates[0]]
    if len(df) > 0:
        dates = df.index.date
        df = df[dates != dates[-1]]
    return df


def preprocess(raw: pd.DataFrame, info: Dict[str, Any], s: Dict[str, Any],
               sample_rate: Optional[float] = None,
               verbose: bool = True) -> Optional[pd.DataFrame]:
    from actipy import processing as P

    if sample_rate is None:
        if info.get("SampleRate"):
            sample_rate = float(info["SampleRate"])
            info["SampleRateSource"] = "device"
        else:
            sample_rate = infer_sample_rate(raw.index)
            info["SampleRateSource"] = "inferred"
    else:
        info["SampleRateSource"] = "user"
    info["SampleRate"] = float(sample_rate)
    duration_h = (raw.index[-1] - raw.index[0]).total_seconds() / 3600
    info["DurationHours"] = round(duration_h, 3)

    _say("Quality control...", verbose)
    data, i = P.quality_control(raw, sample_rate)
    del raw
    i.pop("ReadErrors", None)
    info.update(i)

    _say("Gravity calibration...", verbose)
    data, i = P.calibrate_gravity(data)
    info.update(i)
    if int(i.get("CalibOK", 0)) != 1:
        logger.warning("Gravity calibration failed (CalibOK=0): the data are "
                       "used uncalibrated.")
    data = data[["x", "y", "z"]]

    detect = s["detect_nonwear"]
    if detect == "auto":
        detect = duration_h >= float(s["min_wear_hours"])
        if not detect:
            _say(f"Recording is {duration_h:.1f} h, under min_wear_hours: "
                 "non-wear detection and wear-time validation are off.",
                 verbose)
    info["NonwearDetection"] = bool(detect)
    if detect:
        _say("Nonwear detection...", verbose)
        data, i = P.flag_nonwear(data, patience=s["nonwear_patience"],
                                 stdtol=float(s["nonwear_stdtol"]))
        info.update(i)

    _say("Resampling...", verbose)
    data, i = P.resample(data, TARGET_FS)
    info.update(i)

    if detect:
        ok, i = validate_wear_time(data, TARGET_FS, float(s["min_wear_hours"]),
                                   bool(s["require_all_hours"]))
        info.update(i)
        if not ok:
            logger.warning("Wear-time validation failed: %s",
                           i["WearValidation"])
            return None
        data = impute_missing(data, TARGET_FS, float(s["max_gap_minutes"]))

    drop = s["drop_first_last_days"]
    if drop in (True, "always") or (
            drop == "if_3_days" and len(set(data.index.date)) >= 3):
        data = drop_edge_days(data)
    if len(data) == 0:
        logger.warning("No data remaining after preprocessing")
        return None
    return data


# ==========================================================================
# Gait detection
# ==========================================================================
def _window_view(acc: np.ndarray, window_len: int, step_len: int) -> np.ndarray:
    """Windows (n, window_len, 3) as a view of ``acc`` (no copy)."""
    n = max(0, (len(acc) - window_len) // step_len + 1)
    if n == 0:
        return np.empty((0, window_len, 3))
    v = np.lib.stride_tricks.sliding_window_view(acc, window_len, axis=0)
    return v[:n * step_len:step_len].transpose(0, 2, 1)


def otsu_threshold_log(values: np.ndarray, n_bins: int = 256,
                       eps: float = 1e-6) -> float:
    values = np.asarray(values)
    if len(values) == 0:
        return 0.0
    if np.all(values == values[0]):
        return float(values[0])
    hist, edges = np.histogram(np.log(values + eps), bins=n_bins)
    centers = (edges[:-1] + edges[1:]) / 2
    total = hist.sum()
    sum_total = float(np.sum(hist * centers))
    sum_bg, weight_bg, max_var = 0.0, 0, 0.0
    threshold = centers[0]
    for count, center in zip(hist, centers):
        weight_bg += count
        if weight_bg == 0:
            continue
        weight_fg = total - weight_bg
        if weight_fg == 0:
            break
        sum_bg += count * center
        mean_bg = sum_bg / weight_bg
        mean_fg = (sum_total - sum_bg) / weight_fg
        var = weight_bg * weight_fg * (mean_bg - mean_fg) ** 2
        if var > max_var:
            max_var, threshold = var, center
    return float(np.exp(threshold) - eps)


def detect_gait(acc: np.ndarray, model, device: str, s: Dict[str, Any],
                info: Dict[str, Any], verbose: bool = True) -> np.ndarray:
    """Per-window gait (1) / not gait (0); 10 s windows, 1 s stride."""
    window_len = TARGET_FS * WINDOW_SEC
    step_len = int(TARGET_FS * (WINDOW_SEC - s["window_overlap_sec"]))
    windows = _window_view(acc, window_len, step_len)
    n = len(windows)
    pred = np.zeros(n, dtype=int)
    if n == 0:
        return pred
    if s["filter_static_windows"]:
        chunk = 50_000
        variance = np.concatenate([
            np.var(windows[i:i + chunk], axis=1).mean(axis=1)
            for i in range(0, n, chunk)])
        threshold = otsu_threshold_log(variance)
        ceiling = s["static_variance_ceiling"]
        if ceiling is not None and threshold > ceiling:
            threshold = float(ceiling)
        info["StaticVarianceThreshold"] = threshold
        active = np.where(variance > threshold)[0]
    else:
        active = np.arange(n)
    _say(f"Gait detection on {len(active)} of {n} windows...", verbose)
    bs = int(s["batch_size"])
    for i in range(0, len(active), bs):
        idx = active[i:i + bs]
        pred[idx] = _predict(model, windows[idx], device, bs,
                             classification=True).astype(int)
    return pred


def window_predictions_to_seconds(pred: np.ndarray, window_sec: int) -> np.ndarray:
    pred = np.asarray(pred)
    n_seconds = len(pred) + window_sec - 1
    out = np.zeros(n_seconds, dtype=int)
    centers = np.arange(len(pred)) + window_sec // 2
    keep = centers < n_seconds
    out[centers[keep]] = pred[keep].astype(int)
    return out


def merge_bouts(pred: np.ndarray, min_bout_sec: int = 10,
                merge_gap_sec: int = 3) -> np.ndarray:
    pred = np.asarray(pred)
    if len(pred) == 0:
        return pred
    diff = np.diff(np.concatenate([[0], pred, [0]]))
    starts = list(np.where(diff == 1)[0])
    ends = list(np.where(diff == -1)[0])
    if not starts:
        return np.zeros_like(pred)
    i = 0
    while i < len(starts) - 1:
        if starts[i + 1] - ends[i] <= merge_gap_sec:
            ends[i] = ends[i + 1]
            starts.pop(i + 1)
            ends.pop(i + 1)
        else:
            i += 1
    merged = np.zeros_like(pred)
    for a, b in zip(starts, ends):
        if b - a >= min_bout_sec:
            merged[a:b] = 1
    return merged


def find_bouts(seconds: np.ndarray):
    diff = np.diff(np.concatenate([[0], np.asarray(seconds), [0]]))
    starts = np.where(diff == 1)[0]
    ends = np.where(diff == -1)[0]
    return [{"bout_id": k, "start_sec": int(a), "end_sec": int(b),
             "duration_sec": int(b - a), "start_sample": int(a * TARGET_FS),
             "end_sample": int(b * TARGET_FS)}
            for k, (a, b) in enumerate(zip(starts, ends), 1)]


# ==========================================================================
# Signal features (daily-living-gait-aging signal_features.py)
# ==========================================================================
def _xcov_biased(x):
    n = len(x)
    xc = x - np.mean(x)
    c = np.correlate(xc, xc, mode="full") / n
    return c, np.arange(-n + 1, n)


def _smooth(x, fs):
    w = int(0.2 * fs)
    if w % 2 == 0:
        w += 1
    sm = np.array(pd.Series(x).rolling(window=w, center=True).mean()
                  .to_numpy(), dtype=float, copy=True)
    nan = np.isnan(sm)
    sm[nan] = x[nan]
    return sm


def _correct_peaks(data, pks, locs):
    if len(locs) < 2:
        return pks, locs
    from scipy.signal import find_peaks  # noqa: F401
    win = int(np.ceil(0.2 * np.median(np.diff(locs))))
    valid = (locs > win) & (locs < (len(data) - win))
    pks, locs = pks[valid].copy(), locs[valid].copy()
    for i in range(len(locs)):
        a = locs[i] - win
        seg = data[a:locs[i] + (win // 2) + 1]
        j = int(np.argmax(seg))
        pks[i] = seg[j]
        locs[i] = a + j
    close = np.where(np.diff(locs) < win)[0]
    for idx in close[::-1]:
        if pks[idx] > pks[idx + 1]:
            pks = np.delete(pks, idx + 1)
            locs = np.delete(locs, idx + 1)
        else:
            pks = np.delete(pks, idx)
            locs = np.delete(locs, idx)
    return pks, locs


def calc_regularity(vm: np.ndarray, fs: float) -> float:
    """Stride regularity (autocorrelation) of a whole bout's magnitude."""
    from scipy.signal import find_peaks
    if len(vm) < int(2 * fs):
        return 0.0
    c, lags = _xcov_biased(vm)
    nc = c / c.max()
    nc = nc[lags >= 0]
    sm = _smooth(nc, fs)
    locs, _ = find_peaks(sm, distance=int(fs / 4))
    pks = sm[locs]
    keep = pks > 0
    pks, locs = _correct_peaks(nc, pks[keep], locs[keep])
    if pks.size > 1:
        return max(0.0, float(pks[1]))
    return 0.0


def _sample_entropy_counts(x: np.ndarray, m: int, threshold: float):
    """Pair counts of the template-matching sample entropy, as the
    O(N^2) loops of daily-living-gait-aging, vectorised row by row."""
    n = len(x)
    k = n - m
    emb = np.stack([x[i:i + k] for i in range(m)], axis=1)   # (k, m)
    nxt = x[m:m + k]
    count_m = 0.0
    count_m1 = 0.0
    for i in range(k):
        d = np.max(np.abs(emb - emb[i]), axis=1)
        d[i] = np.inf
        match = d <= threshold
        count_m += float(match.sum())
        d1 = np.maximum(d, np.abs(nxt - nxt[i]))
        count_m1 += float((d1 <= threshold).sum())
    return count_m, count_m1


def calc_sample_entropy(x: np.ndarray, m: int = 2, r: float = 0.15,
                        max_samples: int = 3600) -> float:
    if len(x) <= 200:
        return np.nan
    if len(x) > max_samples:
        x = x[:max_samples]
    sd = np.std(x)
    if sd == 0:
        return np.nan
    cm, cm1 = _sample_entropy_counts(np.asarray(x, dtype=float), m, r * sd)
    if cm == 0 or cm1 == 0:
        return np.nan
    return float(-np.log(cm1 / cm))


def compute_psd_features(x: np.ndarray, fs: float, nperseg: int = 256) -> dict:
    from scipy.signal import welch
    nans = {"dom_freq": np.nan, "psd_amp": np.nan, "psd_width": np.nan,
            "psd_slope": np.nan}
    if len(x) < 2 * fs:
        return nans
    try:
        x = x - np.mean(x)
        f, psd = welch(x, fs=fs, nperseg=min(nperseg, len(x)))
        band = (f >= 0.5) & (f <= 6.0)
        if not np.any(band):
            return nans
        fg, pg = f[band], psd[band]
        k = int(np.argmax(pg))
        amp = pg[k]
        half = amp / 2
        lo = k
        while lo > 0 and pg[lo] > half:
            lo -= 1
        hi = k
        while hi < len(pg) - 1 and pg[hi] > half:
            hi += 1
        if (lo == 0 and pg[0] > half) or (hi == len(pg) - 1 and pg[-1] > half):
            width = np.nan
        else:
            width = fg[hi] - fg[lo]
            if width == 0:
                width = np.nan
        slope = amp / width if (width and not np.isnan(width)) else np.nan
        return {"dom_freq": float(fg[k]), "psd_amp": float(amp),
                "psd_width": float(width), "psd_slope": float(slope)}
    except Exception:
        return nans


def _step_freq_window(vm: np.ndarray, fs: int, f_low=0.5, f_high=4.0) -> float:
    if len(vm) < 2 * fs:
        return np.nan
    x = vm - np.mean(vm)
    freqs = np.fft.rfftfreq(len(x), d=1.0 / fs)
    spec = np.abs(np.fft.rfft(x))
    band = (freqs >= f_low) & (freqs <= f_high)
    if not np.any(band):
        return np.nan
    return float(freqs[band][np.argmax(spec[band])])


def arm_swing_window(vm: np.ndarray, fs: int) -> float:
    """Brink-Kjaer et al. (2023) arm-swing amplitude of one window."""
    from scipy.signal import find_peaks
    f_step = _step_freq_window(vm, fs)
    if np.isnan(f_step) or f_step <= 0:
        return np.nan
    dist = max(1, int(round(0.75 * fs / f_step)))
    pos, _ = find_peaks(vm, distance=dist)
    neg, _ = find_peaks(-vm, distance=dist)
    if len(pos) < 2 or len(neg) < 2:
        return np.nan
    return float(np.median(vm[pos]) - np.median(vm[neg]))


# ==========================================================================
# Per-window and per-bout features
# ==========================================================================
def bout_features(acc: np.ndarray, index: pd.DatetimeIndex, bouts: list,
                  models: Dict[str, Any], device: str, s: Dict[str, Any],
                  verbose: bool = True):
    """Window rows (ElderNet estimates per 10 s window) and bout rows
    (medians of the windows and signal features of the whole bout), as
    daily-living-gait-aging feature_extraction.py."""
    window_len = TARGET_FS * WINDOW_SEC
    step_len = int(TARGET_FS * (WINDOW_SEC - s["window_overlap_sec"]))
    samples_per_day = 24 * 3600 * TARGET_FS
    max_entropy = int(TARGET_FS * s["entropy_max_seconds"])

    kept, all_windows = [], []
    for b in bouts:
        a, e = b["start_sample"], min(b["end_sample"], len(acc))
        if e - a < window_len:
            continue
        w = _window_view(acc[a:e], window_len, step_len)
        if len(w) == 0:
            continue
        kept.append((b, a, e, len(w)))
        all_windows.append(w)
    window_rows, bout_rows = [], []
    if not kept:
        return window_rows, bout_rows

    stacked = np.concatenate(all_windows)
    _say(f"Gait quality on {len(stacked)} windows in {len(kept)} bouts...",
         verbose)
    preds = {name: _predict(models[name], stacked, device, int(s["batch_size"]))
             for name in QUALITY_MODELS}
    del stacked

    offset = 0
    for b, a, e, n_win in kept:
        sl = slice(offset, offset + n_win)
        offset += n_win
        speed = preds["gait_speed"][sl]
        cadence = preds["cadence"][sl]
        length = preds["gait_length"][sl]
        regularity = preds["regularity"][sl]
        steps = np.round(preds["step_count"][sl])

        vm = np.linalg.norm(acc[a:e], axis=1)
        arm = np.array([arm_swing_window(vm[k * step_len:k * step_len + window_len],
                                         TARGET_FS) for k in range(n_win)])
        psd = compute_psd_features(vm, TARGET_FS, nperseg=int(s["psd_nperseg"]))
        duration = (e - a) / TARGET_FS
        total_steps = np.round(np.median(steps / WINDOW_SEC) * duration)
        for k in range(n_win):
            ws = a + k * step_len
            sp, cd = float(speed[k]), float(cadence[k])
            window_rows.append({
                "bout_id": b["bout_id"], "window_id": k,
                "time": index[ws] if ws < len(index) else pd.NaT,
                "speed": sp, "cadence": cd,
                "gait_length": float(length[k]),
                "gait_length_indirect": 120 * sp / cd if cd > 0 else np.nan,
                "regularity_eldernet": float(regularity[k]),
                "step_count": float(steps[k]),
                "arm_swing_amplitude": float(arm[k]),
            })
        med_speed, med_cad = float(np.median(speed)), float(np.median(cadence))
        bout_rows.append({
            "bout_id": b["bout_id"],
            "start_time": index[a] if a < len(index) else pd.NaT,
            "end_time": index[e - 1] if e - 1 < len(index) else pd.NaT,
            "day": a // samples_per_day,
            "duration_sec": b["duration_sec"],
            "n_windows": n_win,
            "total_steps": float(total_steps),
            "speed": med_speed,
            "cadence": med_cad,
            "gait_length": float(np.median(length)),
            "gait_length_indirect": (120 * med_speed / med_cad
                                     if med_cad > 0 else np.nan),
            "regularity_eldernet": float(np.median(regularity)),
            "regularity_sp": calc_regularity(vm, TARGET_FS),
            "entropy": calc_sample_entropy(vm, m=int(s["entropy_m"]),
                                           r=float(s["entropy_r"]),
                                           max_samples=max_entropy),
            "dom_freq": psd["dom_freq"], "psd_amp": psd["psd_amp"],
            "psd_width": psd["psd_width"], "psd_slope": psd["psd_slope"],
            "pa_amplitude": float(np.mean(vm)),
            "pa_variability": float(np.std(vm)),
            "arm_swing_amplitude": (float(np.nanmedian(arm))
                                    if np.isfinite(arm).any() else np.nan),
        })
    return window_rows, bout_rows


def daily_pa(acc: np.ndarray, index: pd.DatetimeIndex) -> pd.DataFrame:
    """ENMO (mg) per full day of the processed signal: mean, SD and total
    daily physical activity (sum of 15 s epoch sums of ENMO in g)."""
    enmo = np.clip(np.linalg.norm(acc, axis=1) - 1.0, 0, None) * 1000
    per_day = 24 * 3600 * TARGET_FS
    n_days = len(enmo) // per_day
    if n_days == 0:
        return pd.DataFrame(columns=["day", "date", "daily_pa_mean",
                                     "daily_pa_std", "tdpa"])
    days = enmo[:n_days * per_day].reshape(n_days, per_day)
    epoch = TARGET_FS * 15
    tdpa = (enmo[:n_days * per_day] / 1000.0).reshape(-1, epoch).sum(axis=1)
    tdpa = tdpa.reshape(n_days, -1).sum(axis=1)
    return pd.DataFrame({
        "day": np.arange(n_days),
        # label each day by its middle sample, so a grid that starts a hair
        # before midnight cannot take the previous day's date
        "date": [index[d * per_day + per_day // 2].strftime("%Y-%m-%d")
                 for d in range(n_days)],
        "daily_pa_mean": days.mean(axis=1),
        "daily_pa_std": days.std(axis=1),
        "tdpa": tdpa,
    })


# ==========================================================================
# Person-level metrics (daily-living-gait-aging aggregate_subjects.py)
# ==========================================================================
LOG_TRANSFORM_METRICS = {"duration_sec", "total_steps", "psd_amp", "psd_slope"}
GLOBAL_RANGES = {
    "duration_sec": (np.log1p(10), np.log1p(500)),
    "total_steps": (np.log1p(5), np.log1p(500)),
    "psd_amp": (np.log1p(0), np.log1p(0.15)),
    "psd_slope": (np.log1p(0), np.log1p(0.5)),
    "speed": (0.1, 1.5),
    "cadence": (60, 140),
    "gait_length": (0.2, 1.5),
    "gait_length_indirect": (0.1, 1.5),
    "regularity_eldernet": (0, 0.8),
    "regularity_sp": (0, 0.85),
    "entropy": (0.3, 2.5),
    "dom_freq": (0.5, 4.0),
    "psd_width": (0.2, 1.0),
    "pa_amplitude": (0.98, 1.12),
}
N_BINS = 10
VAR_OF_VAR_METRICS = ["speed", "cadence", "gait_length", "gait_length_indirect",
                      "regularity_eldernet", "arm_swing_amplitude"]
CORE_METRICS = ["speed", "cadence", "gait_length", "gait_length_indirect",
                "regularity_eldernet"]
MIN_SAMPLE_SIZE = 30
BOUT_METRICS = [
    "duration_sec", "speed", "cadence", "gait_length", "gait_length_indirect",
    "regularity_eldernet", "regularity_sp", "entropy", "dom_freq", "psd_amp",
    "psd_width", "psd_slope", "pa_amplitude", "pa_variability", "total_steps",
    "arm_swing_amplitude",
]


def _maybe_log(data, metric):
    return np.log1p(data) if metric in LOG_TRANSFORM_METRICS else data


def lmom_ratios(x: np.ndarray, nmom: int = 4) -> np.ndarray:
    """Sample L-moments l1, l2 and ratios t3, t4 (unbiased probability
    weighted moments; as lmoments3.lmom_ratios)."""
    x = np.sort(np.asarray(x, dtype=float))
    n = len(x)
    i = np.arange(1, n + 1, dtype=float)
    b0 = x.mean()
    b1 = np.sum((i - 1) / (n - 1) * x) / n
    b2 = np.sum((i - 1) * (i - 2) / ((n - 1) * (n - 2)) * x) / n
    b3 = np.sum((i - 1) * (i - 2) * (i - 3)
                / ((n - 1) * (n - 2) * (n - 3)) * x) / n
    l1 = b0
    l2 = 2 * b1 - b0
    l3 = 6 * b2 - 6 * b1 + b0
    l4 = 20 * b3 - 30 * b2 + 12 * b1 - b0
    return np.array([l1, l2, l3 / l2, l4 / l2])


def _calc_stats(data, prefix: str, robust: bool = True,
                metric: Optional[str] = None) -> dict:
    from scipy.stats import kurtosis, median_abs_deviation, skew
    data = np.asarray(data, dtype=float).ravel()
    data = data[np.isfinite(data)]
    names = ["median", "mean", "std", "p10", "p90", "kurtosis", "skewness",
             "range", "iqr", "cv"]
    if robust:
        names += ["mad", "l_skewness", "l_kurtosis"]
    if len(data) == 0:
        return {f"{prefix}{s}": np.nan for s in names}
    n = len(data)
    out = {
        f"{prefix}median": float(np.median(data)),
        f"{prefix}mean": float(np.mean(data)),
        f"{prefix}std": float(np.std(data)),
        f"{prefix}p10": float(np.percentile(data, 10)),
        f"{prefix}p90": float(np.percentile(data, 90)),
        f"{prefix}range": float(np.ptp(data)),
        f"{prefix}iqr": float(np.percentile(data, 75) - np.percentile(data, 25)),
    }
    shape = _maybe_log(data, metric)
    shape_mean = np.mean(shape)
    out[f"{prefix}kurtosis"] = float(kurtosis(shape)) if n > 3 else np.nan
    out[f"{prefix}skewness"] = float(skew(shape)) if n > 3 else np.nan
    out[f"{prefix}cv"] = (float(np.std(shape) / shape_mean)
                          if shape_mean != 0 else np.nan)
    if robust:
        out[f"{prefix}mad"] = (float(median_abs_deviation(data))
                               if n >= MIN_SAMPLE_SIZE else np.nan)
        ls = lk = np.nan
        if n >= MIN_SAMPLE_SIZE:
            with np.errstate(divide="ignore", invalid="ignore"):
                r = lmom_ratios(shape)
            ls = float(r[2]) if np.isfinite(r[2]) else np.nan
            lk = float(r[3]) if np.isfinite(r[3]) else np.nan
        out[f"{prefix}l_skewness"] = ls
        out[f"{prefix}l_kurtosis"] = lk
    return out


def _with_day(bouts: pd.DataFrame) -> pd.DataFrame:
    df = bouts.copy()
    df["start_time"] = pd.to_datetime(df["start_time"])
    df["date"] = df["start_time"].dt.date
    return df


def _distribution_shape(bouts: pd.DataFrame) -> dict:
    from scipy.stats import entropy, norm, wasserstein_distance
    try:
        import diptest
    except ImportError:
        diptest = None
        logger.warning("diptest is not installed: dip statistics are NaN")
    out = {}
    for metric in CORE_METRICS:
        p = f"dist_{metric}_"
        out.update({f"{p}dip_stat": np.nan, f"{p}dip_pvalue": np.nan,
                    f"{p}shannon_entropy": np.nan,
                    f"{p}wasserstein_to_normal": np.nan})
        if metric not in bouts.columns:
            continue
        raw = bouts[metric].dropna().to_numpy(dtype=float)
        if len(raw) < MIN_SAMPLE_SIZE:
            continue
        data = _maybe_log(raw, metric)
        if diptest is not None:
            try:
                d, pv = diptest.diptest(data)
                out[f"{p}dip_stat"], out[f"{p}dip_pvalue"] = float(d), float(pv)
            except Exception:
                pass
        lo, hi = GLOBAL_RANGES[metric]
        counts, _ = np.histogram(data, bins=np.linspace(lo, hi, N_BINS + 1))
        if counts.sum() > 0:
            out[f"{p}shannon_entropy"] = float(
                entropy(counts / counts.sum() + 1e-10))
        mu, sigma = norm.fit(data)
        if sigma > 0:
            # the global seed, as upstream, so the reference sample matches
            np.random.seed(42)
            sample = norm.rvs(loc=mu, scale=sigma, size=len(data))
            out[f"{p}wasserstein_to_normal"] = float(
                wasserstein_distance(data, sample))
    return out


def _between_day_stability(df: pd.DataFrame) -> dict:
    from scipy.stats import wasserstein_distance
    out = {}
    for metric in CORE_METRICS:
        out[f"stability_{metric}_mean_wasserstein"] = np.nan
        out[f"stability_{metric}_std_wasserstein"] = np.nan
        out[f"stability_{metric}_n_day_pairs"] = 0
    if df.empty:
        return out
    days = df["date"].unique()
    if len(days) < 2:
        return out
    for metric in CORE_METRICS:
        daily = {}
        for day in days:
            vals = df.loc[df["date"] == day, metric].dropna().to_numpy(float)
            if len(vals) >= MIN_SAMPLE_SIZE:
                daily[day] = _maybe_log(vals, metric)
        if len(daily) < 2:
            continue
        dist = [wasserstein_distance(daily[a], daily[b])
                for a, b in combinations(list(daily), 2)]
        out[f"stability_{metric}_mean_wasserstein"] = float(np.mean(dist))
        out[f"stability_{metric}_std_wasserstein"] = float(np.std(dist))
        out[f"stability_{metric}_n_day_pairs"] = len(dist)
    return out


def _bout_volume(df: pd.DataFrame) -> dict:
    out = {}
    for p in ("daily_n_bouts_", "daily_n_bouts_gt30s_", "daily_n_bouts_gt60s_"):
        out.update(_calc_stats(np.array([]), p))
    if df.empty:
        return out
    dates = df["date"].unique()
    out.update(_calc_stats(df.groupby("date").size().to_numpy(), "daily_n_bouts_"))
    for sec in (30, 60):
        sub = df[df["duration_sec"] > sec]
        counts = (sub.groupby("date").size().reindex(dates, fill_value=0)
                  .to_numpy() if not sub.empty else np.zeros(len(dates)))
        out.update(_calc_stats(counts, f"daily_n_bouts_gt{sec}s_"))
    return out


def _time_of_day(df: pd.DataFrame) -> dict:
    out = {f"tod_{p}_proportion": np.nan
           for p in ("morning", "afternoon", "evening", "night")}
    out.update({f"tod_{p}_n_bouts": 0
                for p in ("morning", "afternoon", "evening", "night")})
    if df.empty:
        return out
    hour = df["start_time"].dt.hour
    n = len(df)
    for name, (a, b) in {"morning": (6, 12), "afternoon": (12, 17),
                         "evening": (17, 24), "night": (0, 6)}.items():
        k = int(((hour >= a) & (hour < b)).sum())
        out[f"tod_{name}_n_bouts"] = k
        out[f"tod_{name}_proportion"] = k / n
    return out


def _var_of_var(windows: pd.DataFrame) -> dict:
    out = {}
    for metric in VAR_OF_VAR_METRICS:
        out[f"var_var_{metric}_median"] = np.nan
        out[f"var_var_{metric}_std"] = np.nan
        if windows.empty or metric not in windows.columns:
            continue
        sds = []
        for _, g in windows.groupby("bout_id"):
            v = g[metric].dropna().to_numpy(float)
            if len(v) >= 5:
                sds.append(float(np.std(v)))
        if sds:
            out[f"var_var_{metric}_median"] = float(np.median(sds))
            out[f"var_var_{metric}_std"] = float(np.std(sds))
    return out


def aggregate(bouts: pd.DataFrame, windows: pd.DataFrame,
              daily: pd.DataFrame) -> Dict[str, Any]:
    """Person-level metrics of one recording.  Bouts longer than 10,000 s or
    with a mean magnitude above 5 g are dropped first, as upstream."""
    bouts = pd.DataFrame(bouts)
    windows = pd.DataFrame(windows)
    daily = pd.DataFrame(daily)
    if not bouts.empty:
        bouts = bouts[(bouts["duration_sec"] <= 10000)
                      & (bouts["pa_amplitude"] <= 5)]
    row: Dict[str, Any] = {"wear_days": int(len(daily))}
    df = _with_day(bouts) if not bouts.empty else bouts
    if df.empty:
        row.update(_calc_stats(np.array([]), "daily_walking_", robust=False))
        row.update(_calc_stats(np.array([]), "daily_step_count_", robust=False))
    else:
        row.update(_calc_stats(
            (df.groupby("date")["duration_sec"].sum() / 60).to_numpy(),
            "daily_walking_", robust=False))
        row.update(_calc_stats(df.groupby("date")["total_steps"].sum().to_numpy(),
                               "daily_step_count_", robust=False))
    for metric in BOUT_METRICS:
        data = (bouts[metric].dropna().to_numpy(float)
                if metric in bouts.columns else np.array([]))
        row.update(_calc_stats(data, f"bout_{metric}_", metric=metric))
    row.update(_distribution_shape(bouts))
    row.update(_between_day_stability(df))
    row.update(_bout_volume(df))
    row.update(_time_of_day(df))
    row.update(_var_of_var(windows))
    for key in ("daily_pa_mean", "daily_pa_std", "tdpa"):
        data = (daily[key].to_numpy(float) if key in daily.columns
                else np.array([]))
        row.update(_calc_stats(data, f"{key}_", robust=False))
    row["n_bouts"] = int(len(bouts))
    return row


# ==========================================================================
# Everything
# ==========================================================================
def _clean(info: Dict[str, Any]) -> Dict[str, Any]:
    out = {}
    for k, v in info.items():
        if hasattr(v, "isoformat"):
            v = v.isoformat()
        elif isinstance(v, (np.floating, np.integer, np.bool_)):
            v = v.item()
        if isinstance(v, float) and math.isnan(v):
            v = None
        out[k] = v
    return out


def _fmt_times(frame: pd.DataFrame, cols) -> pd.DataFrame:
    for c in cols:
        if c in frame.columns:
            frame[c] = pd.to_datetime(frame[c]).dt.strftime(
                "%Y-%m-%d %H:%M:%S.%f")
    return frame


def run(data: Any, models: Dict[str, Any], preset: str = "dlgi",
        settings: Optional[Dict[str, Any]] = None,
        sample_rate: Optional[float] = None,
        csv_txyz: str = "time,x,y,z", csv_start_row: int = 0,
        csv_date_format: Optional[str] = None, use_temperature: bool = True,
        return_seconds: bool = False, verbose: bool = True) -> Dict[str, Any]:
    s = settings_for(preset, **(settings or {}))
    if float(models.get("_cadence_max_mu", s["cadence_max_mu"])) != \
            float(s["cadence_max_mu"]):
        raise ValueError(
            f"The cadence model was loaded with max_mu = "
            f"{models['_cadence_max_mu']}, but these settings need "
            f"{s['cadence_max_mu']}; load the models with the same value.")
    device = models.get("_device", "cpu")
    raw, info = read_raw(data, csv_txyz=csv_txyz,
                         csv_start_row=int(csv_start_row or 0),
                         csv_date_format=csv_date_format,
                         use_temperature=use_temperature, verbose=verbose)
    if len(raw) == 0:
        raise ValueError("No data to process.")
    vm = np.linalg.norm(raw[["x", "y", "z"]].to_numpy()[:100000], axis=1)
    vm = vm[np.isfinite(vm)]
    if len(vm) and not (0.5 < float(np.median(vm)) < 2.0):
        logger.warning("Median acceleration magnitude is %.3f: the models "
                       "need data in g (divide m/s^2 by 9.81).",
                       float(np.median(vm)))
    out: Dict[str, Any] = {"settings": s}
    processed = preprocess(raw, info, s, sample_rate=sample_rate,
                           verbose=verbose)
    del raw
    empty_w = pd.DataFrame(columns=["bout_id", "window_id", "time"])
    empty_b = pd.DataFrame(columns=["bout_id", "start_time", "end_time"])
    if processed is None:
        info["Processed"] = False
        out.update(windows=empty_w, bouts=empty_b,
                   daily=daily_pa(np.empty((0, 3)), pd.DatetimeIndex([])),
                   features=None, info=_clean(info))
        return out
    info["Processed"] = True
    acc = processed[["x", "y", "z"]].to_numpy(dtype=float)
    index = processed.index
    del processed
    info["ProcessedStart"] = index[0].strftime("%Y-%m-%d %H:%M:%S.%f")
    info["ProcessedHours"] = round(len(acc) / (TARGET_FS * 3600), 3)

    pred = detect_gait(acc, models["gait_detection"], device, s, info, verbose)
    seconds = window_predictions_to_seconds(pred, WINDOW_SEC)
    merged = merge_bouts(seconds, int(s["min_bout_duration_sec"]),
                         int(s["merge_gap_sec"]))
    bouts = find_bouts(merged)
    info["GaitWindows"] = int(pred.sum())
    info["Windows"] = int(len(pred))
    info["WalkingSeconds"] = int(merged.sum())
    _say(f"{len(bouts)} bouts, {merged.sum() / 60:.1f} min walking", verbose)

    window_rows, bout_rows = bout_features(acc, index, bouts, models, device,
                                           s, verbose)
    windows = pd.DataFrame(window_rows) if window_rows else empty_w
    bout_df = pd.DataFrame(bout_rows) if bout_rows else empty_b
    daily = daily_pa(acc, index)
    features = aggregate(bout_df, windows, daily)
    out["windows"] = _fmt_times(windows, ["time"])
    out["bouts"] = _fmt_times(bout_df, ["start_time", "end_time"])
    out["daily"] = daily
    out["features"] = features
    if return_seconds:
        n = len(merged)
        out["seconds"] = pd.DataFrame({
            "time": index[np.minimum(np.arange(n) * TARGET_FS, len(index) - 1)]
            .strftime("%Y-%m-%d %H:%M:%S.%f"),
            "walking": merged.astype(int)})
    out["info"] = _clean(info)
    return out


def aggregate_from_r(bouts: pd.DataFrame, windows: pd.DataFrame,
                     daily: pd.DataFrame) -> Dict[str, Any]:
    return aggregate(bouts, windows, daily)
