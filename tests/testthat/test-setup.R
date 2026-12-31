test_that("Python requirements depend on the platform", {
  withr::local_options(gaitquality.torch = NULL, gaitquality.numpy = NULL,
                       gaitquality.python_version = NULL)
  withr::local_envvar(GAITQUALITY_TORCH = "", GAITQUALITY_NUMPY = "",
                      GAITQUALITY_PYTHON_VERSION = "")
  intel = gaitquality_python_packages("intel_mac")
  expect_true("torch>=2.2,<2.3" %in% intel)
  expect_true("numpy<2" %in% intel)
  expect_true("diptest" %in% intel)
  arm = gaitquality_python_packages("arm_mac")
  expect_true(all(c("torch", "numpy", "diptest") %in% arm))
  expect_equal(gaitquality_python_version("intel_mac"), ">=3.10,<3.13")
  expect_equal(gaitquality_python_version("linux"), ">=3.10")
})

test_that("requirements can be overridden", {
  withr::local_options(gaitquality.torch = "torch==2.8.0")
  expect_true("torch==2.8.0" %in% gaitquality_python_packages("linux"))
  withr::local_options(gaitquality.torch = NULL)
  withr::local_envvar(GAITQUALITY_TORCH = "torch==2.7.0")
  expect_true("torch==2.7.0" %in% gaitquality_python_packages("linux"))
})

test_that("platform detection", {
  expect_equal(gaitquality:::gq_platform("Darwin", "x86_64"), "intel_mac")
  expect_equal(gaitquality:::gq_platform("Darwin", "aarch64"), "arm_mac")
  expect_equal(gaitquality:::gq_platform("Linux", "x86_64"), "linux")
  expect_equal(gaitquality:::gq_platform("Windows", "x86_64"), "windows")
})

test_that("weight metadata", {
  info = gq_weight_info()
  expect_equal(nrow(info), 6)
  expect_setequal(info$model, c("gait_detection", "step_count", "gait_speed",
                                "cadence", "gait_length", "regularity"))
  expect_true(all(nchar(info$md5) == 32))
  expect_true(all(startsWith(
    info$url,
    "https://github.com/yonbrand/daily-living-gait-aging/releases/download/v1.0/"
  )))
  withr::local_options(gaitquality.weights_dir = "/some/dir")
  expect_equal(gq_weights_dir(), "/some/dir")
  expect_equal(gaitquality:::gq_cadence_max_mu("dlgi"), 150)
  expect_equal(gaitquality:::gq_cadence_max_mu("gaitquality"), 150)
})

test_that("weight files are found under either naming scheme", {
  d = withr::local_tempdir()
  file.create(file.path(d, c("gait_detection_model.pt",
                             "stride_length_model.pt",
                             "cadence_weights.pt")))
  p = gaitquality:::gq_weight_paths(d)
  expect_equal(basename(p[["gait_detection"]]), "gait_detection_model.pt")
  expect_equal(basename(p[["gait_length"]]), "stride_length_model.pt")
  expect_equal(basename(p[["cadence"]]), "cadence_weights.pt")
  expect_true(is.na(p[["gait_speed"]]))
})

test_that("gq_download_weights downloads and checks MD5 sums", {
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "true")
  d = withr::local_tempdir()
  urls = character(0)
  local_mocked_bindings(
    curl_download = function(url, destfile, ...) {
      urls <<- c(urls, url)
      writeLines("w", destfile)
      destfile
    },
    .package = "curl"
  )
  local_mocked_bindings(
    md5sum = function(files) {
      stats::setNames(rep("5dbb8993d684c93ab39ccd09c550394d", length(files)),
                      files)
    },
    .package = "tools"
  )
  p = gq_download_weights(d, models = "gait_detection")
  expect_equal(basename(p), "gait_detection_model.pt")
  expect_true(file.exists(p))
  expect_length(urls, 1)
  # present with the right MD5: not downloaded again
  gq_download_weights(d, models = "gait_detection")
  expect_length(urls, 1)
  expect_error(gq_download_weights(d, models = "cadence"), "MD5")
})

