# Getting started

## Notes

Server names and addresses (`<dbservername>`, `<dbserver>`,
`<jumphost>`) have been redacted for security reasons - ask KGY or look
at private Github repo <https://github.com/drkgyoung/CPRD_Aurum/R>
package archive and scripts/vignettes/getting-started.Rmd for details

The code on this page needs a connection to the database, so it is shown
but not run here.

## Configuration and environments

Configuration is stored in a private file in the users account on
`<dbservername>` - which by default is named `~/.aurum.yaml`.

The aurum database is connected to via the mysql driver which needs a
bit of configuration, in terms of username, password and server. The
config file also defines the possible CPRD environments you will be
using, e.g. `analysis` or `test-analysis`.

The config file must be similar as follows:

``` yaml
default:
  user: <your cprd database username>
  password: <your cprd database password>
  server: "localhost"
  port: <mysql port>
  sessionConfig:
    SESSION default_storage_engine: "MyISAM"
  
analysis:
  dataDatabase: cprd_data
  analysisDatabase: cprd_analysis
  
test-analysis:
  dataDatabase: cprd_data
  analysisDatabase: cprd_analysis_dev
```

`<mysql port>` is the port the MySQL server listens on (a number, no
quotes).

In general for the `dataDatabase` you will want to use `cprd_data`, as
`cprd_data_dev` is really for testing the load process, and will not
contain a complete data set. For the `analysisDatabase` you may wish to
use `cprd_analysis_dev` while building an analysis and `cprd_analysis`
when you think you have a stable approach and want to run it. In this
example both are defined and can be selected when the connection to CPRD
is made.

#### Different connections

The example above assumes all R analysis is running on `<dbservername>`,
as well as any database queries the R analysis entails. This may or may
not be desirable, depending on what your connection to `<dbservername>`
is like. Over a lower bandwidth connection, e.g. for remotely testing
the analysis over an SSH tunnel you can combine this `~/.aurum.yaml`
config

``` yaml
test-remote:
  dataDatabase: cprd_data
  analysisDatabase: cprd_analysis_dev
  server: 127.0.0.1
  port: <local port>
```

with this SSH configuration (`~/.ssh/config`)

``` console
host <servername>
    HostName <serveraddress>
    User <serverusername>
    Cipher chacha20-poly1305@openssh.com
    ForwardX11 yes
    Compression yes
    LocalForward <local port> 127.0.0.1:<mysql port>

Host *
    ServerAliveInterval 15
    ServerAliveCountMax 4
```

`<local port>` is any free port on your own computer. It must be the
same number in both files. The tunnel is open while you are logged in
with `ssh <servername>`.

If you are using VPN it should be possible to do the same thing with:

``` yaml
test-vpn:
  dataDatabase: cprd_data
  analysisDatabase: cprd_analysis_dev
  server: <dbserver>
  port: <mysql port>
```

#### Session config

Querying the CPRD data may put a lot of load on MySQL. We didn’t get a
lot of info about sensible settings from the people that required us to
use MyISAM. The `sessionConfig` option in the `~/.aurum.yaml` file allow
you to change the memory configuration of MySQL as you are querying it.
Some of the possible options for these are detailed in various
resources:

- <https://www.liquidweb.com/kb/mysql-performance-myisam/>
- <https://dba.stackexchange.com/questions/136349/mysql-performance-tuning-for-myisam>
- <https://dev.mysql.com/doc/refman/5.7/en/repair-table-optimization.html>
- <https://dev.mysql.com/doc/refman/8.0/en/myisam-start.html>

This may need tweaking to optimise query performance.

#### Overriding defaults

``` r


# Sets a global debugging option which makes the library spew out debugging information
options("cprd.debug"=TRUE)

# sets the location of the configuration file (~/.aurum.yaml is the default)
options("cprd.config"="~/.aurum.yaml")

# Sets the environment that you will use for the CPRD connection. This must be one of the configurations defined in the ~/.aurum.yaml file
options("cprd.environment"="test-analysis")
```

### Connecting to the aurum database

To connect to the aurum database you first need to load this library

``` r

here::i_am("vignettes/getting-started.Rmd")
library(tidyverse)

# when stable load the aurum library

# library(aurum)

# for development and testing:

try({
  # clean up previous runs if restarting
  cprd$finalize()
  rm(cprd)
})

devtools::load_all(here::here())
```

Then you need to make the connection

