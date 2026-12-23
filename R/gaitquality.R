#' Estimate Daily-Living Gait from Wrist Accelerometry
#'
#' Reads wrist accelerometer data, processes it, finds walking bouts with the
#' ElderNet gait detection model, estimates gait speed, cadence, stride
#' length, stride regularity and step count for every 10-second window of
#' every bout, and summarizes each recording by the person-level gait metrics
#' of the Daily-Living Gait Index (DLGI; see [gq_dlgi()]).
#'
#' @section Steps:
#' Every input type is read without processing into the same raw data (clock
#' times and `x`, `y`, `z` in g), then:
#' 1. quality control of the time stamps, gravity calibration, non-wear
#'    detection (`actipy`) and resampling to 30 Hz;
#' 2. wear-time validation (at least `min_wear_hours` of wear and, with
#'    `require_all_hours`, data in every hour of the day), imputation of
#'    non-wear gaps up to `max_gap_minutes` from the same time on other days
#'    (keeping the longest segment without longer gaps), and removal of the
#'    first and last (partial) days;
#' 3. gait detection on 10 s windows with a 1 s stride, skipping windows too
#'    still to be walking (Otsu threshold of the log window variance);
#'    each window's label goes to its center second, gaps of up to
#'    `merge_gap_sec` are bridged and bouts shorter than
#'    `min_bout_duration_sec` dropped;
#' 4. gait quality models on the 10 s windows of each bout, and signal
#'    features of each whole bout (autocorrelation regularity, sample
#'    entropy, dominant frequency, arm-swing amplitude);
#' 5. daily physical activity (ENMO) and the person-level metrics.
#'
#' @section Settings:
#' `settings` chooses the defaults of the two upstream pipelines; any of
#' them can be changed with the arguments below.
#' \describe{
#'   \item{`"dlgi"`}{the extraction used for every recording of Brand et al.
#'   (2026) (`daily-living-gait-aging`): no ceiling on the static-window
#'   threshold, non-wear detection and the 72 h wear-time requirement always
#'   on, first and last days always dropped.  Use this for the DLGI.  The
#'   paper's extraction used cadence `max_mu` 160; this package uses 150, the
#'   value the cadence model was trained with (160 makes every cadence 6.7%
#'   too high).  Pass `cadence_max_mu = 160` to reproduce the paper's
#'   extraction exactly.}
#'   \item{`"gaitquality"`}{`pipelines/general.py` of `gait-quality`:
#'   cadence `max_mu` 150 (the value the model was trained with), the static
#'   threshold capped at 0.013^2 g^2 so that a recording that is mostly
#'   walking does not lose walking windows, non-wear detection only for
#'   recordings of at least `min_wear_hours`, and edge days dropped only
#'   from recordings spanning 3 or more days.  Suited to short recordings.}
#' }
#'
#' @section Running:
#' Running is out of scope.  The cadence and step-count heads are fitted for
#' walking, and on external data with foot-switch ground truth their
#' predictions track the truth at walking cadences and then fall away as true
#' cadence rises into running -- far enough that a faster runner can be
#' reported with a lower cadence than a slower one.  In normal use the gait
#' detector rejects almost all running windows, so running contributes little
#' to a result; this describes what the heads report when detection is
#' bypassed.  Analysis:
#' <https://github.com/muschellij2/temporal-step-supervision>.
#'
#' @section Times:
#' Device time stamps are kept (the upstream code rebuilt them from the start
#' time and a rounded sample interval, which is exact for 50 and 100 Hz but
#' not, e.g., for 80 Hz).  For a `data.frame`, times are clock times in the
#' time zone of its `time` column and results are returned in that zone; for
#' files, times are clock times labelled `"UTC"`.
#'
#' @param file a file path (`.cwa`, `.gt3x`, `.bin` device files, `.csv`,
#' `.pkl` or `.parquet`, optionally compressed) or a `data.frame` with a
#' time column (`time`, `HEADER_TIMESTAMP` or `HEADER_TIME_STAMP`) and `x`,
#' `y`, `z` in g.  A list or vector of these gives a list of results.
#' @param settings `"dlgi"` (the default) or `"gaitquality"`; see Settings.
#' @param models models from [gq_load_models()].  If `NULL`, they are loaded
#' (and downloaded if needed) with `weights_dir`, `cadence_max_mu` and
#' `device`.
#' @param weights_dir directory of the weights; see [gq_weights_dir()].
#' @param device `torch` device; see [gq_load_models()].
#' @param sample_rate sample rate in Hz.  If `NULL`, `attr(file,
#' "sample_rate")`, the device header or an estimate from the time stamps
#' (the samples per whole second, so time stamps rounded to milliseconds
#' at 80 Hz give 80).  Times always come from the time stamps themselves;
#' they are never rebuilt from the sample rate.
#' @param pass_method how a `data.frame` is given to Python: `"direct"`
#' (NumPy arrays) or `"csv"` (a temporary CSV); both give the same results.
#' @param use_temperature use a `temperature` column, if present, in gravity
#' calibration.
#' @param cadence_max_mu cadence `max_mu`; see [gq_load_models()].  Must
#' match the models if `models` is given.
#' @param detect_nonwear `TRUE`, `FALSE` or `"auto"` (only for recordings
#' of at least `min_wear_hours`).  With `FALSE`, there is no wear-time
#' validation or imputation.
#' @param min_wear_hours,require_all_hours wear-time validation.
#' @param max_gap_minutes longest non-wear gap to impute.
#' @param nonwear_patience,nonwear_stdtol non-wear: still periods of at
#' least `nonwear_patience` (e.g. `"120m"`) with standard deviation below
#' `nonwear_stdtol` g.
#' @param drop_first_last_days `TRUE`, `FALSE` or `"if_3_days"`.
#' @param static_variance_ceiling cap (g^2) on the Otsu threshold of the
#' static-window filter; `Inf` for none.
#' @param filter_static_windows skip windows too still to be walking.
#' @param min_bout_duration_sec,merge_gap_sec bout assembly, in seconds.
#' @param batch_size number of windows per model batch.
#' @param csv_txyz column names of time, x, y, z in a CSV file.
#' @param csv_start_row row of the CSV header (1 is the first row).
#' @param csv_date_format format of CSV time stamps (Python `strftime`
#' codes); if `NULL`, ISO 8601.
#' @param return_seconds also return the walking label of every second.
#' @param verbose print progress messages.
#'
#' @return A list of class `gaitquality_result` with
#' \describe{
#'   \item{`windows`}{one row per 10 s window of each bout: `bout_id`,
#'   `window_id`, `time`, `speed` (m/s), `cadence` (steps/min),
#'   `gait_length` (stride length, m), `gait_length_indirect` (120 x speed /
#'   cadence), `regularity_eldernet`, `step_count` (steps per window) and
#'   `arm_swing_amplitude` (g).}
#'   \item{`bouts`}{one row per bout: start and end, `duration_sec`,
#'   `n_windows`, `total_steps`, the median of each window estimate, and
#'   `regularity_sp`, `entropy`, `dom_freq`, `psd_*`, `pa_amplitude`,
#'   `pa_variability` of the whole bout.}
#'   \item{`daily`}{ENMO per full day: `daily_pa_mean`, `daily_pa_std` (mg)
#'   and `tdpa` (total daily physical activity).}
#'   \item{`features`}{a one-row `data.frame` of person-level metrics,
#'   including the 70 gait metrics and 4 physical activity metrics used by
#'   [gq_dlgi()]; `NULL` if the recording failed wear-time validation.}
#'   \item{`seconds`}{if `return_seconds`, the walking label of each
#'   second.}
#'   \item{`info`}{information about the data and processing.}
#'   \item{`settings`, `tz`}{settings used and the time zone of the times.}
#' }
#' @export
#'
#' @examples
#' # Not run on CRAN: this needs the Python stack and the ElderNet weights,
#' # which are downloaded on first use (about 260 MB) under a licence the
#' # user has to accept; see gaitquality_accept_license().
#' if (Sys.getenv("NOT_CRAN") == "true" && gaitquality_check()) {
#'   file = system.file("extdata/toy_wrist.csv.gz", package = "gaitquality")
#'   out = gaitquality(file, settings = "gaitquality", sample_rate = 100,
#'                     device = "cpu")
#'   out
#'   head(out$bouts)
#' }
gaitquality = function(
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
) {
  settings = match.arg(settings)
  if (is.null(cadence_max_mu)) {
    cadence_max_mu = gq_cadence_max_mu(settings)
  }
  # several inputs: run each with the same (once-loaded) models
  if (!is.data.frame(file) && (is.list(file) || length(file) > 1)) {
    if (is.null(models)) {
      models = gq_load_models(weights_dir = weights_dir,
                              cadence_max_mu = cadence_max_mu,
                              device = device, verbose = verbose)
    }
    args = mget(setdiff(names(formals(gaitquality)), "file"))
    args$settings = settings
    args$pass_method = args$pass_method[1]
    args$models = models
    out = lapply(file, function(f) {
      args$file = f
      do.call(gaitquality, args)
    })
    if (is.character(file)) names(out) = file
    return(out)
  }

  pass_method = match.arg(pass_method)
  if (is.null(sample_rate)) {
    sample_rate = attr(file, "sample_rate")
  }
  assertthat::assert_that(
    null_or_number(sample_rate),
    null_or_number(cadence_max_mu),
    is.null(detect_nonwear) || identical(detect_nonwear, "auto") ||
      assertthat::is.flag(detect_nonwear),
    is.null(drop_first_last_days) ||
      identical(drop_first_last_days, "if_3_days") ||
      assertthat::is.flag(drop_first_last_days),
    is.null(min_wear_hours) || (assertthat::is.number(min_wear_hours) &&
                                  min_wear_hours >= 0),
    null_or_logical(require_all_hours),
    null_or_number(max_gap_minutes),
    null_or_string(nonwear_patience),
    null_or_number(nonwear_stdtol),
    is.null(static_variance_ceiling) ||
      (is.numeric(static_variance_ceiling) &&
         length(static_variance_ceiling) == 1 &&
         !is.na(static_variance_ceiling) && static_variance_ceiling > 0),
    null_or_logical(filter_static_windows),
    null_or_count(min_bout_duration_sec),
    is.null(merge_gap_sec) || (assertthat::is.number(merge_gap_sec) &&
                                 merge_gap_sec >= 0),
    null_or_count(batch_size),
    assertthat::is.flag(use_temperature),
    assertthat::is.flag(return_seconds),
    assertthat::is.flag(verbose),
    assertthat::is.count(csv_start_row),
    null_or_string(csv_date_format),
    null_or_string(device)
  )
  overrides = list(
    cadence_max_mu = cadence_max_mu,
    detect_nonwear = detect_nonwear,
    min_wear_hours = min_wear_hours,
    require_all_hours = require_all_hours,
    max_gap_minutes = max_gap_minutes,
    nonwear_patience = nonwear_patience,
    nonwear_stdtol = nonwear_stdtol,
    drop_first_last_days = drop_first_last_days,
    static_variance_ceiling = static_variance_ceiling,
    filter_static_windows = filter_static_windows,
    min_bout_duration_sec = if (!is.null(min_bout_duration_sec)) {
      as.integer(min_bout_duration_sec)
    },
    merge_gap_sec = if (!is.null(merge_gap_sec)) as.integer(merge_gap_sec),
    batch_size = if (!is.null(batch_size)) as.integer(batch_size)
  )
  overrides = overrides[!vapply(overrides, is.null, logical(1))]

  if (is.null(models)) {
    models = gq_load_models(weights_dir = weights_dir,
                            cadence_max_mu = cadence_max_mu,
                            device = device, verbose = verbose)
  }

  tz = gq_input_tz(file)
  data = gq_prepare_input(file, pass_method = pass_method,
                          use_temperature = use_temperature,
                          verbose = verbose)
  if (isTRUE(attr(data, "remove_file"))) {
    temp_file = as.character(data)
    on.exit(unlink(temp_file), add = TRUE)
  }
  gq = gq_pipeline(convert = FALSE)
  res = gq$run(
    data = data,
    models = models,
    preset = settings,
    settings = reticulate::dict(overrides),
    sample_rate = sample_rate,
    csv_txyz = paste(csv_txyz, collapse = ","),
    csv_start_row = as.integer(csv_start_row - 1),
    csv_date_format = csv_date_format,
    use_temperature = use_temperature,
    return_seconds = return_seconds,
    verbose = verbose
  )
  rm(data)
  gq_format_result(reticulate::py_to_r(res), tz = tz, settings = settings)
}

