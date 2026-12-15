skip_if_no_pipeline = function() {
  skip_on_cran()
  skip_if_not(gaitquality_check(), "Python modules for gaitquality missing")
  if (anyNA(gaitquality:::gq_weight_paths(gq_weights_dir()))) {
    skip_if_offline("github.com")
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
  out = gaitquality(toy(), settings = "dlgi", sample_rate = 100,
                    device = "cpu", detect_nonwear = FALSE,
                    drop_first_last_days = FALSE, verbose = FALSE)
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
                           verbose = FALSE), "max_mu")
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
