# cached2 helpers that need no database; SQL comes from dbplyr, not hand-written strings

db = "test_analysis"
con = dbplyr::simulate_mysql()
lf = function(name, ..., schema = NULL) {
  from = if (is.null(schema)) name else dbplyr::in_schema(schema, name)
  dbplyr::tbl_lazy(data.frame(...), con = con, name = from)
}
render = function(q) as.character(dbplyr::sql_render(q))

obs = lf("mm_obs", patid = 1L, obsdate = "a", medcodeid = "a", testvalue = 1, schema = db)
obs_plain = lf("mm_obs", patid = 1L, obsdate = "a", medcodeid = "a", testvalue = 1)
drugs = lf("mm_drugs", patid = 1L, drug = "a", schema = db)
raw = lf("observation", patid = 1L, medcodeid = "a", schema = "test_data")
codes = lf("code_sets", codeid = "a", category = "a", setname = "a", version = "a", schema = db)

test_that("normalisation collapses whitespace outside string literals", {
  q = obs %>% dplyr::filter(testvalue > 5, medcodeid == "a  b")
  one = c2_normalise_sql(render(q), db)
  spaced = c2_normalise_sql(gsub(" ", "  \n ", render(q), fixed = TRUE), db)
  expect_false(grepl("\\s{2,}|\n", gsub(c2_literal_regex, "", one, perl = TRUE)))
  expect_match(one, "'a  b'", fixed = TRUE)
  # extra whitespace between words gives the same text, different whitespace inside a literal does not
  expect_identical(c2_normalise_sql(gsub(" WHERE ", " \n  WHERE\t", render(q), fixed = TRUE), db), one)
  expect_false(identical(spaced, one))
})

test_that("normalisation strips the analysis database qualifier", {
  q1 = obs %>% dplyr::filter(testvalue > 5) %>% dplyr::select(patid, testvalue)
  q2 = obs_plain %>% dplyr::filter(testvalue > 5) %>% dplyr::select(patid, testvalue)
  expect_match(render(q1), "`test_analysis`.`mm_obs`", fixed = TRUE)
  expect_false(grepl("test_analysis", c2_normalise_sql(render(q1), db), fixed = TRUE))
  expect_identical(c2_normalise_sql(render(q1), db), c2_normalise_sql(render(q2), db))
  # another database keeps its qualifier
  expect_match(c2_normalise_sql(render(raw), db), "`test_data`.`observation`", fixed = TRUE)
})

test_that("temporary table names are replaced by the checksum of their data", {
  t1 = lf("dbplyr_AbC12xYz", patid = 1L, grp = "a")
  t2 = lf("dbplyr_zZ9_Qq01", patid = 1L, grp = "a")
  s1 = render(obs %>% dplyr::inner_join(t1, by = "patid"))
  s2 = render(obs %>% dplyr::inner_join(t2, by = "patid"))
  expect_true("dbplyr_AbC12xYz" %in% c2_tables_in_sql(s1, db))
  n1 = c2_normalise_sql(s1, db, c(dbplyr_AbC12xYz = "123"))
  n2 = c2_normalise_sql(s2, db, c(dbplyr_zZ9_Qq01 = "123"))
  expect_false(grepl("dbplyr_", n1, fixed = TRUE))
  expect_match(n1, "`tmp:123`", fixed = TRUE)
  expect_identical(n1, n2)
  expect_false(identical(n1, c2_normalise_sql(s2, db, c(dbplyr_zZ9_Qq01 = "456"))))
})

test_that("input tables are the tables after FROM or JOIN in the analysis database", {
  expect_identical(c2_tables_in_sql(render(obs), db), "mm_obs")
  expect_identical(c2_tables_in_sql(render(obs_plain), db), "mm_obs")
  joined = obs %>% dplyr::inner_join(drugs, by = "patid") %>% dplyr::left_join(raw, by = "patid")
  expect_setequal(c2_tables_in_sql(render(joined), db), c("mm_obs", "mm_drugs"))
  sub = obs %>% dplyr::group_by(patid) %>% dplyr::summarise(n = dplyr::n()) %>% dplyr::filter(n > 1) %>%
    dplyr::semi_join(drugs %>% dplyr::filter(drug == "x"), by = "patid")
  expect_setequal(c2_tables_in_sql(render(sub), db), c("mm_obs", "mm_drugs"))
  # the codesets table is found here and left out of the inputs by name
  expect_setequal(c2_tables_in_sql(render(obs %>% dplyr::inner_join(codes, by = c("medcodeid" = "codeid"))), db), c("mm_obs", "code_sets"))
})

