#' ElderNet Model Weights
#'
#' The six ElderNet models (gait detection, step count, gait speed, cadence,
#' stride length and stride regularity) are downloaded from release `v1.0`
#' of <https://github.com/yonbrand/daily-living-gait-aging> (the weights
#' used for Brand et al. 2026), which are byte-identical to the `weights/`
#' folder of <https://github.com/yonbrand/gait-quality>.  Each is about 45
#' MB.
#'
#' @return `gq_weight_info` returns a `data.frame` with the model name,
#' file name, MD5 sum, size and download URL of each model.
#' `gq_weights_dir` returns the directory the weights are stored in: the
#' option `gaitquality.weights_dir`, else the environment variable
#' `GAITQUALITY_WEIGHTS_DIR`, else `tools::R_user_dir("gaitquality",
#' "cache")`.  `gq_config_dir` returns where settings that are not a cache
#' are kept -- at present only the record that you accepted the Academic Use
#' Licence, see [gaitquality_accept_license()]: the option
#' `gaitquality.config_dir`, else `GAITQUALITY_CONFIG_DIR`, else
#' `tools::R_user_dir("gaitquality", "config")`.  The two are deliberately
#' separate, so that clearing the 260 MB cache does not also discard your
#' acceptance of the licence.
#' @export
#' @examples
#' gq_weight_info()[, c("model", "file")]
#' gq_weights_dir()
#' gq_config_dir()
gq_weight_info = function() {
  base = paste0("https://github.com/", gq_release_repo(), "/releases/download/",
                gq_release_tag(), "/")
  files = c(
    gait_detection = "gait_detection_model.pt",
    step_count = "step_count_model.pt",
    gait_speed = "gait_speed_model.pt",
    cadence = "cadence_model.pt",
    gait_length = "stride_length_model.pt",
    regularity = "regularity_model.pt"
  )
  md5 = c(
    gait_detection = "5dbb8993d684c93ab39ccd09c550394d",
    step_count = "67dd3051005b42e2cfb94678a868567e",
    gait_speed = "4e996e9faf12408fe9378c646ce7bae3",
    cadence = "94d7577cb96c9c9b329999e73a4b9dff",
    gait_length = "ffd75cd676b86f26c6af0b51afbaa7d2",
    regularity = "e89dd68291458ebfe6186c5406ddb698"
  )
  size = c(
    gait_detection = 44734111, step_count = 44770673, gait_speed = 44734819,
    cadence = 44770673, gait_length = 44770673, regularity = 44768039
  )
  data.frame(model = names(files), file = unname(files), md5 = unname(md5),
             size = unname(size), url = paste0(base, unname(files)),
             stringsAsFactors = FALSE)
}

gq_release_repo = function() "yonbrand/daily-living-gait-aging"
gq_release_tag = function() "v1.0"

#' @export
#' @rdname gq_weight_info
gq_weights_dir = function() {
  dir = getOption("gaitquality.weights_dir")
  if (is.null(dir) || !nzchar(dir[1])) {
    dir = Sys.getenv("GAITQUALITY_WEIGHTS_DIR", unset = "")
  }
  if (!nzchar(dir[1])) {
    dir = tools::R_user_dir("gaitquality", which = "cache")
  }
  dir[1]
}

#' @export
#' @rdname gq_weight_info
gq_config_dir = function() {
  dir = getOption("gaitquality.config_dir")
  if (is.null(dir) || !nzchar(dir[1])) {
    dir = Sys.getenv("GAITQUALITY_CONFIG_DIR", unset = "")
  }
  if (!nzchar(dir[1])) {
    dir = tools::R_user_dir("gaitquality", which = "config")
  }
  dir[1]
}

# Path of each model's weights in `weights_dir` (either naming scheme), NA if
# absent
gq_weight_paths = function(weights_dir = gq_weights_dir()) {
  info = gq_weight_info()
  alt = c(gait_detection = "gait_detection_weights.pt",
          step_count = "step_count_weights.pt",
          gait_speed = "gait_speed_weights.pt",
          cadence = "cadence_weights.pt",
          gait_length = "gait_length_weights.pt",
          regularity = "regularity_weights.pt")
  out = vapply(seq_len(nrow(info)), function(i) {
    p = file.path(weights_dir, c(info$file[i], alt[[info$model[i]]]))
    p = p[file.exists(p)]
    if (length(p)) p[1] else NA_character_
  }, character(1))
  stats::setNames(out, info$model)
}

