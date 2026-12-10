# Building tables with cached2()

`cached2()` stores the result of a query as a table in the analysis
database, like `cached()`. The difference is that it checks an existing
table before using it.

The code on this page needs a connection to the database, so it is shown
but not run here. Table names, user names and numbers in the examples
are made up.

## What cached() does, and where it goes wrong

`cached()` looks for a table with the name you give it. If the table
exists, it is used. If not, the query is run and stored.

``` r

analysis <- cprd$analysis("my_study")

hba1c <- cprd$tables$observation %>%
  inner_join(codes$hba1c, by = "medcodeid") %>%
  analysis$cached("base_hba1c", indexes = c("patid"))
```

The only check is the name. So `cached()` also uses the table when:

- **The build did not finish.** MySQL creates the table first and fills
  it afterwards. If you run the same line while the table is still
  filling, or after the build was stopped half way, you get a table with
  some of the rows.
- **The code has changed.** You edit the query and run the script again.
  The old table is still there, so the old result is used.
- **An earlier table has changed.** You rebuild a table at the top of a
  script. Every table made from it later on still holds results from the
  old version.
- **A code list has changed.** Same problem: the table was made with the
  old codes.
- **The table is empty.** A query that returns 0 rows (a typo in a
  filter, a join on the wrong column) is stored and reused without any
  message.
- **The indexes are missing.** A build that was stopped while adding
  indexes leaves a table without them. Later joins on it are slow.

The way around these has been to drop tables by hand before running a
script again, and to remember every table that was made from them.

## What cached2() does instead

- It builds the table under a temporary name and gives it the real name
  only when it is complete, with its indexes. A half-built table can
  never be used.
- It writes every build to a log table: who built it, from which script,
  when, how many rows, and what it was built from.
- It reuses an existing table only when the query, the input tables and
  the code lists are the same as at the last build. Otherwise it
  rebuilds the table.
- It stops when a table would be empty, and keeps nothing.
- It stops when a table that yours is built from is out of date, however
  many steps back, and names the script to run first.
- When two people (or two R sessions) ask for the same table at the same
  time, one builds and the other waits.
- The build runs on the server in one step. If your R session is closed
  during a build, the server still finishes it.

`cached()` is not changed. Scripts that use it work as before.

## Basic use

Use it in the same place as `cached()`:

``` r

analysis <- cprd$analysis("my_study")

hba1c <- cprd$tables$observation %>%
  inner_join(codes$hba1c, by = "medcodeid") %>%
  analysis$cached2("base_hba1c", indexes = c("patid"))
```

The table name in MySQL is the analysis name, an underscore, and the
name you give: here `my_study_base_hba1c`. The result (`hba1c`) is a
lazy table that points to it, ready for the next step.

The first run builds the table:

    11:53:45 building my_study_base_hba1c
    11:58:12 done my_study_base_hba1c: 4.4 min, 123,456 rows (build 2)

The second run finds it and uses it:

    12:10:03 using existing my_study_base_hba1c (build 2, 2026-01-15 11:58, up to date)

Each call on an existing table takes a second or two, because it asks
the server whether anything has changed.

### Arguments

