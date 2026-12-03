"""
Pipeline used by the R package `harnet` to run the self-supervised
`harnet5`, `harnet10` and `harnet30` models from
https://github.com/OxWearables/ssl-wearables on accelerometer data.

Every input type (a device file read by actipy, a CSV file, a pickle file or
an R data.frame passed directly as arrays) is first turned into the same raw
DataFrame (DatetimeIndex of naive clock times, float32 x/y/z in g) and then
goes through exactly the same steps, in the same order, as
``actipy.read_device()``:

    quality_control -> lowpass -> calibrate_gravity -> flag_nonwear ->
    resample -> (start_time/end_time) -> windows -> model

``actipy.read_device()`` runs ``quality_control`` but ``actipy.process()``
(the usual route for CSV files) does not, and device files and CSVs have been
filtered differently in other OxWearables tools. Doing the reading here with
all processing switched off, and the processing in one place, avoids results
that depend on how the same recording was supplied.
"""

import math
import pathlib
from typing import Any, Dict, Optional, Tuple

import numpy as np
import pandas as pd

SSL_SAMPLE_RATE = 30  # all harnet models expect 30 Hz input
EPOCH_LENGTHS = (5, 10, 30)
HUB_REPO = "OxWearables/ssl-wearables"
# Tag of OxWearables/ssl-wearables used by actinet, asleep and stepcount;
# the weights and hubconf.py are identical to the latest commit (150550e)
HUB_REF = "v1.0.0"
DEVICE_EXTENSIONS = (".cwa", ".gt3x", ".bin")
TABLE_EXTENSIONS = (".csv", ".pkl", ".pickle", ".parquet")
COMPRESSED_EXTENSIONS = (".gz", ".xz", ".lzma", ".bz2", ".zip")


def _say(msg: str, verbose: bool) -> None:
    if verbose:
        print(msg, flush=True)


# --------------------------------------------------------------------------
# Reading: raw data only, no filtering/calibration/resampling
# --------------------------------------------------------------------------
def file_type(filepath: str) -> str:
    p = pathlib.Path(filepath)
    ftype = p.suffix.lower()
    if ftype in COMPRESSED_EXTENSIONS:
        ftype = pathlib.Path(p.stem).suffix.lower()
    return ftype


OPTIONAL_COLUMNS = ("temperature",)


def _standardise(data: pd.DataFrame, use_temperature: bool = True,
                 copy: bool = False) -> pd.DataFrame:
    """
    DatetimeIndex of naive clock times named 'time', float32 x, y, z, and
    'temperature' if present and ``use_temperature``. actipy's gravity
    calibration uses temperature when the column exists, so it must be kept
    (or dropped) the same way for every input type.
    """
    if not isinstance(data.index, pd.DatetimeIndex):
        cols = {c.lower(): c for c in data.columns}
        tcol = None
        for cand in ("time", "header_timestamp", "header_time_stamp",
                     "timestamp"):
            if cand in cols:
                tcol = cols[cand]
                break
        if tcol is None:
            raise ValueError(
                "Data must have a DatetimeIndex or a time column "
                "(time, HEADER_TIMESTAMP, HEADER_TIME_STAMP or timestamp)."
            )
        data = data.set_index(tcol)
        data.index = pd.to_datetime(data.index)
    data.columns = [str(c).lower() for c in data.columns]
    missing = [c for c in ("x", "y", "z") if c not in data.columns]
    if missing:
        raise ValueError(f"Data is missing columns: {missing}")
    index = data.index
    if index.tz is not None:
        # keep the recorded clock time, as device files do
        index = index.tz_localize(None)
    index = index.astype("datetime64[ns]")
    cols = ["x", "y", "z"]
    if use_temperature:
        cols += [c for c in OPTIONAL_COLUMNS if c in data.columns]
    # copy=True for data that belong to the caller, since processing is
    # done in place
    out = pd.DataFrame(
        {c: np.array(data[c].to_numpy(), dtype=np.float32, copy=copy)
         for c in cols},
        index=pd.DatetimeIndex(index, name="time"),
        copy=False,
    )
    return out


