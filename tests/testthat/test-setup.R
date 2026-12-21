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
  local_mocked_bindings(
    curl_download = function(url, destfile, ...) stop("Could not resolve host"),
    .package = "curl"
  )
  expect_error(gq_download_weights(withr::local_tempdir(), models = "cadence"),
               "Unable to download cadence_model.pt.*Could not resolve host")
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
  expect_named(v, c("torch", "actipy", "pandas", "numpy", "scipy", "diptest"))
  expect_false(anyNA(v[c("torch", "pandas", "numpy")]))
})