test_that("gq_download_weights reports download failures", {
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "true")
  local_mocked_bindings(
    curl_download = function(url, destfile, ...) stop("Could not resolve host"),
    .package = "curl"
  )
  expect_error(gq_download_weights(withr::local_tempdir(), models = "cadence"),
               "Unable to download cadence_model.pt.*Could not resolve host")
})

test_that("the Academic Use Licence gates every download", {
  d = withr::local_tempdir()
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = d,
                       gaitquality.weights_dir = d)
  expect_false(gq_license_accepted(d))
  # nothing restricted is fetched without acceptance
  expect_error(gq_download_weights(d, models = "cadence", ask = FALSE),
               "Academic Use Licence")
  # and gait-quality is kept out of the Python requirements
  expect_false(any(grepl("gait-quality",
                         gaitquality_python_packages(gait_quality = FALSE))))
  # accepting is recorded, and remembered
  suppressMessages(gaitquality_accept_license(TRUE, dir = d))
  expect_true(gq_license_accepted(d))
  expect_true(any(grepl("gait-quality",
                        gaitquality_python_packages(gait_quality = TRUE))))
  # and can be withdrawn
  expect_message(gaitquality_accept_license(FALSE, dir = d),
                 "Not accepted")
  expect_false(gq_license_accepted(d))
  # the environment variable overrides the marker either way
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "true")
  expect_true(gq_license_accepted(d))
})

test_that("acceptance outlives the weights cache", {
  cfg = withr::local_tempdir()
  cache = withr::local_tempdir()
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = cfg,
                       gaitquality.weights_dir = cache)
  suppressMessages(gaitquality_accept_license(TRUE))
  # recorded with the settings, not among the 260 MB of weights
  expect_true(file.exists(file.path(cfg, "ACADEMIC-USE-LICENCE-ACCEPTED")))
  expect_false(file.exists(file.path(cache, "ACADEMIC-USE-LICENCE-ACCEPTED")))
  unlink(cache, recursive = TRUE)
  expect_true(gq_license_accepted())
})

test_that("a marker left in the weights cache by an older version still counts", {
  cfg = withr::local_tempdir()
  cache = withr::local_tempdir()
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = cfg,
                       gaitquality.weights_dir = cache)
  expect_false(gq_license_accepted())
  writeLines("accepted", file.path(cache, "ACADEMIC-USE-LICENCE-ACCEPTED"))
  expect_true(gq_license_accepted())
  # but naming a directory asks about that directory alone
  expect_false(gq_license_accepted(withr::local_tempdir()))
})

test_that("an acceptance that cannot be recorded still holds for the session", {
  # a file where a directory is needed, so dir.create and writeLines both fail
  bad = tempfile()
  file.create(bad)
  withr::defer(unlink(bad))
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = bad)
  w = testthat::capture_warnings(
    suppressMessages(res <- gaitquality_accept_license(TRUE, dir = bad)))
  expect_true(any(grepl("session only", w)))
  # what it returns and what it reports agree
  expect_true(res)
  expect_true(gq_license_accepted())
  expect_true(any(grepl("gait-quality", gaitquality_python_packages())))
})

test_that("withdrawing from a named directory leaves the default alone", {
  cfg = withr::local_tempdir()
  cache = withr::local_tempdir()
  other = withr::local_tempdir()
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = cfg,
                       gaitquality.weights_dir = cache)
  suppressMessages(gaitquality_accept_license(TRUE))
  legacy = file.path(cache, "ACADEMIC-USE-LICENCE-ACCEPTED")
  writeLines("accepted", legacy)
  # withdrawing from an unrelated directory touches neither
  suppressMessages(gaitquality_accept_license(FALSE, dir = other))
  expect_true(gq_license_accepted())
  expect_true(file.exists(legacy))
  # withdrawing from the default clears it and the legacy marker together
  suppressMessages(gaitquality_accept_license(FALSE))
  expect_false(gq_license_accepted())
  expect_false(file.exists(legacy))
})

test_that("withdrawing clears a session-only acceptance", {
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = TRUE,
                       gaitquality.config_dir = withr::local_tempdir(),
                       gaitquality.weights_dir = withr::local_tempdir())
  expect_true(gq_license_accepted())
  suppressMessages(gaitquality_accept_license(FALSE))
  expect_false(gq_license_accepted())
})

