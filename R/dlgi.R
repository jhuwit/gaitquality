gq_facet_keys = c(F1 = "L2", F2 = "L1", F3 = "L3", F4 = "L4", F5 = "L5")

gq_facet_names = c(
  L2 = "F1_gait_quantity",
  L1 = "F2_gait_bout_characteristics",
  L3 = "F3_within_bout_variability",
  L4 = "F4_bout_to_bout_variability",
  L5 = "F5_distribution_day_to_day",
  MI = "DLGI",
  PA = "physical_activity"
)

#' Metrics of the Gait Facets
#'
#' The 70 person-level gait metrics of Brand et al. (2026), assigned a
#' priori to five facets, and the four metrics of total daily physical
#' activity, the comparator measure:
#' \describe{
#'   \item{F1 gait quantity (7)}{median across days of daily walking time,
#'   daily steps, daily bouts, daily bouts over 30 s and 60 s, and the median
#'   bout duration and steps.}
#'   \item{F2 gait bout characteristics (24)}{median, 10th and 90th
#'   percentile across bouts of speed, cadence, stride length (from speed and
#'   cadence), arm-swing amplitude, ElderNet and signal regularity, entropy
#'   and dominant frequency.}
#'   \item{F3 within-bout variability (5)}{median within-bout SD relative
#'   to the bout median (`l3cv_*`), of speed, cadence, stride length,
#'   regularity and arm swing.}
#'   \item{F4 bout-to-bout variability (10)}{coefficient of variation across
#'   bouts of ten bout characteristics.}
#'   \item{F5 distribution shape and day-to-day variability (24)}{dip
#'   statistic, histogram entropy, Wasserstein distance to a normal
#'   distribution, day-to-day Wasserstein distance, L-skewness and
#'   L-kurtosis of speed, cadence, stride length and regularity.}
#' }
#'
#' @return A `data.frame` with `facet` (internal key, `L1`-`L5` or `PA`),
#' `name` and `metric`.
#' @export
#' @examples
#' table(gq_facet_metrics()$name)
gq_facet_metrics = function() {
  l1 = c("speed", "cadence", "gait_length_indirect", "arm_swing_amplitude",
         "regularity_eldernet", "regularity_sp", "entropy", "dom_freq")
  l2 = c("daily_walking", "daily_step_count", "daily_n_bouts",
         "daily_n_bouts_gt30s", "daily_n_bouts_gt60s", "bout_duration_sec",
         "bout_total_steps")
  l3 = c("speed", "cadence", "gait_length_indirect", "regularity_eldernet",
         "arm_swing_amplitude")
  l4 = c("speed", "cadence", "gait_length_indirect", "regularity_eldernet",
         "regularity_sp", "arm_swing_amplitude", "entropy", "dom_freq",
         "duration_sec", "total_steps")
  core4 = c("speed", "cadence", "gait_length_indirect", "regularity_eldernet")
  l5 = c(
    unlist(lapply(core4, function(m) {
      c(paste0("dist_", m, c("_dip_stat", "_shannon_entropy",
                             "_wasserstein_to_normal")),
        paste0("stability_", m, "_mean_wasserstein"))
    })),
    unlist(lapply(core4, function(m) {
      paste0("bout_", m, c("_l_skewness", "_l_kurtosis"))
    }))
  )
  metrics = list(
    L1 = c(paste0("bout_", l1, "_median"), paste0("bout_", l1, "_p10"),
           paste0("bout_", l1, "_p90")),
    L2 = paste0(l2, "_median"),
    L3 = paste0("l3cv_", l3),
    L4 = paste0("bout_", l4, "_cv"),
    L5 = l5,
    PA = paste0("tdpa_", c("median", "mean", "p10", "p90"))
  )
  out = do.call(rbind, lapply(names(metrics), function(k) {
    data.frame(facet = k, name = gq_facet_names[[k]], metric = metrics[[k]],
               stringsAsFactors = FALSE)
  }))
  rownames(out) = NULL
  out
}

