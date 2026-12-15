# Run `gaitquality` in a Separate R Process

Runs
[`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
in a new R session with
[`callr::r()`](https://callr.r-lib.org/reference/r.html), so the Python
environment (and the memory used by `torch`) does not stay in the
current session.

## Usage

``` r
py_gaitquality(
  ...,
  pyenv_function = function() gaitquality::py_require_gaitquality(),
  show = TRUE
)
```

## Arguments

- ...:

  arguments to pass to
  [`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)

- pyenv_function:

  function that sets up Python in the new session. By default, it calls
  [`py_require_gaitquality()`](https://jhuwit.github.io/gaitquality/reference/py_require_gaitquality.md).

- show:

  show the output of the child process, passed to
  [`callr::r()`](https://callr.r-lib.org/reference/r.html)

## Value

The output of
[`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
