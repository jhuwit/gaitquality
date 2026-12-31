#' Python Requirements for `gaitquality`
#'
#' Declares the Python packages `gaitquality` needs for prediction with
#' [reticulate::py_require()]: `actipy` (reading device files and
#' processing), `torch`, `numpy`, `pandas`, `scipy`, `diptest` (the
#' Hartigan dip statistic of the DLGI) and `gait-quality`, which holds the
#' ElderNet models.  Nothing for training is installed.
#'
#' @details
#' `gait-quality` is not on PyPI and is not bundled with this package: it is
#' under the University of Oxford Academic Use Licence, which allows academic,
#' non-commercial research only, so it is installed from GitHub at first use
#' and only after you accept those terms with
#' [gaitquality_accept_license()].  See [gq_gait_quality_spec()].
#'
#' The remaining requirements are left unpinned so that `uv` installs the
#' newest versions that the platform has wheels for, except on Intel
#' (x86_64) macOS, including R under Rosetta: the last `torch` built for
#' Intel Macs is 2.2.x, which needs `numpy < 2` and Python 3.8-3.12, so
#' `torch>=2.2,<2.3`, `numpy<2` and Python `<3.13` are requested.  The
#' platform is taken from the architecture of the running R
#' (`R.version$arch`), since Python must match it.
#'
#' Any requirement can be overridden, before `gaitquality` is loaded, with
#' the options (or environment variables) `gaitquality.torch`
#' (`GAITQUALITY_TORCH`), `gaitquality.numpy` (`GAITQUALITY_NUMPY`),
#' `gaitquality.actipy` (`GAITQUALITY_ACTIPY`),
#' `gaitquality.gait_quality` (`GAITQUALITY_GAIT_QUALITY`) and
#' `gaitquality.python_version` (`GAITQUALITY_PYTHON_VERSION`).
#'
#' @param ... arguments to pass to [reticulate::py_require()]
#'
#' @returns The result of [reticulate::py_require()], invisibly.
#' @export
#' @examples
#' gaitquality_python_packages()
#' gaitquality_python_version()
#' gq_gait_quality_spec()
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

#' The `gait-quality` Python Requirement
#'
#' The pip requirement for `gait-quality`, the Python package holding the
#' ElderNet model architecture, strict checkpoint loading, preprocessing and
#' gait detection.  It is pinned to the `v0.1.0` tag of
#' <https://github.com/yonbrand/gait-quality>.
#'
#' `gait-quality` is under the University of Oxford Academic Use Licence and
#' is therefore not redistributed with `gaitquality`; it is installed from
#' GitHub, and only once you have accepted those terms with
#' [gaitquality_accept_license()].
#'
#' Override it with the option `gaitquality.gait_quality` or the environment
#' variable `GAITQUALITY_GAIT_QUALITY`, e.g. to point at your own checkout.
#'
#' @return A length-one character vector: a pip requirement specifier.
#' @export
#' @examples
#' gq_gait_quality_spec()
gq_gait_quality_spec = function() {
  gq_option(
    "gait_quality",
    paste0("gait-quality @ git+https://github.com/yonbrand/gait-quality@",
           gq_gait_quality_ref())
  )
}

gq_gait_quality_ref = function() "v0.1.0"