#' Frozen Weights and Loadings of the DLGI
#'
#' `gq_map_loadings` gives the first principal component loadings of each
#' facet in the MAP baseline sample (n = 1,023), oriented to the in-clinic
#' gait speed, from `frozen/map_pc1_loadings.json` of
#' `daily-living-gait-aging`.  They are used to orient the facet scores of
#' other cohorts, as the paper did for NHANES.  `gq_dlgi_weights` gives the
#' weights of the five facet scores in the DLGI: the MAP weights (used in
#' the paper's MAP analyses) or the NHANES weights.
#'
#' @param weights `"map"` or `"nhanes"`.
#'
#' @return `gq_map_loadings`: a `data.frame` with `facet`, `metric` and
#' `loading`.  `gq_dlgi_weights`: a named vector over `L1`-`L5`.
#' @export
#' @examples
#' gq_dlgi_weights()
#' head(gq_map_loadings())
gq_map_loadings = function() {
  file = system.file("extdata", "map_pc1_loadings.csv",
                     package = "gaitquality", mustWork = TRUE)
  utils::read.csv(file, stringsAsFactors = FALSE)
}

#' @export
#' @rdname gq_map_loadings
gq_dlgi_weights = function(weights = c("map", "nhanes")) {
  switch(
    match.arg(weights),
    map = c(L1 = 0.19010918376918937, L2 = 0.19302774497617944,
            L3 = 0.20507629119603343, L4 = 0.19318857898320307,
            L5 = 0.21859820107539463),
    nhanes = c(L1 = 0.2324188927817225, L2 = 0.1723706700556267,
               L3 = 0.12788153590071252, L4 = 0.22014393169486693,
               L5 = 0.2471849695670715)
  )
}

#' NHANES Demonstration Features
#'
#' Person-level metrics of 200 public-use NHANES 2011-2014 participants
#' aged 20-79 (`demo/nhanes_demo.csv` of `daily-living-gait-aging`), with
#' `seqn`, age, sex, education and valid wear days.
#'
#' @return A `data.frame`.
#' @export
#' @examples
#' dim(gq_nhanes_demo())
gq_nhanes_demo = function() {
  file = system.file("extdata", "nhanes_demo_features.csv",
                     package = "gaitquality", mustWork = TRUE)
  utils::read.csv(file, stringsAsFactors = FALSE)
}

# l3cv_<m> = within-bout SD / |bout median|
gq_add_l3cv = function(df) {
  for (m in c("speed", "cadence", "gait_length_indirect",
              "regularity_eldernet", "arm_swing_amplitude")) {
    vv = paste0("var_var_", m, "_median")
    med = paste0("bout_", m, "_median")
    if (!all(c(vv, med) %in% names(df))) next
    denom = abs(df[[med]])
    denom[!is.finite(denom) | denom <= 0] = NA
    out = df[[vv]] / denom
    out[!is.finite(out)] = NA
    df[[paste0("l3cv_", m)]] = out
  }
  df
}

# pandas Series.quantile (linear, NA skipped)
gq_quantile = function(x, p) {
  x = x[!is.na(x)]
  if (!length(x)) return(rep(NA_real_, length(p)))
  unname(stats::quantile(x, p, type = 7))
}

gq_baseline_index = function(df, id, age) {
  if (is.null(id) || !id %in% names(df)) {
    return(seq_len(nrow(df)))
  }
  ord = if (!is.null(age) && age %in% names(df)) {
    order(df[[age]], method = "radix")
  } else {
    seq_len(nrow(df))
  }
  ord[!duplicated(df[[id]][ord])]
}

gq_tucker = function(a, b) {
  shared = intersect(names(a), names(b))
  if (length(shared) < 3) return(NA_real_)
  x = a[shared]
  y = b[shared]
  d = sqrt(sum(x^2)) * sqrt(sum(y^2))
  if (d == 0) NA_real_ else sum(x * y) / d
}

# PC1 of standardized `cols` fit on the baseline rows of `df`
gq_fit_pc1 = function(df, base, cols, min_features = 3) {
  cols = intersect(cols, names(df))
  if (length(cols) < min_features) return(NULL)
  X = as.matrix(df[, cols, drop = FALSE])
  storage.mode(X) = "double"
  X[!is.finite(X)] = NA
  empty = rowSums(!is.na(X)) == 0
  base = base[!empty[base]]
  if (length(base) < min(3, length(cols))) return(NULL)
  B = X[base, , drop = FALSE]
  mu = colMeans(B, na.rm = TRUE)
  sdv = apply(B, 2, stats::sd, na.rm = TRUE)
  sdv[!is.na(sdv) & sdv == 0] = 1
  zb = sweep(sweep(B, 2, mu), 2, sdv, "/")
  zb[is.na(zb)] = 0
  center = colMeans(zb)
  pc = stats::prcomp(zb, center = center, scale. = FALSE)
  v = pc$rotation[, 1]
  names(v) = cols
  list(cols = cols, mu = mu, sd = sdv, center = center, loadings = v,
       pc1_var = pc$sdev[1]^2 / sum(pc$sdev^2), n_baseline = length(base))
}

