#' Run a `harnet` Model on Accelerometer Data
#'
#' Reads accelerometer data, processes it, splits it into `epoch_len`-second
#' windows at 30 Hz and runs `harnet5`, `harnet10` or `harnet30` from
#' <https://github.com/OxWearables/ssl-wearables>, returning the
#' self-supervised features (embeddings) and classifier outputs per window.
#'
#' @section Same results for every input type:
#' A device file, a CSV file, a pickle file and a `data.frame` (passed
#' directly or through a CSV) of the same recording give the same results.
#' Each input is read into the same raw data (clock times, `float32` `x`,
#' `y`, `z` and, if present, `temperature`), with no processing during
#' reading, and then goes through exactly the same steps, in the same order
#' as `actipy.read_device()`: quality control (fixing non-increasing times),
#' low-pass filter, gravity calibration, non-wear detection and resampling.
#' (`actipy.process()`, which tools such as `actinet` use for CSV files,
#' skips the quality control step that `actipy.read_device()` runs.)
#'
#' Gravity calibration uses `temperature` when it is present, so a CSV or
#' `data.frame` without it will only match a device file if
#' `use_temperature = FALSE`.  The sample rate of a device file comes from
#' its header; for other inputs it is inferred from the time stamps unless
#' `sample_rate` (or `attr(file, "sample_rate")`) is given.
#'
#' @section Times:
#' Accelerometers record clock (wall) time.  Times are kept as clock times
#' throughout: for a `data.frame`, `time` is converted to the clock time in
#' its own time zone; results are returned in that time zone.  For files,
#' the returned `time` is the clock time labelled `"UTC"`.  `clock_time`
#' gives the same times as character strings.
#'
#' @section The classifier head:
#' Only the feature extractor is pretrained upstream; the classifier head is
#' randomly initialised (see [hn_load_model()]).  Unless the model was loaded
#' with fine-tuned `weights_path`, use `features`, not `logits` or
#' `probabilities`.
#'
#' @param file a file path (`.cwa`, `.gt3x`, `.bin` device files, `.csv`,
#' `.pkl` or `.parquet`, optionally compressed) or a `data.frame` with a
#' time column (`time`, `HEADER_TIMESTAMP` or `HEADER_TIME_STAMP`) and
#' `x`, `y`, `z` in g, and optionally `temperature`.  A list or vector of
#' these gives a list of results.
#' @param epoch_len window length in seconds: 30, 10 or 5.
#' @param model a model from [hn_load_model()].  If `NULL`, one is loaded
#' with `epoch_len`, `device` and `model_args`.
#' @param model_args a named list of arguments passed to [hn_load_model()]
#' when `model` is `NULL`, e.g. `list(class_num = 5, weights_path = ...)`.
#' @param sample_rate sample rate of the data in Hz (need not be an
#' integer).  If `NULL`, `attr(file, "sample_rate")` is used if set,
#' otherwise the device header (device files) or an estimate from the time
#' stamps.
#' @param pass_method how a `data.frame` is given to Python: `"direct"`
#' (the default) gives the columns to Python as NumPy arrays that point at
#' R's memory (no copy); `"csv"` writes a temporary CSV with
#' [hn_write_csv()], which needs more time, disk and some more memory.  Both
#' give the same results.  Peak memory beyond the `data.frame` is about 110
#' bytes per sample plus about 0.5 GB (see the README).
#' @param lowpass_hz cut-off frequency (Hz) of a Butterworth low-pass filter,
#' or `NULL` for none (the default, as in `actinet`).
#' @param calibrate_gravity perform gravity calibration (van Hees et al.
#' 2014).
#' @param detect_nonwear flag non-wear periods (long stationary periods) as
#' missing; windows with missing data are not given to the model.
#' @param resample_hz sample rate to resample to.  The default, 30, is the
#' rate the models use.  `"uniform"` resamples to `sample_rate`, and
#' windows are then interpolated to 30 Hz (as in `actinet`).
#' @param start_first_complete_minute start resampled data at the first
#' complete minute.
#' @param calibration_stdtol_min minimum standard deviation tolerance (g)
#' for stationary periods in calibration (`stdtol_min`); added to
#' `calibrate_gravity_kwargs`.
#' @param calibrate_gravity_kwargs,flag_nonwear_kwargs named lists of other
#' arguments for `actipy.processing.calibrate_gravity` (e.g. `calib_cube`,
#' `stdtol`, `window`) and `actipy.processing.flag_nonwear` (e.g.
#' `patience = "90m"`, `window = "10s"`, `stdtol`).
#' @param start_time,end_time only keep data between these clock times
#' (character, e.g. `"2024-01-01 12:00:00"`), applied after calibration
#' and non-wear detection.
#' @param csv_txyz column names for time, x, y, z in a CSV file.
#' @param csv_txyz_idxs column indices (0-indexed) for time, x, y, z in a
#' CSV file; overrides `csv_txyz`.
#' @param csv_start_row row number of the CSV header (1 is the first row).
#' @param csv_date_format format of CSV time stamps (Python `strftime`
#' codes, e.g. `"%Y-%m-%d %H:%M:%S.%f"`).  If `NULL`, it is inferred.
#' @param use_temperature use a `temperature` column, if present, in gravity
#' calibration.
#' @param min_window_fraction windows with more than this fraction of the
#' expected samples are wrap-padded; shorter windows are missing.
#' @param window_origin origin of the windows, passed to `pandas`
#' `resample(origin = )`: `"start"` (first sample, as `actinet`),
#' `"start_day"` (midnight) or `"epoch"`.
#' @param batch_size number of windows per model batch; it bounds the
#' memory used by the model.  On a CPU, larger batches were not faster.
#' @param device `torch` device; see [hn_load_model()].
#' @param return_features,return_logits return the features and the
#' classifier outputs.
#' @param verbose print progress messages.
#'
#' @return A list (of class `harnet_result`) with
#' \describe{
#'   \item{`epochs`}{a `data.frame` with one row per window: `time`,
#'   `clock_time`, `valid` (whether the model was run), and `logit_*` and
#'   `prob_*` columns if `return_logits`.}
#'   \item{`features`}{a matrix of features, one row per window (`NA` if not
#'   valid), with 1024 columns (512 for `harnet5`).}
#'   \item{`logits`, `probabilities`}{matrices of classifier outputs and
#'   their softmax.}
#'   \item{`info`}{information about the data and processing from `actipy`.}
#'   \item{`epoch_len`, `tz`, `args`}{settings used.}
#' }
#' @export
#'
#' @examples
#' \donttest{
#' file = system.file("extdata/P30_wrist100.csv.gz", package = "harnet")
#' if (harnet_check()) {
#'   out = harnet(file, epoch_len = 30, device = "cpu")
#'   dim(out$features)
#'   head(out$epochs)
#' }
#' }
harnet = function(
    file,
    epoch_len = 30,
    model = NULL,
    model_args = list(),
    sample_rate = NULL,
    pass_method = c("direct", "csv"),
    lowpass_hz = NULL,
    calibrate_gravity = TRUE,
    detect_nonwear = TRUE,
    resample_hz = 30,
    start_first_complete_minute = FALSE,
    calibration_stdtol_min = NULL,
    calibrate_gravity_kwargs = NULL,
    flag_nonwear_kwargs = NULL,
    start_time = NULL,
    end_time = NULL,
    csv_txyz = c("time", "x", "y", "z"),
    csv_txyz_idxs = NULL,
    csv_start_row = 1,
    csv_date_format = NULL,
    use_temperature = TRUE,
    min_window_fraction = 0.5,
    window_origin = c("start", "start_day", "epoch"),
    batch_size = 128,
    device = NULL,
    return_features = TRUE,
    return_logits = TRUE,
    verbose = TRUE
) {
  # several inputs: run each with the same (once-loaded) model
  if (!is.data.frame(file) && (is.list(file) || length(file) > 1)) {
    epoch_len = hn_check_epoch_len(epoch_len)
    if (is.null(model)) {
      model = do.call(hn_load_model, c(
        list(epoch_len = epoch_len, device = device, verbose = verbose),
        model_args))
    }
    args = mget(setdiff(names(formals(harnet)), "file"))
    args$pass_method = args$pass_method[1]
    args$window_origin = args$window_origin[1]
    args$model = model
    out = lapply(file, function(f) {
      args$file = f
      do.call(harnet, args)
    })
    if (is.character(file)) names(out) = file
    return(out)
  }

  epoch_len = hn_check_epoch_len(epoch_len)
  pass_method = match.arg(pass_method)
  window_origin = match.arg(window_origin)
  if (is.null(sample_rate)) {
    sample_rate = attr(file, "sample_rate")
  }
  assertthat::assert_that(
    null_or_number(sample_rate),
    null_or_number(lowpass_hz),
    is.null(resample_hz) || identical(resample_hz, "uniform") ||
      isFALSE(resample_hz) || null_or_number(resample_hz),
    assertthat::is.flag(calibrate_gravity),
    assertthat::is.flag(detect_nonwear),
    assertthat::is.flag(start_first_complete_minute),
    assertthat::is.flag(use_temperature),
    assertthat::is.flag(return_features),
    assertthat::is.flag(return_logits),
    assertthat::is.flag(verbose),
    null_or_number(calibration_stdtol_min),
    is.null(calibrate_gravity_kwargs) || is.list(calibrate_gravity_kwargs),
    is.null(flag_nonwear_kwargs) || is.list(flag_nonwear_kwargs),
    is.list(model_args),
    null_or_scalar(start_time),
    null_or_scalar(end_time),
    null_or_string(csv_date_format),
    null_or_string(device),
    assertthat::is.count(csv_start_row),
    assertthat::is.count(batch_size),
    is.numeric(min_window_fraction), length(min_window_fraction) == 1,
    min_window_fraction >= 0, min_window_fraction <= 1
  )
  if (!is.null(calibration_stdtol_min)) {
    calibrate_gravity_kwargs = c(
      list(stdtol_min = calibration_stdtol_min),
      calibrate_gravity_kwargs[names(calibrate_gravity_kwargs) != "stdtol_min"]
    )
  }
  if (!is.null(csv_txyz)) {
    csv_txyz = paste(csv_txyz, collapse = ",")
  }
  if (!is.null(csv_txyz_idxs)) {
    csv_txyz_idxs = paste(as.integer(csv_txyz_idxs), collapse = ",")
  }
  if (inherits(start_time, "POSIXt")) {
    start_time = format(start_time, "%Y-%m-%d %H:%M:%OS6")
  }
  if (inherits(end_time, "POSIXt")) {
    end_time = format(end_time, "%Y-%m-%d %H:%M:%OS6")
  }

  tz = hn_input_tz(file)
  data = hn_prepare_input(file, pass_method = pass_method,
                          use_temperature = use_temperature,
                          verbose = verbose)
  if (isTRUE(attr(data, "remove_file"))) {
    temp_file = as.character(data)
    on.exit(unlink(temp_file), add = TRUE)
  }

  if (is.null(model)) {
    model = do.call(hn_load_model, c(
      list(epoch_len = epoch_len, device = device, verbose = verbose),
      model_args))
  }

  hn = hn_pipeline(convert = FALSE)
  res = hn$run(
    data = data,
    model = model,
    epoch_len = epoch_len,
    sample_rate = sample_rate,
    lowpass_hz = lowpass_hz,
    calibrate_gravity = calibrate_gravity,
    detect_nonwear = detect_nonwear,
    resample_hz = if (isFALSE(resample_hz)) NULL else resample_hz,
    start_first_complete_minute = start_first_complete_minute,
    calibrate_gravity_kwargs = calibrate_gravity_kwargs,
    flag_nonwear_kwargs = flag_nonwear_kwargs,
    start_time = start_time,
    end_time = end_time,
    csv_txyz = csv_txyz,
    csv_txyz_idxs = csv_txyz_idxs,
    csv_start_row = as.integer(csv_start_row - 1),
    csv_date_format = csv_date_format,
    use_temperature = use_temperature,
    min_window_fraction = min_window_fraction,
    window_origin = window_origin,
    batch_size = as.integer(batch_size),
    device = device,
    return_features = return_features,
    return_logits = return_logits,
    verbose = verbose
  )
  rm(data)
  res = reticulate::py_to_r(res)
  hn_format_result(res, tz = tz, args = list(
    epoch_len = epoch_len, sample_rate = sample_rate,
    pass_method = pass_method, lowpass_hz = lowpass_hz,
    calibrate_gravity = calibrate_gravity, detect_nonwear = detect_nonwear,
    resample_hz = resample_hz,
    start_first_complete_minute = start_first_complete_minute,
    calibrate_gravity_kwargs = calibrate_gravity_kwargs,
    flag_nonwear_kwargs = flag_nonwear_kwargs,
    start_time = start_time, end_time = end_time,
    use_temperature = use_temperature,
    min_window_fraction = min_window_fraction,
    window_origin = window_origin
  ))
}

