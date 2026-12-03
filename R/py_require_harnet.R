#' Command for `py_require` for `harnet`
#'
#' Declares the Python packages `harnet` needs for prediction: `actipy`
#' (reading device files and processing), `torch`, `numpy`, `pandas` and
#' `scipy`.  The models themselves are downloaded by `torch.hub` when first
#' loaded.  Nothing for training is installed.
#'
#' @details
#' Requirements are left unpinned so that `uv` installs the newest versions
#' that the platform has wheels for, with these exceptions, chosen from the
#' architecture of the running R (`R.version$arch`), since Python must match
#' it:
#' \describe{
#'   \item{Apple Silicon (arm64) macOS}{no constraints: the newest `torch`,
#'   `numpy` (2.x) and Python.}
#'   \item{Intel (x86_64) macOS, including R under Rosetta}{the last `torch`
#'   built for Intel Macs is 2.2.x, which needs `numpy < 2` and has wheels
#'   only for Python 3.8-3.12, so `torch>=2.2,<2.3`, `numpy<2` and Python
#'   `<3.13` are requested.}
#'   \item{Windows, Linux}{no constraints.}
#' }
#'
#' Any requirement can be overridden, before `harnet` is loaded, with the
#' options (or environment variables) `harnet.torch` (`HARNET_TORCH`),
#' `harnet.numpy` (`HARNET_NUMPY`), `harnet.actipy` (`HARNET_ACTIPY`) and
#' `harnet.python_version` (`HARNET_PYTHON_VERSION`), e.g.
#' `options(harnet.torch = "torch==2.8.0")`.
#'
#' @param ... arguments to pass to [reticulate::py_require()]
#'
#' @returns The result of [reticulate::py_require()], invisibly.
#' @export
#' @examples
#' harnet_python_packages()
#' harnet_python_version()
py_require_harnet = function(...) {
  reticulate::py_require(
    harnet_python_packages(),
    python_version = harnet_python_version(),
    ...)
}

harnet_option = function(name, default) {
  value = getOption(paste0("harnet.", name))
  if (is.null(value) || !nzchar(value[1])) {
    value = Sys.getenv(paste0("HARNET_", toupper(name)), unset = "")
  }
  if (!nzchar(value[1])) default else value[1]
}

# "intel_mac", "arm_mac", or the OS type
harnet_platform = function(sysname = Sys.info()[["sysname"]],
                           arch = R.version$arch) {
  if (identical(sysname, "Darwin")) {
    if (arch %in% c("x86_64", "x86-64", "i386", "amd64")) {
      return("intel_mac")
    }
    return("arm_mac")
  }
  if (identical(.Platform$OS.type, "windows") ||
      identical(sysname, "Windows")) {
    return("windows")
  }
  "linux"
}

#' @export
#' @rdname py_require_harnet
#' @param platform one of `"arm_mac"`, `"intel_mac"`, `"windows"` or
#' `"linux"`; by default, the platform of the running R.
harnet_python_packages = function(platform = harnet_platform()) {
  intel_mac = identical(platform, "intel_mac")
  c(
    harnet_option("actipy", "actipy>=3.8.3"),
    harnet_option("torch", if (intel_mac) "torch>=2.2,<2.3" else "torch"),
    harnet_option("numpy", if (intel_mac) "numpy<2" else "numpy"),
    "pandas",
    "scipy"
  )
}

#' @export
#' @rdname py_require_harnet
harnet_python_version = function(platform = harnet_platform()) {
  harnet_option(
    "python_version",
    if (identical(platform, "intel_mac")) ">=3.10,<3.13" else ">=3.10"
  )
}
