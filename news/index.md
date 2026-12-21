# Changelog

## gaitquality 0.2.0

- `settings = "dlgi"` now uses cadence `max_mu` 150, the value the
  cadence model was trained with, instead of the 160 of the paper’s
  extraction. On OxWalk (video-annotated steps) and Mobilise-D TVS
  (INDIP reference) 160 made every cadence about 7.7 steps/min (6.7%)
  too high; 150 is close to unbiased. Cadence, `gait_length_indirect`
  and the metrics built on them change by the factor 150/160;
  standardized DLGI facets change only through 2 histogram entropies.
  `gaitquality(cadence_max_mu = 160)` reproduces the paper’s extraction
  exactly.

## gaitquality 0.1.0

- Initial version, built from the `harnet` package.
- [`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
  runs the ElderNet models of
  [gait-quality](https://github.com/yonbrand/gait-quality) on device
  files (`.cwa`, `.gt3x`, `.bin`), CSV, pickle or parquet files, or a
  `data.frame`: preprocessing, gait detection, walking bouts, per-window
  gait speed, cadence, stride length, regularity and step count,
  per-bout signal features, daily physical activity and the person-level
  gait metrics.
- `settings = "dlgi"` follows the extraction of
  [daily-living-gait-aging](https://github.com/yonbrand/daily-living-gait-aging)
  (Brand et al. 2026, medRxiv) and `settings = "gaitquality"` follows
  gait-quality’s `pipelines/general.py`. On the gait-quality toy
  recording both reproduce their upstream outputs (window estimates to
  float32 precision, all 354 person-level metrics).
- [`gq_dlgi()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md),
  [`gq_dlgi_fit()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md)
  and [`predict()`](https://rdrr.io/r/stats/predict.html) score the five
  gait facets, the Daily-Living Gait Index and physical activity,
  relative to a reference cohort; on the NHANES demonstration data they
  reproduce the scores of `daily-living-gait-aging`.
- [`gq_download_weights()`](https://jhuwit.github.io/gaitquality/reference/gq_download_weights.md)
  downloads the ElderNet weights from release `v1.0` of
  daily-living-gait-aging and checks their MD5 sums;
  [`gq_load_models()`](https://jhuwit.github.io/gaitquality/reference/gq_load_models.md)
  loads them strictly (a checkpoint that does not match is an error).
- Only what prediction needs is installed in Python (`actipy`, `torch`,
  `numpy`, `pandas`, `scipy`, `diptest`), not the training stack.
