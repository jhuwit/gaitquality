test_that("model metadata helpers", {
  expect_equal(hn_model_filename(30), "mtl_30_best.mdl")
  expect_equal(hn_model_filename(10), "mtl_best.mdl")
  expect_equal(hn_model_filename(5), "mtl_5_best.mdl")
  expect_equal(harnet:::hn_model_md5(30), "0e209366d6a5c15d1f2119fc846bb5b2")
  expect_error(hn_model_filename(15), "epoch_len")
  expect_equal(hn_hub_repo(), "OxWearables/ssl-wearables")
  expect_equal(hn_hub_ref(), "v1.0.0")
})

test_that("hn_download_model downloads and verifies checksums", {
  captured = NULL
  model_path = tempfile()
  testthat::local_mocked_bindings(
    curl_download = function(url, destfile, ...) {
      captured <<- list(url = url, destfile = destfile)
      writeLines("model", destfile)
      destfile
    },
    .package = "curl"
  )
  testthat::local_mocked_bindings(
    md5sum = function(files) {
      stats::setNames("15f85f2d1f09e1ea4c8750f305a292cd", files)
    },
    .package = "tools"
  )
  expect_equal(hn_download_model(model_path, epoch_len = 5), model_path)
  expect_equal(
    captured$url,
    paste0("https://github.com/OxWearables/ssl-wearables/raw/v1.0.0/",
           "model_check_point/mtl_5_best.mdl")
  )
  expect_error(hn_download_model(model_path, epoch_len = 30), "MD5")
})

test_that("hn_download_model reports download failures clearly", {
  testthat::local_mocked_bindings(
    curl_download = function(url, destfile, ...) stop("Could not resolve host"),
    .package = "curl"
  )
  expect_error(
    hn_download_model(tempfile()),
    "Unable to download the harnet model.*Could not resolve host"
  )
})

test_that("hn_load_model passes all arguments to Python", {
  captured = NULL
  testthat::local_mocked_bindings(
    hn_pipeline = function(convert = FALSE) {
      list(load_model = function(...) {
        captured <<- list(...)
        "model"
      })
    }
  )
  weights = tempfile()
  writeLines("w", weights)
  expect_equal(
    hn_load_model(10, class_num = 5, weights_path = weights,
                  hub_dir = tempdir(), device = "cpu", force_reload = TRUE,
                  verbose = FALSE),
    "model"
  )
  expect_equal(captured$epoch_len, 10L)
  expect_equal(captured$class_num, 5L)
  expect_true(captured$pretrained)
  expect_equal(captured$weights_path, normalizePath(weights, winslash = "/"))
  expect_equal(captured$ref, "v1.0.0")
  expect_equal(captured$device, "cpu")
  expect_true(captured$force_reload)
  expect_false(captured$verbose)
  expect_error(hn_load_model(15))
  expect_error(hn_load_model(30, weights_path = "missing-file"))
})

test_that("harnet passes every argument through to the Python pipeline", {
  captured = NULL
  testthat::local_mocked_bindings(
    hn_pipeline = function(convert = FALSE) {
      list(run = function(...) {
        captured <<- list(...)
        "result"
      })
    },
    hn_format_result = function(res, tz, args) list(res = res, tz = tz)
  )
  testthat::local_mocked_bindings(
    py_to_r = function(x) x,
    .package = "reticulate"
  )
  input = tempfile(fileext = ".csv")
  writeLines("time,x,y,z", input)
  out = harnet(
    input, epoch_len = 10, model = "model", sample_rate = 85.7,
    lowpass_hz = 20, calibrate_gravity = FALSE, detect_nonwear = FALSE,
    resample_hz = "uniform", start_first_complete_minute = TRUE,
    calibration_stdtol_min = 0.02,
    calibrate_gravity_kwargs = list(calib_cube = 0.2, stdtol_min = 9),
    flag_nonwear_kwargs = list(patience = "60m"),
    start_time = "2024-01-01 00:00:00", end_time = "2024-01-02 00:00:00",
    csv_txyz = c("t", "a", "b", "c"), csv_txyz_idxs = 0:3,
    csv_start_row = 3, csv_date_format = "%Y-%m-%d %H:%M:%S.%f",
    use_temperature = FALSE, min_window_fraction = 0.9,
    window_origin = "start_day", batch_size = 16, device = "cpu",
    return_features = FALSE, return_logits = TRUE, verbose = FALSE
  )
  expect_equal(out$res, "result")
  expect_equal(out$tz, "UTC")
  expect_equal(captured$data, normalizePath(input, winslash = "/"))
  expect_equal(captured$model, "model")
  expect_equal(captured$epoch_len, 10L)
  expect_equal(captured$sample_rate, 85.7)
  expect_equal(captured$lowpass_hz, 20)
  expect_false(captured$calibrate_gravity)
  expect_false(captured$detect_nonwear)
  expect_equal(captured$resample_hz, "uniform")
  expect_true(captured$start_first_complete_minute)
  expect_equal(captured$calibrate_gravity_kwargs,
               list(stdtol_min = 0.02, calib_cube = 0.2))
  expect_equal(captured$flag_nonwear_kwargs, list(patience = "60m"))
  expect_equal(captured$start_time, "2024-01-01 00:00:00")
  expect_equal(captured$end_time, "2024-01-02 00:00:00")
  expect_equal(captured$csv_txyz, "t,a,b,c")
  expect_equal(captured$csv_txyz_idxs, "0,1,2,3")
  expect_equal(captured$csv_start_row, 2L)
  expect_equal(captured$csv_date_format, "%Y-%m-%d %H:%M:%S.%f")
  expect_false(captured$use_temperature)
  expect_equal(captured$min_window_fraction, 0.9)
  expect_equal(captured$window_origin, "start_day")
  expect_equal(captured$batch_size, 16L)
  expect_equal(captured$device, "cpu")
  expect_false(captured$return_features)
  expect_true(captured$return_logits)
  expect_false(captured$verbose)
})

