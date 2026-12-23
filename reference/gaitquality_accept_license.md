# Accept the Academic Use Licence of the ElderNet Components

`gaitquality` is under the MIT licence, but the two pieces it downloads
are not: the ElderNet weights
([`gq_download_weights()`](https://jhuwit.github.io/gaitquality/reference/gq_download_weights.md))
and the `gait-quality` Python package
([`gq_gait_quality_spec()`](https://jhuwit.github.io/gaitquality/reference/gq_gait_quality_spec.md))
are under the University of Oxford Academic Use Licence, which permits
academic, non-commercial research only. Neither is distributed with this
package.

## Usage

``` r
gaitquality_accept_license(accept = NA, weights_dir = gq_weights_dir())

gq_license_accepted(weights_dir = gq_weights_dir())
```

## Arguments

- accept:

  `TRUE` to accept, `FALSE` to withdraw a previous acceptance, or `NA`
  (the default) to be asked, which needs an interactive session.

- weights_dir:

  directory the acceptance is recorded in; see
  [`gq_weights_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md).

## Value

`gaitquality_accept_license()` returns, invisibly, whether the licence
is accepted. `gq_license_accepted()` returns the same without asking
anything.

## Details

Call this once to record that you accept those terms. Until you do,
`gaitquality` will not download the weights and will not add
`gait-quality` to the Python requirements; in an interactive session it
asks the first time it needs them.

Acceptance is recorded as a file in
[`gq_weights_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md),
so it is remembered between sessions. In a script or on a cluster, set
the environment variable `GAITQUALITY_ACCEPT_LICENSE=true` (or the
option `gaitquality.accept_license = TRUE`) instead, which needs no
writable cache.

## Examples

``` r
gq_license_accepted()
#> [1] FALSE
```