# A file path, or a data.frame as NumPy arrays ("direct") or a CSV ("csv")
gq_prepare_input = function(file, pass_method = c("direct", "csv"),
                            use_temperature = TRUE, verbose = TRUE) {
  pass_method = match.arg(pass_method)
  if (is.data.frame(file)) {
    data = gq_rename_data(file)
    if (!use_temperature) {
      data$temperature = NULL
    }
    if (pass_method == "csv") {
      if (verbose) message("Writing data to CSV...")
      path = gq_write_csv(data, path = tempfile(fileext = ".csv"))
      attr(path, "remove_file") = TRUE
      return(path)
    }
    if (verbose) message("Passing data to Python...")
    out = list(
      time_us = reticulate::np_array(gq_clock_us(data$time), dtype = "float64"),
      x = reticulate::np_array(as.numeric(data$x), dtype = "float64"),
      y = reticulate::np_array(as.numeric(data$y), dtype = "float64"),
      z = reticulate::np_array(as.numeric(data$z), dtype = "float64")
    )
    if ("temperature" %in% colnames(data)) {
      out$temperature = reticulate::np_array(as.numeric(data$temperature),
                                             dtype = "float64")
    }
    return(reticulate::dict(out))
  }
  assertthat::assert_that(
    assertthat::is.string(file),
    assertthat::is.readable(file)
  )
  normalizePath(path.expand(file), winslash = "/")
}

