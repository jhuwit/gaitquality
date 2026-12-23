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
  ask = interactive(),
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

- ask:

  ask for confirmation before downloading, in an interactive session.
  Accepting the Academic Use Licence is asked for separately and is
  always required; see
  [`gaitquality_accept_license()`](https://jhuwit.github.io/gaitquality/reference/gaitquality_accept_license.md).

- ...:

  additional arguments passed to
  [`curl::curl_download()`](https://rdrr.io/pkg/curl/man/curl_download.html)

## Value

The paths of the weight files, invisibly.

## Details

The weights are under the University of Oxford Academic Use Licence of
`ssl-wearables`, on which ElderNet is built: by downloading them you
agree to its terms (academic, non-commercial research only).
