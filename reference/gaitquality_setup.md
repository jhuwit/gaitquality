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

## Details

These are not cheap predicates. Asking whether the modules are available
starts Python, and on a machine where `reticulate` has not yet
provisioned an environment that means downloading `uv`, a Python
interpreter and the whole requirement list – several hundred MB –
without asking first. That is `reticulate`'s own cache and its own
behaviour, not something this package writes, but it is worth knowing
before calling `gaitquality_check()` in a loop or on a cluster node.
With no network it is slow rather than quick: about a minute and a half
in one test before it gave up and returned `FALSE`. Use
`reticulate::py_available(initialize = FALSE)` if you want a question
that costs nothing.

## Examples

``` r
# Needs the Python stack, so it is not run on CRAN.
if (Sys.getenv("NOT_CRAN") == "true" && gaitquality_check()) {
  gaitquality_versions()
}
```
