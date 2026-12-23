# Estimate Daily-Living Gait from Wrist Accelerometry

Reads wrist accelerometer data, processes it, finds walking bouts with
the ElderNet gait detection model, estimates gait speed, cadence, stride
length, stride regularity and step count for every 10-second window of
every bout, and summarizes each recording by the person-level gait
metrics of the Daily-Living Gait Index (DLGI; see
[`gq_dlgi()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md)).

## Usage

``` r
gaitquality(
  file,
  settings = c("dlgi", "gaitquality"),
  models = NULL,
  weights_dir = gq_weights_dir(),
  device = NULL,
  sample_rate = NULL,
  pass_method = c("direct", "csv"),
  use_temperature = TRUE,
  cadence_max_mu = NULL,
  detect_nonwear = NULL,
  min_wear_hours = NULL,
  require_all_hours = NULL,
  max_gap_minutes = NULL,
  nonwear_patience = NULL,
  nonwear_stdtol = NULL,
  drop_first_last_days = NULL,
  static_variance_ceiling = NULL,
  filter_static_windows = NULL,
  min_bout_duration_sec = NULL,
  merge_gap_sec = NULL,
  batch_size = NULL,
  csv_txyz = c("time", "x", "y", "z"),
  csv_start_row = 1,
  csv_date_format = NULL,
  return_seconds = FALSE,
  verbose = TRUE
)
```

## Arguments

- file:

  a file path (`.cwa`, `.gt3x`, `.bin` device files, `.csv`, `.pkl` or
  `.parquet`, optionally compressed) or a `data.frame` with a time
  column (`time`, `HEADER_TIMESTAMP` or `HEADER_TIME_STAMP`) and `x`,
  `y`, `z` in g. A list or vector of these gives a list of results.

- settings:

  `"dlgi"` (the default) or `"gaitquality"`; see Settings.

- models:

  models from
  [`gq_load_models()`](https://jhuwit.github.io/gaitquality/reference/gq_load_models.md).
  If `NULL`, they are loaded (and downloaded if needed) with
  `weights_dir`, `cadence_max_mu` and `device`.

- weights_dir:

  directory of the weights; see
  [`gq_weights_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md).

- device:

  `torch` device; see
  [`gq_load_models()`](https://jhuwit.github.io/gaitquality/reference/gq_load_models.md).

- sample_rate:

  sample rate in Hz. If `NULL`, `attr(file, "sample_rate")`, the device
  header or an estimate from the time stamps (the samples per whole
  second, so time stamps rounded to milliseconds at 80 Hz give 80).
  Times always come from the time stamps themselves; they are never
  rebuilt from the sample rate.

- pass_method:

  how a `data.frame` is given to Python: `"direct"` (NumPy arrays) or
  `"csv"` (a temporary CSV); both give the same results.

- use_temperature:

  use a `temperature` column, if present, in gravity calibration.

- cadence_max_mu:

  cadence `max_mu`; see
  [`gq_load_models()`](https://jhuwit.github.io/gaitquality/reference/gq_load_models.md).
  Must match the models if `models` is given.

- detect_nonwear:

  `TRUE`, `FALSE` or `"auto"` (only for recordings of at least
  `min_wear_hours`). With `FALSE`, there is no wear-time validation or
  imputation.

- min_wear_hours, require_all_hours:

  wear-time validation.

- max_gap_minutes:

  longest non-wear gap to impute.

- nonwear_patience, nonwear_stdtol:

  non-wear: still periods of at least `nonwear_patience` (e.g. `"120m"`)
  with standard deviation below `nonwear_stdtol` g.

- drop_first_last_days:

  `TRUE`, `FALSE` or `"if_3_days"`.

- static_variance_ceiling:

  cap (g^2) on the Otsu threshold of the static-window filter; `Inf` for
  none.

- filter_static_windows:

  skip windows too still to be walking.

- min_bout_duration_sec, merge_gap_sec:

  bout assembly, in seconds.

- batch_size:

  number of windows per model batch.

- csv_txyz:

  column names of time, x, y, z in a CSV file.

- csv_start_row:

  row of the CSV header (1 is the first row).

- csv_date_format:

  format of CSV time stamps (Python `strftime` codes); if `NULL`, ISO
  8601.

- return_seconds:

  also return the walking label of every second.

- verbose:

  print progress messages.

## Value

A list of class `gaitquality_result` with

- `windows`:

  one row per 10 s window of each bout: `bout_id`, `window_id`, `time`,
  `speed` (m/s), `cadence` (steps/min), `gait_length` (stride length,
  m), `gait_length_indirect` (120 x speed / cadence),
  `regularity_eldernet`, `step_count` (steps per window) and
  `arm_swing_amplitude` (g).

- `bouts`:

  one row per bout: start and end, `duration_sec`, `n_windows`,
  `total_steps`, the median of each window estimate, and
  `regularity_sp`, `entropy`, `dom_freq`, `psd_*`, `pa_amplitude`,
  `pa_variability` of the whole bout.

- `daily`:

  ENMO per full day: `daily_pa_mean`, `daily_pa_std` (mg) and `tdpa`
  (total daily physical activity).

- `features`:

  a one-row `data.frame` of person-level metrics, including the 70 gait
  metrics and 4 physical activity metrics used by
  [`gq_dlgi()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md);
  `NULL` if the recording failed wear-time validation.

- `seconds`:

  if `return_seconds`, the walking label of each second.

- `info`:

  information about the data and processing.

- `settings`, `tz`:

  settings used and the time zone of the times.

## Steps

Every input type is read without processing into the same raw data
(clock times and `x`, `y`, `z` in g), then:

1.  quality control of the time stamps, gravity calibration, non-wear
    detection (`actipy`) and resampling to 30 Hz;

2.  wear-time validation (at least `min_wear_hours` of wear and, with
    `require_all_hours`, data in every hour of the day), imputation of
    non-wear gaps up to `max_gap_minutes` from the same time on other
    days (keeping the longest segment without longer gaps), and removal
    of the first and last (partial) days;

3.  gait detection on 10 s windows with a 1 s stride, skipping windows
    too still to be walking (Otsu threshold of the log window variance);
    each window's label goes to its center second, gaps of up to
    `merge_gap_sec` are bridged and bouts shorter than
    `min_bout_duration_sec` dropped;

4.  gait quality models on the 10 s windows of each bout, and signal
    features of each whole bout (autocorrelation regularity, sample
    entropy, dominant frequency, arm-swing amplitude);

5.  daily physical activity (ENMO) and the person-level metrics.

## Settings

`settings` chooses the defaults of the two upstream pipelines; any of
them can be changed with the arguments below.

- `"dlgi"`:

  the extraction used for every recording of Brand et al. (2026)
  (`daily-living-gait-aging`): no ceiling on the static-window
  threshold, non-wear detection and the 72 h wear-time requirement
  always on, first and last days always dropped. Use this for the DLGI.
  The paper's extraction used cadence `max_mu` 160; this package uses
  150, the value the cadence model was trained with (160 makes every
  cadence 6.7% too high). Pass `cadence_max_mu = 160` to reproduce the
  paper's extraction exactly.

- `"gaitquality"`:

  `pipelines/general.py` of `gait-quality`: cadence `max_mu` 150 (the
  value the model was trained with), the static threshold capped at
  0.013^2 g^2 so that a recording that is mostly walking does not lose
  walking windows, non-wear detection only for recordings of at least
  `min_wear_hours`, and edge days dropped only from recordings spanning
  3 or more days. Suited to short recordings.

## Running

Running is out of scope. The cadence and step-count heads are fitted for
walking, and on external data with foot-switch ground truth their
predictions track the truth at walking cadences and then fall away as
true cadence rises into running – far enough that a faster runner can be
reported with a lower cadence than a slower one. In normal use the gait
detector rejects almost all running windows, so running contributes
little to a result; this describes what the heads report when detection
is bypassed. Analysis:
<https://github.com/muschellij2/temporal-step-supervision>.

## Times

Device time stamps are kept (the upstream code rebuilt them from the
start time and a rounded sample interval, which is exact for 50 and 100
Hz but not, e.g., for 80 Hz). For a `data.frame`, times are clock times
in the time zone of its `time` column and results are returned in that
zone; for files, times are clock times labelled `"UTC"`.

## Examples

``` r
# Not run on CRAN: this needs the Python stack and the ElderNet weights,
# which are downloaded on first use (about 260 MB) under a licence the
# user has to accept; see gaitquality_accept_license().
if (Sys.getenv("NOT_CRAN") == "true" && gaitquality_check()) {
  file = system.file("extdata/toy_wrist.csv.gz", package = "gaitquality")
  out = gaitquality(file, settings = "gaitquality", sample_rate = 100,
                    device = "cpu")
  out
  head(out$bouts)
}
#> Downloading uv...
#> Done!
```
