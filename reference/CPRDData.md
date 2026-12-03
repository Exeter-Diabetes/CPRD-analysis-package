# Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

## Details

This function sets up a connection to the cprd data databse, and
provides a set of basic functions for manipulating the CPRD

## Super class

[`aurum::AbstractCPRDConnection`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.md)
-\> `CPRDData`

## Public fields

- `tables`:

  \- the raw database tables

## Methods

### Public methods

- [`CPRDData$new()`](#method-CPRDData-new)

- [`CPRDData$analysis()`](#method-CPRDData-analysis)

- [`CPRDData$codesets()`](#method-CPRDData-codesets)

- [`CPRDData$finalize()`](#method-CPRDData-finalize)

- [`CPRDData$print()`](#method-CPRDData-print)

- [`CPRDData$clone()`](#method-CPRDData-clone)

Inherited methods

- [`aurum::AbstractCPRDConnection$appendDf()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-appendDf)
- [`aurum::AbstractCPRDConnection$conv()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-conv)
- [`aurum::AbstractCPRDConnection$enableAdmin()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-enableAdmin)
- [`aurum::AbstractCPRDConnection$execSql()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-execSql)
- [`aurum::AbstractCPRDConnection$fetchSql()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-fetchSql)
- [`aurum::AbstractCPRDConnection$lazySql()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-lazySql)
- [`aurum::AbstractCPRDConnection$namingConventions()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-namingConventions)
- [`aurum::AbstractCPRDConnection$tableExists()`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.html#method-tableExists)

------------------------------------------------------------------------

### Method `new()`

Create a new CPRD data table connection.

#### Usage

    CPRDData$new(
      cprdEnv = getOption("cprd.environment", default = "test-analysis"),
      cprdConf = getOption("cprd.config", default = "~/.aurum.yaml"),
      cprdConnection = NULL
    )

#### Arguments

- `cprdEnv`:

  a profile for the connection.

- `cprdConf`:

  an absolute path to a .aurum.yaml configuration file.

- `cprdConnection`:

  if a connection has already been established you can supply it here
  and it will be used instead. Anything than inherits from
  AbstractCPRDConnection will work. This is really for internal methods

- `con`:

  an existing mysql connection if one exists.

#### Returns

A new CPRDData object.

------------------------------------------------------------------------

### Method `analysis()`

Create or retrieve a cprd analysis container.

#### Usage

    CPRDData$analysis(name)

#### Arguments

- `name`:

  the name of the analysis - convention dictates this should be a
  lowercase name with underscores instead of spaces.

#### Returns

a cprd analysis container

------------------------------------------------------------------------

### Method `codesets()`

Retrieve the cprd codesets container.

#### Usage

    CPRDData$codesets()

#### Returns

a cprd codesets container

------------------------------------------------------------------------

### Method `finalize()`

Shutdown the connection to the CPRD data table.

#### Usage

    CPRDData$finalize()

#### Returns

nothing.

------------------------------------------------------------------------

### Method [`print()`](https://rdrr.io/r/base/print.html)

Prints the database connection information.

#### Usage

    CPRDData$print()

#### Returns

nothing.

------------------------------------------------------------------------

### Method `clone()`

The objects of this class are cloneable with this method.

#### Usage

    CPRDData$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.