| Argument | Default | What it does |
|----|----|----|
| `name` |  | The table name, without the analysis prefix. The full name can have letters, digits, `_`, `-` and `$` only, and 64 characters at most. |
| `indexes` | none | Columns to index. A character vector (`c("patid", "date")` makes two indexes) or a list of character vectors for indexes on several columns together (`list(c("patid", "date"))`). Same forms as [`dplyr::compute()`](https://dplyr.tidyverse.org/reference/compute.html). Column names can have letters, digits, `_` and `$` only. |
| `unique_indexes` | none | The same, for unique indexes. The build fails if the values are not unique. |
| `engine` | `"MyISAM"` | The storage engine of the table. |
| `allow_empty` | `FALSE` | `TRUE` keeps a table with 0 rows. |
| `recompute` | `FALSE` | `TRUE` rebuilds the table even when it is up to date. It also replaces a table that has no build record. |
| `adopt` | `FALSE` | `TRUE` keeps an existing table that has no build record (see [Tables made by cached()](#tables-made-by-cached)). |

## When a table is rebuilt

`cached2()` compares three things with what the log says about the last
build.

**The query.** The SQL that dbplyr writes for your query, plus the
indexes and the engine. Extra spaces and line breaks do not count. If
you upload a small data frame into the query (`copy = TRUE`), its data
counts, not the temporary name it gets.

    11:53:52 out of date: my_study_base_hba1c (code changed)
    11:53:52 building my_study_base_hba1c
    11:58:20 done my_study_base_hba1c: 4.5 min, 120,001 rows (build 3)

A changed query rebuilds the table straight away only when the last
build was yours and was made with the same package versions. Otherwise
`cached2()` stops and asks for `recompute = TRUE` (see [Error
messages](#error-messages-and-what-to-do)).

**The input tables.** These are the tables in the analysis database that
the query reads. For each one the log holds the build it was read from.
If an input has been rebuilt with different content since then, the
table is rebuilt.

    11:54:01 out of date: my_study_first_hba1c (input my_study_base_hba1c changed)
    11:54:01 building my_study_first_hba1c
    11:54:40 done my_study_first_hba1c: 0.6 min, 45,678 rows (build 4)

**The code lists.** If the query uses the code sets table, the log holds
the number of codes and a hash of the codes for each code list named in
the query, over all its versions. If a code list has changed, the table
is rebuilt.

    11:58:29 out of date: my_study_base_hba1c (codelist hba1c changed)
    11:58:29 building my_study_base_hba1c

To rebuild a table when nothing has changed, use `recompute = TRUE`:

    12:00:21 rebuilding my_study_base_hba1c (recompute requested)
    12:00:21 building my_study_base_hba1c

### Same content after a rebuild

Sometimes a table is rebuilt and comes out the same. For example, you
tidied the code without changing what it does. `cached2()` then says so,
and the tables made from it are not rebuilt:

    11:54:05 out of date: my_study_base_hba1c (code changed)
    11:54:05 building my_study_base_hba1c
    11:58:31 done my_study_base_hba1c: 4.4 min, 120,001 rows (build 8), same content as build 3
    12:01:07 using existing my_study_first_hba1c (build 4, 2026-01-15 11:54, up to date)

This works for MyISAM tables. For InnoDB tables MySQL keeps no checksum,
so every rebuild counts as new content and the tables made from it are
rebuilt too.

### Run scripts in order

`cached2()` only rebuilds the table you ask for. It does not rebuild the
tables it reads.

Before it builds or uses anything, it follows the log back from the
tables your query reads: their inputs, the inputs of those, and so on to
the start. If a table on the way is out of date, the call stops and
nothing is built. The message names the table to remake first and the
script that makes it:

    Error: my_study_first_hba1c is out of date: my_study_base_hba1c changed (now @9, built from @6).
      Last made by scripts/02_first_hba1c.R. Run that script first.

Read this as: `my_study_first_hba1c` was made from build 6 of
`my_study_base_hba1c`, which is now at build 9. Run
`scripts/02_first_hba1c.R` again, then your own script.

The table named is the earliest one that needs remaking: everything it
was built from is up to date. When it is more than one step away from
your call, a third line shows how your table depends on it:

    Error: my_study_first_hba1c is out of date: my_study_base_hba1c changed (now @9, built from @6).
      Last made by scripts/02_first_hba1c.R. Run that script first.
      Chain: my_study_cohort <- my_study_baseline <- my_study_first_hba1c

Here the call was for `my_study_cohort`, which reads
`my_study_baseline`, which reads `my_study_first_hba1c`. Run the script
named in the message, then the scripts for the other tables in the
chain, from right to left.

A table in the chain counts as out of date when:

- a table it was built from has changed
  (`... changed (now @9, built from @6)`);
- a code list it used has changed (`codelist ... changed`);
- it was dropped and made again without `cached2()`
  (`it was replaced outside cached2`);
- it was dropped (`... does not exist`).

## Opening an existing table by name

To use a table that another script has built, give only the name:

``` r

hba1c <- analysis$cached2("base_hba1c")
```

    12:47:10 using existing my_study_base_hba1c (build 55, 2026-01-15 12:40)

This opens the table and never builds it. Before it returns, it:

- checks the whole chain the table was built from, as described under
  [Run scripts in order](#run-scripts-in-order), and stops with the same
  messages if the table or anything before it is out of date;
- waits if the table, or one of the tables it reads directly, is being
  built at that moment;
- stops if the table does not exist.

&nbsp;

    Error: my_study_base_hba1c does not exist. Run scripts/01_hba1c.R first.

The script is named when the log knows the table. For a table that was
never built with `cached2()` the message is
`... does not exist. Run the script that makes it first.`

This form takes the name and nothing else. With any other argument it
stops:

    Error: cached2("name") opens an existing table and takes no other arguments (given: recompute).
      To build or rebuild the table, pass the query: query %>% cached2("name", ...).

Two more things you may see:

- A table that has no build record (made by `cached()` or by hand) is
  opened as it is, without any check:
  `using my_study_old_table (no cached2 build record)`.
- If the latest attempt to rebuild the table failed, the last good
  version is opened and the message says so:
  `using existing my_study_base_hba1c (build 57, 2026-01-15 13:51) (note: a later build 58 failed: <MySQL message>)`.

With `cached()` people often wrote
`hba1c <- hba1c %>% analysis$cached("base_hba1c")` to get a table back
in a new session. That worked because `cached()` never looked at the
query when the table existed. `cached2()` needs a real query to compare
with the last build, so use the by-name form instead.

## Two sessions, one table

Each build holds a lock on the table name. What a second session sees
depends on its code.

**Same code.** The second session waits, then uses the finished table.
The table is built once.

    11:55:32 waiting: my_study_base_hba1c is being built by abc123 since 11:55 (same code; to cancel: KILL 1243)
    11:59:46 using existing my_study_base_hba1c (build 18, 2026-01-15 11:59, up to date)

While it waits it asks the server every 30 seconds, and repeats the
message every 10 minutes with the minutes waited.

**Different code.** The second session stops. Nothing is touched.

    Error: my_study_base_hba1c is being built by abc123 since 11:56 with different code (their script: scripts/01_hba1c.R).
      Wait for it to finish and rerun (your version will then rebuild it), or check with abc123.

**A table your query reads is being built.** The call waits for it, then
starts again from the top, so it sees the new version:

    12:49:55 waiting: input my_study_base_hba1c is being built by abc123 since 12:49

This wait covers the tables your query reads directly. A table further
back in the chain that is being rebuilt at that moment is not waited
for.

Two different tables can be built at the same time from two sessions
without any waiting.

## Tables made by cached()

A table made by `cached()`, or made or replaced by hand, has no build
record. `cached2()` does not guess whether it is good:

    Error: my_study_base_hba1c exists but has no cached2 build record (made by cached() or replaced by hand).
      Drop it or rerun with recompute = TRUE to rebuild, or rerun with adopt = TRUE to keep it.

You have two choices.

**Rebuild it.** Drop the table and run the line again, or run the line
once with `recompute = TRUE`:

    13:45:39 rebuilding my_study_base_hba1c (recompute requested; no build record)
    13:45:39 building my_study_base_hba1c

**Keep it**, with `adopt = TRUE`:

``` r

hba1c <- cprd$tables$observation %>%
  inner_join(codes$hba1c, by = "medcodeid") %>%
  analysis$cached2("base_hba1c", indexes = c("patid"), adopt = TRUE)
```

    11:58:10 adopting existing my_study_base_hba1c (no build record; kept as is)

Adopting does not rebuild the table or check its content. It records the
table as it is, with the current query as its code. You are the one
saying that the table matches that query. It does check that the indexes
and the engine in your call are there, and stops if not:

    Error: my_study_base_hba1c cannot be adopted: no index on (hba1c).

After adoption the table behaves like any other `cached2()` table.

Take `adopt = TRUE` out of the script after that one run. Left in, it
would accept the table again without a check if the table were ever
replaced by hand. The same goes for `recompute = TRUE`, which would
rebuild the table on every run.

A table made by `cached()` can also be read by a `cached2()` query
without being adopted. It is recorded as `unlogged`, and `cached2()`
cannot see when it changes.

## The build log

Every analysis database has one log table, `cached2_log`. It is made the
first time someone uses `cached2()` in that database. Each build adds
one row.

| Column | Content |
|----|----|
| `build_id` | The number of the build. It is the number in the console messages and in the table comment. |
| `table_name` | The full table name. |
| `status` | `building`, `done`, `failed`, `abandoned` (a build whose session went away before it finished) or `adopted`. |
| `built_by` | The MySQL user. |
| `script` | The script the call came from (see [Script name](#script-name)). |
| `started`, `finished`, `minutes` | When the build ran and how long it took. |
| `n_rows` | The number of rows. |
| `inputs` | The input tables and the build each was read from, e.g. `my_study_base_hba1c@3`. |
| `codelists` | The code lists used, each with its number of codes and a hash. |
| `content_id` | The earliest build with this same content. It equals `build_id` unless the build said “same content as build …”. |
| `packages` | The versions of aurum, dbplyr, dplyr and RMariaDB. |
| `note` | The error message of a failed build. |
| `conn_id` | The MySQL connection that ran the build. |
| `token`, `fingerprint`, `checksum`, `columns_hash` | Used by `cached2()` to compare builds. |

Do not edit or delete rows in the log, and do not drop it. `cached2()`
treats a table without a matching log row as having no build record.

### Looking at the log in MySQL Workbench

Open a query tab on the analysis database and run one of these.

The history of one table:

``` sql
SELECT build_id, status, built_by, script, started, minutes, n_rows, inputs, note
FROM cached2_log
WHERE table_name = 'my_study_base_hba1c'
ORDER BY build_id DESC;
```

The latest finished build of every table of an analysis:

``` sql
SELECT l.table_name, l.build_id, l.status, l.built_by, l.script, l.finished, l.minutes, l.n_rows
FROM cached2_log l
JOIN (SELECT table_name, MAX(build_id) AS build_id
      FROM cached2_log
      WHERE status IN ('done', 'adopted')
      GROUP BY table_name) m ON m.build_id = l.build_id
WHERE l.table_name LIKE 'my\_study\_%'
ORDER BY l.table_name;
```

What is being built now:

``` sql
SELECT table_name, built_by, script, started, conn_id
FROM cached2_log
WHERE status = 'building';
```

Builds that failed in the last week:

``` sql
SELECT build_id, table_name, built_by, script, started, note
FROM cached2_log
WHERE status = 'failed' AND started > NOW() - INTERVAL 7 DAY
ORDER BY build_id DESC;
```

Tables that were built from a given table:

``` sql
SELECT table_name, build_id, finished, inputs
FROM cached2_log
WHERE status = 'done' AND inputs LIKE '%my\_study\_base\_hba1c@%'
ORDER BY build_id DESC;
```

The same log can be read from R:

``` r

dplyr::tbl(analysis$.con, dbplyr::in_schema(analysis$.analysisDb, "cached2_log")) %>%
  filter(table_name == "my_study_base_hba1c") %>%
  arrange(desc(build_id))
```

## Table comments

Each table built by `cached2()` carries a comment with its build:

    cached2 build 2: 2026-01-15 11:58 by abc123, scripts/01_hba1c.R

An adopted table has `cached2 adopted <id>: ...` instead.

In Workbench the comment shows in the table information (hover over the
table name and click the “i” icon). Or run:

``` sql
SELECT table_name, table_comment, create_time
FROM information_schema.TABLES
WHERE table_schema = DATABASE() AND table_name LIKE 'my\_study\_%';
```

`cached2()` uses the comment to see that the table is still the one in
the log. A table that was dropped and made again another way loses the
comment, and is then treated as having no build record.

## Script name

The log and the comment name the script the call came from. `cached2()`
finds it in this order:

1.  the option `aurum.cached2.script`, if you set it;
2.  the file open in the editor (RStudio, or VS Code through
    `rstudioapi`);
3.  the file given to `Rscript`;
4.  otherwise `interactive`.

A path that was found automatically is given from the top folder of the
git repository when there is one, otherwise only the file name.

To set the name yourself, put the option at the top of the script:

``` r

options(aurum.cached2.script = "scripts/01_hba1c.R")
```

## Error messages and what to do

Most messages start with the full table name (shown as `...` below).
`cached2()` stops at the first problem.

### Before anything is sent to the server

| Message | What it means | What to do |
|----|----|----|
| `table name can only have letters, digits, _, - and $: ...` | The full table name has another character (a space, a dot). | Change the name. |
| `table name too long (65 characters, limit 64): ...` | MySQL table names can have 64 characters at most, counting the analysis prefix. | Use a shorter name. |
| `index column name can only have letters, digits, _ and $: ...` | A column in `indexes` or `unique_indexes` has another character. | Rename the column in the query, or correct the argument. |
| `engine is not a storage engine name: ...` | The `engine` argument is not a single word. | Use e.g. `"MyISAM"` or `"InnoDB"`. |
| `cached2("name") opens an existing table and takes no other arguments (given: ...).` | You gave only a name, plus other arguments. | To open the table, give the name only. To build it, pass the query. |

### First use in a database

| Message | What it means | What to do |
|----|----|----|
| `cannot create the cached2 log table ... (needs the CREATE right on ...)` | Nobody has used `cached2()` in this database yet, and your MySQL account could not create the log table. | Ask the database administrator for the right named in the message, or ask someone who has it to run a `cached2()` call first. |
| `cannot create the cached2 procedure ... (needs the CREATE ROUTINE right on ...)` | The same, for the stored procedure that runs the builds. | The same. |

### A table that yours is built from

| Message | What it means | What to do |
|----|----|----|
| `... is out of date: <table> changed (now @9, built from @6). Last made by <script>. Run that script first.` | The table named first was made from an older version of `<table>`. | Run the script named in the message, then yours. With a `Chain:` line, run the scripts for the other tables in the chain as well, from right to left. |
| `... is out of date: codelist <name> changed. Last made by <script>. Run that script first.` | The table named first was made with an older version of a code list. | The same. |
| `... is out of date: it was replaced outside cached2 (its last build record is build <n>). Last made by <script>. Run that script first.` | The table named first was dropped and made again with `cached()` or by hand after its last `cached2()` build. | Run the script named in the message. It will stop with the “no build record” message below: choose `recompute = TRUE` or `adopt = TRUE` there. Then run yours. |
| `... does not exist. Run <script> first.` | A table yours was built from is not in the database. When opening by name: the table itself is not there. | Run the script named in the message, then yours. |

### Another session has the table

| Message | What it means | What to do |
|----|----|----|
| `... is being built by <user> since <time> with different code (their script: ...)` | Someone is building this table now from a different query. | Wait for it to finish and run again. Your version will then replace theirs, so check with them first. |
| `... is locked by connection <id> with no build record; check with the team or KILL <id>.` | A session holds the lock of this table but is not building it. | Ask who is working on the table. If the session is yours and stuck, close that R session, or run `KILL <id>;` in Workbench. |
| `...: could not get the build lock (5 tries) although no other session is seen holding it; check with the team.` | The server would not give the lock for this table, and `cached2()` cannot see who has it. | Wait a minute and run again. If it keeps happening, ask who is working on the table. |

### The table exists already

| Message | What it means | What to do |
|----|----|----|
| `... exists but has no cached2 build record (made by cached() or replaced by hand). Drop it or rerun with recompute = TRUE to rebuild, or rerun with adopt = TRUE to keep it.` | The table was not made by `cached2()`. | Run once with `recompute = TRUE` to rebuild it, or once with `adopt = TRUE` to keep it. Then take the argument out. |
| `... cannot be adopted: no index on (x); engine is A, not B.` | `adopt = TRUE`, but the table does not have the indexes or the engine in your call. | Rebuild it with `recompute = TRUE`, or change the call to match the table. |
| `... was last built by <user> on <date> (<script>, dbplyr <version>) from different code. If you mean to replace it, rerun with recompute = TRUE.` | The query differs from the last build, and that build was made by someone else or with other package versions. `cached2()` does not replace the table without being asked, because the difference may come from a package update and not from your code. | If you mean to replace the table, run once with `recompute = TRUE`. |

### During the build

| Message | What it means | What to do |
|----|----|----|
| `... has 0 rows, not kept (build 12). Built from: ...` | The query gave no rows. No table was made. The message lists the input tables. | Check the query and the inputs it lists. If 0 rows is a valid result, use `allow_empty = TRUE`. |
| `... was not built: <MySQL message>` | MySQL gave an error during the build, e.g. a function that does not exist, a duplicate value in a unique index, or the query was killed. Nothing was kept, and the log has a `failed` row with the message. | Fix what the MySQL message says and run again. |
| `...: connection lost; the build may still be running on the server. Reconnect and rerun to wait for it.` | R lost its connection to the server during the build. `cached2()` cannot tell whether the server carried on. | Connect again and run the same line. If the build is still running, the call waits for it. If it finished, the table is used. If it stopped, the table is built again. |
| `Warning: built ..., but: <MySQL message>` | A warning, not an error. The new table is in place and is returned, but a step after that gave an error. The log row is `done`, with the message in `note`. | Carry on. If you see it more than once, report the message. |
| `...: no build record found after the build; check <log table>.` | The build call returned but its row is not in the log. This should not happen. | Look at the log for this table in Workbench and report it. |

### Stopping a build

The build runs on the server, so closing R does not stop it. The server
finishes the table and logs it.

To stop a build, run `KILL QUERY <id>;` in Workbench, with the
connection number from the `waiting` message or from `conn_id` in the
log. The table is not made, the log row becomes `failed`, and the next
call builds it again.

Rows left as `building` by a session that went away, and temporary
tables left behind (their names start with `c2tmp_` or `c2old_`,
followed by the first 49 characters of the table name, so a running
build can be read in the process list), are cleaned up by the next build
of the same table.

### Rebuilding a table that someone is reading

A rebuild does not disturb a query that is reading the old table. The
new table is made beside it and takes its name at the end.

That last step has to wait for queries that are running on the old table
at that moment. A long query on it delays the end of the rebuild by as
long as the query runs. `cached2()` keeps trying for about an hour. If
the old table is still being read then, the build fails and the old
table stays.

A session that read the table earlier and is now idle does not hold
anything up.

## Options

| Option | Default | Use |
|----|----|----|
| `aurum.cached2.script` | found automatically | The script name written to the log and the comment. |
| `aurum.cached2.poll_seconds` | `30` | How often a waiting session asks the server. |
| `aurum.cached2.log_table` | `"cached2_log"` | The name of the log table. |
| `aurum.cached2.procedure` | `"cached2_build_v1"` | The name of the stored procedure that runs the build. |
| `aurum.cached2.codesets_table` | `"code_sets"` | The name of the code sets table. |

The last three exist for testing. Leave them alone in analysis scripts:
everyone must use the same log.

## Known limits

- **Code that was edited but not run.** `cached2()` only sees a query
  when it runs. If you change the code for a table and do not run that
  line, the table and everything made from it still count as up to date.
- **Raw tables have no build id.** The CPRD data tables
  (`cprd$tables$...`) are not recorded as inputs. If the raw data are
  reloaded, tables built from them are not marked out of date.
- **Table names in SQL you wrote yourself.** Input tables are found by
  reading the SQL. A table named without backquotes in your own SQL
  (`sql()`, `lazySql()`) is missed. Tables used through dbplyr are
  found.
- **Package updates.** A dbplyr update can change the wording of the SQL
  for the same R code. The next call then stops and asks for
  `recompute = TRUE`.
- **InnoDB tables** have no checksum, so “same content” cannot be
  detected for them.
- **Tables made by `cached()`** that a query reads are recorded as
  `unlogged`. Changes to them are not seen.
- **Waiting covers one step.** A call waits for its own table and for
  the tables it reads directly. It does not wait for a table further
  back in the chain that is being rebuilt at that moment.
- **A long read can block a rebuild.** See [Rebuilding a table that
  someone is reading](#rebuilding-a-table-that-someone-is-reading).
- **No dry run.** There is no way yet to ask what would be rebuilt
  without building it. There is also no mode that warns and carries on:
  an out-of-date table in the chain always stops the call.
- **Other MySQL accounts.** The first person to use `cached2()` in an
  analysis database creates the log table and the stored procedure.
  Other accounts need the right to run that procedure.