test_that("listing gait-quality without acceptance warns", {
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = withr::local_tempdir(),
                       gaitquality.weights_dir = withr::local_tempdir())
  expect_false(gq_license_accepted())
  expect_warning(pkgs <- gaitquality_python_packages(gait_quality = TRUE),
                 "has not been accepted")
  expect_true(any(grepl("gait-quality", pkgs)))
  # the default and an explicit FALSE say nothing
  expect_silent(gaitquality_python_packages())
  expect_silent(gaitquality_python_packages(gait_quality = FALSE))
})

test_that("accepting after Python has started does not just ask for a restart", {
  skip_if_not_installed("testthat", "3.2.0")
  cfg = withr::local_tempdir()
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = cfg,
                       gaitquality.weights_dir = withr::local_tempdir())
  declared = FALSE
  testthat::local_mocked_bindings(
    py_available = function(...) TRUE, .package = "reticulate")
  testthat::local_mocked_bindings(
    py_require_gaitquality = function(...) {
      declared <<- TRUE
      invisible(NULL)
    })
  expect_message(gaitquality_accept_license(TRUE), "added on top")
  expect_true(declared)
})

test_that("accepting non-interactively needs an explicit answer", {
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  expect_error(gaitquality_accept_license(NA, dir = withr::local_tempdir()),
               "interactive")
})

test_that("gq_load_models errors when weights are missing and not downloaded", {
  expect_error(
    gq_load_models(withr::local_tempdir(), download = FALSE),
    "Weights missing"
  )
})

test_that("argument checks happen before Python is used", {
  expect_error(gaitquality(data.frame(), sample_rate = -1, models = list()))
  expect_error(gaitquality("x.csv", detect_nonwear = "yes", models = list()))
  expect_error(gaitquality("x.csv", static_variance_ceiling = -1,
                           models = list()))
})

test_that("gaitquality_versions works in a fresh R session", {
  skip_on_cran()
  skip_if_not_installed("callr")
  v = callr::r(function() {
    library(gaitquality)
    gaitquality_versions()
  })
  expect_named(v, c("torch", "actipy", "pandas", "numpy", "scipy", "diptest",
                    "gait_quality"))
  expect_false(anyNA(v[c("torch", "pandas", "numpy")]))
})

test_that("no download is announced before the licence is accepted", {
  withr::local_envvar(GAITQUALITY_ACCEPT_LICENSE = "")
  withr::local_options(gaitquality.accept_license = NULL,
                       gaitquality.config_dir = withr::local_tempdir(),
                       gaitquality.weights_dir = withr::local_tempdir())
  empty = withr::local_tempdir()
  # the licence error must arrive on its own, with no "Downloading ..." first
  expect_silent(expect_error(gq_load_models(empty, download = TRUE),
                             "Academic Use Licence"))
})

test_that("gaitquality_check(initialize = FALSE) starts nothing", {
  skip_on_cran()
  skip_if_not_installed("callr")
  # a fresh session, with no Python running and none to find
  out = callr::r(
    function() {
      library(gaitquality)
      # Under R CMD check the installed package is the one under test. Under
      # devtools::test() it may be an older install, which would otherwise be
      # silently tested in place of the source.
      if (!"initialize" %in% names(formals(gaitquality_check))) return(NULL)
      t0 = Sys.time()
      res = gaitquality_check(initialize = FALSE)
      list(res = res,
           secs = as.numeric(difftime(Sys.time(), t0, units = "secs")),
           started = reticulate::py_available(initialize = FALSE))
    },
    env = c(callr::rcmd_safe_env(),
            RETICULATE_PYTHON = tempfile("no-such-python")))
  skip_if(is.null(out), "installed gaitquality predates initialize=")
  # nothing is running, so the answer is FALSE ...
  expect_false(out$res)
  # ... it arrived without starting anything ...
  expect_false(out$started)
  # ... and without going looking, which is the whole point
  expect_lt(out$secs, 5)
})
