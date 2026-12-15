# Daily-Living Gait Index (DLGI) and Gait Facet Scores

Scores the five gait facets, the Daily-Living Gait Index (DLGI) and
total daily physical activity of Brand et al. (2026), from the
person-level metrics of
[`gq_features()`](https://jhuwit.github.io/gaitquality/reference/gq_features.md),
following `daily-living-gait-aging`.

## Usage

``` r
gq_dlgi(
  features,
  reference = NULL,
  id = "id",
  age = NULL,
  orient = NULL,
  weights = "map"
)

gq_dlgi_fit(reference, id = "id", age = NULL, orient = NULL, weights = "map")

# S3 method for class 'gq_dlgi_fit'
predict(object, newdata, ...)
```

## Arguments

- features:

  a `data.frame` of person-level metrics, one row per recording, e.g.
  from
  [`gq_features()`](https://jhuwit.github.io/gaitquality/reference/gq_features.md).

- reference:

  a `data.frame` of the same metrics for the reference cohort, or a fit
  from `gq_dlgi_fit()`. By default, `features`.

- id, age:

  names of the participant identifier and age columns, used to fit on
  each participant's first (youngest) recording. If `id` is absent,
  every row is a participant.

- orient:

  name of a column (e.g. clinic gait speed) whose correlation sets the
  sign of each facet score; see Details.

- weights:

  weights of the facet scores in the DLGI: `"map"`, `"nhanes"` or a
  named vector over `L1`-`L5`.

- object, newdata:

  a fit from `gq_dlgi_fit()` and the metrics to score.

- ...:

  not used.

## Value

`gq_dlgi` and `predict` return a `data.frame` with the `id` column (if
present) and `F1_gait_quantity`, `F2_gait_bout_characteristics`,
`F3_within_bout_variability`, `F4_bout_to_bout_variability`,
`F5_distribution_day_to_day`, `DLGI` and `physical_activity`, in SD
units of the reference sample. The fit is in `attr(, "fit")`.
`gq_dlgi_fit` returns a fit of class `gq_dlgi_fit`, with the loadings,
proportion of variance (`pc1_var`) and standardization of each facet.

## Details

The scores are relative to a cohort, as in the paper: there are no
published population means or SDs to score one person against. Each
facet score is the first principal component of the facet's standardized
metrics, fit on each participant's first recording in the `reference`
cohort (missing metrics are set to the mean), then standardized to unit
SD in that sample. Its sign is set so that higher is better: from the
correlation with `orient` (in the paper, the in-clinic gait speed) when
it is given for more than 50 participants, and otherwise by aligning the
loadings with the frozen MAP loadings
([`gq_map_loadings()`](https://jhuwit.github.io/gaitquality/reference/gq_map_loadings.md)),
as the paper did for NHANES. The DLGI is the weighted mean of the five
facet scores
([`gq_dlgi_weights()`](https://jhuwit.github.io/gaitquality/reference/gq_map_loadings.md)),
restandardized to unit SD in the reference sample. Values above 3 times
the reference 99th percentile of a metric are set to missing (extraction
artefacts), and the physical activity metrics are winsorized at the
reference 1st and 99th percentiles.

To score individuals against a cohort, give the cohort as `reference`
(or fit once with `gq_dlgi_fit()` and use
[`predict()`](https://rdrr.io/r/stats/predict.html)); by default the
scores are relative to `features` itself, which needs a sample of people
(the paper used 1,023 and 7,502). The PCA needs at least 3 participants,
but scores from small samples are unstable.

## References

Brand YE, Oveisgharan S, Buchman AS, Perlman O, Hausdorff JM (2026).
Multifaceted Daily-Living Gait Reveals Age-Related Differences during
Midlife and Predicts Adverse Health Outcomes. medRxiv.
[doi:10.64898/2026.12.07.26369816](https://doi.org/10.64898/2026.12.07.26369816)

## Examples

``` r
demo = gq_nhanes_demo()
scores = gq_dlgi(demo, id = "seqn", age = "age_at_visit",
                 weights = "nhanes")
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
cor(scores$DLGI, demo$age_at_visit)
#> [1] -0.4395441

# one person scored against the demo cohort
fit = gq_dlgi_fit(demo, id = "seqn", weights = "nhanes")
predict(fit, demo[1, ])
#>    seqn F1_gait_quantity F2_gait_bout_characteristics
#> 1 62228        0.1075205                    0.3496642
#>   F3_within_bout_variability F4_bout_to_bout_variability
#> 1                   1.268978                   0.5097013
#>   F5_distribution_day_to_day      DLGI physical_activity
#> 1                   1.232544 0.9728644         -1.231816
```
