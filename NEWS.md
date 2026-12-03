# harnet 0.1.0

* Initial version, adapted from the `actinet` R package.
* `harnet()` runs `harnet5`, `harnet10` or `harnet30` from
  OxWearables/ssl-wearables (tag `v1.0.0`, as used by `actinet`, `asleep`
  and `stepcount`) on device files (`.cwa`, `.gt3x`, `.bin`), CSV, pickle or
  parquet files, or a `data.frame`, and returns window features and
  classifier outputs.
* All input types are read without processing and then go through one
  identical `actipy` pipeline (quality control, low-pass filter, gravity
  calibration, non-wear detection, resampling to 30 Hz), so a device file,
  a CSV and a `data.frame` of the same recording give the same results.
* A `data.frame` can be passed to Python directly as NumPy arrays
  (`pass_method = "direct"`) or through a CSV (`pass_method = "csv"`); both
  use the same microsecond clock times.
* `hn_load_model()`, `hn_download_model()` load the models and weights;
  `py_harnet()` runs `harnet()` in a separate R process.
* Python requirements are unpinned so `uv` installs the newest versions the
  platform supports; on Intel Macs (by the architecture of R)
  `torch>=2.2,<2.3`, `numpy<2` and Python `<3.13` are requested.  Each can be
  overridden with `options(harnet.torch = )` etc. or `HARNET_TORCH` etc.
* Lower memory use for long recordings: `data.frame` columns are passed to
  Python without copying, CSVs are read in chunks, processing is done in
  place, windows are found by binary search, and `batch_size` defaults to
  128.
* Licensed under the University of Oxford Academic Use Licence, as
  `ssl-wearables` is.
