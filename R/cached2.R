## Helpers for CPRDAnalysis$cached2(): build log, locks and change detection

c2_env = new.env()

c2_opt = function(name) {
  defaults = list(poll_seconds = 30, log_table = "cached2_log", procedure = "cached2_build_v1", codesets_table = "code_sets", script = NULL)
  getOption(paste0("aurum.cached2.", name), defaults[[name]])
}

c2_say = function(...) message(format(Sys.time(), "%H:%M:%S"), " ", ...)

#### Names, SQL text ----

c2_md5 = function(x) {
  f = tempfile()
  on.exit(unlink(f))
  writeBin(charToRaw(enc2utf8(x)), f)
  unname(tools::md5sum(f))
}

# lock name: fixed length; temporary and old table names: table name (first 49 characters, readable in the process list) + 8 hex, at most 64
c2_names = function(db, table) {
  h = c2_md5(paste0(db, ".", table))
  tail = paste0(substr(table, 1, 49), "_", substr(h, 1, 8))
  list(lock = paste0("cached2_", h), tmp = paste0("c2tmp_", tail), old = paste0("c2old_", tail))
}

c2_check_name = function(fullName) {
  # hyphens allowed: existing dated tables use them (e.g. mm_2025-03-13_...)
  if (!grepl("^[A-Za-z0-9_$-]+$", fullName)) stop("table name can only have letters, digits, _, - and $: ", fullName, call. = FALSE)
  if (nchar(fullName) > 64) stop(sprintf("table name too long (%d characters, limit 64): %s", nchar(fullName), fullName), call. = FALSE)
  invisible(fullName)
}

# same forms as dplyr::compute(): a character vector is one index per column, a list element is one (composite) index
c2_index_list = function(x) lapply(as.list(x), as.character)

c2_index_def = function(indexes = list(), unique_indexes = list()) {
  bad = grep("^[A-Za-z0-9_$]+$", unlist(c(c2_index_list(indexes), c2_index_list(unique_indexes))), value = TRUE, invert = TRUE)
  if (length(bad)) stop("index column name can only have letters, digits, _ and $: ", bad[1], call. = FALSE)
  one = function(x, keyword) vapply(c2_index_list(x), function(cols) paste0(keyword, " (", paste0("`", cols, "`", collapse = ", "), ")"), character(1))
  paste(c(one(indexes, "INDEX"), one(unique_indexes, "UNIQUE INDEX")), collapse = ", ")
}

c2_literal_regex = "'(?:[^'\\\\]|\\\\.|'')*'"

# split into the text outside string literals (odd positions) and the literals themselves
c2_split_literals = function(sql) {
  sql = paste(as.character(sql), collapse = " ")
  m = gregexpr(c2_literal_regex, sql, perl = TRUE)
  list(other = regmatches(sql, m, invert = TRUE)[[1]], literals = regmatches(sql, m)[[1]])
}

c2_string_literals = function(sql) {
  x = c2_split_literals(sql)$literals
  x = substr(x, 2, nchar(x) - 1)
  x = gsub("''", "'", x, fixed = TRUE)
  x = gsub("\\\\(.)", "\\1", x)
  unique(x)
}

# text used for the fingerprint: whitespace collapsed, analysis database qualifier removed,
# session temporary table names replaced by the checksum of their data (temp = c(name = checksum))
c2_normalise_sql = function(sql, db, temp = character(0)) {
  x = c2_split_literals(sql)
  other = gsub("\\s+", " ", x$other)
  other = gsub(paste0("`", db, "`."), "", other, fixed = TRUE)
  for (t in names(temp)) other = gsub(paste0("`", t, "`"), paste0("`tmp:", temp[[t]], "`"), other, fixed = TRUE)
  out = character(length(other) + length(x$literals))
  out[seq(1, by = 2, length.out = length(other))] = other
  out[seq(2, by = 2, length.out = length(x$literals))] = x$literals
  trimws(paste(out, collapse = ""))
}

# backquoted table names after FROM or JOIN, unqualified or qualified by the analysis database
c2_tables_in_sql = function(sql, db) {
  s = paste(c2_split_literals(sql)$other, collapse = "''")
  re = "(?i)\\bEXTRACT\\s*\\(\\s*\\w+\\s+FROM(*SKIP)(*F)|\\b(?:FROM|JOIN)\\s+(?:`[^`]+`\\.)?`[^`]+`"
  refs = regmatches(s, gregexpr(re, s, perl = TRUE))[[1]]
  refs = sub("(?i)^(?:FROM|JOIN)\\s+", "", refs, perl = TRUE)
  qualified = grepl("`.`", refs, fixed = TRUE)
  refs = refs[!qualified | startsWith(refs, paste0("`", db, "`."))]
  unique(gsub("`", "", sub("^`[^`]+`\\.", "", refs)))
}

#### Script name, package versions ----

c2_rel_path = function(path) {
  path = gsub("~+~", " ", gsub("\\\\", "/", path), fixed = TRUE)
  full = tryCatch(normalizePath(path, winslash = "/", mustWork = FALSE), error = function(e) path)
  d = dirname(full)
  repeat {
    if (file.exists(file.path(d, ".git"))) return(sub("^/", "", substring(full, nchar(d) + 1)))
    up = dirname(d)
    if (up == d) break
    d = up
  }
  basename(full)
}

c2_script = function() {
  p = getOption("aurum.cached2.script")
  if (is.null(p)) {
    p = tryCatch(
      if (requireNamespace("rstudioapi", quietly = TRUE) && rstudioapi::isAvailable()) rstudioapi::getSourceEditorContext()$path else NULL,
      error = function(e) NULL)
    if (is.null(p) || !nzchar(p)) {
      a = grep("^--file=", commandArgs(FALSE), value = TRUE)
      p = if (length(a)) sub("^--file=", "", a[1]) else NULL
    }
    if (is.null(p) || !nzchar(p)) return("interactive")
    p = c2_rel_path(p)
  }
  p = gsub("\\\\", "/", p)
  if (nchar(p) > 200) p = paste0("...", substring(p, nchar(p) - 196))
  p
}

