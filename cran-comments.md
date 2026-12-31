## Test environments

* local macOS 26.6 (x86_64), R 4.4.0
* GitHub Actions: macOS-latest (release), windows-latest (release),
  ubuntu-latest (release and devel)

## R CMD check results

0 errors | 0 warnings | 1 note

The note is the usual "New submission".

## Supersedes an earlier submission

Version 0.3.1 of this package was submitted on 2026-12-31.  A code review
afterwards found that `gaitquality_accept_license()` could report success
when it had not managed to record the acceptance, leaving the user with a
confusing failure later on.  That is fixed here, along with three smaller
inconsistencies in the same code.  Please consider this submission in place
of 0.3.1; 0.3.1 should not be published.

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

Nothing is written outside `tempdir()` during `R CMD check`, and neither
directory below is created merely by asking for its path. Outside of checks,
the weights are cached in `tools::R_user_dir("gaitquality", "cache")`, and the
user is asked before anything is downloaded there (`gq_download_weights(ask
= )`, and `gq_load_models(download = interactive())`).  The one other file the
package may write is a marker recording that the user accepted the Academic
Use Licence, in `tools::R_user_dir("gaitquality", "config")`; it is written
only by `gaitquality_accept_license()`, which the user calls or answers a
prompt for. Users who would rather nothing were written at all can set
`GAITQUALITY_ACCEPT_LICENSE=true` instead, and if the marker cannot be
written the acceptance simply holds for the session with a warning.

`reticulate` provisions its own Python environment, under its own cache
directory, the first time the Python stack is used.  That is `reticulate`'s
write rather than this package's, and it cannot happen during a check: every
path that would reach it is behind `skip_on_cran()` or `NOT_CRAN=true`.

## Downstream dependencies

There are currently no downstream dependencies.