gq_score_pc1 = function(fit, df) {
  X = as.matrix(df[, fit$cols, drop = FALSE])
  storage.mode(X) = "double"
  X[!is.finite(X)] = NA
  empty = rowSums(!is.na(X)) == 0
  z = sweep(sweep(X, 2, fit$mu), 2, fit$sd, "/")
  z[is.na(z)] = 0
  s = drop(sweep(z, 2, fit$center) %*% fit$loadings) * fit$sign
  s[empty] = NA
  s
}

#' Daily-Living Gait Index (DLGI) and Gait Facet Scores
#'
#' Scores the five gait facets, the Daily-Living Gait Index (DLGI) and total
#' daily physical activity of Brand et al. (2026), from the person-level
#' metrics of [gq_features()], following `daily-living-gait-aging`.
#'
#' @details
#' The scores are relative to a cohort, as in the paper: there are no
#' published population means or SDs to score one person against.  Each
#' facet score is the first principal component of the facet's standardized
#' metrics, fit on each participant's first recording in the `reference`
#' cohort (missing metrics are set to the mean), then standardized to unit
#' SD in that sample.  Its sign is set so that higher is better: from the
#' correlation with `orient` (in the paper, the in-clinic gait speed) when
#' it is given for more than 50 participants, and otherwise by aligning the
#' loadings with the frozen MAP loadings ([gq_map_loadings()]), as the paper
#' did for NHANES.  The DLGI is the weighted mean of the five facet scores
#' ([gq_dlgi_weights()]), restandardized to unit SD in the reference
#' sample.  Values above 3 times the reference 99th percentile of a metric
#' are set to missing (extraction artefacts), and the physical activity
#' metrics are winsorized at the reference 1st and 99th percentiles.
#'
#' To score individuals against a cohort, give the cohort as `reference`
#' (or fit once with `gq_dlgi_fit()` and use [predict()]); by default the
#' scores are relative to `features` itself, which needs a sample of people
#' (the paper used 1,023 and 7,502).  The PCA needs at least 3 participants,
#' but scores from small samples are unstable.
#'
#' @param features a `data.frame` of person-level metrics, one row per
#' recording, e.g. from [gq_features()].
#' @param reference a `data.frame` of the same metrics for the reference
#' cohort, or a fit from `gq_dlgi_fit()`.  By default, `features`.
#' @param id,age names of the participant identifier and age columns, used
#' to fit on each participant's first (youngest) recording.  If `id` is
#' absent, every row is a participant.
#' @param orient name of a column (e.g. clinic gait speed) whose correlation
#' sets the sign of each facet score; see Details.
#' @param weights weights of the facet scores in the DLGI: `"map"`,
#' `"nhanes"` or a named vector over `L1`-`L5`.
#' @param object,newdata a fit from `gq_dlgi_fit()` and the metrics to score.
#' @param ... not used.
#'
#' @return `gq_dlgi` and `predict` return a `data.frame` with the `id`
#' column (if present) and `F1_gait_quantity`,
#' `F2_gait_bout_characteristics`, `F3_within_bout_variability`,
#' `F4_bout_to_bout_variability`, `F5_distribution_day_to_day`, `DLGI` and
#' `physical_activity`, in SD units of the reference sample.  The fit is in
#' `attr(, "fit")`.  `gq_dlgi_fit` returns a fit of class `gq_dlgi_fit`,
#' with the loadings, proportion of variance (`pc1_var`) and standardization
#' of each facet.
#' @export
#' @references Brand YE, Oveisgharan S, Buchman AS, Perlman O, Hausdorff JM
#' (2026). Multifaceted Daily-Living Gait Reveals Age-Related Differences
#' during Midlife and Predicts Adverse Health Outcomes. medRxiv.
#' \doi{10.64898/2026.12.07.26369816}
#' @examples
#' demo = gq_nhanes_demo()
#' scores = gq_dlgi(demo, id = "seqn", age = "age_at_visit",
#'                  weights = "nhanes")
#' head(scores)
#' cor(scores$DLGI, demo$age_at_visit)
#'
#' # one person scored against the demo cohort
#' fit = gq_dlgi_fit(demo, id = "seqn", weights = "nhanes")
#' predict(fit, demo[1, ])
gq_dlgi = function(features, reference = NULL, id = "id", age = NULL,
                   orient = NULL, weights = "map") {
  fit = if (inherits(reference, "gq_dlgi_fit")) {
    reference
  } else {
    gq_dlgi_fit(if (is.null(reference)) features else reference,
                id = id, age = age, orient = orient, weights = weights)
  }
  out = stats::predict(fit, features)
  attr(out, "fit") = fit
  out
}

