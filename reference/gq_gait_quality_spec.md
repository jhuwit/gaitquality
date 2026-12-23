# The `gait-quality` Python Requirement

The pip requirement for `gait-quality`, the Python package holding the
ElderNet model architecture, strict checkpoint loading, preprocessing
and gait detection. It is pinned to a commit of
<https://github.com/jhuwit/gait-quality>, a fork of
<https://github.com/yonbrand/gait-quality> that differs only in
packaging: upstream declares the `gait_quality` and `pipelines` packages
but not the top-level `models` and `regularity` modules they import, so
a non-editable install cannot build a model.

## Usage

``` r
gq_gait_quality_spec()
```

## Value

A length-one character vector: a pip requirement specifier.

## Details

`gait-quality` is under the University of Oxford Academic Use Licence
and is therefore not redistributed with `gaitquality`; it is installed
from GitHub, and only once you have accepted those terms with
[`gaitquality_accept_license()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md).

Override it with the option `gaitquality.gait_quality` or the
environment variable `GAITQUALITY_GAIT_QUALITY`, e.g. to point at your
own checkout.

## Examples

``` r
gq_gait_quality_spec()
#> [1] "gait-quality @ git+https://github.com/jhuwit/gait-quality@381d6518804f7975affb306e4cbd78504e4ccf35"
```
