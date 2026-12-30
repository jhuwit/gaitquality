# ElderNet Model Weights

The six ElderNet models (gait detection, step count, gait speed,
cadence, stride length and stride regularity) are downloaded from
release `v1.0` of <https://github.com/yonbrand/daily-living-gait-aging>
(the weights used for Brand et al. 2026), which are byte-identical to
the `weights/` folder of <https://github.com/yonbrand/gait-quality>.
Each is about 45 MB.

## Usage

``` r
gq_weight_info()

gq_weights_dir()

gq_config_dir()
```

## Value

`gq_weight_info` returns a `data.frame` with the model name, file name,
MD5 sum, size and download URL of each model. `gq_weights_dir` returns
the directory the weights are stored in: the option
`gaitquality.weights_dir`, else the environment variable
`GAITQUALITY_WEIGHTS_DIR`, else
`tools::R_user_dir("gaitquality", "cache")`. `gq_config_dir` returns
where settings that are not a cache are kept – at present only the
record that you accepted the Academic Use Licence, see
[`gaitquality_accept_license()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md):
the option `gaitquality.config_dir`, else `GAITQUALITY_CONFIG_DIR`, else
`tools::R_user_dir("gaitquality", "config")`. The two are deliberately
separate, so that clearing the 260 MB cache does not also discard your
acceptance of the licence.

## Examples

``` r
gq_weight_info()[, c("model", "file")]
#>            model                    file
#> 1 gait_detection gait_detection_model.pt
#> 2     step_count     step_count_model.pt
#> 3     gait_speed     gait_speed_model.pt
#> 4        cadence        cadence_model.pt
#> 5    gait_length  stride_length_model.pt
#> 6     regularity     regularity_model.pt
gq_weights_dir()
#> [1] "/home/runner/.cache/R/gaitquality"
gq_config_dir()
#> [1] "/home/runner/.config/R/gaitquality"
```