def read_table(
    filepath: str,
    csv_txyz: str = "time,x,y,z",
    csv_txyz_idxs: Optional[str] = None,
    csv_start_row: int = 0,
    csv_date_format: Optional[str] = None,
    use_temperature: bool = True,
) -> pd.DataFrame:
    ftype = file_type(filepath)
    if ftype == ".csv":
        if csv_txyz_idxs is not None:
            idxs = [int(i) for i in str(csv_txyz_idxs).split(",")]
            if len(idxs) != 4 or any(i < 0 for i in idxs):
                raise ValueError(
                    "csv_txyz_idxs must be 4 comma-separated non-negative "
                    f"integers, got: '{csv_txyz_idxs}'"
                )
            header = pd.read_csv(
                filepath, nrows=0, skiprows=csv_start_row
            ).columns.tolist()
            if max(idxs) >= len(header):
                raise ValueError(
                    f"Column index {max(idxs)} out of range. "
                    f"CSV has {len(header)} columns."
                )
            tcol, xcol, ycol, zcol = [header[i] for i in idxs]
        else:
            tcol, xcol, ycol, zcol = [
                s.strip() for s in str(csv_txyz).split(",")
            ]
        return read_csv_chunked(
            filepath, tcol, xcol, ycol, zcol,
            csv_start_row=csv_start_row, csv_date_format=csv_date_format,
            use_temperature=use_temperature,
        )
    elif ftype in (".pkl", ".pickle"):
        data = pd.read_pickle(filepath)
    elif ftype == ".parquet":
        data = pd.read_parquet(filepath)
    else:
        raise ValueError(f"Unknown table format: {ftype}")
    return _standardise(data, use_temperature=use_temperature)


CSV_CHUNK_ROWS = 2_000_000


def _guess_date_format(value: str) -> Optional[str]:
    try:
        from pandas.tseries.api import guess_datetime_format
    except ImportError:  # pandas < 2.2
        from pandas.core.tools.datetimes import guess_datetime_format
    return guess_datetime_format(str(value))


def _time_to_ns(time: pd.Series, date_format: Optional[str]) -> np.ndarray:
    parsed = pd.to_datetime(time, format=date_format)
    if getattr(parsed.dt, "tz", None) is not None:
        parsed = parsed.dt.tz_localize(None)
    return parsed.to_numpy().astype("datetime64[ns]").view("int64")


def read_csv_chunked(
    filepath: str,
    tcol: str, xcol: str, ycol: str, zcol: str,
    csv_start_row: int = 0,
    csv_date_format: Optional[str] = None,
    use_temperature: bool = True,
    chunk_rows: int = CSV_CHUNK_ROWS,
) -> pd.DataFrame:
    """
    Read a CSV in chunks so that the time column is never held in memory
    as text for the whole recording; only the parsed int64 times and
    float32 values are kept.  The date format is guessed once, from the
    first time stamp, so every chunk is parsed the same way.
    """
    header = pd.read_csv(
        filepath, nrows=0, skiprows=csv_start_row
    ).columns.tolist()
    extra = [c for c in header
             if use_temperature and str(c).lower() in OPTIONAL_COLUMNS]
    value_cols = [xcol, ycol, zcol] + extra
    names = ["x", "y", "z"] + [str(c).lower() for c in extra]
    dtype = {c: "float64" for c in value_cols}
    dtype[tcol] = str
    reader = pd.read_csv(
        filepath,
        usecols=[tcol] + value_cols,
        skiprows=csv_start_row,
        dtype=dtype,
        chunksize=int(chunk_rows),
    )
    times, values = [], {nm: [] for nm in names}
    date_format = csv_date_format
    for chunk in reader:
        if len(chunk) == 0:
            continue
        if date_format is None:
            date_format = _guess_date_format(chunk[tcol].iloc[0])
            if date_format is None:
                date_format = "ISO8601"
        times.append(_time_to_ns(chunk[tcol], date_format))
        for col, nm in zip(value_cols, names):
            values[nm].append(chunk[col].to_numpy(dtype=np.float32))
        del chunk
    if times:
        ns = np.concatenate(times)
        cols = {nm: np.concatenate(v) for nm, v in values.items()}
    else:
        ns = np.empty(0, dtype="int64")
        cols = {nm: np.empty(0, dtype=np.float32) for nm in names}
    del times, values
    index = pd.DatetimeIndex(ns.view("datetime64[ns]"), name="time")
    return pd.DataFrame(cols, index=index, copy=False)


