# Load the ElderNet Models

Builds the six ElderNet models and loads their weights strictly: a
checkpoint that does not match the architecture is an error rather than
a partially random model. Missing weights are downloaded with
[`gq_download_weights()`](https://jhuwit.github.io/gaitquality/reference/gq_download_weights.md)
if `download = TRUE`.

## Usage

``` r
gq_load_models(
  weights_dir = gq_weights_dir(),
  cadence_max_mu = NULL,
  settings = c("dlgi", "gaitquality"),
  device = NULL,
  download = interactive(),
  verbose = TRUE
)
```

## Arguments

- weights_dir:

  directory with the weights, see
  [`gq_weights_dir()`](https://jhuwit.github.io/gaitquality/reference/gq_weight_info.md).
  The file names of the `daily-living-gait-aging` release (`*_model.pt`)
  and of the `gait-quality` repository (`*_weights.pt`) are both
  accepted.

- cadence_max_mu:

  upper limit (`max_mu`) of the cadence model, in steps/min. Every
  regression head ends in `max_mu * sigmoid(x)`, so this multiplies
  every cadence prediction. `gait-quality` uses 150 (the value the model
  was trained with); the extraction behind the DLGI paper used 160,
  which makes every cadence 6.7% larger. By default 150 for both
  `settings`; pass 160 to reproduce the paper's extraction exactly.

- settings:

  `"dlgi"` or `"gaitquality"`; see
  [`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md).

- device:

  `torch` device, e.g. `"cpu"` or `"cuda"`. If `NULL`, `cuda` if
  available, else `cpu`.

- download:

  download missing weights. By default only in an interactive session,
  where
  [`gq_download_weights()`](https://jhuwit.github.io/gaitquality/reference/gq_download_weights.md)
  asks first; in a script, download them yourself or pass
  `download = TRUE`.

- verbose:

  print progress messages.

## Value

A Python `dict` of models, to pass to
[`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
as `models`.