test_that("harnet uses attr(file, 'sample_rate') and loads a model", {
  captured = NULL
  loaded = NULL
  testthat::local_mocked_bindings(
    hn_pipeline = function(convert = FALSE) {
      list(run = function(...) {
        captured <<- list(...)
        "result"
      })
    },
    hn_load_model = function(...) {
      loaded <<- list(...)
      "loaded-model"
    },
    hn_prepare_input = function(file, ...) "data",
    hn_format_result = function(res, tz, args) list(tz = tz)
  )
  testthat::local_mocked_bindings(
    py_to_r = function(x) x,
    .package = "reticulate"
  )
  df = data.frame(
    time = as.POSIXct("2024-01-01", tz = "Europe/London") + 0:9 / 50,
    x = 0, y = 0, z = 1
  )
  attr(df, "sample_rate") = 50
  out = harnet(df, epoch_len = 5, model_args = list(class_num = 3),
               verbose = FALSE)
  expect_equal(out$tz, "Europe/London")
  expect_equal(captured$sample_rate, 50)
  expect_equal(captured$model, "loaded-model")
  expect_equal(loaded$epoch_len, 5L)
  expect_equal(loaded$class_num, 3)
})

test_that("harnet runs each of several inputs with one model", {
  loads = 0
  files = NULL
  testthat::local_mocked_bindings(
    hn_load_model = function(...) {
      loads <<- loads + 1
      "model"
    },
    hn_pipeline = function(convert = FALSE) {
      list(run = function(data, ...) {
        files <<- c(files, data)
        "result"
      })
    },
    hn_format_result = function(res, tz, args) res
  )
  testthat::local_mocked_bindings(
    py_to_r = function(x) x,
    .package = "reticulate"
  )
  f1 = tempfile(fileext = ".csv")
  f2 = tempfile(fileext = ".csv")
  writeLines("a", f1)
  writeLines("a", f2)
  out = harnet(c(f1, f2), verbose = FALSE, pass_method = "csv")
  expect_equal(loads, 1)
  expect_length(out, 2)
  expect_named(out, c(f1, f2))
  expect_equal(unname(files), normalizePath(c(f1, f2), winslash = "/"))
})

test_that("harnet validates arguments before invoking Python", {
  expect_error(harnet("missing.csv", epoch_len = 15), "epoch_len")
  expect_error(harnet("missing.csv", model = "m", sample_rate = -1))
  expect_error(harnet("missing.csv", model = "m", detect_nonwear = NA))
  expect_error(harnet("missing.csv", model = "m", window_origin = "middle"))
  expect_error(harnet("missing.csv", model = "m", resample_hz = "fast"))
  expect_error(harnet("missing.csv", model = "m"))
})

test_that("hn_prepare_input writes a CSV that is removed afterwards", {
  df = data.frame(time = as.POSIXct("2024-01-01", tz = "UTC") + 0:4,
                  x = 0, y = 0, z = 1, temperature = 20)
  expect_message(
    p <- harnet:::hn_prepare_input(df, pass_method = "csv"),
    "Writing data to CSV"
  )
  expect_true(isTRUE(attr(p, "remove_file")))
  expect_equal(readLines(p)[1], "time,x,y,z,temperature")
  p2 = harnet:::hn_prepare_input(df, pass_method = "csv",
                                 use_temperature = FALSE, verbose = FALSE)
  expect_equal(readLines(p2)[1], "time,x,y,z")
})

