# Python Requirements for `gaitquality`

Declares the Python packages `gaitquality` needs for prediction with
[`reticulate::py_require()`](https://rstudio.github.io/reticulate/reference/py_require.html):
`actipy` (reading device files and processing), `torch`, `numpy`,
`pandas`, `scipy`, `diptest` (the Hartigan dip statistic of the DLGI)
and `gait-quality`, which holds the ElderNet models. Nothing for
training is installed.

## Usage

``` r
py_require_gaitquality(...)

gaitquality_python_packages(
  platform = gq_platform(),
  gait_quality = gq_license_accepted()
)

gaitquality_python_version(platform = gq_platform())
```

## Arguments

- ...:

  arguments to pass to
  [`reticulate::py_require()`](https://rstudio.github.io/reticulate/reference/py_require.html)

- platform:

  one of `"arm_mac"`, `"intel_mac"`, `"windows"` or `"linux"`; by
  default, the platform of the running R.

- gait_quality:

  include the `gait-quality` requirement. By default, only once its
  licence has been accepted; see
  [`gaitquality_accept_license()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md).
  This function installs nothing, so `TRUE` is honoured without
  acceptance, but it warns.

## Value

The result of
[`reticulate::py_require()`](https://rstudio.github.io/reticulate/reference/py_require.html),
invisibly.

## Details

`gait-quality` is not on PyPI and is not bundled with this package: it
is under the University of Oxford Academic Use Licence, which allows
academic, non-commercial research only, so it is installed from GitHub
at first use and only after you accept those terms with
[`gaitquality_accept_license()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md).
See
[`gq_gait_quality_spec()`](https://jhuwit.github.io/gaitquality/reference/gq_gait_quality_spec.md).

The remaining requirements are left unpinned so that `uv` installs the
newest versions that the platform has wheels for, except on Intel
(x86_64) macOS, including R under Rosetta: the last `torch` built for
Intel Macs is 2.2.x, which needs `numpy < 2` and Python 3.8-3.12, so
`torch>=2.2,<2.3`, `numpy<2` and Python `<3.13` are requested. The
platform is taken from the architecture of the running R
(`R.version$arch`), since Python must match it.

Any requirement can be overridden, before `gaitquality` is loaded, with
the options (or environment variables) `gaitquality.torch`
(`GAITQUALITY_TORCH`), `gaitquality.numpy` (`GAITQUALITY_NUMPY`),
`gaitquality.actipy` (`GAITQUALITY_ACTIPY`), `gaitquality.gait_quality`
(`GAITQUALITY_GAIT_QUALITY`) and `gaitquality.python_version`
(`GAITQUALITY_PYTHON_VERSION`).

## Examples

``` r
gaitquality_python_packages()
#> [1] "actipy>=3.8.3" "torch"         "numpy"         "pandas"       
#> [5] "scipy"         "diptest"      
gaitquality_python_version()
#> [1] ">=3.10"
gq_gait_quality_spec()
#> [1] "gait-quality @ git+https://github.com/yonbrand/gait-quality@v0.1.0"
```
