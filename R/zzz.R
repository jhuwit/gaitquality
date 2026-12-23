.onLoad <- function(libname, pkgname) {
  # Declares the Python requirements; it does not start Python. gait-quality
  # is included only once its Academic Use Licence has been accepted.
  try(py_require_gaitquality(), silent = TRUE)
}