test_that("hn_format_result builds epochs, features and probabilities", {
  res = list(
    time = list("2024-01-01 00:00:00.000000", "2024-01-01 00:00:30.000000"),
    valid = c(TRUE, FALSE),
    features = matrix(c(1, NA, 2, NA), nrow = 2),
    logits = matrix(c(0, NA, 0, NA), nrow = 2),
    epoch_len = 30L,
    info = list(SampleRate = 100)
  )
  out = harnet:::hn_format_result(res, tz = "America/New_York")
  expect_s3_class(out, "harnet_result")
  expect_equal(attr(out$epochs$time, "tzone"), "America/New_York")
  expect_equal(format(out$epochs$time[2], "%H:%M:%S"), "00:00:30")
  expect_equal(colnames(out$features), c("feature_0001", "feature_0002"))
  expect_equal(unname(out$probabilities[1, ]), c(0.5, 0.5))
  expect_true(all(c("logit_0", "logit_1", "prob_0", "prob_1") %in%
                    colnames(out$epochs)))
  expect_named(hn_features(out),
               c("time", "valid", "feature_0001", "feature_0002"))
  expect_output(print(out), "2 windows \\(1 valid\\), 2 features")
})

test_that("module helpers query reticulate state", {
  testthat::local_mocked_bindings(
    py_module_available = function(module) identical(module, "numpy"),
    py_list_packages = function() data.frame(package = "numpy",
                                             version = "1.2.3"),
    .package = "reticulate"
  )
  expect_equal(harnet:::module_version("numpy"), "1.2.3")
  expect_error(harnet:::module_version("missing"), "missing is not installed")
  expect_false(have_harnet())
  expect_false(harnet_check())
})

test_that("py_harnet runs harnet in a child process", {
  callr_args = NULL
  harnet_args = NULL
  pyenv_called = FALSE
  testthat::local_mocked_bindings(
    r = function(func, args, show) {
      callr_args <<- list(args = args, show = show)
      do.call(func, args)
    },
    .package = "callr"
  )
  testthat::local_mocked_bindings(
    harnet = function(...) {
      harnet_args <<- list(...)
      "result"
    }
  )
  expect_equal(
    py_harnet(file = "input.csv", pyenv_function = function() {
      pyenv_called <<- TRUE
    }),
    "result"
  )
  expect_true(pyenv_called)
  expect_true(callr_args$show)
  expect_equal(harnet_args$file, "input.csv")

  py_harnet(file = "input.csv",
            pyenv_function = function(args) c(args, list(verbose = FALSE)))
  expect_false(harnet_args$verbose)
})

test_that("python requirements depend on the platform", {
  expect_equal(harnet:::harnet_platform("Darwin", "x86_64"), "intel_mac")
  expect_equal(harnet:::harnet_platform("Darwin", "aarch64"), "arm_mac")
  expect_equal(harnet:::harnet_platform("Linux", "x86_64"),
               if (.Platform$OS.type == "windows") "windows" else "linux")
  latest = c("actipy>=3.8.3", "torch", "numpy", "pandas", "scipy")
  expect_equal(harnet_python_packages("arm_mac"), latest)
  expect_equal(harnet_python_packages("linux"), latest)
  expect_equal(harnet_python_packages("windows"), latest)
  expect_equal(
    harnet_python_packages("intel_mac"),
    c("actipy>=3.8.3", "torch>=2.2,<2.3", "numpy<2", "pandas", "scipy")
  )
  expect_equal(harnet_python_version("arm_mac"), ">=3.10")
  expect_equal(harnet_python_version("intel_mac"), ">=3.10,<3.13")
})

test_that("python requirements can be overridden", {
  withr::local_options(harnet.torch = "torch==2.8.0")
  withr::local_envvar(HARNET_PYTHON_VERSION = "3.11", HARNET_NUMPY = "")
  expect_equal(harnet_python_packages("windows")[2], "torch==2.8.0")
  expect_equal(harnet_python_packages("intel_mac")[3], "numpy<2")
  expect_equal(harnet_python_version("intel_mac"), "3.11")
})

test_that(".onLoad declares the Python dependency", {
  captured = NULL
  testthat::local_mocked_bindings(
    py_require = function(packages, python_version, ...) {
      captured <<- list(packages = packages, python_version = python_version)
      invisible(NULL)
    },
    .package = "reticulate"
  )
  harnet:::.onLoad(tempdir(), "harnet")
  expect_equal(captured$packages, harnet:::harnet_python_packages())
  expect_equal(captured$python_version, harnet_python_version())
})