gq_parse_time = function(x, tz) {
  as.POSIXct(as.character(x), format = "%Y-%m-%d %H:%M:%OS", tz = tz)
}

gq_null_to_na = function(x) {
  lapply(x, function(v) if (is.null(v) || length(v) == 0) NA else v)
}

gq_format_result = function(res, tz = "UTC", settings = "dlgi") {
  as_df = function(x) {
    if (is.null(x)) return(NULL)
    x = as.data.frame(x, stringsAsFactors = FALSE)
    attr(x, "pandas.index") = NULL
    rownames(x) = NULL
    x
  }
  windows = as_df(res$windows)
  if ("time" %in% names(windows)) {
    windows$time = gq_parse_time(windows$time, tz)
  }
  bouts = as_df(res$bouts)
  for (col in intersect(c("start_time", "end_time"), names(bouts))) {
    bouts[[col]] = gq_parse_time(bouts[[col]], tz)
  }
  daily = as_df(res$daily)
  if ("date" %in% names(daily)) {
    daily$date = as.Date(as.character(daily$date))
  }
  features = res$features
  if (!is.null(features)) {
    features = as.data.frame(gq_null_to_na(features), stringsAsFactors = FALSE)
  }
  out = list(
    windows = windows,
    bouts = bouts,
    daily = daily,
    features = features,
    info = res$info,
    settings = res$settings,
    tz = tz
  )
  if (!is.null(res$seconds)) {
    seconds = as_df(res$seconds)
    seconds$time = gq_parse_time(seconds$time, tz)
    seconds$walking = as.logical(seconds$walking)
    out$seconds = seconds
  }
  class(out) = "gaitquality_result"
  out
}

