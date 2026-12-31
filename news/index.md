# Changelog

## gaitquality 0.3.2

- `gaitquality_accept_license(TRUE)` no longer reports success when the
  acceptance could not be written to disk. It now keeps the acceptance
  for the rest of the session, so that what it returns, what
  [`gq_license_accepted()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md)
  reports and the Python requirements it declares all agree.
- Accepting the licence after Python has started now declares the
  `gait-quality` requirement instead of only asking for a restart;
  `reticulate` supports adding packages to a running ephemeral
  environment.
- Withdrawing acceptance from a named directory no longer deletes the
  marker left in the weights cache by version 0.3.1 and earlier, and
  withdrawing from the default location now also clears a session-only
  acceptance.
- `gaitquality_python_packages(gait_quality = TRUE)` warns when the
  Academic Use Licence has not been accepted.
- `gq_load_models(download = TRUE)` no longer announces a download
  before checking that the licence has been accepted, so a refusal is no
  longer preceded by a message saying the fetch had started.
- [`gaitquality_check()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_setup.md)
  gains an `initialize` argument. With `initialize = FALSE` it answers
  from the running session alone: no Python is started and nothing is
  provisioned. On a machine with no Python and no network, where the
  default took 99 seconds and left `reticulate`’s `uv` in the cache, it
  returned `FALSE` in under a second and wrote nothing. The default is
  still `TRUE`, because a `FALSE` that only means “Python has not
  started yet” would be a poor answer to an honest question.
- [`?gaitquality_check`](https://jhuwit.github.io/gaitquality/reference/gaitquality_setup.md)
  now says what the default costs: it starts Python, and on a machine
  with no `reticulate` environment yet that provisions one.

## gaitquality 0.3.1

- [`gq_gait_quality_spec()`](https://jhuwit.github.io/gaitquality/reference/gq_gait_quality_spec.md)
  now points at the `v0.1.0` tag of
  <https://github.com/yonbrand/gait-quality>, instead of a commit of the
  `jhuwit` fork. The packaging fixes the fork carried are upstream as of
  that tag, so there is no longer a fork in the install path, and a tag
  is a steadier thing to pin than a commit.
- The three upstream fixes listed under 0.3.0 below are merged into
  <https://github.com/yonbrand/gait-quality> and are in `v0.1.0`, along
  with the packaging changes that make a non-editable install work.
- Acceptance of the Academic Use Licence is now recorded in the new
  [`gq_config_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md)
  (`tools::R_user_dir("gaitquality", "config")`) instead of among the
  weights in
  [`gq_weights_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md),
  so clearing the 260 MB cache no longer silently withdraws it. A marker
  written by an earlier version is still honoured, so nobody is asked
  twice.
- [`gq_pipeline()`](https://jhuwit.github.io/gaitquality/reference/gq_pipeline.md)
  registers its [`on.exit()`](https://rdrr.io/r/base/on.exit.html)
  handler before setting `sys.dont_write_bytecode`, closing the window
  in which an interrupt could leave bytecode writing disabled for the
  rest of the session.

## gaitquality 0.3.0

### Licensing and distribution

- The package is now under the **MIT licence** instead of the University
  of Oxford Academic Use Licence. The ElderNet model architecture,
  strict checkpoint loading, preprocessing and gait detection are no
  longer vendored in `inst/python/`: they come from the `gait-quality`
  Python package, which is installed from GitHub at first use. Nothing
  whose licence restricts use is distributed with `gaitquality` any
  more.
- [`gaitquality_accept_license()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md)
  records that you accept the Oxford Academic Use Licence (academic,
  non-commercial research only), which covers both the `gait-quality`
  package and the ElderNet weights. Until you do, `gaitquality` does not
  add `gait-quality` to the Python requirements and does not download
  the weights; in an interactive session it asks the first time it needs
  them. Set `GAITQUALITY_ACCEPT_LICENSE=true` in a script or on a
  cluster.
  [`gq_license_accepted()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md)
  reports the current state.
- [`gq_gait_quality_spec()`](https://jhuwit.github.io/gaitquality/reference/gq_gait_quality_spec.md)
  gives the pip requirement used, pinned to a commit of
  <https://github.com/jhuwit/gait-quality>, a fork of
  <https://github.com/yonbrand/gait-quality> that differs only in
  packaging (upstream does not ship the top-level `models` and
  `regularity` modules its own code imports, so a non-editable install
  cannot build a model). Override it with the option
  `gaitquality.gait_quality` or `GAITQUALITY_GAIT_QUALITY`.
- `LICENSE.note` and `inst/COPYRIGHTS` record the terms of everything
  the package derives from or downloads. The upstream copyright holders
  are credited in `Authors@R`.

### Downloads and user consent

- [`gq_download_weights()`](https://jhuwit.github.io/gaitquality/reference/gq_download_weights.md)
  gains `ask`, and
  [`gq_load_models()`](https://jhuwit.github.io/gaitquality/reference/gq_load_models.md)’s
  `download` now defaults to
  [`interactive()`](https://rdrr.io/r/base/interactive.html): the 260 MB
  of weights are no longer fetched silently. Pass `download = TRUE` in a
  script.

### Documentation

- [`?gaitquality`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
  now records that running is out of scope: the cadence and step-count
  heads are fitted for walking, and above walking cadences their
  predictions move opposite to the truth. The gait detector rejects
  almost all running windows, so this surfaces only when detection is
  bypassed. Analysis:
  <https://github.com/muschellij2/temporal-step-supervision>
  (`docs/free_living_benchmark.md`, section 11).

### Fixes

- Importing the Python pipeline no longer writes `__pycache__` into the
  installed package directory, which may be read-only.
- The examples that need Python and the weights now run only when
  `NOT_CRAN=true`.

### Upstream fixes carried in the fork

These were found by this package’s tests and fixed in
`jhuwit/gait-quality`:

- `impute_missing()` built its grid from a `freq`, so a 30 Hz grid
  drifted and gained a sample (0.86 s per day on a microsecond index);
  it is now built from a period count.
- `impute_missing()` wrote into the array `Series.to_numpy()` returned,
  which raises under pandas 3 copy-on-write.
- `make_windows()` materialised every overlapping window (4.3 GB for a
  week at 30 Hz); it now returns a view.
- `models.weight_init()` needed `utils`, which imports the whole
  training stack (sklearn, pingouin, matplotlib, seaborn), for one
  seeding helper.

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
