test_that("70 gait metrics in five facets, and 4 physical activity metrics", {
  m = gq_facet_metrics()
  expect_equal(sum(m$facet != "PA"), 70)
  expect_equal(as.vector(table(m$facet)[c("L1", "L2", "L3", "L4", "L5", "PA")]),
               c(24, 7, 5, 10, 24, 4))
  expect_false(anyDuplicated(m$metric) > 0)
  load = gq_map_loadings()
  for (k in c("L1", "L2", "L3", "L4", "L5")) {
    expect_setequal(load$metric[load$facet == k], m$metric[m$facet == k])
  }
  expect_equal(sum(gq_dlgi_weights("map")), 1)
  expect_equal(sum(gq_dlgi_weights("nhanes")), 1)
})

test_that("the NHANES demo scores match daily-living-gait-aging", {
  demo = gq_nhanes_demo()
  expected = utils::read.csv(system.file("extdata", "nhanes_demo_scores.csv",
                                         package = "gaitquality"))
  s = gq_dlgi(demo, id = "seqn", age = "age_at_visit", weights = "nhanes")
  expect_identical(s$seqn, expected$seqn)
  key = c(L2 = "F1_gait_quantity", L1 = "F2_gait_bout_characteristics",
          L3 = "F3_within_bout_variability", L4 = "F4_bout_to_bout_variability",
          L5 = "F5_distribution_day_to_day", MI = "DLGI",
          PA = "physical_activity")
  for (k in names(key)) {
    expect_equal(is.na(s[[key[[k]]]]), is.na(expected[[k]]), info = k)
    # expected values are rounded to 6 decimals
    expect_lt(max(abs(s[[key[[k]]]] - expected[[k]]), na.rm = TRUE), 1e-6)
  }
  fit = attr(s, "fit")
  expect_s3_class(fit, "gq_dlgi_fit")
  expect_output(print(fit), "200 reference participants")
})

test_that("scores have unit SD in the reference and higher is better", {
  demo = gq_nhanes_demo()
  s = gq_dlgi(demo, id = "seqn")
  for (col in c("F1_gait_quantity", "F2_gait_bout_characteristics", "DLGI",
                "physical_activity")) {
    expect_equal(stats::sd(s[[col]], na.rm = TRUE), 1, info = col)
    expect_equal(mean(s[[col]], na.rm = TRUE), 0, info = col)
  }
  # faster walkers score higher on bout characteristics
  expect_gt(stats::cor(s$F2_gait_bout_characteristics,
                       demo$bout_speed_median, use = "complete"), 0)
  expect_gt(stats::cor(s$physical_activity, demo$tdpa_median,
                       use = "complete"), 0)
  # older people have a lower DLGI
  expect_lt(stats::cor(s$DLGI, demo$age_at_visit, use = "complete"), 0)
})

test_that("individuals are scored against a reference cohort", {
  demo = gq_nhanes_demo()
  fit = gq_dlgi_fit(demo, id = "seqn", weights = "nhanes")
  all = predict(fit, demo)
  one = predict(fit, demo[7, ])
  expect_equal(nrow(one), 1)
  expect_equal(unlist(one), unlist(all[7, ]))
  expect_equal(gq_dlgi(demo[7, ], reference = fit), one,
               ignore_attr = TRUE)
  expect_equal(gq_dlgi(demo[7:8, ], reference = demo, id = "seqn",
                       weights = "nhanes")$DLGI, all$DLGI[7:8])
  expect_error(predict(fit, demo[, -6]), "missing metrics")
})

test_that("orientation by a clinical column", {
  demo = gq_nhanes_demo()
  demo$walk = demo$bout_speed_median + stats::rnorm(nrow(demo), sd = 0.01)
  fit = gq_dlgi_fit(demo, id = "seqn", orient = "walk")
  expect_equal(fit$facets$L1$orientation, "walk")
  s = predict(fit, demo)
  expect_gt(stats::cor(s$F2_gait_bout_characteristics, demo$walk,
                       use = "complete"), 0)
  # too few people with the column: fall back to the MAP loadings
  demo$walk[-(1:10)] = NA
  fit = gq_dlgi_fit(demo, id = "seqn", orient = "walk")
  expect_equal(fit$facets$L1$orientation, "map_loadings")
})

test_that("repeated recordings: fit on each person's first recording", {
  demo = gq_nhanes_demo()[1:60, ]
  rep = demo
  rep$age_at_visit = rep$age_at_visit + 2
  rep$bout_speed_median = rep$bout_speed_median * 0.9
  both = rbind(demo, rep)
  s = gq_dlgi(both, id = "seqn", age = "age_at_visit")
  base = gq_dlgi(demo, id = "seqn", age = "age_at_visit")
  expect_equal(s$DLGI[1:60], base$DLGI)
  expect_lt(mean(s$F2_gait_bout_characteristics[61:120] -
                   s$F2_gait_bout_characteristics[1:60]), 0)
})

test_that("l3cv and the outlier guard", {
  df = data.frame(var_var_speed_median = c(0.1, 0.2, 0.3),
                  bout_speed_median = c(1, -2, 0))
  out = gaitquality:::gq_add_l3cv(df)
  expect_equal(out$l3cv_speed, c(0.1, 0.1, NA))
  g = gaitquality:::gq_apply_guard(data.frame(a = c(1, 10, 40)), c(a = 10))
  expect_equal(g$a, c(1, 10, NA))
})