#' Download the ElderNet Weights
#'
#' Downloads the weights of the six ElderNet models (about 270 MB in total)
#' and checks their MD5 sums.  Files that are already present with the right
#' MD5 sum are not downloaded again.
#'
#' The weights are under the University of Oxford Academic Use Licence of
#' `ssl-wearables`, on which ElderNet is built: by downloading them you agree
#' to its terms (academic, non-commercial research only).
#'
#' @param weights_dir directory to store the weights in.
#' @param models which models to download; by default all six.
#' @param overwrite download even if a file with the right MD5 sum exists.
#' @param ask ask for confirmation before downloading, in an interactive
#' session.  Accepting the Academic Use Licence is asked for separately and
#' is always required; see [gaitquality_accept_license()].
#' @param ... additional arguments passed to [curl::curl_download()]
#'
#' @return The paths of the weight files, invisibly.
#' @export
gq_download_weights = function(
    weights_dir = gq_weights_dir(),
    models = gq_weight_info()$model,
    overwrite = FALSE,
    ask = interactive(),
    ...
) {
  info = gq_weight_info()
  models = match.arg(models, info$model, several.ok = TRUE)
  info = info[info$model %in% models, , drop = FALSE]
  missing = info[overwrite | !vapply(seq_len(nrow(info)), function(i) {
    p = file.path(weights_dir, info$file[i])
    file.exists(p) && identical(unname(tools::md5sum(p)), info$md5[i])
  }, logical(1)), , drop = FALSE]
  if (nrow(missing)) {
    gq_require_license("the ElderNet weights")
    if (isTRUE(ask) &&
        !gq_confirm_download(sum(missing$size) / 1e6, weights_dir,
                             paste(nrow(missing), "ElderNet model weights"))) {
      stop("Download cancelled.", call. = FALSE)
    }
  }
  dir.create(weights_dir, showWarnings = FALSE, recursive = TRUE)
  paths = file.path(weights_dir, info$file)
  for (i in seq_len(nrow(info))) {
    path = paths[i]
    if (!overwrite && file.exists(path) &&
        identical(unname(tools::md5sum(path)), info$md5[i])) {
      next
    }
    tmp = paste0(path, ".part")
    on.exit(unlink(tmp), add = TRUE)
    tryCatch(
      curl::curl_download(url = info$url[i], destfile = tmp, ...),
      error = function(e) {
        stop("Unable to download ", info$file[i], " from ", info$url[i],
             ". Check your internet connection, or download it manually ",
             "into ", weights_dir, ". Details: ", conditionMessage(e),
             call. = FALSE)
      }
    )
    if (!identical(unname(tools::md5sum(tmp)), info$md5[i])) {
      stop("MD5 sum of the downloaded ", info$file[i], " does not match ",
           "the released weights", call. = FALSE)
    }
    file.rename(tmp, path)
  }
  invisible(stats::setNames(paths, info$model))
}

#' Load the ElderNet Models
#'
#' Builds the six ElderNet models and loads their weights strictly: a
#' checkpoint that does not match the architecture is an error rather than
#' a partially random model.  Missing weights are downloaded with
#' [gq_download_weights()] if `download = TRUE`.
#'
#' @param weights_dir directory with the weights, see [gq_weights_dir()].
#' The file names of the `daily-living-gait-aging` release
#' (`*_model.pt`) and of the `gait-quality` repository (`*_weights.pt`) are
#' both accepted.
#' @param cadence_max_mu upper limit (`max_mu`) of the cadence model, in
#' steps/min.  Every regression head ends in `max_mu * sigmoid(x)`, so this
#' multiplies every cadence prediction.  `gait-quality` uses 150 (the value
#' the model was trained with); the extraction behind the DLGI paper used
#' 160, which makes every cadence 6.7% larger.  By default 150 for both
#' `settings`; pass 160 to reproduce the paper's extraction exactly.
#' @param settings `"dlgi"` or `"gaitquality"`; see [gaitquality()].
#' @param device `torch` device, e.g. `"cpu"` or `"cuda"`.  If `NULL`, `cuda`
#' if available, else `cpu`.
#' @param download download missing weights.  By default only in an
#' interactive session, where [gq_download_weights()] asks first; in a
#' script, download them yourself or pass `download = TRUE`.
#' @param verbose print progress messages.
#'
#' @return A Python `dict` of models, to pass to [gaitquality()] as
#' `models`.
#' @export
gq_load_models = function(
    weights_dir = gq_weights_dir(),
    cadence_max_mu = NULL,
    settings = c("dlgi", "gaitquality"),
    device = NULL,
    download = interactive(),
    verbose = TRUE
) {
  settings = match.arg(settings)
  if (is.null(cadence_max_mu)) {
    cadence_max_mu = gq_cadence_max_mu(settings)
  }
  assertthat::assert_that(
    assertthat::is.string(weights_dir),
    null_or_number(cadence_max_mu),
    null_or_string(device),
    assertthat::is.flag(download),
    assertthat::is.flag(verbose)
  )
  paths = gq_weight_paths(weights_dir)
  if (anyNA(paths)) {
    if (!download) {
      stop("Weights missing in ", weights_dir, " for: ",
           paste(names(paths)[is.na(paths)], collapse = ", "),
           "; run gq_download_weights()", call. = FALSE)
    }
    # Consent first, then say what is about to happen: announcing the
    # download before gq_download_weights() can refuse it tells the user a
    # fetch has started that never does. It asks again, and returns at once.
    gq_require_license("the ElderNet weights")
    if (verbose) message("Downloading ElderNet weights to ", weights_dir)
    gq_download_weights(weights_dir, models = names(paths)[is.na(paths)])
    paths = gq_weight_paths(weights_dir)
  }
  gq = gq_pipeline(convert = FALSE)
  gq$load_models(
    weights_dir = normalizePath(weights_dir, winslash = "/"),
    device = device,
    cadence_max_mu = as.numeric(cadence_max_mu),
    verbose = verbose
  )
}

gq_cadence_max_mu = function(settings = c("dlgi", "gaitquality")) {
  switch(match.arg(settings), dlgi = 150, gaitquality = 150)
}
