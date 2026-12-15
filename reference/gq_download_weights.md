# Download the ElderNet Weights

Downloads the weights of the six ElderNet models (about 270 MB in total)
and checks their MD5 sums. Files that are already present with the right
MD5 sum are not downloaded again.

## Usage

``` r
gq_download_weights(
  weights_dir = gq_weights_dir(),
  models = gq_weight_info()$model,
  overwrite = FALSE,
  ...
)
```

## Arguments

- weights_dir:

  directory to store the weights in.

- models:

  which models to download; by default all six.

- overwrite:

  download even if a file with the right MD5 sum exists.

- ...:

  additional arguments passed to
  [`curl::curl_download()`](https://rdrr.io/pkg/curl/man/curl_download.html)

## Value

The paths of the weight files, invisibly.

## Details

The weights are under the University of Oxford Academic Use Licence of
`ssl-wearables`, on which ElderNet is built: by downloading them you
agree to its terms (academic, non-commercial research only).
