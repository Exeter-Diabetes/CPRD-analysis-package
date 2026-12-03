# Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

## Details

This function sets up a connection to the cprd data databse, and
provides a set of basic functions for manipulating the CPRD

## Public fields

- `.con`:

  \- internal the mySQL connection

- `.profile`:

  \- internal the connection details

- `.dataDb`:

  \- internal the name of the cprd data database

- `.analysisDb`:

  \- internal the name of the cprd analysis database

- `.conventions`:

  \- internal the table naming conventions in the databases

## Methods

### Public methods

- [`AbstractCPRDConnection$new()`](#method-AbstractCPRDConnection-new)

- [`AbstractCPRDConnection$enableAdmin()`](#method-AbstractCPRDConnection-enableAdmin)

- [`AbstractCPRDConnection$namingConventions()`](#method-AbstractCPRDConnection-namingConventions)

- [`AbstractCPRDConnection$execSql()`](#method-AbstractCPRDConnection-execSql)

- [`AbstractCPRDConnection$fetchSql()`](#method-AbstractCPRDConnection-fetchSql)

- [`AbstractCPRDConnection$lazySql()`](#method-AbstractCPRDConnection-lazySql)

- [`AbstractCPRDConnection$appendDf()`](#method-AbstractCPRDConnection-appendDf)

- [`AbstractCPRDConnection$tableExists()`](#method-AbstractCPRDConnection-tableExists)

- [`AbstractCPRDConnection$conv()`](#method-AbstractCPRDConnection-conv)

- [`AbstractCPRDConnection$print()`](#method-AbstractCPRDConnection-print)

- [`AbstractCPRDConnection$clone()`](#method-AbstractCPRDConnection-clone)

------------------------------------------------------------------------

### Method `new()`

Create a new CPRD data table connection.

#### Usage

    AbstractCPRDConnection$new(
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

  an existing thing that inherits from AbstractCPRDConnection if one
  exists.

#### Returns

A new AbstractCPRDConnection object.

------------------------------------------------------------------------

### Method `enableAdmin()`

Internal function to switch to an admin role

#### Usage

    AbstractCPRDConnection$enableAdmin()

------------------------------------------------------------------------

### Method `namingConventions()`

get the set of table names for this database and analysis.

#### Usage

    AbstractCPRDConnection$namingConventions(analysisName = "test")

#### Arguments

- `analysisName`:

  the prefix for the analysis tables

------------------------------------------------------------------------

### Method `execSql()`

Internal function to execute an SQL statement provided in the template
substituting names as appropriate

#### Usage

    AbstractCPRDConnection$execSql(
      template,
      ...,
      analysisName = "test",
      varsList = self$namingConventions(analysisName),
      debug = getOption("cprd.debug", FALSE)
    )

#### Arguments

- `template`:

  an SQL glue template

- `...`:

  additional name=value for the glue substitution

- `analysisName`:

  the name of the analysis in progress if there is one

- `varsList`:

  (optional) all the names of the various configurable tables

- `debug`:

  log the generated SQL

------------------------------------------------------------------------

### Method `fetchSql()`

Internal function to execute an SQL statement and fetch the query result
provided in the template substituting names as appropriate

#### Usage

    AbstractCPRDConnection$fetchSql(
      template,
      ...,
      analysisName = "test",
      varsList = self$namingConventions(analysisName),
      debug = getOption("cprd.debug", FALSE)
    )

#### Arguments

- `template`:

  an SQL glue template

- `...`:

  additional name=value for the glue substitution

- `analysisName`:

  the name of the analysis in progress if there is one

- `varsList`:

  (optional) all the names of the various configurable tables

- `debug`:

  log the generated SQL

------------------------------------------------------------------------

### Method `lazySql()`

Internal function to execute an SQL statement and wrap the query result
in a lazy dataframe from the template substituting names as appropriate

#### Usage

    AbstractCPRDConnection$lazySql(
      template,
      ...,
      analysisName = "test",
      varsList = self$namingConventions(analysisName),
      debug = getOption("cprd.debug", FALSE)
    )

#### Arguments

- `template`:

  an SQL glue template

- `...`:

  additional name=value for the glue substitution

- `analysisName`:

  the name of the analysis in progress if there is one

- `varsList`:

  (optional) all the names of the various configurable tables

- `debug`:

  log the generated SQL

------------------------------------------------------------------------

### Method `appendDf()`

Internal function to append a dataframe to a SQL table

#### Usage

    AbstractCPRDConnection$appendDf(df, table, database = self$.analysisDb)

#### Arguments

- `df`:

  a dataframe

- `table`:

  a table name

- `database`:

  the database

------------------------------------------------------------------------

### Method `tableExists()`

Internal function to check if a table exists

#### Usage

    AbstractCPRDConnection$tableExists(table, database = self$.analysisDb)

#### Arguments

- `table`:

  a table name

- `database`:

  the database

------------------------------------------------------------------------

### Method `conv()`

#### Usage

    AbstractCPRDConnection$conv(name)

------------------------------------------------------------------------

### Method [`print()`](https://rdrr.io/r/base/print.html)

Shutdown the connection to the CPRD data table.

Prints the database connection information.

#### Usage

    AbstractCPRDConnection$print()

#### Returns

nothing.

------------------------------------------------------------------------

### Method `clone()`

The objects of this class are cloneable with this method.

#### Usage

    AbstractCPRDConnection$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.
