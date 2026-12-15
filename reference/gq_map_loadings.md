# Frozen Weights and Loadings of the DLGI

`gq_map_loadings` gives the first principal component loadings of each
facet in the MAP baseline sample (n = 1,023), oriented to the in-clinic
gait speed, from `frozen/map_pc1_loadings.json` of
`daily-living-gait-aging`. They are used to orient the facet scores of
other cohorts, as the paper did for NHANES. `gq_dlgi_weights` gives the
weights of the five facet scores in the DLGI: the MAP weights (used in
the paper's MAP analyses) or the NHANES weights.

## Usage

``` r
gq_map_loadings()

gq_dlgi_weights(weights = c("map", "nhanes"))
```

## Arguments

- weights:

  `"map"` or `"nhanes"`.

## Value

`gq_map_loadings`: a `data.frame` with `facet`, `metric` and `loading`.
`gq_dlgi_weights`: a named vector over `L1`-`L5`.

## Examples

``` r
gq_dlgi_weights()
#>        L1        L2        L3        L4        L5 
#> 0.1901092 0.1930277 0.2050763 0.1931886 0.2185982 
head(gq_map_loadings())
#>   facet                           metric    loading
#> 1    L1                bout_speed_median 0.26617739
#> 2    L1              bout_cadence_median 0.20795037
#> 3    L1 bout_gait_length_indirect_median 0.24492597
#> 4    L1  bout_arm_swing_amplitude_median 0.25243504
#> 5    L1  bout_regularity_eldernet_median 0.06507601
#> 6    L1        bout_regularity_sp_median 0.23087533
```
