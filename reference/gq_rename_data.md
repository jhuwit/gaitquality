# Rename data for `gaitquality`

Upper/lower-case column names are accepted, and `HEADER_TIMESTAMP`,
`HEADER_TIME_STAMP` or `TIME` are renamed to `time`.

## Usage

``` r
gq_rename_data(data)

gq_write_csv(data, path = tempfile(fileext = ".csv"), chunk_size = 1e+06)
```

## Arguments

- data:

  a `data.frame` of raw accelerometry with a time column and `x`, `y`,
  `z` (in g). An optional `temperature` column is kept.

- path:

  path to the CSV output file

- chunk_size:

  number of rows written at a time, which bounds the memory used for
  long recordings. The file is the same for any `chunk_size`.

## Value

A `data.frame` with columns `time`, `x`, `y`, `z` (and `temperature` if
present).

## Details

`gq_write_csv` writes time as clock time with microseconds
(`%Y-%m-%d %H:%M:%OS6`) in the time zone of the `time` column, the same
time stamps that
[`gaitquality()`](https://jhuwit.github.io/gaitquality/reference/gaitquality.md)
sends to Python when a `data.frame` is passed directly. Millisecond time
stamps would make the sample interval of non-integer sample rates (e.g.
85.7 Hz) irregular.
