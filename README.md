
<!-- README.md is generated from README.Rmd. Please edit that file -->

# CPRD-analysis-package

<!-- badges: start -->

<!-- badges: end -->

This package (`aurum`) provides functions to query a CPRD Aurum database
on a local or remote MySQL server. It uses the dbplyr package (part of
the tidyverse) to translate dplyr code into SQL. Analyses and outputs
are run/stored on the remote server.

Documentation:
<https://exeter-diabetes.github.io/CPRD-analysis-package/>

## Installation

You can install `aurum` from
[GitHub](https://github.com/Exeter-Diabetes/CPRD-analysis-package) with:

``` r
# install.packages("devtools")
devtools::install_github("Exeter-Diabetes/CPRD-analysis-package")
```

## Use

Users make a configuration text file (by default `~/.aurum.yaml`)
containing username, password and server details to connect to the MySQL
server. They can then connect by running e.g.

``` r
library(aurum)
cprd = CPRDData$new(cprdEnv = "test-remote", cprdConf = "~/.aurum.yaml")

# the CPRD tables as lazy dbplyr tables
cprd$tables$patient

# code lists stored in the database
codesets = cprd$codesets()

# an analysis: a set of tables in the analysis database with a common prefix
analysis = cprd$analysis("my_study")
```

Nothing here can be run without a connection to a MySQL server that
holds the data.

## Articles

- [Getting
  started](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/getting-started.html):
  the configuration file and connecting to the database.
- [Loading and using code
  sets](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/loading-and-using-codesets.html):
  adding, deleting and using codelists (e.g. of medcodeids or
  prodcodeids). Codelists developed by the Exeter Diabetes team can be
  found at
  [CPRD-Codelists](https://github.com/Exeter-Diabetes/CPRD-Codelists).
- [Setting up an
  analysis](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/setting-up-an-analysis.html):
  making an analysis and storing results as tables with `cached()`.
- [Building tables with
  cached2()](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/building-tables-with-cached2.html):
  storing tables with a build log, so a stored table is only reused when
  it is complete and up to date.
- [Setting up the
  database](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/setting-up-the-database.html):
  for administrators who load the CPRD data into MySQL. Data and lookup
  MySQL tables are named as per `data-raw/data-tables.yaml` and
  `data-raw/lookup-tables.yaml`.

All functions are listed in the
[reference](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/index.html).