test_that("a column or string named like a table is not an input", {
  t = lf("mm_obs", patid = 1L, mm_drugs = 1, obsdate = as.Date("2020-01-01"), schema = db)
  q = t %>% dplyr::filter(mm_drugs > 1) %>% dplyr::mutate(label = "from `mm_drugs` join `mm_drugs`", mm_drugs = mm_drugs + 1)
  expect_identical(c2_tables_in_sql(render(q), db), "mm_obs")
  ex = lf("mm_obs", patid = 1L, mm_drugs = as.Date("2020-01-01"), schema = db) %>% dplyr::mutate(yr = dplyr::sql("EXTRACT(year FROM `mm_drugs`)"))
  expect_identical(c2_tables_in_sql(render(ex), db), "mm_obs")
})

test_that("codelist names are among the string literals", {
  q = obs %>% dplyr::inner_join(codes %>% dplyr::filter(setname == "hba1c" & version == max(version, na.rm = TRUE)), by = c("medcodeid" = "codeid")) %>%
    dplyr::filter(obsdate != "it's", medcodeid %in% c("smoking", "hba1c"))
  lits = c2_string_literals(render(q))
  expect_true(all(c("hba1c", "smoking", "it's") %in% lits))
  expect_identical(sum(lits == "hba1c"), 1L)
  expect_identical(c2_string_literals(render(obs)), character(0))
})

test_that("a table name of 64 characters passes and 65 stops", {
  n64 = paste0("mm_", strrep("a", 61))
  expect_identical(nchar(n64), 64L)
  expect_silent(c2_check_name(n64))
  expect_error(c2_check_name(paste0(n64, "a")), "table name too long (65 characters, limit 64): mm_a", fixed = TRUE)
})

test_that("lock name has a fixed length; temporary and old names carry the table name, at most 64", {
  short = c2_names(db, "a")
  long = c2_names(db, paste0("mm_", strrep("a", 61)))
  long2 = c2_names(db, paste0("mm_", strrep("a", 60), "b"))
  expect_identical(nchar(short$lock), nchar(long$lock))
  expect_match(short$lock, "^cached2_[0-9a-f]{32}$")
  expect_match(short$tmp, "^c2tmp_a_[0-9a-f]{8}$")
  expect_identical(nchar(long$tmp), 64L)
  expect_identical(substr(long$tmp, 7, 55), substr(paste0("mm_", strrep("a", 61)), 1, 49))
  expect_false(identical(long$tmp, long2$tmp))   # same first 49 characters, hash keeps them apart
  expect_identical(sub("c2tmp_", "", short$tmp), sub("c2old_", "", short$old))
  expect_identical(sub("c2tmp_", "", long$tmp), sub("c2old_", "", long$old))
  expect_false(identical(short$lock, long$lock))
  expect_identical(c2_names(db, "a"), short)
  # md5 as MySQL MD5() gives it
  expect_identical(c2_md5("abc"), "900150983cd24fb0d6963f7d28e17f72")
})

test_that("index definitions take the forms of dplyr::compute", {
  expect_identical(c2_index_def(), "")
  expect_identical(c2_index_def(c("patid", "obsdate")), "INDEX (`patid`), INDEX (`obsdate`)")
  expect_identical(c2_index_def(list(c("patid", "obsdate")), "patid"), "INDEX (`patid`, `obsdate`), UNIQUE INDEX (`patid`)")
})