#' @export
#' @rdname py_require_gaitquality
#' @param platform one of `"arm_mac"`, `"intel_mac"`, `"windows"` or
#' `"linux"`; by default, the platform of the running R.
#' @param gait_quality include the `gait-quality` requirement.  By default,
#' only once its licence has been accepted; see
#' [gaitquality_accept_license()].  This function installs nothing, so `TRUE`
#' is honoured without acceptance, but it warns.
gaitquality_python_packages = function(platform = gq_platform(),
                                       gait_quality = gq_license_accepted()) {
  if (isTRUE(gait_quality) && !gq_license_accepted()) {
    warning("Listing gait-quality, which is under the University of Oxford ",
            "Academic Use Licence (academic, non-commercial research only), ",
            "although that licence has not been accepted.  Nothing is ",
            "installed by this call, but passing the result to ",
            "reticulate::py_require() would install it.  See ",
            "gaitquality_accept_license(); terms: ", gq_license_url(),
            call. = FALSE)
  }
  intel_mac = identical(platform, "intel_mac")
  c(
    gq_option("actipy", "actipy>=3.8.3"),
    gq_option("torch", if (intel_mac) "torch>=2.2,<2.3" else "torch"),
    gq_option("numpy", if (intel_mac) "numpy<2" else "numpy"),
    "pandas",
    "scipy",
    "diptest",
    if (isTRUE(gait_quality)) gq_gait_quality_spec()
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
  c("torch", "actipy", "pandas", "numpy", "scipy", "diptest", "gait_quality")
}

#' Check the Python Modules for `gaitquality`
#'
#' @details
#' These are not cheap predicates.  Asking whether the modules are available
#' starts Python, and on a machine where `reticulate` has not yet provisioned
#' an environment that means downloading `uv`, a Python interpreter and the
#' whole requirement list -- several hundred MB -- without asking first.  That
#' is `reticulate`'s own cache and its own behaviour, not something this
#' package writes, but it is worth knowing before calling
#' `gaitquality_check()` in a loop or on a cluster node.  With no network it
#' is slow rather than quick: about a minute and a half in one test before it
#' gave up and returned `FALSE`.
#'
#' Pass `initialize = FALSE` for the cheap question instead: *is the stack
#' usable right now*, answered without starting anything.  It returns `FALSE`
#' whenever Python has not already started in this session, even on a machine
#' where everything is installed and a single `gaitquality()` call would have
#' worked, so it is the right question for a script deciding whether to take a
#' fast path, and the wrong one for deciding whether the user can use this
#' package at all.  It is not the default because that `FALSE` would otherwise
#' be an unhelpful answer to an honest question.
#'
#' @return `have_gaitquality` and `gaitquality_check` return a logical value:
#' whether `torch`, `actipy`, `pandas`, `numpy`, `scipy`, `diptest` and
#' `gait_quality` are available (and, for `gaitquality_check`, the pipeline
#' can be imported).  `gaitquality_versions` returns the versions of these
#' modules.
#' @export
#' @rdname gaitquality_setup
#' @examples
#' # Needs the Python stack, so it is not run on CRAN.
#' if (Sys.getenv("NOT_CRAN") == "true" && gaitquality_check()) {
#'   gaitquality_versions()
#' }
have_gaitquality = function() {
  all(vapply(gq_modules(), reticulate::py_module_available, logical(1)))
}

#' @export
#' @rdname gaitquality_setup
#' @param initialize start Python if it is not already running.  `FALSE`
#' answers from the current session alone and never provisions anything; see
#' the details.
gaitquality_check = function(initialize = TRUE) {
  assertthat::assert_that(assertthat::is.flag(initialize))
  if (!isTRUE(initialize)) {
    started = tryCatch(reticulate::py_available(initialize = FALSE),
                       error = function(e) FALSE)
    if (!isTRUE(started)) {
      return(FALSE)
    }
  }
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
  dist = c(torch = "torch", actipy = "actipy", pandas = "pandas",
           numpy = "numpy", scipy = "scipy", diptest = "diptest",
           gait_quality = "gait-quality")
  vapply(dist, function(m) {
    tryCatch(as.character(md$version(m)), error = function(e) NA_character_)
  }, character(1))
}

#' Import the `gaitquality` Python Pipeline
#'
#' @param convert passed to [reticulate::import_from_path()]
#'
#' @details Python is told not to write byte code while the module is
#' imported, so that no `__pycache__` appears inside the installed package;
#' a package directory in the R library may be read-only, and writing there
#' is not something a package should do.
#'
#' @return The Python module in `inst/python/gaitquality_pipeline.py`
#' @export
gq_pipeline = function(convert = FALSE) {
  sys = reticulate::import("sys", convert = TRUE)
  old = sys$dont_write_bytecode
  # Registered before the flag is set: on.exit runs on error and on
  # interrupt, but only for a handler that is already in place.
  on.exit(try(sys$dont_write_bytecode <- old, silent = TRUE), add = TRUE)
  sys$dont_write_bytecode = TRUE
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