#' @export
#' @rdname gq_dlgi
gq_dlgi_fit = function(reference, id = "id", age = NULL, orient = NULL,
                       weights = "map") {
  assertthat::assert_that(is.data.frame(reference), nrow(reference) > 0,
                          null_or_string(id), null_or_string(age),
                          null_or_string(orient))
  if (is.character(weights)) {
    weights = gq_dlgi_weights(weights)
  }
  stopifnot(is.numeric(weights), !is.null(names(weights)),
            all(names(weights) %in% gq_facet_keys))
  df = gq_add_l3cv(as.data.frame(reference))
  base = gq_baseline_index(df, id, age)
  metrics = gq_facet_metrics()
  map = gq_map_loadings()

  # gross-outlier guard on the facet metrics, from the baseline rows
  gait_cols = intersect(metrics$metric[metrics$facet != "PA"], names(df))
  guard = vapply(gait_cols, function(c) {
    gq_quantile(as.numeric(df[[c]][base]), 0.99)
  }, numeric(1))
  df = gq_apply_guard(df, guard)

  facets = list()
  for (k in c("L1", "L2", "L3", "L4", "L5")) {
    f = gq_fit_pc1(df, base, metrics$metric[metrics$facet == k])
    if (is.null(f)) {
      warning("Facet ", gq_facet_names[[k]], " has fewer than 3 metrics or ",
              "participants; it is not scored", call. = FALSE)
      next
    }
    f$sign = 1
    f$orientation = "none"
    if (!is.null(orient) && orient %in% names(df)) {
      f$orientation = orient
      s = gq_score_pc1(f, df[base, , drop = FALSE])
      ok = stats::complete.cases(s, df[[orient]][base])
      if (sum(ok) > 50) {
        r = stats::cor(s[ok], df[[orient]][base][ok])
        if (is.finite(r) && r < 0) f$sign = -1
      } else {
        f$orientation = "none"
      }
    }
    if (identical(f$orientation, "none")) {
      ref = map[map$facet == k, ]
      phi = gq_tucker(f$loadings, stats::setNames(ref$loading, ref$metric))
      f$orientation = "map_loadings"
      f$tucker_phi = phi
      if (is.finite(phi) && phi < 0) f$sign = -1
    }
    s = gq_score_pc1(f, df[base, , drop = FALSE])
    f$score_mean = mean(s, na.rm = TRUE)
    f$score_sd = stats::sd(s, na.rm = TRUE)
    facets[[k]] = f
  }
  fit = list(facets = facets, weights = weights[names(weights) %in%
                                                  names(facets)],
             guard = guard, id = id, age = age,
             n_reference = length(base))

  # DLGI standardization on the baseline rows
  mi = gq_dlgi_raw(fit, df[base, , drop = FALSE])
  fit$dlgi_mean = mean(mi, na.rm = TRUE)
  fit$dlgi_sd = stats::sd(mi, na.rm = TRUE)

  # physical activity: guard, winsorize, PC1 oriented on tdpa_median
  pa_cols = intersect(metrics$metric[metrics$facet == "PA"], names(df))
  if (length(pa_cols) >= 3) {
    pa_guard = vapply(pa_cols, function(c) {
      gq_quantile(as.numeric(df[[c]][base]), 0.99)
    }, numeric(1))
    pdf = gq_apply_guard(df, pa_guard)
    winsor = lapply(pa_cols, function(c) {
      gq_quantile(as.numeric(pdf[[c]][base]), c(0.01, 0.99))
    })
    names(winsor) = pa_cols
    pdf = gq_winsorize(pdf, winsor)
    f = gq_fit_pc1(pdf, base, pa_cols)
    if (!is.null(f)) {
      f$sign = 1
      anchor = "tdpa_median"
      s = gq_score_pc1(f, pdf[base, , drop = FALSE])
      if (anchor %in% names(pdf)) {
        ok = stats::complete.cases(s, pdf[[anchor]][base])
        if (sum(ok) >= 3) {
          r = stats::cor(s[ok], pdf[[anchor]][base][ok])
          if (is.finite(r) && r < 0) f$sign = -1
        }
      }
      s = gq_score_pc1(f, pdf[base, , drop = FALSE])
      f$score_mean = mean(s, na.rm = TRUE)
      f$score_sd = stats::sd(s, na.rm = TRUE)
      f$guard = pa_guard
      f$winsor = winsor
      fit$pa = f
    }
  }
  class(fit) = "gq_dlgi_fit"
  fit
}