``` r


# Connect using the defaults defined in the options above
# cprd = CPRDData$new()

# connect using explicit options
cprd = CPRDData$new(cprdEnv = "test-remote",cprdConf = "~/.aurum.yaml")
```

The `cprd` object contains a range of options for interacting with the
database. The main point of it though is to lazily access the tables in
the database as a set of `dbplyr` tables

``` r

# list out all the tables:
names(cprd$tables)

# glimpse the contents of one table:
cprd$tables$patient %>% glimpse()


cprd$tables$problem %>% glimpse()
```

### Disconnecting

Best practice is to disconnect from the cprd database. This will be
automatically done when the `cprd` object is removed, but should also
happen if the script terminates. It is possible the `cprd` connection
gets lost when inactive for a long time (although I hope I fixed that).
In any of these cases

``` r

rm(cprd)
```

#### Extensibility and configuration

Not really a getting started topic but all the tables in the CPRD data
are driven by configuration. This is so we can extend the tables when we
get the linked data. This configuration is defined in
[`aurum::dataSql`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/dataSql.md),
and
[`aurum::lookupSql`](https://exeter-diabetes.github.io/CPRD-analysis-package/reference/lookupSql.md).

``` r

c(
  names(aurum::dataSql$tables),
  names(aurum::lookupSql$tables)
)
#>  [1] "consultation"             "drugIssue"               
#>  [3] "observation"              "patient"                 
#>  [5] "practice"                 "problem"                 
#>  [7] "referral"                 "staff"                   
#>  [9] "patidsWithLinkage"        "hesPatient"              
#> [11] "hesHospital"              "hesMaternity"            
#> [13] "hesEpisodes"              "hesDiagnosisEpi"         
#> [15] "hesDiagnosisHosp"         "hesPrimaryDiagHosp"      
#> [17] "hesProceduresEpi"         "hesAcp"                  
#> [19] "hesCcare"                 "patientImd"              
#> [21] "practiceImd"              "onsDeath"                
#> [23] "denominatorData"          "medDict"                 
#> [25] "productDict"              "commonDose"              
#> [27] "consSource"               "drugSubstanceClassLookup"
#> [29] "emisCodeCat"              "gender"                  
#> [31] "jobCat"                   "numUnit"                 
#> [33] "obsType"                  "ohaLookup"               
#> [35] "orgType"                  "parentProbRel"           
#> [37] "patientType"              "probStatus"              
#> [39] "quantUnit"                "refMode"                 
#> [41] "refServiceType"           "refUrgency"              
#> [43] "region"                   "sign"                    
#> [45] "validDateLookup"          "visionToEmisMigrators"   
#> [47] "acpdisp"                  "acploc"                  
#> [49] "acpout"                   "acpplan"                 
#> [51] "acpsour"                  "acpspef"                 
#> [53] "admimeth"                 "admisorc"                
#> [55] "ccadmisorc"               "ccadmitype"              
#> [57] "ccapcrel"                 "ccdisdest"               
#> [59] "ccdisloc"                 "ccdisstat"               
#> [61] "ccsorcloc"                "ccunitfun"               
#> [63] "classpat"                 "disdest"                 
#> [65] "dismeth"                  "epitype"                 
#> [67] "firstreg"                 "gen_ethnicity"           
#> [69] "intmanig"                 "icd10Dict"               
#> [71] "mainspef"                 "nhs_indicator"           
#> [73] "opcs4Dict"                "orgsup"                  
#> [75] "tretspef"                 "trustid"                 
#> [77] "unitbedconfig"            "pod_cod"                 
#> [79] "pod_establishment_type"   "numbaby"                 
#> [81] "neocare"                  "birordr"                 
#> [83] "birstat"                  "biresus"                 
#> [85] "sexbaby"                  "delmeth"                 
#> [87] "delonset"                 "delinten"                
#> [89] "delplac"                  "delchang"                
#> [91] "delprean"                 "delposan"                
#> [93] "delstat"
#names(aurum::codeSetsSql$tables)
#names(aurum::analysisSql$tables)
```

### Next steps

- [`vignette("loading-and-using-codesets")`](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/loading-and-using-codesets.md):
  load code lists and use them in queries.
- [`vignette("setting-up-an-analysis")`](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/setting-up-an-analysis.md):
  make an analysis and store tables with `cached()`.
- [`vignette("building-tables-with-cached2")`](https://exeter-diabetes.github.io/CPRD-analysis-package/articles/building-tables-with-cached2.md):
  store tables with `cached2()`, which checks that a stored table is
  complete and up to date.
