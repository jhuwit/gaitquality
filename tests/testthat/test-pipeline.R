skip_if_no_pipeline = function() {
  skip_on_cran()
  skip_if_not(gaitquality_check(), "Python modules for gaitquality missing")
  if (anyNA(gaitquality:::gq_weight_paths(gq_weights_dir()))) {
    skip_if_not(gq_license_accepted(), "Academic Use Licence not accepted")
    skip_if_offline("github.com")
    # gq_load_models(download = ) defaults to interactive(), so nothing is
    # fetched automatically in a test run: ask for the weights explicitly.
    gq_download_weights(ask = FALSE)
  }
}

toy = function() {
  system.file("extdata", "toy_wrist.csv.gz", package = "gaitquality")
}

test_that("gaitquality settings reproduce gait-quality's toy example", {
  skip_if_no_pipeline()
  out = gaitquality(toy(), settings = "gaitquality", sample_rate = 100,
                    device = "cpu", verbose = FALSE)
  expect_s3_class(out, "gaitquality_result")
  expected = utils::read.csv(test_path("fixtures", "toy_wrist_windows.csv"))
  # structure exactly, values to float32 precision
  expect_equal(nrow(out$bouts), 6)
  expect_equal(out$info$WalkingSeconds, 470)
  expect_equal(out$windows$bout_id, expected$bout_id)
  expect_equal(out$windows$speed, expected$gait_speed_m_s, tolerance = 1e-4)
  expect_equal(out$windows$cadence, expected$cadence_steps_min,
               tolerance = 1e-4)
  expect_equal(out$windows$gait_length, expected$stride_length_m,
               tolerance = 1e-4)
  expect_equal(out$windows$regularity_eldernet, expected$regularity_eldernet,
               tolerance = 1e-4)
  expect_equal(out$windows$step_count, round(expected$step_count))
  expect_equal(format(out$windows$time[1:2], "%H:%M:%S"),
               c("00:00:20", "00:00:21"))
  expect_output(print(out), "6 walking bouts")
})

test_that("dlgi settings reproduce daily-living-gait-aging's extraction", {
  skip_if_no_pipeline()
  # the upstream extraction used cadence max_mu 160
  out = gaitquality(toy(), settings = "dlgi", sample_rate = 100,
                    device = "cpu", detect_nonwear = FALSE,
                    drop_first_last_days = FALSE, cadence_max_mu = 160,
                    verbose = FALSE)
  bouts = utils::read.csv(test_path("fixtures", "toy_dlgi_bouts.csv"))
  expect_equal(nrow(out$bouts), nrow(bouts))
  for (col in c("duration_sec", "n_windows", "total_steps", "speed",
                "cadence", "gait_length_indirect", "regularity_sp", "entropy",
                "dom_freq", "arm_swing_amplitude")) {
    expect_equal(out$bouts[[col]], bouts[[col]], tolerance = 1e-5, info = col)
  }
  ref = utils::read.csv(test_path("fixtures", "toy_dlgi_features.csv"))
  f = gq_features(list(toy = out))
  common = intersect(names(f), names(ref))
  expect_gt(length(common), 300)
  for (col in common) {
    expect_equal(as.numeric(f[[col]]), as.numeric(ref[[col]]),
                 tolerance = 1e-5, info = col)
  }
  # recomputing the metrics from the bouts gives the same
  f2 = gq_features(out, recompute = TRUE)
  expect_equal(f2[, common], f[, common], ignore_attr = TRUE)
})

test_that("dlgi at its default cadence max_mu 150 is the 160 run rescaled", {
  skip_if_no_pipeline()
  out = gaitquality(toy(), settings = "dlgi", sample_rate = 100,
                    device = "cpu", detect_nonwear = FALSE,
                    drop_first_last_days = FALSE, verbose = FALSE)
  expect_equal(out$settings$cadence_max_mu, 150)
  bouts = utils::read.csv(test_path("fixtures", "toy_dlgi_bouts.csv"))
  expect_equal(nrow(out$bouts), nrow(bouts))
  # the cadence head is max_mu * sigmoid(z): cadence scales by 150/160 and
  # gait_length_indirect (120 * speed / cadence) by 160/150
  expect_equal(out$bouts$cadence, bouts$cadence * 150 / 160, tolerance = 1e-5)
  expect_equal(out$bouts$gait_length_indirect,
               bouts$gait_length_indirect * 160 / 150, tolerance = 1e-5)
  for (col in c("duration_sec", "n_windows", "total_steps", "speed",
                "regularity_sp", "entropy", "dom_freq",
                "arm_swing_amplitude")) {
    expect_equal(out$bouts[[col]], bouts[[col]], tolerance = 1e-5, info = col)
  }
  f = gq_features(out)
  f2 = gq_features(out, recompute = TRUE)
  expect_equal(f2, f, ignore_attr = TRUE)
  ref = utils::read.csv(test_path("fixtures", "toy_dlgi_features.csv"))
  cad = grep("cadence", intersect(names(f), names(ref)), value = TRUE)
  expect_gt(length(cad), 5)
  # cadence metrics differ from the 160 fixture
  expect_false(isTRUE(all.equal(as.numeric(f[cad]), as.numeric(ref[cad]))))
})