def from_arrays(time_us: Any, x: Any, y: Any, z: Any,
                temperature: Any = None) -> pd.DataFrame:
    """
    Build the raw DataFrame from arrays sent directly from R.

    ``time_us`` holds clock times as microseconds since 1970-01-01 (the
    clock time in the data's time zone, i.e. without a UTC offset), as
    doubles. CSVs written by R carry the same microseconds as text, so both
    routes give identical time stamps.
    """
    t = np.asarray(time_us, dtype=np.float64)  # a view of R's memory
    ns = np.empty(t.shape[0], dtype="int64")
    step = 1_000_000
    for i in range(0, t.shape[0], step):
        # integer microseconds first: t * 1000 as a double would lose
        # precision (> 2^53)
        ns[i:i + step] = np.rint(t[i:i + step]).astype("int64") * 1000
    index = pd.DatetimeIndex(ns.view("datetime64[ns]"), name="time")
    cols = {"x": np.asarray(x, dtype=np.float32),
            "y": np.asarray(y, dtype=np.float32),
            "z": np.asarray(z, dtype=np.float32)}
    if temperature is not None:
        cols["temperature"] = np.asarray(temperature, dtype=np.float32)
    return pd.DataFrame(cols, index=index, copy=False)


def read_raw(
    data: Any,
    csv_txyz: str = "time,x,y,z",
    csv_txyz_idxs: Optional[str] = None,
    csv_start_row: int = 0,
    csv_date_format: Optional[str] = None,
    use_temperature: bool = True,
    verbose: bool = True,
) -> Tuple[pd.DataFrame, Dict[str, Any]]:
    """Raw x/y/z with no processing, and what is known about the source."""
    info: Dict[str, Any] = {}
    if isinstance(data, dict):
        _say("Using data passed from R...", verbose)
        temp = data.get("temperature") if use_temperature else None
        raw = from_arrays(data["time_us"], data["x"], data["y"], data["z"],
                          temperature=temp)
        info["Filename"] = ""
        info["Device"] = "data.frame"
        return raw, info
    if isinstance(data, pd.DataFrame):
        info["Filename"] = ""
        info["Device"] = "DataFrame"
        return _standardise(data, use_temperature=use_temperature,
                            copy=True), info

    filepath = str(data)
    ftype = file_type(filepath)
    info["Filename"] = filepath
    info["Filesize(MB)"] = round(
        pathlib.Path(filepath).stat().st_size / (1024 * 1024), 1
    )
    if ftype in DEVICE_EXTENSIONS:
        import actipy
        _say("Reading device file...", verbose)
        # all processing off: it is done once, below, for every input type
        raw, dinfo = actipy.read_device(
            filepath,
            lowpass_hz=None,
            calibrate_gravity=False,
            detect_nonwear=False,
            resample_hz=None,
            verbose=verbose,
        )
        info.update(dinfo)
        raw = _standardise(raw, use_temperature=use_temperature)
        return raw, info
    if ftype in TABLE_EXTENSIONS:
        _say("Reading table file...", verbose)
        raw = read_table(
            filepath,
            csv_txyz=csv_txyz,
            csv_txyz_idxs=csv_txyz_idxs,
            csv_start_row=csv_start_row,
            csv_date_format=csv_date_format,
            use_temperature=use_temperature,
        )
        info["Device"] = ftype
        return raw, info
    raise ValueError(f"Unknown file format: {ftype}")


