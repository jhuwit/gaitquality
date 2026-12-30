# Licence acceptance for the Oxford Academic Use Licence components.
#
# gaitquality itself is MIT. The ElderNet weights and the `gait-quality`
# Python package are not: both are under the University of Oxford Academic
# Use Licence, which permits academic, non-commercial research only. Neither
# is bundled, so nothing restricted is distributed with this package; they
# are fetched at first use, and only once the user has said yes.

gq_license_url = function() {
  "https://github.com/OxWearables/ssl-wearables/blob/main/LICENSE.md"
}

gq_license_marker = function(dir = gq_config_dir()) {
  file.path(dir, "ACADEMIC-USE-LICENCE-ACCEPTED")
}

gq_license_text = function() {
  paste0(
    "The ElderNet model weights and the 'gait-quality' Python package are\n",
    "under the University of Oxford Academic Use Licence, not the MIT\n",
    "licence of this R package.  They are downloaded, not bundled.\n\n",
    "  * academic, non-commercial research only\n",
    "  * not for or on behalf of a third party, and not to provide a\n",
    "    service or to be built into a product for sale or licence\n",
    "  * cite 'Copyright (c) 2022, University of Oxford' wherever the\n",
    "    software is reproduced or described\n",
    "  * provided 'as is', with no warranty of any kind\n\n",
    "Full terms: ", gq_license_url(), "\n",
    "They also apply to <https://github.com/yonbrand/gait-quality>, whose\n",
    "ElderNet backbone comes from OxWearables/ssl-wearables.\n")
}

#' Accept the Academic Use Licence of the ElderNet Components
#'
#' `gaitquality` is under the MIT licence, but the two pieces it downloads
#' are not: the ElderNet weights ([gq_download_weights()]) and the
#' `gait-quality` Python package ([gq_gait_quality_spec()]) are under the
#' University of Oxford Academic Use Licence, which permits academic,
#' non-commercial research only.  Neither is distributed with this package.
#'
#' Call this once to record that you accept those terms.  Until you do,
#' `gaitquality` will not download the weights and will not add
#' `gait-quality` to the Python requirements; in an interactive session it
#' asks the first time it needs them.
#'
#' @details
#' Acceptance is recorded as a file in [gq_config_dir()], so it is
#' remembered between sessions.  It is kept there rather than in
#' [gq_weights_dir()] so that clearing the 260 MB weights cache does not
#' silently withdraw it; a marker left in the weights directory by version
#' 0.3.1 or earlier is still honoured.  In a script or on a cluster, set the
#' environment variable `GAITQUALITY_ACCEPT_LICENSE=true` (or the option
#' `gaitquality.accept_license = TRUE`) instead, which needs nothing
#' writable at all.
#'
#' @param accept `TRUE` to accept, `FALSE` to withdraw a previous
#' acceptance, or `NA` (the default) to be asked, which needs an interactive
#' session.
#' @param dir directory the acceptance is recorded in; see
#' [gq_config_dir()].
#'
#' @return `gaitquality_accept_license()` returns, invisibly, whether the
#' licence is accepted.  `gq_license_accepted()` returns the same without
#' asking anything.
#' @export
#' @examples
#' gq_license_accepted()
gaitquality_accept_license = function(accept = NA, dir = gq_config_dir()) {
  assertthat::assert_that(assertthat::is.flag(accept),
                          assertthat::is.string(dir))
  if (is.na(accept)) {
    if (!interactive()) {
      stop("gaitquality_accept_license() needs an interactive session to ask. ",
           "Call gaitquality_accept_license(TRUE), or set the environment ",
           "variable GAITQUALITY_ACCEPT_LICENSE=true, if you accept the ",
           "terms at ", gq_license_url(), call. = FALSE)
    }
    cat("\n", gq_license_text(), "\n", sep = "")
    ans = utils::menu(c("Yes, I accept (academic, non-commercial use)", "No"),
                      title = "Do you accept these terms?")
    accept = identical(ans, 1L)
  }
  marker = gq_license_marker(dir)
  if (!accept) {
    unlink(c(marker, gq_license_marker(gq_weights_dir())))
    message("Not accepted. gaitquality will not download the ElderNet ",
            "weights or the gait-quality Python package.")
    return(invisible(FALSE))
  }
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  ok = tryCatch({
    writeLines(c("University of Oxford Academic Use Licence accepted",
                 paste("date:", format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z")),
                 paste("terms:", gq_license_url())), marker)
    TRUE
  }, error = function(e) FALSE)
  if (!ok) {
    warning("Could not record the acceptance in ", dir,
            "; set GAITQUALITY_ACCEPT_LICENSE=true instead.", call. = FALSE)
  }
  # Python may not have started yet, in which case the requirement can still
  # be declared for this session.
  started = tryCatch(reticulate::py_available(initialize = FALSE),
                     error = function(e) FALSE)
  if (isTRUE(started)) {
    message("Python has already started: restart R so that gait-quality ",
            "can be installed.")
  } else {
    try(py_require_gaitquality(), silent = TRUE)
  }
  invisible(TRUE)
}

#' @export
#' @rdname gaitquality_accept_license
gq_license_accepted = function(dir = gq_config_dir()) {
  opt = getOption("gaitquality.accept_license")
  if (isTRUE(opt)) return(TRUE)
  if (isFALSE(opt)) return(FALSE)
  env = tolower(Sys.getenv("GAITQUALITY_ACCEPT_LICENSE", unset = ""))
  if (env %in% c("true", "yes", "1")) return(TRUE)
  if (env %in% c("false", "no", "0")) return(FALSE)
  if (file.exists(gq_license_marker(dir))) return(TRUE)
  # Up to 0.3.1 the marker was written into the weights cache. Honour one
  # left there, but only when asked about the default location, so that a
  # caller naming a directory gets an answer about that directory alone.
  identical(dir, gq_config_dir()) &&
    file.exists(gq_license_marker(gq_weights_dir()))
}

# Make sure the licence has been accepted before anything restricted is
# fetched. Asks in an interactive session, errors otherwise.
gq_require_license = function(what = "the ElderNet components",
                              dir = gq_config_dir()) {
  if (gq_license_accepted(dir)) {
    return(invisible(TRUE))
  }
  if (!interactive()) {
    stop("Downloading ", what, " needs you to accept the University of ",
         "Oxford Academic Use Licence (academic, non-commercial research ",
         "only): run gaitquality_accept_license(), or set the environment ",
         "variable GAITQUALITY_ACCEPT_LICENSE=true. Terms: ",
         gq_license_url(), call. = FALSE)
  }
  accepted = gaitquality_accept_license(accept = NA, dir = dir)
  if (!isTRUE(accepted)) {
    stop("The Academic Use Licence was not accepted, so ", what,
         " will not be downloaded.", call. = FALSE)
  }
  invisible(TRUE)
}

# Ask before writing a large download into the user's cache.
gq_confirm_download <- function(size_mb, dest, what) {
  if (!interactive()) {
    return(TRUE)
  }
  cat(sprintf("\n%s (about %d MB) will be downloaded to:\n  %s\n",
              what, round(size_mb), dest))
  identical(utils::menu(c("Download now", "Cancel")), 1L)
}