# A file path, or a data.frame as NumPy arrays ("direct") or a CSV ("csv")
hn_prepare_input = function(file, pass_method = c("direct", "csv"),
                            use_temperature = TRUE, verbose = TRUE) {
  pass_method = match.arg(pass_method)
  if (is.data.frame(file)) {
    data = hn_rename_data(file)
    if (!use_temperature) {
      data$temperature = NULL
    }
    if (pass_method == "csv") {
      if (verbose) message("Writing data to CSV...")
      path = hn_write_csv(data, path = tempfile(fileext = ".csv"))
      attr(path, "remove_file") = TRUE
      return(path)
    }
    if (verbose) message("Passing data to Python...")
    out = list(
      time_us = reticulate::np_array(hn_clock_us(data$time),
                                     dtype = "float64"),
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

softmax_rows = function(x) {
  if (is.null(x) || ncol(x) == 0) return(x)
  m = apply(x, 1, max)
  e = exp(x - m)
  e / rowSums(e)
}

hn_format_result = function(res, tz = "UTC", args = list()) {
  clock_time = unlist(res$time)
  time = as.POSIXct(clock_time, format = "%Y-%m-%d %H:%M:%OS", tz = tz)
  valid = as.logical(res$valid)
  epochs = data.frame(time = time, clock_time = clock_time, valid = valid,
                      stringsAsFactors = FALSE)
  features = res$features
  if (!is.null(features)) {
    features = matrix(as.numeric(features), nrow = nrow(features))
    colnames(features) = sprintf("feature_%04d", seq_len(ncol(features)))
  }
  logits = res$logits
  probabilities = NULL
  if (!is.null(logits)) {
    logits = matrix(as.numeric(logits), nrow = nrow(logits))
    colnames(logits) = paste0("logit_", seq_len(ncol(logits)) - 1L)
    probabilities = softmax_rows(logits)
    colnames(probabilities) = paste0("prob_", seq_len(ncol(logits)) - 1L)
    epochs = cbind(epochs, as.data.frame(logits),
                   as.data.frame(probabilities))
  }
  info = res$info
  out = list(
    epochs = epochs,
    features = features,
    logits = logits,
    probabilities = probabilities,
    info = info,
    epoch_len = as.integer(res$epoch_len),
    tz = tz,
    args = args
  )
  class(out) = "harnet_result"
  out
}

#' @export
print.harnet_result = function(x, ...) {
  cat("harnet", x$epoch_len, " result: ", nrow(x$epochs), " windows (",
      sum(x$epochs$valid), " valid)", sep = "")
  if (!is.null(x$features)) {
    cat(", ", ncol(x$features), " features", sep = "")
  }
  cat("\n")
  invisible(x)
}

#' Features as a `data.frame`
#'
#' @param x output of [harnet()]
#'
#' @return A `data.frame` with `time`, `valid` and the feature columns
#' @export
hn_features = function(x) {
  stopifnot(inherits(x, "harnet_result"), !is.null(x$features))
  cbind(x$epochs[, c("time", "valid")], as.data.frame(x$features))
}