test_that("recorded inputs and codelists are compared with the current ones", {
  current = list(id = c(a = "3", b = "7", c = "9"), status = c(a = "done", b = "adopted", c = "done"))
  expect_null(c2_changed_input("a@3,b@7", current))
  expect_identical(c2_changed_input("a@2,b@7", current), list(table = "a", now = "3", was = "2"))
  # recorded unlogged: still unlogged or adopted since is the same, rebuilt is not
  expect_null(c2_changed_input("b@unlogged,z@unlogged", current))
  expect_identical(c2_changed_input("c@unlogged", current)$table, "c")
  expect_null(c2_changed_input("", current))
  expect_identical(c2_changed_input("a@3", list(id = c(a = "3", b = "7"), status = c(a = "done", b = "done")), both = TRUE)$table, "b")
  expect_null(c2_changed_codelist("s=20:11,t=3:5", c(s = "20:11", t = "3:5", u = "1:1")))
  expect_identical(c2_changed_codelist("s=20:11,t=3:5", c(s = "20:12", t = "3:5")), "s")
  expect_identical(c2_changed_codelist("s=20:11", character(0)), "s")
  expect_identical(c2_changed_codelist("", c(s = "1:1"), both = TRUE), "s")
})

test_that("the build id is read from a cached2 table comment only", {
  expect_identical(c2_comment_id("cached2 build 12: 2026-01-01 10:00 by someone, a/b.R"), 12L)
  expect_identical(c2_comment_id("cached2 adopted 5: 2026-01-01 10:00 by someone, a/b.R"), 5L)
  expect_identical(c2_comment_id(""), NA_integer_)
  expect_identical(c2_comment_id("built by hand, cached2 build 3: no"), NA_integer_)
})

test_that("a table matches its log row only through the build id in its comment", {
  done = data.frame(build_id = 12L, status = "done", note = "")
  expect_true(c2_comment_matches("cached2 build 12: 2026-01-01 10:00 by someone, a/b.R", done))
  expect_false(c2_comment_matches("cached2 build 11: 2026-01-01 10:00 by someone, a/b.R", done))
  expect_false(c2_comment_matches("", done))
  # adopted without a comment: matched on the log only, unless another build's comment is there
  adopted = data.frame(build_id = 5L, status = "adopted", note = "comment not set")
  expect_true(c2_comment_matches("", adopted))
  expect_false(c2_comment_matches("cached2 build 4: 2026-01-01 10:00 by someone, a/b.R", adopted))
  expect_false(c2_comment_matches("", data.frame(build_id = 5L, status = "adopted", note = "")))
})

test_that("handle mode is a table name on its own", {
  f = function(queryDf, name) c2_is_handle_call(queryDf, missing(name))
  expect_true(f("ohains"))
  expect_false(f("ohains", "ohains"))
  expect_false(f(obs))
  expect_false(f(obs, "ohains"))
  expect_false(f(c("a", "b")))
  expect_false(f(NA_character_))
  expect_false(f(1))
})

test_that("the script name comes from the option, shortened to fit", {
  old = options(aurum.cached2.script = "cohort\\baseline.R")
  on.exit(options(old))
  expect_identical(c2_script(), "cohort/baseline.R")
  options(aurum.cached2.script = paste0(strrep("d/", 200), "x.R"))
  expect_identical(nchar(c2_script()), 200L)
  expect_match(c2_script(), "x.R$")
})

test_that("handle mode takes no other arguments", {
  none = c(indexes = FALSE, recompute = FALSE, adopt = FALSE)
  expect_silent(c2_handle_only_name(none))
  expect_error(c2_handle_only_name(c(indexes = FALSE, recompute = TRUE, adopt = TRUE)), "takes no other arguments (given: recompute, adopt)", fixed = TRUE)
})

test_that("table names are letters, digits, _, - and $ only; index columns without -", {
  expect_silent(c2_check_name("mm_ohains$1"))
  expect_silent(c2_check_name("mm_2025-03-13_t2d_1stinstance"))
  expect_error(c2_check_name("mm_oha`ins"), "table name can only have letters, digits, _, - and $: mm_oha`ins", fixed = TRUE)
  expect_error(c2_check_name("mm ohains"), "table name can only have")
  expect_error(c2_check_name(""), "table name can only have")
  expect_error(c2_index_def("patid`) x"), "index column name can only have letters, digits, _ and $: patid`) x", fixed = TRUE)
  expect_error(c2_index_def(list(c("patid", "obs date"))), "index column name can only have")
  expect_error(c2_index_def(unique_indexes = "a-b"), "index column name can only have")
})

