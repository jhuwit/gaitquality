# Person-Level Gait Metrics

Collects the person-level metrics of one or several results of
[`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
into a `data.frame` for
[`gq_dlgi()`](https://jhuwit.github.io/gaitquality/reference/gq_dlgi.md),
or recomputes them from a result's bouts, windows and daily physical
activity.

## Usage

``` r
gq_features(x, id = NULL, recompute = FALSE)
```

## Arguments

- x:

  a result of
  [`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
  or a (named) list of them.

- id:

  identifiers of the results, by default the names of `x` (or their
  position).

- recompute:

  recompute the metrics in Python from `x$bouts`, `x$windows` and
  `x$daily` (e.g. after removing bouts) rather than using `x$features`.

## Value

A `data.frame` with one row per result (results without metrics are
dropped with a warning), an `id` column and the metrics.