test_that("a data.frame gives the same results as the file", {
  skip_if_no_pipeline()
  models = gq_load_models(settings = "gaitquality", device = "cpu",
                          verbose = FALSE)
  file_out = gaitquality(toy(), settings = "gaitquality", models = models,
                         sample_rate = 100, verbose = FALSE)
  df = readr::read_csv(toy(), show_col_types = FALSE)
  direct = gaitquality(df, settings = "gaitquality", models = models,
                       verbose = FALSE)
  csv = gaitquality(df, settings = "gaitquality", models = models,
                    pass_method = "csv", verbose = FALSE)
  expect_equal(direct$windows$speed, file_out$windows$speed)
  expect_equal(csv$windows, direct$windows)
  expect_equal(csv$features, direct$features)
  # models loaded with another cadence max_mu are refused
  expect_error(gaitquality(df, settings = "dlgi", models = models,
                           cadence_max_mu = 160, verbose = FALSE), "max_mu")
})

test_that("a short recording fails wear-time validation with dlgi settings", {
  skip_if_no_pipeline()
  out = gaitquality(toy(), settings = "dlgi", sample_rate = 100,
                    device = "cpu", verbose = FALSE)
  expect_false(out$info$Processed)
  expect_null(out$features)
  expect_output(print(out), "not processed")
  expect_warning(f <- gq_features(out), "No metrics")
  expect_null(f)
})

test_that("the imputation grid is exact 30 Hz and days are labelled by date", {
  skip_on_cran()
  skip_if_not(gaitquality_check(), "Python modules for gaitquality missing")
  gq = gq_pipeline()
  code = paste(
    "import numpy as np, pandas as pd",
    "idx = pd.date_range('2000-01-02 12:30:00.013', periods=30*86400*4,",
    "                    freq=pd.Timedelta(seconds=1)/30).as_unit('us')",
    "d = pd.DataFrame(np.ones((len(idx), 3)), index=idx, columns=['x','y','z'])",
    "d.iloc[5000:9000] = np.nan",
    sep = "\n")
  env = reticulate::py_run_string(code, local = TRUE, convert = FALSE)
  out = gq$drop_edge_days(gq$impute_missing(env$d, 30L, 180))
  stamps = out$index$strftime("%Y-%m-%d %H:%M:%S.%f")
  stamp = function(i) reticulate::py_to_r(reticulate::py_get_item(stamps, i))
  expect_equal(stamp(0L), "2000-01-03 00:00:00.000000")
  expect_equal(reticulate::py_len(stamps), 3 * 30 * 86400)
  # one sample per 1/30 s, no drift by the end of the third day
  expect_equal(stamp(-1L), "2000-01-05 23:59:59.966666")
  daily = reticulate::py_to_r(gq$daily_pa(out$to_numpy(), out$index))
  expect_equal(as.character(daily$date),
               c("2000-01-03", "2000-01-04", "2000-01-05"))
})

test_that("the sample rate is inferred from millisecond time stamps", {
  skip_on_cran()
  skip_if_not(gaitquality_check(), "Python modules for gaitquality missing")
  gq = gq_pipeline()
  code = paste(
    "import numpy as np, pandas as pd",
    "t0 = pd.Timestamp('2000-01-02 12:30')",
    "nhanes = pd.DatetimeIndex(t0 + pd.to_timedelta(",
    "    np.round(np.arange(80 * 600) * 12.5), unit='ms'))",
    "gappy = pd.date_range(t0, periods=12500, freq=pd.Timedelta(seconds=1)/12.5)",
    "gappy = gappy.delete(slice(1000, 3000)).as_unit('us')",
    sep = "\n")
  env = reticulate::py_run_string(code, local = TRUE, convert = FALSE)
  expect_equal(reticulate::py_to_r(gq$infer_sample_rate(env$nhanes)), 80)
  expect_equal(reticulate::py_to_r(gq$infer_sample_rate(env$gappy)), 12.5)
})
