#' Python Requirements for `gaitquality`
#'
#' Declares the Python packages `gaitquality` needs for prediction with
#' [reticulate::py_require()]: `actipy` (reading device files and
#' processing), `torch`, `numpy`, `pandas`, `scipy` and `diptest` (the
#' Hartigan dip statistic of the DLGI).  Nothing for training is installed.
#'
#' @details
#' Requirements are left unpinned so that `uv` installs the newest versions
#' that the platform has wheels for, except on Intel (x86_64) macOS,
#' including R under Rosetta: the last `torch` built for Intel Macs is
#' 2.2.x, which needs `numpy < 2` and Python 3.8-3.12, so
#' `torch>=2.2,<2.3`, `numpy<2` and Python `<3.13` are requested.  The
#' platform is taken from the architecture of the running R
#' (`R.version$arch`), since Python must match it.
#'
#' Any requirement can be overridden, before `gaitquality` is loaded, with
#' the options (or environment variables) `gaitquality.torch`
#' (`GAITQUALITY_TORCH`), `gaitquality.numpy` (`GAITQUALITY_NUMPY`),
#' `gaitquality.actipy` (`GAITQUALITY_ACTIPY`) and
#' `gaitquality.python_version` (`GAITQUALITY_PYTHON_VERSION`).
#'
#' @param ... arguments to pass to [reticulate::py_require()]
#'
#' @returns The result of [reticulate::py_require()], invisibly.
#' @export
#' @examples
#' gaitquality_python_packages()
#' gaitquality_python_version()
py_require_gaitquality = function(...) {
  reticulate::py_require(
    gaitquality_python_packages(),
    python_version = gaitquality_python_version(),
    ...)
}

gq_option = function(name, default) {
  value = getOption(paste0("gaitquality.", name))
  if (is.null(value) || !nzchar(value[1])) {
    value = Sys.getenv(paste0("GAITQUALITY_", toupper(name)), unset = "")
  }
  if (!nzchar(value[1])) default else value[1]
}

# "intel_mac", "arm_mac", "windows" or "linux"
gq_platform = function(sysname = Sys.info()[["sysname"]],
                       arch = R.version$arch) {
  if (identical(sysname, "Darwin")) {
    if (arch %in% c("x86_64", "x86-64", "i386", "amd64")) {
      return("intel_mac")
    }
    return("arm_mac")
  }
  if (identical(sysname, "Windows")) {
    return("windows")
  }
  "linux"
}

#' @export
#' @rdname py_require_gaitquality
#' @param platform one of `"arm_mac"`, `"intel_mac"`, `"windows"` or
#' `"linux"`; by default, the platform of the running R.
gaitquality_python_packages = function(platform = gq_platform()) {
  intel_mac = identical(platform, "intel_mac")
  c(
    gq_option("actipy", "actipy>=3.8.3"),
    gq_option("torch", if (intel_mac) "torch>=2.2,<2.3" else "torch"),
    gq_option("numpy", if (intel_mac) "numpy<2" else "numpy"),
    "pandas",
    "scipy",
    "diptest"
  )
}

#' @export
#' @rdname py_require_gaitquality
gaitquality_python_version = function(platform = gq_platform()) {
  gq_option(
    "python_version",
    if (identical(platform, "intel_mac")) ">=3.10,<3.13" else ">=3.10"
  )
}

gq_modules = function() {
  c("torch", "actipy", "pandas", "numpy", "scipy", "diptest")
}

#' Check the Python Modules for `gaitquality`
#'
#' @return `have_gaitquality` and `gaitquality_check` return a logical value:
#' whether `torch`, `actipy`, `pandas`, `numpy`, `scipy` and `diptest` are
#' available (and, for `gaitquality_check`, the pipeline can be imported).
#' `gaitquality_versions` returns the versions of these modules.
#' @export
#' @rdname gaitquality_setup
#' @examples
#' \donttest{
#' if (gaitquality_check()) {
#'   gaitquality_versions()
#' }
#' }
have_gaitquality = function() {
  all(vapply(gq_modules(), reticulate::py_module_available, logical(1)))
}

#' @export
#' @rdname gaitquality_setup
gaitquality_check = function() {
  ok = tryCatch(have_gaitquality(), error = function(e) FALSE)
  if (!isTRUE(ok)) {
    return(FALSE)
  }
  !inherits(try(gq_pipeline(), silent = TRUE), "try-error")
}

#' @export
#' @rdname gaitquality_setup
gaitquality_versions = function() {
  # importlib.metadata starts Python (and its py_require() environment) if
  # needed; reticulate::py_list_packages() fails before Python has started
  md = reticulate::import("importlib.metadata", convert = TRUE)
  vapply(gq_modules(), function(m) {
    tryCatch(as.character(md$version(m)), error = function(e) NA_character_)
  }, character(1))
}

#' Import the `gaitquality` Python Pipeline
#'
#' @param convert passed to [reticulate::import_from_path()]
#'
#' @return The Python module in `inst/python/gaitquality_pipeline.py`
#' @export
gq_pipeline = function(convert = FALSE) {
  reticulate::import_from_path(
    "gaitquality_pipeline",
    path = system.file("python", package = "gaitquality", mustWork = TRUE),
    convert = convert,
    delay_load = FALSE
  )
}

#' Run `gaitquality` in a Separate R Process
#'
#' Runs [gaitquality()] in a new R session with [callr::r()], so the Python
#' environment (and the memory used by `torch`) does not stay in the
#' current session.
#'
#' @param ... arguments to pass to [gaitquality::gaitquality()]
#' @param pyenv_function function that sets up Python in the new session.
#' By default, it calls [gaitquality::py_require_gaitquality()].
#' @param show show the output of the child process, passed to [callr::r()]
#'
#' @return The output of [gaitquality()]
#' @export
py_gaitquality = function(
    ...,
    pyenv_function = function() gaitquality::py_require_gaitquality(),
    show = TRUE
) {
  rlang::check_installed("callr")
  callr::r(
    show = show,
    func = function(..., pyenv_function) {
      pyenv_function()
      gaitquality::gaitquality(...)
    },
    args = list(..., pyenv_function = pyenv_function)
  )
}
