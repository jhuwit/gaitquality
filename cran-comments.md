## Test environments

* local macOS 26.6 (x86_64), R 4.4.0
* GitHub Actions: macOS-latest (release), windows-latest (release),
  ubuntu-latest (release and devel)

## R CMD check results

0 errors | 0 warnings | 1 note

The note is the usual "New submission".

## Notes for the CRAN team

This package is an R interface to the ElderNet gait models. The models
themselves, their weights, and the Python code that builds them are under the
University of Oxford Academic Use Licence (academic, non-commercial research
only). **None of it is distributed with this package.** The package is MIT
licensed and contains only:

* R code written by the maintainer;
* Python glue between R and the upstream package, plus feature and metric
  code derived from `daily-living-gait-aging`, which is MIT licensed;
* a 13-minute excerpt of the Mobilise-D TVS dataset, under CC BY 4.0.

The restricted components are installed or downloaded at run time, and only
after the user accepts those terms with `gaitquality_accept_license()`.  The
`gait-quality` Python package is not on PyPI, so it is installed with `pip`
from a tagged GitHub release (`yonbrand/gait-quality@v0.1.0`); the pin is in
`gq_gait_quality_spec()` and is overridable by option or environment
variable.
`LICENSE.note` reproduces every third-party licence in full, and the upstream
copyright holders are credited in `Authors@R`.

Because of this, the examples and tests that would need the Python stack or
the model weights do not run on CRAN:

* tests are guarded by `skip_on_cran()`;
* the two examples that need Python run only when `NOT_CRAN=true`.

Nothing is written outside `tempdir()` during `R CMD check`. Outside of
checks, the weights are cached in `tools::R_user_dir("gaitquality", "cache")`,
and the user is asked before anything is downloaded there
(`gq_download_weights(ask = )`, and `gq_load_models(download = interactive())`).

## Downstream dependencies

There are currently no downstream dependencies.