gq_apply_guard = function(df, guard) {
  for (c in names(guard)) {
    hi = guard[[c]]
    if (!c %in% names(df) || !is.finite(hi) || hi <= 0) next
    x = as.numeric(df[[c]])
    x[!is.na(x) & x > 3 * hi] = NA
    df[[c]] = x
  }
  df
}

gq_winsorize = function(df, winsor) {
  for (c in names(winsor)) {
    b = winsor[[c]]
    if (!c %in% names(df) || !all(is.finite(b))) next
    df[[c]] = pmin(pmax(as.numeric(df[[c]]), b[1]), b[2])
  }
  df
}

gq_facet_z = function(fit, df) {
  vapply(fit$facets, function(f) {
    if (any(!f$cols %in% names(df))) {
      stop("newdata is missing metrics: ",
           paste(setdiff(f$cols, names(df)), collapse = ", "), call. = FALSE)
    }
    (gq_score_pc1(f, df) - f$score_mean) / f$score_sd
  }, numeric(nrow(df)))
}

gq_dlgi_raw = function(fit, df) {
  z = gq_facet_z(fit, df)
  if (is.null(dim(z))) z = matrix(z, nrow = nrow(df),
                                  dimnames = list(NULL, names(fit$facets)))
  w = fit$weights
  drop(z[, names(w), drop = FALSE] %*% w) / sum(w)
}

#' @export
#' @rdname gq_dlgi
predict.gq_dlgi_fit = function(object, newdata, ...) {
  df = gq_add_l3cv(as.data.frame(newdata))
  df = gq_apply_guard(df, object$guard)
  z = gq_facet_z(object, df)
  if (is.null(dim(z))) z = matrix(z, nrow = nrow(df),
                                  dimnames = list(NULL, names(object$facets)))
  out = data.frame(row.names = seq_len(nrow(df)))
  if (!is.null(object$id) && object$id %in% names(df)) {
    out[[object$id]] = df[[object$id]]
  }
  for (k in c("L2", "L1", "L3", "L4", "L5")) {
    out[[gq_facet_names[[k]]]] = if (k %in% colnames(z)) z[, k] else NA_real_
  }
  out$DLGI = (gq_dlgi_raw(object, df) - object$dlgi_mean) / object$dlgi_sd
  pa = NA_real_
  if (!is.null(object$pa) && all(object$pa$cols %in% names(df))) {
    pdf = gq_winsorize(gq_apply_guard(df, object$pa$guard), object$pa$winsor)
    pa = (gq_score_pc1(object$pa, pdf) - object$pa$score_mean) /
      object$pa$score_sd
  }
  out$physical_activity = pa
  rownames(out) = NULL
  out
}

#' @export
print.gq_dlgi_fit = function(x, ...) {
  cat("DLGI fit on", x$n_reference, "reference participants\n")
  tab = data.frame(
    facet = unname(gq_facet_names[names(x$facets)]),
    n_metrics = vapply(x$facets, function(f) length(f$cols), integer(1)),
    pc1_var = round(vapply(x$facets, function(f) f$pc1_var, numeric(1)), 3),
    orientation = vapply(x$facets, function(f) f$orientation, character(1)),
    weight = round(unname(x$weights[names(x$facets)]), 3),
    row.names = NULL
  )
  print(tab, row.names = FALSE)
  invisible(x)
}
