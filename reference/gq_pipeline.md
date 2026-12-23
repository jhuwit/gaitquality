# Import the `gaitquality` Python Pipeline

Import the `gaitquality` Python Pipeline

## Usage

``` r
gq_pipeline(convert = FALSE)
```

## Arguments

- convert:

  passed to
  [`reticulate::import_from_path()`](https://rstudio.github.io/reticulate/reference/import.html)

## Value

The Python module in `inst/python/gaitquality_pipeline.py`

## Details

Python is told not to write byte code while the module is imported, so
that no `__pycache__` appears inside the installed package; a package
directory in the R library may be read-only, and writing there is not
something a package should do.
