# Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

## Details

This function sets up a connection to the cprd data databse, and
provides a set of basic functions for manipulating the CPRD

## Super class

[`aurum::AbstractCPRDConnection`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.md)
-\> `CPRDAnalysis`

## Public fields

- `.data`:

  \- internal the pointer to the cprdDatabase

- `.codesets`:

  \- internal the pointer to the cprdCodeSets

- `name`:

  \- the name of the analysis

- `tables`:

  \- the tables defined for this analysis

## Methods

### Public methods

- [`CPRDAnalysis$new()`](#method-CPRDAnalysis-new)

- [`CPRDAnalysis$namingConventions()`](#method-CPRDAnalysis-namingConventions)

- [`CPRDAnalysis$execSql()`](#method-CPRDAnalysis-execSql)

- [`CPRDAnalysis$fetchSql()`](#method-CPRDAnalysis-fetchSql)

- [`CPRDAnalysis$lazySql()`](#method-CPRDAnalysis-lazySql)

- [`CPRDAnalysis$delete()`](#method-CPRDAnalysis-delete)

- [`CPRDAnalysis$cached()`](#method-CPRDAnalysis-cached)

- [`CPRDAnalysis$cached2()`](#method-CPRDAnalysis-cached2)

- [`CPRDAnalysis$print()`](#method-CPRDAnalysis-print)

- [`CPRDAnalysis$clone()`](#method-CPRDAnalysis-clone)

Inherited methods

- [`aurum::AbstractCPRDConnection$appendDf()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-appendDf)
- [`aurum::AbstractCPRDConnection$conv()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-conv)
- [`aurum::AbstractCPRDConnection$enableAdmin()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-enableAdmin)
- [`aurum::AbstractCPRDConnection$tableExists()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-tableExists)

------------------------------------------------------------------------

### Method `new()`

Create a cprd analysis container.

#### Usage

    CPRDAnalysis$new(name, cprdData, cprdCodeSets)

#### Arguments

- `name`:

  the name of the analysis - convention dictates this should be a
  lowercase name with underscores instead of spaces.

- `cprdData`:

  an existing cprd data container.

- `cprdCodeSets`:

  an existing cprd codesets container.

#### Returns

A new CPRDAnalysis object.

------------------------------------------------------------------------

### Method `namingConventions()`

Get the table names in use within this analysis.

#### Usage

    CPRDAnalysis$namingConventions(...)

#### Arguments

- `...`:

  not used

------------------------------------------------------------------------

### Method `execSql()`

Internal function to execute an SQL statement provided in the template
substituting names as appropriate

#### Usage

    CPRDAnalysis$execSql(template, ...)

#### Arguments

- `template`:

  an SQL glue template

- `...`:

  additional name=value for the glue substitution

------------------------------------------------------------------------

### Method `fetchSql()`

Internal function to execute an SQL statement and fetch the query result
provided in the template substituting names as appropriate

#### Usage

    CPRDAnalysis$fetchSql(template, ...)

#### Arguments

- `template`:

  an SQL glue template

- `...`:

  additional name=value for the glue substitution

------------------------------------------------------------------------

### Method `lazySql()`

Internal function to execute an SQL statement and wrap the query result
in a lazy dataframe from the template substituting names as appropriate

#### Usage

    CPRDAnalysis$lazySql(template, ...)

#### Arguments

- `template`:

  an SQL glue template

- `...`:

  additional name=value for the glue substitution

------------------------------------------------------------------------

### Method `delete()`

delete this analysis. This will affect all users of the CPRD database.

#### Usage

    CPRDAnalysis$delete(sure = FALSE)

#### Returns

the CPRDData root

------------------------------------------------------------------------

### Method `cached()`

compute a query or retrieve a precomputed query

#### Usage

    CPRDAnalysis$cached(queryDf, name, ..., recompute = FALSE)

#### Arguments

- `queryDf`:

  \- a dplyr query dataframe

- `name`:

  \- the analysis local identifier

- `recompute`:

  \- force re-computation of the query

------------------------------------------------------------------------

### Method `cached2()`

compute a query or retrieve a precomputed query, with a build log. The
table is built under a temporary name by one server-side call and
swapped in when complete, so a half-built table is never used. Every
build is recorded in a log table (default `cached2_log`) with the query
fingerprint, the input tables and codelists it was built from, and a
content id. An existing table is reused only if the query, its input
tables and its codelists are unchanged; otherwise it is rebuilt. If an
input table is itself out of date the call stops and names the script to
run first. If another session is building the same table with the same
code the call waits for it. Not covered: code that was edited but not
run; changes to the raw data tables; input tables written without
backquotes in raw SQL. A dbplyr update that rewords the SQL makes the
next call stop and ask for recompute = TRUE. There is no dry-run or
warn-only mode. Options: aurum.cached2.poll_seconds (30),
aurum.cached2.log_table, aurum.cached2.procedure,
aurum.cached2.codesets_table, aurum.cached2.script. Handle mode: with
the table name as the only argument, e.g.
`ohains <- analysis$cached2("ohains")`, an existing table is opened
without building (no other argument is accepted). It stops if the table
does not exist or if the tables or codelists it was built from have
changed, and waits if the table is being built.

#### Usage

    CPRDAnalysis$cached2(
      queryDf,
      name,
      indexes = list(),
      unique_indexes = list(),
      engine = "MyISAM",
      allow_empty = FALSE,
      recompute = FALSE,
      adopt = FALSE
    )

#### Arguments

- `queryDf`:

  \- a dplyr query dataframe, or the analysis local identifier on its
  own (handle mode)

- `name`:

  \- the analysis local identifier

- `indexes`:

  \- columns to index, as in dplyr::compute (a character vector, or a
  list of character vectors for composite indexes)

- `unique_indexes`:

  \- columns to index uniquely, same forms as indexes

- `engine`:

  \- the storage engine of the table

- `allow_empty`:

  \- keep a table with 0 rows (the default is to stop and keep nothing)

- `recompute`:

  \- force re-computation of the query (also replaces a table that has
  no build record)

- `adopt`:

  \- keep an existing table that has no build record (e.g. made by
  cached()) and record it as it is

#### Returns

a lazy dataframe pointing to the table

------------------------------------------------------------------------

### Method [`print()`](https://rdrr.io/r/base/print.html)

Prints the database connection information.

#### Usage

    CPRDAnalysis$print()

#### Returns

nothing.

------------------------------------------------------------------------

### Method `clone()`

The objects of this class are cloneable with this method.

#### Usage

    CPRDAnalysis$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.
