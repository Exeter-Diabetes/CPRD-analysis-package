#' Get a handle to the CPRD data databse
#'
#' This function sets up a connection to the cprd data databse, and provides a set of basic functions for manipulating the CPRD
#' @keywords CPRD
#' @export
CPRDAnalysis = R6::R6Class("CPRDAnalysis", inherit = AbstractCPRDConnection, public=list(

  #' @field .data - internal the pointer to the cprdDatabase
  .data = NULL,

  #' @field .codesets - internal the pointer to the cprdCodeSets
  .codesets = NULL,

  #' @field name - the name of the analysis
  name = NULL,

  #' @field tables - the tables defined for this analysis
  tables = list(),

  #### Constructor ----

  #' @description Create a cprd analysis container.
  #' @param name the name of the analysis - convention dictates this should be a lowercase name with underscores instead of spaces.
  #' @param cprdData an existing cprd data container.
  #' @param cprdCodeSets an existing cprd codesets container.
  #' @return A new CPRDAnalysis object.
  initialize = function(name, cprdData, cprdCodeSets) {
    super$initialize(cprdConnection = cprdData)
    self$name = name
    self$.data = cprdData
    self$.codesets = cprdCodeSets

    # DBI::dbSendStatement(con,"SET ROLE 'role_cprd_admin'") %>% DBI::dbClearResult()
    analysisDb = self$.analysisDb
    self$execSql(paste0("USE ",analysisDb,";"))
    con = self$.con
    self$.conventions = super$namingConventions(name)

    for (tableAlias in names(aurum::analysisSql$tables)) {
      if(!self$tableExists(tableAlias)) {
        message("Initialising table: ",tableAlias," as ",self$.conventions[[tableAlias]])
        self$execSql(aurum::analysisSql$tables[[tableAlias]]$create)
      }
      # data tables
      self$tables[[tableAlias]] = dplyr::tbl(con, dbplyr::in_schema(analysisDb, self$.conventions[[tableAlias]]))
    }

  },

  #' @description Get the table names in use within this analysis.
  #' @param ... not used
  namingConventions = function(...) {
    super$namingConventions(analysisName = self$name)
  },

  #' @description Internal function to execute an SQL statement provided in the template substituting names as appropriate
  #' @param template an SQL glue template
  #' @param ... additional name=value for the glue substitution
  execSql = function(template, ...) {
    super$execSql(template, ..., analysisName = self$name, varsList = self$.conventions)
  },

  #' @description Internal function to execute an SQL statement and fetch the query result provided in the template substituting names as appropriate
  #' @param template an SQL glue template
  #' @param ... additional name=value for the glue substitution
  fetchSql = function(template, ...) {
    super$fetchSql(template, ..., analysisName = self$name, varsList = self$.conventions)
  },

  #' @description Internal function to execute an SQL statement and wrap the query result in a lazy dataframe from the template substituting names as appropriate
  #' @param template an SQL glue template
  #' @param ... additional name=value for the glue substitution
  lazySql = function(template, ...) {
    super$lazySql(template, ..., analysisName = self$name, varsList = self$.conventions)
  },

  #' @description delete this analysis. This will affect all users of the CPRD database.
  #' @return the CPRDData root
  delete = function(sure=FALSE) {
    areYouSure("This will delete all the tables associated with this analysis",{
      for (tableAlias in names(aurum::analysisSql$tables)) {
        if(self$tableExists(tableAlias)) {
          message("dropping table: ",self$.conventions[[tableAlias]])
          self$execSql(aurum::analysisSql$tables[[tableAlias]]$drop)
        }
      }
      # TODO: drop temporary analysis tables
      # list all tables, find those that start with paste0(self$name,"_"), drop them.
    },sure)
    return(self$.data)
  },

  #' @description compute a query or retrieve a precomputed query
  #' @param queryDf - a dplyr query dataframe
  #' @param name - the analysis local identifier
  #' @param recompute - force re-computation of the query
  cached = function(queryDf, name, ..., recompute=FALSE) {
    tmpTableName = paste0(self$name,"_",name)
    id = dbplyr::in_schema(self$.analysisDb, tmpTableName)
    # table exists already
    if(!recompute & self$tableExists(tmpTableName, self$.analysisDb)) {
      message("using pre-existing cached table")
      return(dplyr::tbl(self$.con, id))
    }
    # table exists already but we have to recompute it
    if(recompute & self$tableExists(tmpTableName, self$.analysisDb)) {
      self$execSql(glue::glue_sql("DROP TABLE {tbl};",tbl = id, .con = self$.con))
    }
    # compute table
    # TODO: this assumes the correct database has been selected as default. For some reason (I think a bug in dplyr) if we try and specify
    # the database using in_schema() the resulting query is missing a space between the CREATE TABLE and the table name,
    queryDf %>% dplyr::compute(name=tmpTableName, temporary = FALSE, ...) %>% return()
    
  },
  
  #' @description compute a query or retrieve a precomputed query, with a build log.
  #' The table is built under a temporary name by one server-side call and swapped in when complete, so a half-built table is never used.
  #' Every build is recorded in a log table (default `cached2_log`) with the query fingerprint, the input tables and codelists it was built from, and a content id.
  #' An existing table is reused only if the query, its input tables and its codelists are unchanged; otherwise it is rebuilt.
  #' If an input table is itself out of date the call stops and names the script to run first.
  #' If another session is building the same table with the same code the call waits for it.
  #' Not covered: code that was edited but not run; changes to the raw data tables; input tables written without backquotes in raw SQL.
  #' A dbplyr update that rewords the SQL makes the next call stop and ask for recompute = TRUE.
  #' There is no dry-run or warn-only mode.
  #' Options: aurum.cached2.poll_seconds (30), aurum.cached2.log_table, aurum.cached2.procedure, aurum.cached2.codesets_table, aurum.cached2.script.
  #' Handle mode: with the table name as the only argument, e.g. `ohains <- analysis$cached2("ohains")`, an existing table is opened without building (no other argument is accepted).
  #' It stops if the table does not exist or if the tables or codelists it was built from have changed, and waits if the table is being built.
  #' @param queryDf - a dplyr query dataframe, or the analysis local identifier on its own (handle mode)
  #' @param name - the analysis local identifier
  #' @param indexes - columns to index, as in dplyr::compute (a character vector, or a list of character vectors for composite indexes)
  #' @param unique_indexes - columns to index uniquely, same forms as indexes
  #' @param engine - the storage engine of the table
  #' @param allow_empty - keep a table with 0 rows (the default is to stop and keep nothing)
  #' @param recompute - force re-computation of the query (also replaces a table that has no build record)
  #' @param adopt - keep an existing table that has no build record (e.g. made by cached()) and record it as it is
  #' @return a lazy dataframe pointing to the table
  cached2 = function(queryDf, name, indexes=list(), unique_indexes=list(), engine="MyISAM", allow_empty=FALSE, recompute=FALSE, adopt=FALSE) {
    if (c2_is_handle_call(queryDf, missing(name))) {
      c2_handle_only_name(c(indexes=!missing(indexes), unique_indexes=!missing(unique_indexes), engine=!missing(engine),
                            allow_empty=!missing(allow_empty), recompute=!missing(recompute), adopt=!missing(adopt)))
      return(c2_handle(self$.con, self$.analysisDb, self$name, queryDf))
    }
    c2_cached2(self$.con, self$.analysisDb, self$name, queryDf, name, indexes=indexes, unique_indexes=unique_indexes, engine=engine,
               allow_empty=allow_empty, recompute=recompute, adopt=adopt)
  },


  #' @description
  #' Prints the database connection information.
  #' @return nothing.
  print = function() {
    print(paste0("CPRD Analysis: ",self$name))
    super$print()
  }
))
