# NHANES Demonstration Features

Person-level metrics of 200 public-use NHANES 2011-2014 participants
aged 20-79 (`demo/nhanes_demo.csv` of `daily-living-gait-aging`), with
`seqn`, age, sex, education and valid wear days.

## Usage

``` r
gq_nhanes_demo()
```

## Value

A `data.frame`.

## Examples

``` r
dim(gq_nhanes_demo())
#> [1] 200  79
```
