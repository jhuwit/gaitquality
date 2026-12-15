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
whether `torch`, `actipy`, `pandas`, `numpy`, `scipy` and `diptest` are
available (and, for `gaitquality_check`, the pipeline can be imported).
`gaitquality_versions` returns the versions of these modules.

## Examples

``` r
# \donttest{
if (gaitquality_check()) {
  gaitquality_versions()
}
#>    torch   actipy   pandas    numpy    scipy  diptest 
#> "2.15.0"  "4.0.0"  "3.1.2"  "2.5.5" "1.18.1" "0.12.0" 
# }
```