c2_packages = function() {
  v = vapply(c("aurum", "dbplyr", "dplyr", "RMariaDB"), function(p) tryCatch(as.character(utils::packageVersion(p)), error = function(e) "?"), character(1))
  paste(names(v), v, collapse = ", ")
}

#### Recorded inputs and codelists ----

# "a@3,b@unlogged" or "s=20:123" -> named character vector
c2_parse = function(x, sep) {
  if (is.null(x) || is.na(x) || !nzchar(x)) return(stats::setNames(character(0), character(0)))
  parts = strsplit(x, ",", fixed = TRUE)[[1]]
  pos = regexpr(sep, parts, fixed = TRUE)
  stats::setNames(substring(parts, pos + 1), substring(parts, 1, pos - 1))
}

# first input whose content differs from what was recorded; current = list(id = c(table = id), status = c(table = status))
# a recorded "@unlogged" matches a table that is still unlogged or has since been adopted
c2_changed_input = function(recorded, current, both = FALSE) {
  rec = c2_parse(recorded, "@")
  tables = if (both) union(names(rec), names(current$id)) else names(rec)
  for (t in tables) {
    was = if (t %in% names(rec)) rec[[t]] else "none"
    now = if (t %in% names(current$id)) current$id[[t]] else "unlogged"
    same = was == now || (was == "unlogged" && identical(unname(current$status[t]), "adopted"))
    if (!same) return(list(table = t, now = now, was = was))
  }
  NULL
}

# first codelist whose content differs from what was recorded; current = c(setname = "count:hash")
c2_changed_codelist = function(recorded, current, both = FALSE) {
  rec = c2_parse(recorded, "=")
  sets = if (both) union(names(rec), names(current)) else names(rec)
  for (s in sets) {
    if (!(s %in% names(rec)) || !(s %in% names(current)) || rec[[s]] != current[[s]]) return(s)
  }
  NULL
}

# build id in a table comment written by cached2, NA if there is none
c2_comment_id = function(comment) {
  m = regmatches(comment, regexec("^cached2 (?:build|adopted) ([0-9]+):", comment, perl = TRUE))[[1]]
  if (length(m) == 2) as.integer(m[2]) else NA_integer_
}

#### Server objects ----

c2_log_ddl = "CREATE TABLE IF NOT EXISTS {LOG} (
  build_id INT AUTO_INCREMENT PRIMARY KEY, token CHAR(32), table_name VARCHAR(64), status VARCHAR(10), built_by VARCHAR(64), conn_id BIGINT,
  script VARCHAR(255), started DATETIME, finished DATETIME, minutes DECIMAL(10,2), n_rows BIGINT, fingerprint CHAR(32), inputs TEXT, codelists TEXT,
  `checksum` BIGINT, columns_hash CHAR(32), content_id INT, packages VARCHAR(255), note TEXT,
  INDEX (table_name, status)) ENGINE=InnoDB COMMENT='cached2 build log'"

# one call does lock -> build under a temporary name -> swap -> log; it returns no result sets
# the log writes are committed inside (RMariaDB sessions run with autocommit off and commit after each statement they send)
c2_procedure_ddl = "CREATE PROCEDURE IF NOT EXISTS {PROC}(IN p_db VARCHAR(64), IN p_table VARCHAR(64), IN p_tmp VARCHAR(64), IN p_old VARCHAR(64),
  IN p_sql LONGTEXT, IN p_index TEXT, IN p_engine VARCHAR(32), IN p_comment TEXT, IN p_token CHAR(32), IN p_script VARCHAR(255),
  IN p_fp CHAR(32), IN p_inputs TEXT, IN p_codelists TEXT, IN p_packages VARCHAR(255), IN p_allow_empty TINYINT, IN p_lock VARCHAR(64))