#' @export
print.gaitquality_result = function(x, ...) {
  cat("gaitquality result (", x$settings$preset, " settings)\n", sep = "")
  if (!isTRUE(x$info$Processed)) {
    cat("  not processed: ",
        if (!is.null(x$info$WearValidation)) x$info$WearValidation else
          "no data after preprocessing", "\n", sep = "")
    return(invisible(x))
  }
  cat("  ", format(x$info$ProcessedHours), " h processed, ",
      nrow(x$daily), " full days\n", sep = "")
  cat("  ", nrow(x$bouts), " walking bouts, ",
      format(round(x$info$WalkingSeconds / 60, 1)), " min walking, ",
      nrow(x$windows), " windows\n", sep = "")
  if (nrow(x$bouts) > 0) {
    cat("  median bout gait speed ",
        format(round(stats::median(x$bouts$speed), 2)), " m/s, cadence ",
        format(round(stats::median(x$bouts$cadence), 1)), " steps/min\n",
        sep = "")
  }
  invisible(x)
}

#' Person-Level Gait Metrics
#'
#' Collects the person-level metrics of one or several results of
#' [gaitquality()] into a `data.frame` for [gq_dlgi()], or recomputes them
#' from a result's bouts, windows and daily physical activity.
#'
#' @param x a result of [gaitquality()] or a (named) list of them.
#' @param id identifiers of the results, by default the names of `x` (or
#' their position).
#' @param recompute recompute the metrics in Python from `x$bouts`,
#' `x$windows` and `x$daily` (e.g. after removing bouts) rather than using
#' `x$features`.
#'
#' @return A `data.frame` with one row per result (results without metrics
#' are dropped with a warning), an `id` column and the metrics.
#' @export
gq_features = function(x, id = NULL, recompute = FALSE) {
  if (inherits(x, "gaitquality_result")) {
    x = list(x)
  }
  if (is.null(id)) {
    id = names(x)
    if (is.null(id)) id = seq_along(x)
  }
  stopifnot(length(id) == length(x))
  rows = lapply(seq_along(x), function(i) {
    r = x[[i]]
    stopifnot(inherits(r, "gaitquality_result"))
    f = if (recompute && !is.null(r$bouts)) gq_aggregate(r) else r$features
    if (is.null(f)) {
      warning("No metrics for ", id[i], ": ", r$info$WearValidation,
              call. = FALSE)
      return(NULL)
    }
    cbind(data.frame(id = id[i], stringsAsFactors = FALSE), f)
  })
  rows = rows[!vapply(rows, is.null, logical(1))]
  if (!length(rows)) return(NULL)
  out = do.call(rbind, rows)
  rownames(out) = NULL
  out
}

gq_aggregate = function(r) {
  gq = gq_pipeline(convert = FALSE)
  to_py = function(df) {
    df = as.data.frame(df)
    for (col in names(df)) {
      if (inherits(df[[col]], c("POSIXt", "Date"))) {
        df[[col]] = format(df[[col]], "%Y-%m-%d %H:%M:%OS6")
      }
    }
    reticulate::r_to_py(df)
  }
  f = reticulate::py_to_r(gq$aggregate_from_r(to_py(r$bouts),
                                              to_py(r$windows),
                                              to_py(r$daily)))
  as.data.frame(gq_null_to_na(f), stringsAsFactors = FALSE)
}