test_that("a lost connection is told from other errors by the MySQL error number or text", {
  expect_true(c2_lost_message("Lost connection to server during query [2013]"))
  expect_true(c2_lost_message("Server has gone away [2006]"))
  expect_true(c2_lost_message("MySQL server has gone away"))
  expect_false(c2_lost_message("Query execution was interrupted [1317]"))
  expect_false(c2_lost_message("FUNCTION x.no_such_function does not exist [1305]"))
})

# made-up chain: a is built from b, b from c, c from d
chain_state = function(c_inputs = "d@4", d_comment = "cached2 build 4: x", d_content = 4L, b_inputs = "c@3", info_drop = character(0), c_codelists = "") {
  rows = data.frame(table_name = c("a", "b", "c", "d"), build_id = 1:4, status = "done", note = "", script = paste0(c("a", "b", "c", "d"), ".R"),
                    inputs = c("b@2", b_inputs, c_inputs, ""), codelists = c("", "", c_codelists, ""), content_id = c(1L, 2L, 3L, d_content))
  info = data.frame(name = c("a", "b", "c", "d"), comment = c("cached2 build 1: x", "cached2 build 2: x", "cached2 build 3: x", d_comment))
  list(rows = rows, info = info[!(info$name %in% info_drop), ],
       current = list(id = stats::setNames(as.character(rows$content_id), rows$table_name), status = stats::setNames(rows$status, rows$table_name)),
       hashes = c(s = "2:99"))
}

test_that("the whole chain of recorded inputs is checked, inputs first", {
  expect_null(c2_find_stale(chain_state(), "a"))
  # d was rebuilt with other content: c is the table to rebuild, whichever table the call is for
  st = chain_state(d_content = 9L)
  f = c2_find_stale(st, "a")
  expect_equal(f$row$table_name, "c")
  expect_equal(f$path, c("a", "b", "c"))
  expect_equal(f$why, "d changed (now @9, built from @4)")
  expect_equal(c2_find_stale(st, "b", root = "a")$path, c("a", "b", "c"))
  expect_equal(c2_find_stale(st, "c", root = "b")$path, c("b", "c"))
  expect_error(c2_stop_if_stale(st, "a"), "^c is out of date: d changed \\(now @9, built from @4\\)\\.\n  Last made by c\\.R\\. Run that script first\\.\n  Chain: a <- b <- c$")
  expect_error(c2_stop_if_stale(st, "c", root = "b"), "^c is out of date: d changed \\(now @9, built from @4\\)\\.\n  Last made by c\\.R\\. Run that script first\\.$")
  # two tables out of date: the one further down is named
  st = chain_state(d_comment = "", b_inputs = "c@1")
  f = c2_find_stale(st, "a")
  expect_equal(f$row$table_name, "d")
  expect_equal(f$why, "it was replaced outside cached2 (its last build record is build 4)")
  expect_error(c2_stop_if_stale(st, "a"), "Chain: a <- b <- c <- d$")
  # a table of the chain was dropped
  expect_error(c2_stop_if_stale(chain_state(info_drop = "d"), "a"), "^d does not exist\\. Run d\\.R first\\.\n  Chain: a <- b <- c <- d$")
  # a codelist of a table in the chain changed
  expect_equal(c2_find_stale(chain_state(c_codelists = "s=2:11"), "a")$why, "codelist s changed")
  expect_null(c2_find_stale(chain_state(c_codelists = "s=2:99"), "a"))
})

test_that("a loop in the recorded inputs ends, and the target of the call is not checked against itself", {
  st = chain_state(c_inputs = "d@4,a@1")
  expect_null(c2_find_stale(st, "a"))
  st = chain_state(c_inputs = "d@4,a@7")
  expect_equal(c2_find_stale(st, "a")$row$table_name, "c")
  # normal call for a (root): its own record is skipped, the tables built from it are still compared with it
  st = chain_state(c_inputs = "d@4,a@1", d_content = 9L)
  expect_equal(c2_find_stale(st, "b", root = "a")$row$table_name, "c")
})
