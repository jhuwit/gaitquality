# Check the Python Modules for `gaitquality`

Check the Python Modules for `gaitquality`

## Usage

``` r
have_gaitquality()

gaitquality_check()

gaitquality_versions()
```

## Value

`have_gaitquality` and `gaitquality_check` return a logical value:
whether `torch`, `actipy`, `pandas`, `numpy`, `scipy`, `diptest` and
`gait_quality` are available (and, for `gaitquality_check`, the pipeline
can be imported). `gaitquality_versions` returns the versions of these
modules.

## Examples

``` r
# Needs the Python stack, so it is not run on CRAN.
if (Sys.getenv("NOT_CRAN") == "true" && gaitquality_check()) {
  gaitquality_versions()
}
```
