# Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

Get a handle to the CPRD data databse

## Details

This function sets up a connection to the cprd data databse, and
provides a set of basic functions for manipulating the CPRD

## Super class

[`aurum::AbstractCPRDConnection`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/AbstractCPRDConnection.md)
-\> `CPRDCodeSets`

## Public fields

- `.data`:

  \- internal the pointer to the cprdDatabase

- `codeSets`:

  \- the med code sets table

## Methods

### Public methods

- [`CPRDCodeSets$new()`](#method-CPRDCodeSets-new)

- [`CPRDCodeSets$loadMedCodeSet()`](#method-CPRDCodeSets-loadMedCodeSet)

- [`CPRDCodeSets$loadProdCodeSet()`](#method-CPRDCodeSets-loadProdCodeSet)

- [`CPRDCodeSets$loadICD10CodeSet()`](#method-CPRDCodeSets-loadICD10CodeSet)

- [`CPRDCodeSets$loadOPCS4CodeSet()`](#method-CPRDCodeSets-loadOPCS4CodeSet)

- [`CPRDCodeSets$loadCodeSet()`](#method-CPRDCodeSets-loadCodeSet)

- [`CPRDCodeSets$loadAll()`](#method-CPRDCodeSets-loadAll)

- [`CPRDCodeSets$getCodeSetDetails()`](#method-CPRDCodeSets-getCodeSetDetails)

- [`CPRDCodeSets$getCodeSet()`](#method-CPRDCodeSets-getCodeSet)

- [`CPRDCodeSets$getAllCodeSetVersion()`](#method-CPRDCodeSets-getAllCodeSetVersion)

- [`CPRDCodeSets$listCodeSets()`](#method-CPRDCodeSets-listCodeSets)

- [`CPRDCodeSets$deleteCodeSetVersion()`](#method-CPRDCodeSets-deleteCodeSetVersion)

- [`CPRDCodeSets$deleteCodeSet()`](#method-CPRDCodeSets-deleteCodeSet)

- [`CPRDCodeSets$print()`](#method-CPRDCodeSets-print)

- [`CPRDCodeSets$clone()`](#method-CPRDCodeSets-clone)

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

Get a new CPRD codes sets container.

#### Usage

    CPRDCodeSets$new(cprdData)

#### Arguments

- `cprdData`:

  an existing cprd data container

#### Returns

A new CPRDCodeSets container.

------------------------------------------------------------------------

### Method `loadMedCodeSet()`

load a new medcode set into the CPRD data from an R dataframe.

#### Usage

    CPRDCodeSets$loadMedCodeSet(
      codeSetDf,
      category = NULL,
      name,
      version,
      colname = NULL
    )

#### Arguments

- `codeSetDf`:

  a dataframe with minimally a single column of medcode ids.

- `category`:

  (optional) column containing category code. If set to NULL, all values
  are NULL.

- `name`:

  the name of the codeset

- `version`:

  the version of the codeset

- `colname`:

  (optional) the name of the column containing the medcode. If set to
  NULL defaults to the first column.

#### Returns

A TRUE/FALSE depending on if the code set was successfully loaded.

------------------------------------------------------------------------

### Method `loadProdCodeSet()`

load a new prodcode set into the CPRD data from an R dataframe.

#### Usage

    CPRDCodeSets$loadProdCodeSet(
      codeSetDf,
      category = NULL,
      name,
      version,
      colname = NULL
    )

#### Arguments

- `codeSetDf`:

  a dataframe with minimally a single column of prodcode ids.

- `category`:

  (optional) column containing category code. If set to NULL, all values
  are NULL.

- `name`:

  the name of the codeset

- `version`:

  the version of the codeset

- `colname`:

  (optional) the name of the column containing the prodcode. If set to
  NULL defaults to the first column.

#### Returns

A TRUE/FALSE depending on if the code set was successfully loaded.

------------------------------------------------------------------------

### Method `loadICD10CodeSet()`

load a new ICD10 set into the CPRD data from an R dataframe.

#### Usage

    CPRDCodeSets$loadICD10CodeSet(
      codeSetDf,
      category = NULL,
      name,
      version,
      colname = NULL
    )

#### Arguments

- `codeSetDf`:

  a dataframe with minimally a single column of ICD10 codes.

- `category`:

  (optional) column containing category code. If set to NULL, all values
  are NULL.

- `name`:

  the name of the codeset

- `version`:

  the version of the codeset

- `colname`:

  (optional) the name of the column containing the ICD10 code If set to
  NULL defaults to the first column.

#### Returns

A TRUE/FALSE depending on if the code set was successfully loaded.

------------------------------------------------------------------------

### Method `loadOPCS4CodeSet()`

load a new ICD10 set into the CPRD data from an R dataframe.

#### Usage

    CPRDCodeSets$loadOPCS4CodeSet(
      codeSetDf,
      category = NULL,
      name,
      version,
      colname = NULL
    )

#### Arguments

- `codeSetDf`:

  a dataframe with minimally a single column of ICD10 codes.

- `category`:

  (optional) column containing category code. If set to NULL, all values
  are NULL.

- `name`:

  the name of the codeset

- `version`:

  the version of the codeset

- `colname`:

  (optional) the name of the column containing the ICD10 code If set to
  NULL defaults to the first column.

#### Returns

A TRUE/FALSE depending on if the code set was successfully loaded.

------------------------------------------------------------------------

### Method `loadCodeSet()`

load a new code set into the CPRD data from an R dataframe.

#### Usage

    CPRDCodeSets$loadCodeSet(
      codeSetDf,
      category = NULL,
      name,
      version,
      colname = NULL,
      type
    )

#### Arguments

- `codeSetDf`:

  a dataframe with minimally a single column of medcode ids or prodcode
  ids.

- `category`:

  (optional) column containing category code. If set to NULL defaults to
  the third column.

- `name`:

  the name of the codeset

- `version`:

  the version of the codeset

- `colname`:

  the name of the column containing the medcode or prodcode. If set to
  NULL defaults to the first column.

- `type`:

  the type of the code as the column name it will match on e.g.
  medcodeid, prodcodeid. This can be used for any kind of codeid column

#### Returns

A TRUE/FALSE depending on if the code set was successfully loaded.

------------------------------------------------------------------------

### Method `loadAll()`

load a set of med codes from tab separated text files into the CPRD
database. The names of the codesets will be defined by the filenames.
Files will not be loaded if they have the same hash, name and version as
an existing code set.

#### Usage

    CPRDCodeSets$loadAll(paths, version)

#### Arguments

- `paths`:

  a list of file paths to try and load.

- `version`:

  the version of the codesets that are being loaded

#### Returns

Nothing

------------------------------------------------------------------------

### Method `getCodeSetDetails()`

list the codes, and their descriptions, in a given named version of a
code set. The medcodeid or prodcodeid

#### Usage

    CPRDCodeSets$getCodeSetDetails(name, category = NULL, version = NULL)

#### Arguments

- `name`:

  the code set name

- `version`:

  the code set version

#### Returns

a lazy dataframe containing the codes and their descriptions

------------------------------------------------------------------------

### Method `getCodeSet()`

list the codes only in a named code set.

#### Usage

    CPRDCodeSets$getCodeSet(name, category = NULL, version = NULL)

#### Arguments

- `name`:

  the code set name

- `version`:

  (optional) the code set version, if not sepcified returns the maximium
  code

#### Returns

a lazy dataframe containing the code only

------------------------------------------------------------------------

### Method `getAllCodeSetVersion()`

#### Usage

    CPRDCodeSets$getAllCodeSetVersion(version)

------------------------------------------------------------------------

### Method `listCodeSets()`

list the codes only in a named code set.

#### Usage

    CPRDCodeSets$listCodeSets()

#### Returns

a lazy dataframe containing the code only

------------------------------------------------------------------------

### Method `deleteCodeSetVersion()`

delete a code set version. This will affect all users of the CPRD
database.

#### Usage

    CPRDCodeSets$deleteCodeSetVersion(name, version)

#### Arguments

- `name`:

  the code set name

- `version`:

  the code set version

------------------------------------------------------------------------

### Method `deleteCodeSet()`

delete all versions of a code set. This will affect all users of the
CPRD database.

#### Usage

    CPRDCodeSets$deleteCodeSet(name)

#### Arguments

- `name`:

  the code set name

------------------------------------------------------------------------

### Method [`print()`](https://rdrr.io/r/base/print.html)

Prints the database connection information.

#### Usage

    CPRDCodeSets$print()

#### Returns

nothing.

------------------------------------------------------------------------

### Method `clone()`

The objects of this class are cloneable with this method.

#### Usage

    CPRDCodeSets$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.