def infer_sample_rate(index: pd.DatetimeIndex) -> float:
    """Same estimate as actipy: mean of the inter-quartile sample gaps."""
    tdiff = index.to_series().diff()
    q1, q3 = tdiff.quantile([0.25, 0.75])
    tdiff = tdiff[(q1 <= tdiff) & (tdiff <= q3)]
    return float(pd.Timedelta("1s") / pd.Timedelta(tdiff.mean()))


# --------------------------------------------------------------------------
# Processing: identical for every input type
# --------------------------------------------------------------------------
def _inplace_kwargs(fun: Any) -> Dict[str, Any]:
    """
    ``_inplace=True`` if this actipy function accepts it.  The data are
    harnet's own copy, so modifying them saves a full copy per step; the
    results are identical (actipy.read_device() does the same).
    """
    import inspect
    try:
        if "_inplace" in inspect.signature(fun).parameters:
            return {"_inplace": True}
    except (TypeError, ValueError):
        pass
    return {}


def process(
    raw: Any,
    info: Dict[str, Any],
    sample_rate: Optional[float] = None,
    lowpass_hz: Optional[float] = None,
    calibrate_gravity: bool = True,
    detect_nonwear: bool = True,
    resample_hz: Any = SSL_SAMPLE_RATE,
    start_first_complete_minute: bool = False,
    calibrate_gravity_kwargs: Optional[Dict[str, Any]] = None,
    flag_nonwear_kwargs: Optional[Dict[str, Any]] = None,
    start_time: Any = None,
    end_time: Any = None,
    verbose: bool = True,
) -> Tuple[pd.DataFrame, Dict[str, Any]]:
    from actipy import processing as P

    # ``raw`` may be a one-element list, so the caller holds no reference
    # and the raw data can be freed as soon as they are processed
    if isinstance(raw, list):
        raw = raw.pop()

    if sample_rate is None:
        if "SampleRate" in info and info["SampleRate"]:
            sample_rate = float(info["SampleRate"])
            info["SampleRateSource"] = "device"
        else:
            sample_rate = infer_sample_rate(raw.index)
            info["SampleRateSource"] = "inferred"
    else:
        info["SampleRateSource"] = "user"
    sample_rate = float(sample_rate)
    info["SampleRate"] = sample_rate

    _say("Quality control...", verbose)
    data, info_qc = P.quality_control(raw, sample_rate)
    del raw
    info_qc.pop("ReadErrors", None)
    info.update(info_qc)
    if len(data) == 0:
        raise ValueError("No data to process.")

    if lowpass_hz not in (None, False):
        _say("Lowpass filter...", verbose)
        data, i = P.lowpass(data, sample_rate, float(lowpass_hz),
                            **_inplace_kwargs(P.lowpass))
        info.update(i)

    if calibrate_gravity:
        _say("Gravity calibration...", verbose)
        data, i = P.calibrate_gravity(
            data, return_coeffs=False,
            **_inplace_kwargs(P.calibrate_gravity),
            **(calibrate_gravity_kwargs or {})
        )
        info.update(i)

    if detect_nonwear:
        _say("Nonwear detection...", verbose)
        data, i = P.flag_nonwear(data, **_inplace_kwargs(P.flag_nonwear),
                                 **(flag_nonwear_kwargs or {}))
        info.update(i)

    if resample_hz not in (None, False):
        _say("Resampling...", verbose)
        rate = sample_rate if resample_hz in ("uniform", True) \
            else float(resample_hz)
        data, i = P.resample(
            data, rate,
            start_first_complete_minute=start_first_complete_minute,
        )
        info.update(i)
        info["ResampleRate"] = rate
    else:
        info["ResampleRate"] = sample_rate

    # time bounds applied after calibration/nonwear use the whole recording
    if start_time is not None:
        data = data.loc[pd.Timestamp(start_time):]
    if end_time is not None:
        data = data.loc[:pd.Timestamp(end_time)]
    if len(data) == 0:
        raise ValueError("The selected time interval does not contain data.")
    return data, info


