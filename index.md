# gaitquality

`gaitquality` estimates daily-living gait from wrist-worn accelerometry
in R. It runs the ElderNet models of
[gait-quality](https://github.com/yonbrand/gait-quality) ([Brand et
al. 2026, *npj Digital
Medicine*](https://doi.org/10.1038/s41746-026-02528-2)) to find walking
bouts and estimate gait speed, cadence, stride length, stride regularity
and step count, and computes the 70 person-level gait metrics, five gait
facets and the **Daily-Living Gait Index (DLGI)** of [Brand et
al. (2026, medRxiv)](https://doi.org/10.64898/2026.12.07.26369816),
adapted from
[daily-living-gait-aging](https://github.com/yonbrand/daily-living-gait-aging).

It reads device files (`.cwa`, `.gt3x`, `.bin`), CSV, pickle or parquet
files, or a `data.frame`, and processes them identically with `actipy`.

## What the models assume

None of these produce an error when violated; they produce plausible
numbers that are wrong (from gait-quality):

- **wrist-worn** data; other placements are out of distribution;
- **units of g**, gravity calibrated (a magnitude near 1 at rest; divide
  m/s² by 9.81);
- **older adults**, including impaired gait (fine-tuned on Mobilise-D
  and targeted at the Rush Memory and Aging Project); expect a shift in
  young healthy adults;
- **30 Hz, 10-second windows**, fixed by the architecture (resampling is
  done for you);
- gait quality is only meaningful on **detected walking**.

## Installation

``` r

# install.packages("remotes")
remotes::install_github("jhuwit/gaitquality")
```

The ElderNet models are under an academic, non-commercial licence and
are not distributed with this package. Accept the terms once, and
`gaitquality` fetches what it needs:

``` r

library(gaitquality)
gaitquality_accept_license()
```

When loaded, `gaitquality` declares its Python requirements with
[`reticulate::py_require()`](https://rstudio.github.io/reticulate/reference/py_require.html),
and `reticulate` installs them with `uv` the first time. Only what
prediction needs is installed: `actipy`, `torch`, `numpy`, `pandas`,
`scipy`, `diptest` and `gait-quality` (none of the training stack).
`gait-quality` is not on PyPI; it is installed from a pinned commit of
[jhuwit/gait-quality](https://github.com/jhuwit/gait-quality), a fork of
[yonbrand/gait-quality](https://github.com/yonbrand/gait-quality) that
differs only in packaging, and is added to the requirements only once
the licence has been accepted. Reading device files needs Java. On Intel
Macs, `torch>=2.2,<2.3`, `numpy<2` and Python `<3.13` are requested, as
no newer `torch` is built for them; see
[`?py_require_gaitquality`](https://jhuwit.github.io/gaitquality/reference/py_require_gaitquality.md)
to override any requirement.

The six ElderNet models (about 260 MB) are downloaded the first time
they are needed, from release [v1.0 of
daily-living-gait-aging](https://github.com/yonbrand/daily-living-gait-aging/releases/tag/v1.0)
(the same files as gait-quality’s `weights/`), with an MD5 check, into
[`gq_weights_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md).
In an interactive session you are asked first:

``` r

library(gaitquality)
gq_weight_info()[, c("model", "file", "size")]
#>            model                    file     size
#> 1 gait_detection gait_detection_model.pt 44734111
#> 2     step_count     step_count_model.pt 44770673
#> 3     gait_speed     gait_speed_model.pt 44734819
#> 4        cadence        cadence_model.pt 44770673
#> 5    gait_length  stride_length_model.pt 44770673
#> 6     regularity     regularity_model.pt 44768039
```

``` r

gq_download_weights()   # or let gaitquality() do it
```

## Gait in one recording

``` r

file = system.file("extdata/toy_wrist.csv.gz", package = "gaitquality")
out = gaitquality(file, settings = "gaitquality", sample_rate = 100,
                  device = "cpu", verbose = FALSE)
out
#> gaitquality result (gaitquality settings)
#>   0.217 h processed, 0 full days
#>   6 walking bouts, 7.8 min walking, 416 windows
#>   median bout gait speed 0.96 m/s, cadence 97.8 steps/min
head(out$windows)
#>   bout_id window_id                time     speed  cadence gait_length
#> 1       1         0 2020-01-01 00:00:20 0.8199509 82.87603   0.9394342
#> 2       1         1 2020-01-01 00:00:21 0.7912141 83.41431   0.9446500
#> 3       1         2 2020-01-01 00:00:22 0.7849201 83.11970   0.8922578
#> 4       1         3 2020-01-01 00:00:23 0.8076441 86.16745   0.9009234
#> 5       1         4 2020-01-01 00:00:24 0.7550693 90.36672   0.8688565
#> 6       1         5 2020-01-01 00:00:25 0.6976274 90.08691   0.8782518
#>   gait_length_indirect regularity_eldernet step_count arm_swing_amplitude
#> 1            1.1872445           0.2246532         11           0.1512298
#> 2            1.1382422           0.2418642         11           0.1512298
#> 3            1.1331900           0.2247922         12           0.1610882
#> 4            1.1247553           0.2347068         11           0.1472786
#> 5            1.0026735           0.2347247         11           0.1791300
#> 6            0.9292725           0.2290814         12           0.1932521
out$bouts[, c("bout_id", "start_time", "duration_sec", "total_steps", "speed",
              "cadence", "gait_length", "regularity_sp", "arm_swing_amplitude")]
#>   bout_id          start_time duration_sec total_steps     speed   cadence
#> 1       1 2020-01-01 00:00:20           19          21 0.7263483  82.99786
#> 2       2 2020-01-01 00:00:50          292         526 1.1114088 109.03191
#> 3       3 2020-01-01 00:06:27           72         115 0.9469527  97.64156
#> 4       4 2020-01-01 00:09:06           35          51 0.9678334  98.04494
#> 5       5 2020-01-01 00:09:50           12          19 1.0651917 102.74490
#> 6       6 2020-01-01 00:10:55           40          60 0.3476646  87.67081
#>   gait_length regularity_sp arm_swing_amplitude
#> 1   0.8735541    0.19221421           0.1492542
#> 2   1.2345525    0.44251444           0.7474565
#> 3   1.1324420    0.61674698           0.3865768
#> 4   1.0970631    0.08990784           0.3102386
#> 5   1.1362263    0.56671448           0.2796185
#> 6   0.9855117    0.25194606           0.1378128
```

`out$windows` has one row per 10-second window of each walking bout
(1-second stride); `out$bouts` one row per bout, with the median of its
windows and signal features of the whole bout; `out$daily` the physical
activity of each full day; and `out$features` the person-level metrics.
This 13-minute excerpt of the Mobilise-D TVS dataset (CC BY 4.0) is
gait-quality’s reproducibility example, and these are its expected 6
bouts and 7.8 minutes of walking.

## The Daily-Living Gait Index

The DLGI needs multiday free-living recordings: the paper required at
least three valid wear days (72 hours, with data in every hour of the
day). The default `settings = "dlgi"` follows the paper’s extraction.
For each person:

``` r

files = list.files("recordings", pattern = "[.]cwa$", full.names = TRUE)
models = gq_load_models()                  # load once, use for every file
results = lapply(files, gaitquality, models = models)
names(results) = basename(files)
features = gq_features(results)            # one row per recording
scores = gq_dlgi(features)                 # facet scores and the DLGI
```

The metrics are assigned to five facets, each scored by the first
principal component of its standardized metrics, oriented so that higher
is better; the DLGI is the weighted mean of the five facet scores:

``` r

table(gq_facet_metrics()$name)
#> 
#>             F1_gait_quantity F2_gait_bout_characteristics 
#>                            7                           24 
#>   F3_within_bout_variability  F4_bout_to_bout_variability 
#>                            5                           10 
#>   F5_distribution_day_to_day            physical_activity 
#>                           24                            4
gq_dlgi_weights()
#>        L1        L2        L3        L4        L5 
#> 0.1901092 0.1930277 0.2050763 0.1931886 0.2185982
```

### Scores are relative to a cohort

As in the paper, the scores are in SD units of a cohort: the principal
components and standardization are fit in a sample of people (the paper
used 1,023 MAP participants and 7,502 NHANES adults, each scored within
its own cohort), and no population means or SDs were published to score
one person in isolation. So:

- to score a study, pass all its recordings to
  [`gq_dlgi()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md);
  with repeated recordings, give `id` and `age` so that the fit uses
  each person’s first recording, as the paper did;
- to score one person, or new people, against a reference cohort, fit
  once with
  [`gq_dlgi_fit()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md)
  and use [`predict()`](https://rdrr.io/r/stats/predict.html), or pass
  `reference =`.

The signs of the facets follow the frozen MAP loadings of the paper
([`gq_map_loadings()`](https://jhuwit.github.io/gaitquality/reference/gq_map_loadings.md)),
as the paper did for NHANES, unless you give an `orient` column such as
an in-clinic gait speed.

The package includes the paper’s public demonstration data, metrics of
200 NHANES 2011-2014 adults, and reproduces the paper code’s scores for
them:

``` r

demo = gq_nhanes_demo()
scores = gq_dlgi(demo, id = "seqn", age = "age_at_visit", weights = "nhanes")
head(scores)
#>    seqn F1_gait_quantity F2_gait_bout_characteristics
#> 1 62228       0.10752050                    0.3496642
#> 2 62229      -0.86491054                    0.8397338
#> 3 62587      -0.01296675                   -0.1428416
#> 4 62797       0.04304304                    0.6959696
#> 5 62808      -1.06666023                   -0.3192791
#> 6 62841      -1.69961804                   -1.6009572
#>   F3_within_bout_variability F4_bout_to_bout_variability
#> 1                  1.2689779                   0.5097013
#> 2                 -0.4279146                   0.1185711
#> 3                 -1.0154731                  -1.6274488
#> 4                  2.4309608                   1.1508206
#> 5                 -0.6025014                   0.3773983
#> 6                 -3.4916928                  -2.3165307
#>   F5_distribution_day_to_day       DLGI physical_activity
#> 1                 1.23254357  0.9728644        -1.2318161
#> 2                 0.36486370  0.1542558        -0.1640229
#> 3                -1.18408643 -1.1696012        -0.6239269
#> 4                 1.41569321  1.5522953        -0.7719231
#> 5                -0.08101934 -0.3898324         0.6407059
#> 6                -0.81037727 -2.6105218        -1.4009069
attr(scores, "fit")
#> DLGI fit on 200 reference participants
#>                         facet n_metrics pc1_var  orientation weight
#>  F2_gait_bout_characteristics        24   0.473 map_loadings  0.232
#>              F1_gait_quantity         7   0.759 map_loadings  0.172
#>    F3_within_bout_variability         5   0.693 map_loadings  0.128
#>   F4_bout_to_bout_variability        10   0.420 map_loadings  0.220
#>    F5_distribution_day_to_day        24   0.357 map_loadings  0.247
round(cor(scores[, -1], demo$age_at_visit, use = "complete"), 2)
#>                               [,1]
#> F1_gait_quantity             -0.09
#> F2_gait_bout_characteristics -0.49
#> F3_within_bout_variability   -0.01
#> F4_bout_to_bout_variability  -0.33
#> F5_distribution_day_to_day   -0.42
#> DLGI                         -0.44
#> physical_activity            -0.52

# one person against the demo cohort
fit = gq_dlgi_fit(demo, id = "seqn", weights = "nhanes")
predict(fit, demo[1, ])
#>    seqn F1_gait_quantity F2_gait_bout_characteristics
#> 1 62228        0.1075205                    0.3496642
#>   F3_within_bout_variability F4_bout_to_bout_variability
#> 1                   1.268978                   0.5097013
#>   F5_distribution_day_to_day      DLGI physical_activity
#> 1                   1.232544 0.9728644         -1.231816
```

## Settings

`settings` chooses between the two upstream pipelines, and each choice
can be changed with an argument of
[`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md):

|  | `"dlgi"` (default) | `"gaitquality"` |
|----|----|----|
| source | `daily-living-gait-aging` extraction, used for the paper | `gait-quality` `pipelines/general.py` |
| cadence `max_mu` | 150 (the paper used 160) | 150 |
| static-window threshold cap | none | 0.013² g² |
| non-wear detection, 72 h wear requirement | always | only for recordings ≥ 72 h |
| drop first and last day | always | only if 3 or more days |

The differences matter:

- **cadence `max_mu`**: every regression head ends in
  `max_mu * sigmoid(x)`, and `max_mu` is not stored in the checkpoint.
  gait-quality documents 150 as the value the cadence model was trained
  with and 160 as a historical error; the DLGI paper’s extraction
  used 160. Both settings use 150 here: against video-annotated steps
  (OxWalk) and the INDIP reference of Mobilise-D, 160 makes every
  cadence about 7.7 steps/min (6.7%) too high and 150 is close to
  unbiased (daily-living-gait-aging issue \#1). For the DLGI this hardly
  matters: the change rescales cadence and stride length (from speed and
  cadence), which standardization within a cohort removes, except in 2
  of the 70 metrics (their histogram entropies, which use fixed bins).
  `gaitquality(cadence_max_mu = 160)` reproduces the paper’s extraction
  exactly.
- **static threshold cap**: windows too still to be walking are skipped
  by an Otsu threshold of the window variance. Without a cap, a
  recording that is mostly walking loses walking windows: on the toy
  recording the `"dlgi"` settings find 3 bouts (5.1 min) instead of 6
  (7.8 min). This matters for short recordings, not multiday free-living
  ones.

Unlike both upstream pipelines, `gaitquality` keeps the device’s time
stamps. Upstream rebuilt them from the start time and a sample interval
rounded to a whole millisecond, which is exact at 50 and 100 Hz but not,
for example, at 80 Hz (NHANES), where it made the recording about 4%
shorter.

## Licence

`gaitquality` itself is under the [MIT
licence](https://jhuwit.github.io/gaitquality/LICENSE.md) and bundles no
code or data whose licence restricts use.

Two things it *downloads* are restricted, and both are under the
University of Oxford Academic Use Licence — academic, non-commercial
research only:

- the `gait-quality` Python package, which holds the ElderNet
  architecture, strict checkpoint loading, preprocessing and gait
  detection; and
- the six ElderNet model weight files.

Neither ships with this package. `gaitquality` fetches them only after
you accept those terms:

``` r

gaitquality_accept_license()     # asks, then remembers
```

In a script or on a cluster, set `GAITQUALITY_ACCEPT_LICENSE=true`
instead. The full terms of everything `gaitquality` derives from or
downloads are in
[LICENSE.note](https://jhuwit.github.io/gaitquality/LICENSE.note) and
[inst/COPYRIGHTS](https://jhuwit.github.io/gaitquality/inst/COPYRIGHTS).

## Citation

See [CITATION.md](https://jhuwit.github.io/gaitquality/CITATION.md).