SQL SECURITY INVOKER
BEGIN
  DECLARE v_id INT DEFAULT NULL;
  DECLARE v_stage INT DEFAULT 0;
  DECLARE v_start DATETIME DEFAULT NOW();
  DECLARE v_user VARCHAR(64) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
  DECLARE v_n BIGINT DEFAULT NULL;
  DECLARE v_exists INT DEFAULT 0;
  DECLARE v_try INT DEFAULT 0;
  DECLARE v_timeout INT DEFAULT 0;
  DECLARE v_msg TEXT;
  DECLARE v_checksum BIGINT DEFAULT NULL;
  DECLARE v_colhash CHAR(32) DEFAULT NULL;
  DECLARE v_content INT DEFAULT NULL;
  DECLARE v_lwt BIGINT DEFAULT @@SESSION.lock_wait_timeout;
  DECLARE v_exp BIGINT DEFAULT @@SESSION.information_schema_stats_expiry;
  DECLARE v_gcl BIGINT DEFAULT @@SESSION.group_concat_max_len;
  -- outside the handled block: a session that does not get the lock touches nothing
  IF COALESCE(GET_LOCK(p_lock, 0), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'cached2: locked';
  END IF;
  build: BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
      GET STACKED DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
      SET SESSION lock_wait_timeout = v_lwt;
      SET SESSION information_schema_stats_expiry = v_exp;
      SET SESSION group_concat_max_len = v_gcl;
      IF v_stage < 2 THEN
        SET @c2_s = CONCAT('DROP TABLE IF EXISTS `', p_db, '`.`', p_tmp, '`');
        PREPARE c2_st FROM @c2_s; EXECUTE c2_st; DEALLOCATE PREPARE c2_st;
        UPDATE {LOG} SET status = 'failed', finished = NOW(), minutes = ROUND(TIMESTAMPDIFF(SECOND, v_start, NOW()) / 60, 2), note = v_msg
          WHERE build_id = v_id;
      ELSE
        -- the target is already the new table
        UPDATE {LOG} SET status = 'done', finished = NOW(), minutes = ROUND(TIMESTAMPDIFF(SECOND, v_start, NOW()) / 60, 2), n_rows = v_n,
          content_id = v_id, note = v_msg WHERE build_id = v_id;
      END IF;
      COMMIT;
      DO RELEASE_LOCK(p_lock);
      RESIGNAL;
    END;
    -- we hold the lock, so a row still 'building' belongs to a session that is gone; same for leftover tables
    UPDATE {LOG} SET status = 'abandoned', finished = NOW(), note = 'session ended before the build finished'
      WHERE table_name = p_table AND status = 'building';
    SET @c2_s = CONCAT('DROP TABLE IF EXISTS `', p_db, '`.`', p_tmp, '`, `', p_db, '`.`', p_old, '`');
    PREPARE c2_st FROM @c2_s; EXECUTE c2_st; DEALLOCATE PREPARE c2_st;
    INSERT INTO {LOG} (token, table_name, status, built_by, conn_id, script, started, fingerprint, inputs, codelists, packages)
      VALUES (p_token, p_table, 'building', v_user, CONNECTION_ID(), p_script, v_start, p_fp, p_inputs, p_codelists, p_packages);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SET @c2_s = CONCAT('CREATE TABLE `', p_db, '`.`', p_tmp, '` ', IF(p_index = '', '', CONCAT('(', p_index, ') ')), 'ENGINE=', p_engine,
      ' CHECKSUM=1 COMMENT=', QUOTE(CONCAT('cached2 build ', v_id, ': ', DATE_FORMAT(v_start, '%Y-%m-%d %H:%i'), ' by ', v_user, ', ', p_comment)),
      ' AS ', p_sql);
    PREPARE c2_st FROM @c2_s; EXECUTE c2_st; SET v_n = ROW_COUNT(); DEALLOCATE PREPARE c2_st;
    SET v_stage = 1;
    IF v_n = 0 AND p_allow_empty = 0 THEN
      SET @c2_s = CONCAT('DROP TABLE IF EXISTS `', p_db, '`.`', p_tmp, '`');
      PREPARE c2_st FROM @c2_s; EXECUTE c2_st; DEALLOCATE PREPARE c2_st;
      UPDATE {LOG} SET status = 'failed', finished = NOW(), minutes = ROUND(TIMESTAMPDIFF(SECOND, v_start, NOW()) / 60, 2), n_rows = 0,
        note = '0 rows, not kept' WHERE build_id = v_id;
      COMMIT;
      DO RELEASE_LOCK(p_lock);
      LEAVE build;
    END IF;
    -- swap; readers of the target make the rename wait, so retry on lock wait timeout (120 x 30 s)
    SET v_exists = (SELECT COUNT(*) FROM information_schema.TABLES WHERE table_schema = p_db AND table_name = p_table);
    SET @c2_s = IF(v_exists > 0,
      CONCAT('RENAME TABLE `', p_db, '`.`', p_table, '` TO `', p_db, '`.`', p_old, '`, `', p_db, '`.`', p_tmp, '` TO `', p_db, '`.`', p_table, '`'),
      CONCAT('RENAME TABLE `', p_db, '`.`', p_tmp, '` TO `', p_db, '`.`', p_table, '`'));
    SET SESSION lock_wait_timeout = 30;
    PREPARE c2_st FROM @c2_s;
    swap: LOOP
      SET v_timeout = 0;
      BEGIN
        DECLARE CONTINUE HANDLER FOR 1205 SET v_timeout = 1;
        EXECUTE c2_st;
      END;
      IF v_timeout = 0 THEN LEAVE swap; END IF;
      SET v_try = v_try + 1;
      IF v_try >= 120 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'cached2: could not swap the new table in (the existing table was in use for an hour)';
      END IF;
    END LOOP;
    DEALLOCATE PREPARE c2_st;
    SET v_stage = 2;
    SET SESSION lock_wait_timeout = v_lwt;
    IF v_exists > 0 THEN
      SET @c2_s = CONCAT('DROP TABLE IF EXISTS `', p_db, '`.`', p_old, '`');
      PREPARE c2_st FROM @c2_s; EXECUTE c2_st; DEALLOCATE PREPARE c2_st;
    END IF;
    -- content: live checksum (NULL for engines without one) and column definitions
    SET SESSION information_schema_stats_expiry = 0;
    SET v_checksum = (SELECT `CHECKSUM` FROM information_schema.TABLES WHERE table_schema = p_db AND table_name = p_table);
    SET SESSION information_schema_stats_expiry = v_exp;
    SET SESSION group_concat_max_len = 1000000;
    SET v_colhash = (SELECT MD5(GROUP_CONCAT(column_name, ' ', column_type ORDER BY ordinal_position))
      FROM information_schema.COLUMNS WHERE table_schema = p_db AND table_name = p_table);
    SET SESSION group_concat_max_len = v_gcl;
    IF v_checksum IS NOT NULL THEN
      SET v_content = (SELECT content_id FROM {LOG} WHERE table_name = p_table AND status = 'done' AND build_id < v_id
        AND `checksum` = v_checksum AND columns_hash = v_colhash ORDER BY build_id DESC LIMIT 1);
    END IF;
    UPDATE {LOG} SET status = 'done', finished = NOW(), minutes = ROUND(TIMESTAMPDIFF(SECOND, v_start, NOW()) / 60, 2), n_rows = v_n,
      `checksum` = v_checksum, columns_hash = v_colhash, content_id = COALESCE(v_content, v_id) WHERE build_id = v_id;
    COMMIT;
    DO RELEASE_LOCK(p_lock);
  END build;
END"

c2_q = function(con, sql, params = NULL) DBI::dbGetQuery(con, sql, params = params)

c2_in = function(con, x) paste(DBI::dbQuoteString(con, x), collapse = ", ")

# names of the log, procedure and codesets table; creates the log and the procedure on first use
c2_objects = function(con, db) {
  o = list(log_name = c2_opt("log_table"), proc_name = c2_opt("procedure"), codesets_name = c2_opt("codesets_table"))
  o$log = sprintf("`%s`.`%s`", db, o$log_name)
  o$proc = sprintf("`%s`.`%s`", db, o$proc_name)
  o$codesets = sprintf("`%s`.`%s`", db, o$codesets_name)
  key = paste(db, o$log_name, o$proc_name)
  if (!is.null(c2_env[[key]])) return(o)
  has_log = nrow(c2_q(con, "SELECT 1 FROM information_schema.TABLES WHERE table_schema = ? AND table_name = ?", list(db, o$log_name))) > 0
  if (!has_log) tryCatch(
    DBI::dbExecute(con, gsub("{LOG}", o$log, c2_log_ddl, fixed = TRUE)),
    error = function(e) stop(sprintf("cannot create the cached2 log table %s (needs the CREATE right on %s): %s", o$log, db, conditionMessage(e)), call. = FALSE))
  has_proc = nrow(c2_q(con, "SELECT 1 FROM information_schema.ROUTINES WHERE routine_schema = ? AND routine_name = ? AND routine_type = 'PROCEDURE'", list(db, o$proc_name))) > 0
  if (!has_proc) tryCatch(
    DBI::dbExecute(con, gsub("{PROC}", o$proc, gsub("{LOG}", o$log, c2_procedure_ddl, fixed = TRUE), fixed = TRUE)),
    error = function(e) stop(sprintf("cannot create the cached2 procedure %s (needs the CREATE ROUTINE right on %s): %s", o$proc, db, conditionMessage(e)), call. = FALSE))
  c2_env[[key]] = TRUE
  o
}

# this session: connection id, user, and who holds the lock (NA if free)
c2_session = function(con, lock) {
  c2_q(con, "SELECT CAST(CONNECTION_ID() AS CHAR) id, SUBSTRING_INDEX(USER(), '@', 1) user, CAST(IS_USED_LOCK(?) AS CHAR) holder", list(lock))
}

# named locks are counted per session: release until none of ours is left
c2_release = function(con, lock) {
  tryCatch(
    repeat {
      r = c2_q(con, "SELECT CAST(RELEASE_LOCK(?) AS CHAR) r", list(lock))$r
      if (is.na(r) || r != "1") break
    },
    error = function(e) NULL)
  invisible(NULL)
}

# name, engine, comment and who holds the build lock of each table that exists (one query)
c2_table_info = function(con, db, tables) {
  c2_q(con, sprintf("SELECT table_name AS name, engine AS engine, table_comment AS comment,
                     CAST(IS_USED_LOCK(CONCAT('cached2_', MD5(CONCAT(table_schema, '.', table_name)))) AS CHAR) AS locked
                     FROM information_schema.TABLES WHERE table_schema = ? AND table_name IN (%s)", c2_in(con, tables)), list(db))
}

# the table comment carries the build id of its log row (an adopted table whose comment could not be set is matched on the log only)
c2_comment_matches = function(comment, row) {
  identical(c2_comment_id(comment), row$build_id) || (row$status == "adopted" && row$note == "comment not set" && is.na(c2_comment_id(comment)))
}

# session temporary tables: can be read but are not in information_schema; value = checksum of the data
c2_temp_checksums = function(con, tables) {
  out = character(0)
  for (t in tables) {
    chk = tryCatch(suppressWarnings(c2_q(con, sprintf("CHECKSUM TABLE `%s` EXTENDED", t))), error = function(e) NULL)
    if (!is.null(chk) && nrow(chk) == 1 && !is.na(chk[[2]])) out[t] = as.character(chk[[2]])
  }
  out
}

c2_log_columns = "l.build_id, l.table_name, l.status, l.built_by, CAST(l.conn_id AS CHAR) conn_id, COALESCE(l.script, '') script, l.fingerprint,
  COALESCE(l.inputs, '') inputs, COALESCE(l.codelists, '') codelists, l.content_id, COALESCE(l.packages, '') packages, COALESCE(l.note, '') note,
  CAST(l.n_rows AS CHAR) n_rows, CAST(l.minutes AS CHAR) minutes, DATE_FORMAT(l.started, '%H:%i') started_hm,
  DATE_FORMAT(COALESCE(l.finished, l.started), '%Y-%m-%d %H:%i') finished"

# latest 'done' or 'adopted' row of each table
c2_latest_rows = function(con, o, tables) {
  c2_q(con, sprintf("SELECT %s FROM %s l JOIN (SELECT MAX(build_id) m FROM %s WHERE status IN ('done', 'adopted') AND table_name IN (%s) GROUP BY table_name) x ON l.build_id = x.m",
                        c2_log_columns, o$log, o$log, c2_in(con, tables)))
}

c2_building_row = function(con, o, table) {
  c2_q(con, sprintf("SELECT %s FROM %s l WHERE l.table_name = ? AND l.status = 'building' ORDER BY l.build_id DESC LIMIT 1", c2_log_columns, o$log), list(table))
}

c2_token_row = function(con, o, table, token) {
  c2_q(con, sprintf("SELECT %s FROM %s l WHERE l.table_name = ? AND l.token = ?", c2_log_columns, o$log), list(table, token))
}

# setname -> "count:hash" over all versions of the set
c2_codelist_hashes = function(con, o, sets) {
  r = c2_q(con, sprintf("SELECT setname, CAST(COUNT(*) AS CHAR) n, CAST(BIT_XOR(CONV(LEFT(MD5(CONCAT_WS('|', codeid, COALESCE(category, ''), version)), 16), 16, 10)) AS CHAR) h
                         FROM %s WHERE setname IN (%s) GROUP BY setname", o$codesets, c2_in(con, sets)))
  stats::setNames(paste0(r$n, ":", r$h), r$setname)
}

#### Steps ----

# the tables in `tables` and every table they were built from, level by level through the recorded inputs (stop_at: not followed)
c2_chain = function(con, db, o, tables, stop_at = character(0)) {
  info = NULL
  rows = NULL
  seen = character(0)
  todo = unique(tables)
  while (length(todo)) {
    seen = c(seen, todo)
    info = rbind(info, c2_table_info(con, db, todo))
    r = c2_latest_rows(con, o, todo)
    rows = rbind(rows, r)
    r = r[!(r$table_name %in% stop_at), , drop = FALSE]
    todo = setdiff(unique(unlist(lapply(r$inputs, function(x) names(c2_parse(x, "@"))))), seen)
  }
  list(info = info, rows = rows,
       current = list(id = stats::setNames(as.character(rows$content_id), rows$table_name), status = stats::setNames(rows$status, rows$table_name)))
}

c2_recorded_sets = function(codelists) unique(unlist(lapply(codelists, function(x) names(c2_parse(x, "=")))))

# current fingerprint parts that depend on the server: inputs with their content ids, codelist hashes, log rows
c2_state = function(con, db, o, fullName, sql, refs) {
  first = c2_table_info(con, db, unique(c(fullName, refs)))
  # a query that reads its own target does not have it as an input
  inputs = sort(setdiff(intersect(refs, first$name), c(o$codesets_name, o$log_name, fullName)))
  ch = c2_chain(con, db, o, unique(c(fullName, inputs)), stop_at = fullName)
  rows = ch$rows
  current = ch$current
  input_rows = rows[rows$table_name %in% inputs, , drop = FALSE]
  own = list(id = stats::setNames(vapply(inputs, function(t) if (t %in% names(current$id)) current$id[[t]] else "unlogged", character(1)), inputs),
             status = current$status)
  literals = if (o$codesets_name %in% refs) c2_string_literals(sql) else character(0)
  sets = unique(c(literals, c2_recorded_sets(rows$codelists[rows$table_name != fullName])))
  hashes = if (length(sets)) c2_codelist_hashes(con, o, sets) else character(0)
  own_sets = hashes[sort(intersect(names(hashes), literals))]
  list(info = ch$info, inputs = inputs, rows = rows, input_rows = input_rows, current = current, own = own, hashes = hashes, own_sets = own_sets,
       inputs_text = if (length(inputs)) paste0(inputs, "@", own$id[inputs], collapse = ",") else "",
       codelists_text = if (length(own_sets)) paste0(names(own_sets), "=", own_sets, collapse = ",") else "")
}

# why the table of log row r is out of date, NULL if it is not: dropped or replaced outside cached2,
# or built from tables or codelists that have changed since
c2_stale_reason = function(r, st) {
  comment = st$info$comment[st$info$name == r$table_name]
  if (!length(comment)) return("missing")
  if (!c2_comment_matches(comment, r)) return(sprintf("it was replaced outside cached2 (its last build record is build %s)", r$build_id))
  d = c2_changed_input(r$inputs, st$current)
  if (!is.null(d)) return(sprintf("%s changed (now @%s, built from @%s)", d$table, d$now, d$was))
  s = c2_changed_codelist(r$codelists, st$hashes)
  if (!is.null(s)) return(sprintf("codelist %s changed", s))
  NULL
}

# walks the whole chain below `start` through the recorded inputs, inputs before the tables built from them:
# the table found is out of date and none of the tables it was built from is. path = root, ..., that table
c2_find_stale = function(st, start, root = character(0)) {
  seen = root
  visit = function(t, path) {
    if (t %in% seen) return(NULL)
    seen <<- c(seen, t)
    r = st$rows[st$rows$table_name == t, , drop = FALSE]
    if (nrow(r) != 1) return(NULL)
    path = c(path, t)
    for (i in names(c2_parse(r$inputs, "@"))) {
      f = visit(i, path)
      if (!is.null(f)) return(f)
    }
    why = c2_stale_reason(r, st)
    if (is.null(why)) NULL else list(row = r, why = why, path = path)
  }
  for (t in start) {
    f = visit(t, root)
    if (!is.null(f)) return(f)
  }
  NULL
}

c2_stop_if_stale = function(st, start, root = character(0)) {
  f = c2_find_stale(st, start, root)
  if (is.null(f)) return(invisible(NULL))
  chain = if (length(f$path) > 2) paste0("\n  Chain: ", paste(f$path, collapse = " <- ")) else ""
  if (f$why == "missing")
    stop(sprintf("%s does not exist. Run %s first.%s", f$row$table_name, if (nzchar(f$row$script)) f$row$script else "the script that makes it", chain), call. = FALSE)
  stop(sprintf("%s is out of date: %s.\n  Last made by %s. Run that script first.%s", f$row$table_name, f$why, f$row$script, chain), call. = FALSE)
}

# an input is being built by another session: wait for it (the caller then starts again from the top)
c2_wait_for_input = function(con, o, db, table) {
  lock = c2_names(db, table)$lock
  checks = 0
  repeat {
    holder = c2_session(con, lock)$holder
    if (is.na(holder)) return(invisible(NULL))
    b = c2_building_row(con, o, table)
    if (nrow(b) == 1 && identical(b$conn_id, holder)) break
    checks = checks + 1
    if (checks >= 3) stop(sprintf("%s is locked by connection %s with no build record; check with the team or KILL %s.", table, holder, holder), call. = FALSE)
    Sys.sleep(2)
  }
  c2_say("waiting: input ", table, " is being built by ", b$built_by, " since ", b$started_hm)
  repeat {
    Sys.sleep(c2_opt("poll_seconds"))
    if (!identical(c2_session(con, lock)$holder, b$conn_id)) break
  }
  invisible(NULL)
}

# the build lock was not given although no other session was seen holding it: try again a few times, then stop
c2_no_lock = function(tries, fullName) {
  tries = tries + 1
  if (tries >= 5) stop(sprintf("%s: could not get the build lock (%d tries) although no other session is seen holding it; check with the team.", fullName, tries), call. = FALSE)
  Sys.sleep(1)
  tries
}

# another session holds the lock: wait if it is building the same thing, stop otherwise
c2_wait_or_stop = function(con, o, lock, fullName, fingerprint, st) {
  checks = 0
  repeat {
    b = c2_building_row(con, o, fullName)
    holder = c2_session(con, lock)$holder
    if (is.na(holder)) return(invisible(NULL))
    if (nrow(b) == 1 && identical(b$conn_id, holder)) break
    checks = checks + 1
    if (checks >= 3) stop(sprintf("%s is locked by connection %s with no build record; check with the team or KILL %s.", fullName, holder, holder), call. = FALSE)
    Sys.sleep(2)
  }
  if (b$fingerprint != fingerprint || b$inputs != st$inputs_text || b$codelists != st$codelists_text)
    stop(sprintf("%s is being built by %s since %s with different code (their script: %s).\n  Wait for it to finish and rerun (your version will then rebuild it), or check with %s.",
                 fullName, b$built_by, b$started_hm, b$script, b$built_by), call. = FALSE)
  waiting = sprintf("waiting: %s is being built by %s since %s (same code; to cancel: KILL %s)", fullName, b$built_by, b$started_hm, b$conn_id)
  c2_say(waiting)
  t0 = Sys.time()
  last = t0
  repeat {
    Sys.sleep(c2_opt("poll_seconds"))
    if (!identical(c2_session(con, lock)$holder, b$conn_id)) break
    if (as.numeric(difftime(Sys.time(), last, units = "mins")) >= 10) {
      c2_say(waiting, ", ", round(as.numeric(difftime(Sys.time(), t0, units = "mins"))), " min waited")
      last = Sys.time()
    }
  }
  invisible(NULL)
}

# keep an existing table that has no build record; NULL if another session holds the lock
c2_adopt = function(con, db, o, nm, fullName, tinfo, indexes, unique_indexes, engine, fingerprint, st, script, packages) {
  if (!identical(c2_q(con, "SELECT CAST(GET_LOCK(?, 0) AS CHAR) g", list(nm$lock))$g, "1")) return(NULL)
  on.exit(c2_release(con, nm$lock))
  have = c2_q(con, "SELECT index_name AS name, non_unique AS non_unique, GROUP_CONCAT(column_name ORDER BY seq_in_index) AS cols
                    FROM information_schema.STATISTICS WHERE table_schema = ? AND table_name = ? GROUP BY index_name, non_unique", list(db, fullName))
  have$cols = tolower(have$cols)
  key = function(cols) tolower(paste(cols, collapse = ","))
  missing = c(
    unlist(lapply(c2_index_list(indexes), function(cols) if (!(key(cols) %in% have$cols)) sprintf("no index on (%s)", paste(cols, collapse = ", ")))),
    unlist(lapply(c2_index_list(unique_indexes), function(cols) if (!(key(cols) %in% have$cols[as.numeric(have$non_unique) == 0])) sprintf("no unique index on (%s)", paste(cols, collapse = ", ")))))
  if (tolower(tinfo$engine) != tolower(engine)) missing = c(missing, sprintf("engine is %s, not %s", tinfo$engine, engine))
  if (length(missing)) stop(sprintf("%s cannot be adopted: %s.", fullName, paste(missing, collapse = "; ")), call. = FALSE)
  # exact row count where it costs nothing (MyISAM keeps it); not counted for other engines
  n = NA_character_
  if (tolower(tinfo$engine) == "myisam") n = c2_q(con, sprintf("SELECT CAST(COUNT(*) AS CHAR) n FROM `%s`.`%s`", db, fullName))$n
  token = c2_md5(paste(fullName, Sys.time(), Sys.getpid(), stats::runif(1)))
  DBI::dbExecute(con, sprintf("INSERT INTO %s (token, table_name, status, built_by, conn_id, script, started, finished, n_rows, fingerprint, inputs, codelists, packages)
                               VALUES (?, ?, 'adopted', SUBSTRING_INDEX(USER(), '@', 1), CONNECTION_ID(), ?, NOW(), NOW(), ?, ?, ?, ?, ?)", o$log),
                 params = list(token, fullName, script, n, fingerprint,
                               st$inputs_text, st$codelists_text, packages))
  DBI::dbExecute(con, sprintf("UPDATE %s SET content_id = build_id WHERE table_name = ? AND token = ?", o$log), params = list(fullName, token))
  r = c2_token_row(con, o, fullName, token)
  comment = sprintf("cached2 adopted %s: %s by %s, %s", r$build_id, r$finished, r$built_by, script)
  # metadata-only change; if the engine would copy the table, leave the comment and match on the log only
  tryCatch(
    DBI::dbExecute(con, sprintf("ALTER TABLE `%s`.`%s` COMMENT = %s, ALGORITHM=INPLACE", db, fullName, DBI::dbQuoteString(con, comment))),
    error = function(e) DBI::dbExecute(con, sprintf("UPDATE %s SET note = 'comment not set' WHERE build_id = ?", o$log), params = list(r$build_id)))
  r
}

# after a failed CALL: if this session still holds the lock the procedure did not tidy up (e.g. KILL QUERY), so do it here
c2_after_error = function(con, db, o, nm, fullName, token, msg) {
  tryCatch({
    DBI::dbExecute(con, "SET SESSION lock_wait_timeout = DEFAULT")
    s = c2_session(con, nm$lock)
    if (!is.na(s$holder) && s$holder == s$id) {
      r = c2_token_row(con, o, fullName, token)
      if (nrow(r) == 1 && r$status == "building") {
        DBI::dbExecute(con, sprintf("DROP TABLE IF EXISTS `%s`.`%s`", db, nm$tmp))
        tinfo = c2_table_info(con, db, fullName)
        swapped = nrow(tinfo) == 1 && identical(c2_comment_id(tinfo$comment), r$build_id)
        DBI::dbExecute(con, sprintf("UPDATE %s SET status = ?, finished = NOW(), content_id = ?, note = ? WHERE build_id = ?", o$log),
                       params = list(if (swapped) "done" else "failed", if (swapped) r$build_id else NA_integer_,
                                     paste0(msg, " (recorded by the R session)"), r$build_id))
      }
    }
  }, error = function(e) NULL)
  invisible(NULL)
}

# MySQL errors 2006 and 2013
c2_lost_message = function(msg) grepl("\\[20(06|13)\\]|Lost connection|gone away", msg)

c2_lost = function(con, msg) {
  c2_lost_message(msg) || !DBI::dbIsValid(con) || inherits(try(DBI::dbGetQuery(con, "SELECT 1"), silent = TRUE), "try-error")
}

# "ok", or "locked" when another session got the lock first
c2_call = function(con, db, o, nm, fullName, sql, index_def, engine, script, token, fingerprint, st, packages, allow_empty) {
  tryCatch({
    DBI::dbExecute(con, sprintf("CALL %s(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", o$proc),
                   params = list(db, fullName, nm$tmp, nm$old, sql, index_def, engine, script, token, script, fingerprint,
                                 st$inputs_text, st$codelists_text,
                                 packages, as.integer(allow_empty), nm$lock))
    "ok"
  }, error = function(e) {
    msg = conditionMessage(e)
    if (grepl("cached2: locked", msg, fixed = TRUE)) return("locked")
    if (c2_lost(con, msg))
      stop(sprintf("%s: connection lost; the build may still be running on the server. Reconnect and rerun to wait for it.", fullName), call. = FALSE)
    c2_after_error(con, db, o, nm, fullName, token, msg)
    # the error came after the swap: the table is the new one
    r = tryCatch(c2_token_row(con, o, fullName, token), error = function(e) NULL)
    if (!is.null(r) && nrow(r) == 1 && r$status == "done") {
      warning(sprintf("built %s, but: %s", fullName, msg), call. = FALSE)
      return("ok")
    }
    stop(sprintf("%s was not built: %s", fullName, msg), call. = FALSE)
  }, finally = c2_release(con, nm$lock))
}

#### Main ----

c2_cached2 = function(con, db, analysisName, queryDf, name, indexes = list(), unique_indexes = list(), engine = "MyISAM",
                      allow_empty = FALSE, recompute = FALSE, adopt = FALSE) {
  fullName = paste0(analysisName, "_", name)
  c2_check_name(fullName)
  if (!grepl("^[A-Za-z0-9_]+$", engine)) stop("engine is not a storage engine name: ", engine, call. = FALSE)
  out = function() dplyr::tbl(con, dbplyr::in_schema(db, fullName))
  o = c2_objects(con, db)
  nm = c2_names(db, fullName)
  sql = paste(as.character(dbplyr::sql_render(queryDf)), collapse = "\n")
  index_def = c2_index_def(indexes, unique_indexes)
  script = c2_script()
  packages = c2_packages()
  refs = c2_tables_in_sql(sql, db)
  temp = c2_temp_checksums(con, setdiff(refs, c2_table_info(con, db, unique(c(fullName, refs)))$name))
  fingerprint = c2_md5(paste(c2_normalise_sql(sql, db, temp), index_def, engine, sep = "\n"))

  said = FALSE
  tries = 0
  repeat {
    st = c2_state(con, db, o, fullName, sql, refs)

    # an input is being built: wait, then look again
    busy = st$info$name[st$info$name %in% st$inputs & !is.na(st$info$locked)]
    if (length(busy)) {
      c2_wait_for_input(con, o, db, busy[1])
      next
    }
    c2_stop_if_stale(st, st$inputs, fullName)

    # someone else is building it
    me = c2_session(con, nm$lock)
    if (!is.na(me$holder) && me$holder != me$id) {
      c2_wait_or_stop(con, o, nm$lock, fullName, fingerprint, st)
      tries = 0
      next
    }

    # existing table
    tinfo = st$info[st$info$name == fullName, , drop = FALSE]
    row = st$rows[st$rows$table_name == fullName, , drop = FALSE]
    if (nrow(tinfo) == 1) {
      logged = nrow(row) == 1 && c2_comment_matches(tinfo$comment, row)
      if (logged) {
        d = c2_changed_input(row$inputs, st$own, both = TRUE)
        s = c2_changed_codelist(row$codelists, st$own_sets, both = TRUE)
        if (recompute) {
          c2_say("rebuilding ", fullName, " (recompute requested)")
        } else if (row$fingerprint == fingerprint && is.null(d) && is.null(s)) {
          # still the table of that build record?
          now = c2_table_info(con, db, fullName)
          if (nrow(now) != 1 || !c2_comment_matches(now$comment, row)) next
          c2_say("using existing ", fullName, " (build ", row$build_id, ", ", row$finished, ", up to date)")
          return(out())
        } else if (row$fingerprint == fingerprint) {
          c2_say("out of date: ", fullName, " (", if (!is.null(d)) paste0("input ", d$table, " changed") else paste0("codelist ", s, " changed"), ")")
        } else if (row$built_by == me$user && row$packages == packages) {
          c2_say("out of date: ", fullName, " (code changed)")
        } else {
          dbplyr_version = regmatches(row$packages, regexpr("dbplyr [^,]+", row$packages))
          stop(sprintf("%s was last built by %s on %s (%s, %s) from different code.\n  If you mean to replace it, rerun with recompute = TRUE.",
                       fullName, row$built_by, row$finished, row$script, if (length(dbplyr_version)) dbplyr_version else "dbplyr ?"), call. = FALSE)
        }
      } else if (recompute) {
        c2_say("rebuilding ", fullName, " (recompute requested; no build record)")
      } else {
        if (!adopt) stop(sprintf("%s exists but has no cached2 build record (made by cached() or replaced by hand).\n  Drop it or rerun with recompute = TRUE to rebuild, or rerun with adopt = TRUE to keep it.", fullName), call. = FALSE)
        if (is.null(c2_adopt(con, db, o, nm, fullName, tinfo, indexes, unique_indexes, engine, fingerprint, st, script, packages))) {
          tries = c2_no_lock(tries, fullName)
          next
        }
        c2_say("adopting existing ", fullName, " (no build record; kept as is)")
        return(out())
      }
    }

    # build
    if (!said) c2_say("building ", fullName)
    said = TRUE
    token = c2_md5(paste(fullName, Sys.time(), Sys.getpid(), stats::runif(1)))
    if (c2_call(con, db, o, nm, fullName, sql, index_def, engine, script, token, fingerprint, st, packages, allow_empty) == "locked") {
      tries = c2_no_lock(tries, fullName)
      next
    }
    r = c2_token_row(con, o, fullName, token)
    if (nrow(r) != 1) stop(sprintf("%s: no build record found after the build; check %s.", fullName, o$log), call. = FALSE)
    if (r$status == "failed")
      stop(sprintf("%s has 0 rows, not kept (build %s). Built from: %s", fullName, r$build_id,
                   if (nzchar(st$inputs_text)) st$inputs_text else "raw tables"), call. = FALSE)
    c2_say("done ", fullName, ": ", round(as.numeric(r$minutes), 1), " min, ", format(as.numeric(r$n_rows), big.mark = ",", scientific = FALSE),
           if (as.numeric(r$n_rows) == 1) " row" else " rows", " (build ", r$build_id, ")", if (!is.na(r$content_id) && r$content_id < r$build_id) paste0(", same content as build ", r$content_id))
    return(out())
  }
}

#### Handle mode ----

# cached2("name"): a table name on its own, no query
c2_is_handle_call = function(first, name_missing) {
  name_missing && is.character(first) && length(first) == 1 && !is.na(first)
}

# given = c(argument = TRUE if it was supplied)
c2_handle_only_name = function(given) {
  if (any(given))
    stop(sprintf("cached2(\"name\") opens an existing table and takes no other arguments (given: %s).\n  To build or rebuild the table, pass the query: query %%>%% cached2(\"name\", ...).",
                 paste(names(given)[given], collapse = ", ")), call. = FALSE)
  invisible(NULL)
}

# open an existing table without building it
c2_handle = function(con, db, analysisName, name) {
  fullName = paste0(analysisName, "_", name)
  c2_check_name(fullName)
  o = c2_objects(con, db)
  nm = c2_names(db, fullName)
  checks = 0
  repeat {
    # being built: wait for it
    me = c2_session(con, nm$lock)
    if (!is.na(me$holder) && me$holder != me$id) {
      b = c2_building_row(con, o, fullName)
      if (nrow(b) != 1 || !identical(b$conn_id, me$holder)) {
        checks = checks + 1
        if (checks >= 3) stop(sprintf("%s is locked by connection %s with no build record; check with the team or KILL %s.", fullName, me$holder, me$holder), call. = FALSE)
        Sys.sleep(2)
        next
      }
      c2_say("waiting: ", fullName, " is being built by ", b$built_by, " since ", b$started_hm)
      repeat {
        Sys.sleep(c2_opt("poll_seconds"))
        if (!identical(c2_session(con, nm$lock)$holder, b$conn_id)) break
      }
      checks = 0
      next
    }
    ch = c2_chain(con, db, o, fullName)
    row = ch$rows[ch$rows$table_name == fullName, , drop = FALSE]
    info = ch$info[ch$info$name == fullName, , drop = FALSE]
    if (nrow(info) == 0) {
      if (nrow(row) == 1 && nzchar(row$script)) stop(sprintf("%s does not exist. Run %s first.", fullName, row$script), call. = FALSE)
      stop(sprintf("%s does not exist. Run the script that makes it first.", fullName), call. = FALSE)
    }
    if (nrow(row) == 1 && c2_comment_matches(info$comment, row)) {
      # an input is being built: wait, then look again
      busy = ch$info$name[ch$info$name %in% names(c2_parse(row$inputs, "@")) & !is.na(ch$info$locked)]
      if (length(busy)) {
        c2_wait_for_input(con, o, db, busy[1])
        next
      }
      # stale: a table anywhere in the chain it was built from was replaced or dropped, or was built from tables or codelists that have changed
      sets = c2_recorded_sets(ch$rows$codelists)
      ch$hashes = if (length(sets)) c2_codelist_hashes(con, o, sets) else character(0)
      c2_stop_if_stale(ch, fullName)
      # still the table of that build record?
      now = c2_table_info(con, db, fullName)
      if (nrow(now) != 1 || !c2_comment_matches(now$comment, row)) next
      last = c2_q(con, sprintf("SELECT build_id, status, COALESCE(note, '') note FROM %s WHERE table_name = ? ORDER BY build_id DESC LIMIT 1", o$log), list(fullName))
      c2_say("using existing ", fullName, " (build ", row$build_id, ", ", row$finished, ")",
             if (last$status == "failed" && last$build_id > row$build_id) paste0(" (note: a later build ", last$build_id, " failed: ", last$note, ")"))
    } else {
      c2_say("using ", fullName, " (no cached2 build record)")
    }
    return(dplyr::tbl(con, dbplyr::in_schema(db, fullName)))
  }
}
