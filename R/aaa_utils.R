renamer = function(data, old, new) {
  stopifnot(length(old) == length(new))
  cn = colnames(data)
  cn[cn %in% old] = new
  colnames(data) = cn
  data
}

#' Rename data for `gaitquality`
#'
#' Upper/lower-case column names are accepted, and `HEADER_TIMESTAMP`,
#' `HEADER_TIME_STAMP` or `TIME` are renamed to `time`.
#'
#' @param data a `data.frame` of raw accelerometry with a time column and
#' `x`, `y`, `z` (in g).  An optional `temperature` column is kept.
#'
#' @return A `data.frame` with columns `time`, `x`, `y`, `z` (and
#' `temperature` if present).
#' @export
gq_rename_data = function(data) {
  assertthat::assert_that(is.data.frame(data))
  colnames(data) = toupper(colnames(data))
  cn = colnames(data)
  if ("TIME" %in% cn && !"HEADER_TIMESTAMP" %in% cn) {
    data = renamer(data, old = "TIME", new = "HEADER_TIMESTAMP")
  }
  if ("HEADER_TIME_STAMP" %in% cn && !"HEADER_TIMESTAMP" %in% cn) {
    data = renamer(data, old = "HEADER_TIME_STAMP", new = "HEADER_TIMESTAMP")
  }
  stopifnot(all(c("X", "Y", "Z", "HEADER_TIMESTAMP") %in% colnames(data)))
  data = renamer(data, old = "HEADER_TIMESTAMP", new = "time")
  colnames(data) = tolower(colnames(data))
  keep = intersect(c("time", "x", "y", "z", "temperature"), colnames(data))
  data[, keep, drop = FALSE]
}

# Time zone of a data.frame's time column; files are clock times (no zone)
gq_input_tz = function(file) {
  if (is.data.frame(file)) {
    data = gq_rename_data(file)
    if (inherits(data$time, "POSIXct")) {
      tzone = attr(data$time, "tzone")
      if (is.null(tzone) || !nzchar(tzone[1])) {
        return(Sys.timezone())
      }
      return(tzone[1])
    }
  }
  "UTC"
}

# Clock time (the wall-clock time in the data's time zone, as accelerometers
# record it) as microseconds since 1970-01-01, as a double.  Both the direct
# and the CSV route use these same numbers, so they give identical times.
#
# The UTC offset is found once per unique minute (offsets only change on
# minute boundaries) by formatting, which handles time zones and daylight
# saving time, so this is fast for long recordings.
gq_clock_us = function(time, chunk_size = 1e6) {
  if (is.character(time) || is.factor(time)) {
    time = as.POSIXct(
      as.character(time), tz = "UTC",
      tryFormats = c("%Y-%m-%d %H:%M:%OS", "%Y/%m/%d %H:%M:%OS",
                     "%Y-%m-%dT%H:%M:%OS", "%Y-%m-%d %H:%M", "%Y-%m-%d")
    )
  }
  if (inherits(time, "POSIXlt")) {
    time = as.POSIXct(time)
  }
  if (!inherits(time, "POSIXct")) {
    stop("time must be POSIXct or character date-times")
  }
  if (anyNA(time)) {
    stop("time has missing values")
  }
  tz = attr(time, "tzone")
  if (is.null(tz)) tz = ""
  d = unclass(time)
  attributes(d) = NULL
  n = length(d)
  out = numeric(n)
  # chunks bound the temporary memory to a few times chunk_size doubles
  for (start in seq(1, max(n, 1), by = chunk_size)) {
    if (n == 0) break
    rows = seq.int(start, min(n, start + chunk_size - 1))
    dd = d[rows]
    minute = floor(dd / 60)
    unique_minute = unique(minute)
    idx = match(minute, unique_minute)
    starts = .POSIXct(unique_minute * 60, tz = tz)
    clock = as.POSIXct(format(starts, "%Y-%m-%d %H:%M:%S"),
                       format = "%Y-%m-%d %H:%M:%S", tz = "UTC")
    offset = as.numeric(clock) - unique_minute * 60
    out[rows] = round((dd + offset[idx]) * 1e6)
  }
  out
}

# Format clock microseconds as "YYYY-mm-dd HH:MM:SS.ffffff"
gq_format_clock_us = function(us) {
  secs = floor(us / 1e6)
  frac = us - secs * 1e6
  unique_secs = unique(secs)
  prefix = format(.POSIXct(unique_secs, tz = "UTC"), "%Y-%m-%d %H:%M:%S")
  paste0(prefix[match(secs, unique_secs)], ".",
         formatC(frac, width = 6, flag = "0", format = "d", big.mark = ""))
}

#' @export
#' @param path path to the CSV output file
#' @param chunk_size number of rows written at a time, which bounds the memory
#' used for long recordings.  The file is the same for any `chunk_size`.
#' @rdname gq_rename_data
#' @details `gq_write_csv` writes time as clock time with microseconds
#' (`%Y-%m-%d %H:%M:%OS6`) in the time zone of the `time` column, the same
#' time stamps that [gaitquality()] sends to Python when a `data.frame` is passed
#' directly.  Millisecond time stamps would make the sample interval of
#' non-integer sample rates (e.g. 85.7 Hz) irregular.
gq_write_csv = function(data, path = tempfile(fileext = ".csv"),
                        chunk_size = 1e6) {
  data = gq_rename_data(data = data)
  us = gq_clock_us(data$time)
  n = nrow(data)
  if (n == 0) {
    data$time = character(0)
    readr::write_csv(x = data, file = path, progress = FALSE)
    return(path)
  }
  for (start in seq(1, n, by = chunk_size)) {
    rows = seq.int(start, min(n, start + chunk_size - 1))
    chunk = data[rows, , drop = FALSE]
    chunk$time = gq_format_clock_us(us[rows])
    readr::write_csv(x = chunk, file = path, progress = FALSE,
                     append = start > 1, na = "")
  }
  path
}

null_or_scalar = function(x) {
  is.null(x) || assertthat::is.scalar(x)
}

null_or_string = function(x) {
  is.null(x) || assertthat::is.string(x)
}

null_or_count = function(x) {
  is.null(x) || assertthat::is.count(x)
}

null_or_logical = function(x) {
  is.null(x) || assertthat::is.flag(x)
}

null_or_number = function(x) {
  is.null(x) ||
    (is.numeric(x) && length(x) == 1 && is.finite(x) && x > 0)
}