def resize(x: np.ndarray, length: int, axis: int = 1) -> np.ndarray:
    """Linear interpolation to a new window length (as in actinet)."""
    from scipy.interpolate import interp1d
    t_orig = np.linspace(0, 1, x.shape[axis], endpoint=True)
    t_new = np.linspace(0, 1, length, endpoint=True)
    return interp1d(t_orig, x, kind="linear", axis=axis,
                    assume_sorted=True)(t_new)


def window_bounds(
    index: pd.DatetimeIndex, epoch_len: int, origin: str = "start"
) -> Tuple[np.ndarray, np.ndarray, pd.DatetimeIndex]:
    """
    First row, number of rows and start time of each window: the same bins
    as ``pandas.Series.resample(f"{epoch_len}s", origin=origin)`` (closed
    on the left, empty bins kept), found by binary search of the sorted time
    index instead of grouping every row.
    """
    step = int(epoch_len) * 1_000_000_000
    ns = index.asi8
    if len(ns) == 0:
        empty = np.empty(0, dtype=np.int64)
        return empty, empty, pd.DatetimeIndex([], name="time")
    t0, t1 = int(ns[0]), int(ns[-1])
    if origin == "start":
        first = t0
    else:
        if origin == "start_day":
            org = int(pd.Timestamp(t0).normalize().value)
        elif origin == "epoch":
            org = 0
        else:
            raise ValueError("origin must be 'start', 'start_day' or 'epoch'")
        first = org + ((t0 - org) // step) * step
    n_windows = (t1 - first) // step + 1
    edges = first + step * np.arange(n_windows + 1, dtype=np.int64)
    pos = np.searchsorted(ns, edges, side="left")
    times = pd.DatetimeIndex(edges[:-1].view("datetime64[ns]"), name="time")
    return pos[:-1].astype(np.int64), np.diff(pos).astype(np.int64), times


def make_windows(
    data: pd.DataFrame,
    epoch_len: int,
    sample_rate: float,
    min_window_fraction: float = 0.5,
    origin: str = "start",
    verbose: bool = True,
) -> Tuple[np.ndarray, pd.DatetimeIndex]:
    """
    Split into ``epoch_len``-second windows, shape (n, 3, 30 * epoch_len).

    Windows with more than ``min_window_fraction`` of the expected samples
    are wrap-padded (as in actinet); shorter windows, and windows containing
    NaN (e.g. nonwear), are all NaN and not given to the model.
    """
    _say("Defining windows...", verbose)
    window_len = int(round(epoch_len * sample_rate))
    ssl_len = int(SSL_SAMPLE_RATE * epoch_len)
    # views of the columns, no copy
    axes = [data[c].to_numpy(dtype=np.float32, copy=False)
            for c in ("x", "y", "z")]
    starts, counts, times = window_bounds(data.index, epoch_len, origin)
    X = np.full((len(times), 3, window_len), np.nan, dtype=np.float32)
    for k, (s, n) in enumerate(zip(starts, counts)):
        if n == 0:
            continue
        s = int(s)
        n = int(n)
        if n >= window_len:
            for a, v in enumerate(axes):
                X[k, a] = v[s:s + window_len]
        elif n > window_len * min_window_fraction:
            for a, v in enumerate(axes):
                X[k, a] = np.resize(v[s:s + n], window_len)  # wrap-pad
    if window_len != ssl_len:
        X = resize(X, ssl_len, axis=2).astype(np.float32)
    return X, times


# --------------------------------------------------------------------------
# Model
# --------------------------------------------------------------------------
def _device(device: Optional[str]) -> str:
    import torch
    if device:
        return device
    if torch.cuda.is_available():
        return "cuda:0"
    mps = getattr(torch.backends, "mps", None)
    if mps is not None and mps.is_available():
        return "mps"
    return "cpu"


def load_model(
    epoch_len: int = 30,
    class_num: int = 2,
    pretrained: bool = True,
    repo_dir: Optional[str] = None,
    repo: str = HUB_REPO,
    ref: Optional[str] = HUB_REF,
    weights_path: Optional[str] = None,
    checkpoint_path: Optional[str] = None,
    device: Optional[str] = None,
    force_reload: bool = False,
    hub_dir: Optional[str] = None,
    trust_repo: bool = True,
    verbose: bool = True,
) -> Any:
    """
    Load ``harnet{epoch_len}`` through ``torch.hub``.

    The pretrained weights cover the self-supervised feature extractor only;
    the classifier head is randomly initialised upstream. ``weights_path`` is
    a ``state_dict`` (e.g. a fine-tuned model) loaded after the pretrained
    weights; keys starting ``module.`` are renamed. ``checkpoint_path`` is
    an upstream pretrained checkpoint (``mtl_*_best.mdl``, e.g. from
    ``hn_download_model()`` in R) used instead of the repository's copy.
    """
    import torch
    epoch_len = int(epoch_len)
    if epoch_len not in EPOCH_LENGTHS:
        raise ValueError(f"epoch_len must be one of {EPOCH_LENGTHS}")
    device = _device(device)
    if hub_dir:
        torch.hub.set_dir(hub_dir)
    name = f"harnet{epoch_len}"
    use_repo_weights = bool(pretrained) and not checkpoint_path
    kwargs = dict(class_num=int(class_num), pretrained=use_repo_weights,
                  my_device=device)
    if repo_dir:
        model = torch.hub.load(str(repo_dir), name, source="local",
                               verbose=verbose, **kwargs)
    else:
        repo_ref = f"{repo}:{ref}" if ref else repo
        try:
            model = torch.hub.load(
                repo_ref, name, source="github", force_reload=force_reload,
                trust_repo=trust_repo, skip_validation=True,
                verbose=verbose, **kwargs,
            )
        except TypeError:  # torch < 1.12 has no trust_repo
            model = torch.hub.load(
                repo_ref, name, source="github", force_reload=force_reload,
                skip_validation=True, verbose=verbose, **kwargs,
            )
    if checkpoint_path:
        load_checkpoint(model, checkpoint_path, device=device,
                        verbose=verbose)
    if weights_path:
        state = torch.load(str(weights_path), map_location=device)
        if isinstance(state, dict) and "state_dict" in state:
            state = state["state_dict"]
        state = {
            (k[len("module."):] if k.startswith("module.") else k): v
            for k, v in state.items()
        }
        model.load_state_dict(state, strict=True)
    model.to(device)
    model.eval()
    return model


def load_checkpoint(model: Any, checkpoint_path: str, device: str = "cpu",
                    verbose: bool = True) -> Any:
    """
    Load an upstream ``mtl_*_best.mdl`` checkpoint into the feature
    extractor, as ``hubconf.load_weights(is_dist=True, name_start_idx=1)``
    does: drop the first component of each key and keep only keys of the
    model outside the classifier.
    """
    import torch
    state = torch.load(str(checkpoint_path), map_location=device)
    state = {".".join(k.split(".")[1:]): v for k, v in state.items()}
    model_dict = model.state_dict()
    state = {k: v for k, v in state.items()
             if k in model_dict and k.split(".")[0] != "classifier"}
    if not state:
        raise ValueError(f"No weights in {checkpoint_path} match the model")
    model_dict.update(state)
    model.load_state_dict(model_dict)
    _say(f"{len(state)} Weights loaded", verbose)
    return model


def model_info(model: Any) -> Dict[str, Any]:
    n_features = model.classifier.linear1.in_features
    class_num = model.classifier.linear2.out_features
    return {"n_features": int(n_features), "class_num": int(class_num)}


def predict(
    model: Any,
    X: np.ndarray,
    batch_size: int = 128,
    device: Optional[str] = None,
    return_features: bool = True,
    return_logits: bool = True,
    verbose: bool = True,
) -> Dict[str, Any]:
    """Features (feature_extractor output) and/or logits for valid windows."""
    import torch
    if device is None:
        device = str(next(model.parameters()).device)
    info = model_info(model)
    n = X.shape[0]
    valid = ~np.isnan(X).any(axis=(1, 2))
    feats = np.full((n, info["n_features"]), np.nan, dtype=np.float32) \
        if return_features else None
    logits = np.full((n, info["class_num"]), np.nan, dtype=np.float32) \
        if return_logits else None
    idx = np.flatnonzero(valid)
    _say(f"Running model on {len(idx)} of {n} windows...", verbose)
    model.eval()
    with torch.inference_mode():
        for b in range(0, len(idx), int(batch_size)):
            ii = idx[b:b + int(batch_size)]
            x = torch.from_numpy(X[ii]).to(device, dtype=torch.float32)
            f = model.feature_extractor(x).reshape(x.shape[0], -1)
            if return_features:
                feats[ii] = f.cpu().numpy()
            if return_logits:
                logits[ii] = model.classifier(f).cpu().numpy()
    return {"features": feats, "logits": logits, "valid": valid}


# --------------------------------------------------------------------------
# Everything
# --------------------------------------------------------------------------
def run(
    data: Any,
    model: Any = None,
    epoch_len: int = 30,
    sample_rate: Optional[float] = None,
    lowpass_hz: Optional[float] = None,
    calibrate_gravity: bool = True,
    detect_nonwear: bool = True,
    resample_hz: Any = SSL_SAMPLE_RATE,
    start_first_complete_minute: bool = False,
    calibrate_gravity_kwargs: Optional[Dict[str, Any]] = None,
    flag_nonwear_kwargs: Optional[Dict[str, Any]] = None,
    start_time: Any = None,
    end_time: Any = None,
    csv_txyz: str = "time,x,y,z",
    csv_txyz_idxs: Optional[str] = None,
    csv_start_row: int = 0,
    csv_date_format: Optional[str] = None,
    use_temperature: bool = True,
    min_window_fraction: float = 0.5,
    window_origin: str = "start",
    batch_size: int = 128,
    device: Optional[str] = None,
    return_features: bool = True,
    return_logits: bool = True,
    model_kwargs: Optional[Dict[str, Any]] = None,
    verbose: bool = True,
) -> Dict[str, Any]:
    epoch_len = int(epoch_len)
    if epoch_len not in EPOCH_LENGTHS:
        raise ValueError(f"epoch_len must be one of {EPOCH_LENGTHS}")
    if csv_start_row is None:
        csv_start_row = 0
    if csv_txyz is None:
        csv_txyz = "time,x,y,z"
    raw, info = read_raw(
        data, csv_txyz=csv_txyz, csv_txyz_idxs=csv_txyz_idxs,
        csv_start_row=int(csv_start_row), csv_date_format=csv_date_format,
        use_temperature=use_temperature, verbose=verbose,
    )
    holder = [raw]
    del raw
    processed, info = process(
        holder, info, sample_rate=sample_rate, lowpass_hz=lowpass_hz,
        calibrate_gravity=calibrate_gravity, detect_nonwear=detect_nonwear,
        resample_hz=resample_hz,
        start_first_complete_minute=start_first_complete_minute,
        calibrate_gravity_kwargs=calibrate_gravity_kwargs,
        flag_nonwear_kwargs=flag_nonwear_kwargs,
        start_time=start_time, end_time=end_time, verbose=verbose,
    )
    X, times = make_windows(
        processed, epoch_len, info["ResampleRate"],
        min_window_fraction=min_window_fraction, origin=window_origin,
        verbose=verbose,
    )
    del processed
    if model is None:
        model = load_model(epoch_len=epoch_len, device=device,
                           verbose=verbose, **(model_kwargs or {}))
    out = predict(model, X, batch_size=batch_size, device=device,
                  return_features=return_features,
                  return_logits=return_logits, verbose=verbose)
    out["time"] = times.strftime("%Y-%m-%d %H:%M:%S.%f").tolist()
    out["epoch_len"] = epoch_len
    info = {k: (v.isoformat() if hasattr(v, "isoformat") else v)
            for k, v in info.items()}
    info = {k: (None if isinstance(v, float) and math.isnan(v) else v)
            for k, v in info.items()}
    out["info"] = info
    return out
