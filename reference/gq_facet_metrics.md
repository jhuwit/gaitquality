# Metrics of the Gait Facets

The 70 person-level gait metrics of Brand et al. (2026), assigned a
priori to five facets, and the four metrics of total daily physical
activity, the comparator measure:

- F1 gait quantity (7):

  median across days of daily walking time, daily steps, daily bouts,
  daily bouts over 30 s and 60 s, and the median bout duration and
  steps.

- F2 gait bout characteristics (24):

  median, 10th and 90th percentile across bouts of speed, cadence,
  stride length (from speed and cadence), arm-swing amplitude, ElderNet
  and signal regularity, entropy and dominant frequency.

- F3 within-bout variability (5):

  median within-bout SD relative to the bout median (`l3cv_*`), of
  speed, cadence, stride length, regularity and arm swing.

- F4 bout-to-bout variability (10):

  coefficient of variation across bouts of ten bout characteristics.

- F5 distribution shape and day-to-day variability (24):

  dip statistic, histogram entropy, Wasserstein distance to a normal
  distribution, day-to-day Wasserstein distance, L-skewness and
  L-kurtosis of speed, cadence, stride length and regularity.

## Usage

``` r
gq_facet_metrics()
```

## Value

A `data.frame` with `facet` (internal key, `L1`-`L5` or `PA`), `name`
and `metric`.

## Examples

``` r
table(gq_facet_metrics()$name)
#> 
#>             F1_gait_quantity F2_gait_bout_characteristics 
#>                            7                           24 
#>   F3_within_bout_variability  F4_bout_to_bout_variability 
#>                            5                           10 
#>   F5_distribution_day_to_day            physical_activity 
#>                           24                            4 
```
