# Changelog

## SQLite 3.55.0

### Changed
- **SQLite 3.55.0** (from 3.54.1). Upstream fixed a large number of obscure bugs found with AI tools, added a limit on common table expressions (`SQLITE_LIMIT_CTES`) against hostile SQL, and made `LIKE`/`GLOB`, `integrity_check` and materialized CTEs faster. A partial index can now be a covering index. The compile options are unchanged.
- **Stronger checks.** `integrity_check` now finds surplus entries in a partial index, and `quick_check` finds rows of a `WITHOUT ROWID` table that are out of key order. `sqlite3-doctor` and `sqlite3-tool integrity` report both.
- **New in the shell:** `.safe` puts a session into safe mode (no `.shell`, `.read`, `ATTACH` or file writes until exit); `.if` / `.elseif` / `.else` / `.endif` together with the new `capable()` function let a script check what the build has; `.check` has new `--any`, `--not` and `--regexp` options, `-v` shows each passing check, and `--runtests` runs several test scripts and counts their failures. The script that `.recover` writes now starts with `.safe`.

### Added
- **`sqlite3-tool recover <db> <new file>`** rescues what is still readable from a damaged database into a new file (SQLite's `.recover`). The damaged file is only read, an existing destination is never overwritten, the rebuild runs in safe mode so content of the damaged file cannot run commands, and the result is checked with `integrity_check` before it is moved into place. It shows the rows of every table in the copy next to the source and names every table, row, index, view or trigger that is missing; a table or index that uses an Android-only collation (on `contacts2.db` the whole `raw_contacts` table) cannot be rebuilt. Exit code 0 means a complete copy, 2 an incomplete one (or one that could not be compared in full), 1 that nothing was written. Put the copy back with `sqlite3-tool restore`.
- **`sqlite3-doctor` suggests a fix.** When only indexes are damaged it shows the `REINDEX` command that rebuilds them; for other damage, and for a database that cannot be read at all because it is malformed, it points to `sqlite3-tool recover`.

### Fixed
- **Row counts on a damaged database** (`sqlite3-tool tables`, the doctor's table list): the counts stopped at the first table that could not be read, so every table after it was missing or shown as unknown. Now only the damaged table is shown as `?` and every readable table is counted.
- Error messages of `sqlite3-doctor` and `sqlite3-tool` showed the shell's internal "Error in 6th command line argument:" prefix; they now show only SQLite's message.
- Help page: `.safe` and running a script you did not write in safe mode (it stops at the first blocked command), scripts that adapt to the build with `.if` and `capable()`, and the recover workflow.
- sqlite3-tool v2.6, sqlite3-doctor v2.5, test suite v1.3 (57 more tests: the new SQLite features, `recover`, and the doctor's new findings).

---

## SQLite 3.54.1 - r3

### Changed
- The GitHub link on the help page opens in your browser instead of inside the WebUI, where a website could reach the root manager.

## SQLite 3.54.1 - r2

### Fixed
- **`sqlite3-doctor` called every database in use unhealthy.** It counted any non-empty `-wal` file as "Unmerged WAL file" and exited 1. While an app has its database open, SQLite keeps the WAL after a checkpoint and writes it again from the start, so on Android almost every app and system database has one, and the suggested `wal-checkpoint` could not clear it. The WAL size is now shown as information; only a WAL above 4 MB (far past the normal auto-checkpoint size) is warned about, and it is not counted as an issue.
- **A personal `.sqliterc` broke `sqlite3-tool` and `sqlite3-doctor`.** Both read the output of `sqlite3`, and the shell loaded the user's `sqliterc` for them too: with `.mode box` or `.headers on` in it, a good database "FAILED" `integrity`, `backup` refused to finish and `info` printed table borders in every field. The tools now ignore it (`-init /dev/null`). The `sqlite3` command itself still reads your `sqliterc`, as before.
- **Databases with Android's own collations** (`LOCALIZED`, `UNICODE`, `PHONEBOOK`, used by `contacts2.db`, the call log and many app databases) could not be checked: a standalone `sqlite3` does not have those collations, so `integrity_check` stopped at once. `sqlite3-tool backup` then refused a good copy ("Backup failed its own integrity check"), and `integrity`, `restore` and `sqlite3-doctor` reported a failure. They now check such a database table by table, name the tables that need an Android collation, and treat that as "not checked", not as damage. Real damage in any other table is still found.
- **Databases over 2 GB** got a wrong (negative) size in `sqlite3-doctor` and `sqlite3-tool`, and the doctor counted rows on them as if they were small: the Android shell (mksh) calculates with 32-bit numbers. Sizes are now handled without that limit.
- **SELinux labels of `-wal` / `-shm`.** When root opens a database whose app is not running, SQLite creates `-wal` and `-shm` with root's label instead of the app's, and a read-only open (`-readonly`, `sqlite3-tool diskused`) leaves them there. `sqlite3` now gives the files it created the label of the database when it finishes, and `sqlite3-tool` and `sqlite3-doctor` also fix ones left with a wrong label earlier.
- **`sqlite3-doctor` reported foreign key violations on every `contacts2.db`.** Android's contacts schema has a foreign key to a table that does not exist (`REFERENCES mimetype`, the table is `mimetypes`), so every row of `data` was listed and the doctor exited 1. A foreign key to a missing table is now shown as a schema quirk and not counted; real violations are listed per table with a count instead of one line per row.
- Uninstall did not remove interrupted backup temp files from `/sdcard`: KernelSU and SukiSU run the uninstall script before `/sdcard` is available. It now waits in the background until the phone has booted, then cleans up.
- The help page said uninstall clears temp files in `/data/local/tmp`; it clears interrupted backup temp files in `/sdcard` and `/sdcard/Download`, which is where they can be.

### Changed
- `sqlite3-tool wal-checkpoint` uses `TRUNCATE` instead of `FULL`: it merges the WAL as before and then cuts the `-wal` file to 0 bytes, also while an app keeps the database open (as long as no read is running at that moment).
- `sqlite3-doctor` runs `integrity_check` only; it already includes everything `quick_check` does, so the database is read once instead of twice. `--quick` runs `quick_check` as before.
- Fewer processes: `sqlite3-tool info` and the doctor's database info now start `sqlite3` once instead of about ten times, and row counts (`sqlite3-tool tables`, doctor) take two `sqlite3` runs for any number of tables instead of one per table.
- The `sqlite3` wrapper reads the RAM size with shell builtins instead of starting `awk` on every call, which helps scripts that call `sqlite3` in a loop. It also no longer falls back to the smallest `mmap` size when `awk` is not on `PATH`.
- The module description in the manager now follows `module.prop`; the boot script no longer replaces it with a built-in copy.
- Help page: numbered contents at the top that jump to each section and a back-to-top arrow, instead of the tab bar; every command is written as `su -c '...'` with full paths (README too).
- sqlite3-tool v2.5, sqlite3-doctor v2.4, test suite v1.2 (41 more tests for the above).

---

## SQLite 3.54.1

### Changed
- **SQLite 3.54.1** (from 3.54.0), a patch release with fixes for problems reported in 3.54.0. Upstream also fixed a possible heap-buffer overflow that affects only 32-bit builds; this module is 64-bit only, so it was never affected.
- No changes to the wrapper, `sqlite3-tool`, `sqlite3-doctor`, the compile options or the help page.

---

## SQLite 3.54.0

### Changed
- **SQLite 3.54.0** (from 3.53.4). Upstream reports about 4% fewer CPU cycles than 3.53.4, faster `UNION ... LIMIT 1`, better handling of `expr OR TRUE` / `expr OR FALSE`, `IN (SELECT DISTINCT ...)`, and `UPDATE` no longer rewrites an expression index when the indexed value did not change.
- `ALTER TABLE` now refuses to add, drop or rename a column named `rowid`, `_rowid_` or `oid`.
- Column output modes (`column`, `box`, `table`, ...) print the header even when a query returns no rows.
- On-disk temporary files are opened with `O_TMPFILE` where the file system supports it, so they are never visible in the directory.

### New
- **`.diskused`** and the **`diskused()`** SQL function: a full space report per table and index (payload, metadata, unused space, fragmentation, overflow pages). It replaces the deprecated `sqlite3_analyzer` program.
- **`sqlite3-tool diskused <db> [schema]`** (sqlite3-tool v2.4): the same report from the command line. It opens the database read-only, so it is safe on a database an app is using.
- Date and time: the `weekday -N` modifier (back to the previous weekday N) and `end of day` / `end of month` / `end of year`.
- `format()` / `printf()`: `%J` writes a value as a quoted, escaped JSON string, `%j` the same without the quotes.
- `.mode` options `--rowcount on` (prints "(N rows)"), `--ifmt` and `--fpfmt` (printf-style formats for integers and floating-point values).
- The interactive prompt can show state through escape sequences and is read from `SQLITE_PS1` / `SQLITE_PS2`; it honours `NO_COLOR`.
- Test suite v1.1: 29 more tests for the above, plus on-disk temporary files. Tests for features newer than the installed binary are reported as SKIP, so the suite also checks older builds.

### Fixed
- The test suite deleted its whole scratch directory before and after a run. With `WORK` pointed at an existing folder (for example `WORK=/data/local/tmp`) that removed everything in it. It now only ever deletes a directory it created itself, and refuses a non-empty one.

---

## SQLite 3.53.4 - r4

### Fixed
- **`sqlite3 -bail` silently did nothing.** The wrapper set `busy_timeout` and `mmap_size` with SQL through `-cmd`, and the SQLite shell ends the program right after the first SQL `-cmd` whenever `-bail` is given. `sqlite3 -bail app.db "DELETE …"` exited with status 0 without running the statement and without an error. The wrapper now uses `.timeout` (a dot-command) and `-mmap` (a command-line option), which the shell handles correctly. The bug is in the SQLite shell itself (3.53.x and trunk), so it is worked around here rather than waiting for an upstream fix.
- `.open` inside the shell now keeps the RAM-scaled `mmap_size`; only `busy_timeout` is reset, as before.
- `build.sh --zip` failed about one build in five with a false "module.prop is not at the root" error: `unzip -l | grep -q` under `pipefail` lost a race with SIGPIPE.

### Changed
- `sqlite3-tool` and `sqlite3-doctor` (v2.3) set their busy timeout with `.timeout` too - same behaviour, and immune to the `-bail` problem.
- `mmap_size` set by the wrapper is now also the ceiling: a larger `PRAGMA mmap_size` is capped. Pass `-mmap N` to go higher, `-mmap 0` to turn it off.

### New
- `tests/sqlite3-module-test.sh` - 168 tests covering the binary, every compile option, the SQL features, the wrapper (including lock waiting), `sqldiff`, `sqlite3-tool`, `sqlite3-doctor` and, on the phone, the installed module. Run it on the device after every release.
- WebUI help page: new **Test Suite** section - how to run the suite on the phone and read its result.
- WebUI help page is now pure documentation: no version badge, no version in the footer and no "New in" notes. Release notes live here and on the GitHub release.
- `build.sh` runs the same suite against the host build and the module's own scripts before anything is written, so a new SQLite version that breaks the wrapper or the tools cannot ship.

---

## SQLite 3.53.4 - r3

### New
- `UPDATE` / `DELETE … ORDER BY … LIMIT` now actually works - earlier builds only listed the flag while the statement was a syntax error.
- Double-quoted string literals are accepted again (`SQLITE_DQS=3`), so app databases whose views or triggers use `"text"` can be queried, written and altered.
- Commits use `fdatasync()` instead of `fsync()`, and allocations use bionic's `malloc_usable_size()` - two flags that previously had no effect at all.
- `build.sh` verifies itself before writing anything: compile options, platform flags, ELF checks on both binaries, and a functional test run on the build machine.

### Fixed
- `sqlite3-tool backup` could delete the database it was backing up when source and destination were the same file, and a failed backup destroyed the previous good copy.
- `sqlite3-tool restore` copied files with `cp` and removed `-shm` under live connections, which could corrupt a database an app still had open; it now restores through SQLite and keeps owner and SELinux label.
- `sqlite3-tool` hid SQLite's error messages, so `vacuum`, `analyze` and `optimize` failed without saying why, and `wal-checkpoint` reported success even when another connection kept it from finishing.
- `sqlite3-doctor` reported a locked or unreadable database as healthy, because it could not tell "the check found nothing" from "the check could not run".
- `service.sh` dropped the last line of `module.prop` at boot when the file had no trailing newline - normally `updateJson=`, which silently disabled update checks.
- `.sqliterc-full` had its WAL checkpoint advice backwards, printed values at startup, and set `mmap_size` and `busy_timeout` that the wrapper overrides anyway.
- WebUI help page: every example is now tested - the FTS test commands no longer fail with `syntax error: unexpected '('` - flag tables are readable on phones, and obsolete entries are gone.

Full details in [CHANGELOG.md](https://github.com/nikakvo/sqlite3-android-arm64-only/blob/main/CHANGELOG.md).

---

## v3.53.4-r2

### Fixed - the tools

- **`sqlite3-tool backup` could delete the database it was backing up.** It
  started with `rm -f "$DEST"`, so `sqlite3-tool backup app.db app.db` removed
  the source, and any failed backup destroyed the previous good copy. It now
  refuses when source and destination are the same file, writes to a temporary
  file next to the destination, checks it with `integrity_check`, and only then
  moves it into place.
- **`sqlite3-tool restore` could corrupt a database that was still open.** It
  copied the file with `cp` and then deleted `-wal` and `-shm` beside it;
  removing `-shm` under a live connection is unsafe, and the copy could land
  mid-write. Restore now uses `.restore`, which goes through SQLite's backup
  API with proper locking, handles WAL itself, and keeps the file's owner and
  SELinux label so the app can still open its database. The result is verified
  with `integrity_check`.
- Paths containing `'` broke `backup`: dot-command arguments do not use SQL
  quoting. They are now quoted the way the shell expects.
- `sqlite3-tool --help` printed literal `\033[1;37m` sequences in a colour
  terminal, because the colour variables held the text `\033` and the help
  text goes through `cat`. They hold real escape bytes now.
- `sqlite3-doctor` reported an empty (0-byte) `-wal` file as an unmerged WAL
  and exited 1. Apps that keep a WAL database open always leave one; only a
  non-empty WAL is flagged now.
- Both tools are v2.1.

### Fixed - the module

- `customize.sh` ran `pkill -x sqlite3`, which never matched anything - the
  wrapper `exec`s into `sqlite3.real` - and was not needed, since the new files
  are only mounted after a reboot. Removed.
- `files/sqliterc-full` set the busy timeout with a PRAGMA that printed `5000`
  at startup when loaded with `-init`. It uses `.timeout 5000` now.

### Fixed - the WebUI help page

Every example was run against a build with the same flags as the shipped
binary.

- **The FTS5 and FTS4 test commands failed through `su -c`** with
  `/system/bin/sh: syntax error: unexpected '('`. `su -c` joins its arguments
  and re-parses them, so the quotes around the SQL are lost. The tests now feed
  SQL through a here-document into `:memory:`, which works directly, through
  `su -c`, and leaves no file behind. Basic Usage explains the `su -c` pitfall.
- `percentile_cont(0.95) WITHIN GROUP (ORDER BY value)` is not SQLite syntax;
  it is `percentile_cont(value, 0.95)`. The p50/p95/p99 example queried a table
  that did not exist.
- The scan-status example used `.scanstatus` (the command is `.scanstats`) and
  claimed `STMT_SCANSTATUS` was compiled in. It is opt-in; the page shows
  `.eqp on` instead and explains how to get `.scanstats`.
- `log()` is base 10 in SQLite; the natural-log example now uses `ln()`.
  `floor()`/`ceil()` return `3.0 | 4.0`, not `3 | 4`.
- The Geopoly example used a column `shape`; the column is `_shape`. It also
  inserts a polygon now, so the query returns a row.
- `sqlite_compileoption_used('DQS')` returns 1 (the option is present with
  value 0), and `ENABLE_DESERIALIZE` returns 0 - both examples claimed the
  opposite. `PRAGMA temp_store` reports 0, not 2.
- The Session Config section still described the old nine-PRAGMA wrapper
  (`cache_size=-20000`, `wal_autocheckpoint=500`, `recursive_triggers`, …). It
  now lists what the wrapper really sets, what is compiled in, and the `.open`
  caveat. The mmap table includes the 512 MB tier.
- `SQLITE_ENABLE_UPDATE_DELETE_LIMIT` is documented as having no effect: SQLite
  only honours it when the parser is regenerated from canonical sources, and
  this build compiles the amalgamation, so `DELETE … LIMIT` is a syntax error.
- The linker table listed `-llog` and `-ldl` as required; the binary needs only
  `libc.so` and `libm.so`. Added `--as-needed`, `-z relro`, `-z now` and
  `common-page-size`.
- Shell examples used `-- comments`, which the copy button pasted as command
  arguments. Shell blocks use `#`, and COPY now strips comments entirely. It
  also falls back to `execCommand` where the WebView has no clipboard API.
- The sqlite3-doctor example output was a v1.0 transcript and rendered inside
  the block header because of a missing `</div>`. An unclosed `<strong>` made
  the backup note bold to the end. Both fixed; the output is from v2.1.
- The safe-area padding targeted a `.header` class that did not exist, and
  navigation from the mobile drawer scrolled past the section heading. Fixed.

---

---

## v3.53.4-r1

Same SQLite release, rebuilt. The changes are in how it was compiled and in the
scripts around it.

### Fixed - the build

- **`SQLITE_SECURE_DELETE` was enabled in every previous build.** The flag was
  passed as `-DSQLITE_SECURE_DELETE=0`, but SQLite tests it with `#ifdef`, not
  by value:

  ```c
  /* btree.c */
  #if defined(SQLITE_SECURE_DELETE)
      pBt->btsFlags |= BTS_SECURE_DELETE;
  ```

  Defining it as `0` still defines it. Every `DELETE` was zero-filling its
  freed pages and every `VACUUM` was doing extra write work - the exact
  opposite of what the documentation claimed. The flag is now omitted
  entirely. Use `PRAGMA secure_delete=ON` per connection if you want it, or
  `SQLITE_FAST_SECURE_DELETE` for the cheaper in-page variant.

- **Two flags did nothing at all.** `SQLITE_ENABLE_JSON1` and
  `SQLITE_ENABLE_DESERIALIZE` appear nowhere in the SQLite source any more -
  JSON has been built in since 3.38 and deserialize since 3.36 (you disable it
  with `SQLITE_OMIT_DESERIALIZE`). Both were removed. Nothing is lost; the
  features were always there. The old docs told you to verify them with
  `sqlite_compileoption_used()`, which returned 0 and looked like a broken
  build.

- **`liblog.so` was linked but never used.** `readelf` showed it as a `NEEDED`
  dependency while the binary contained no `__android_log_*` symbol at all.
  `-Wl,--as-needed` drops it.

- **The version decoder was wrong.** `sqlite-amalgamation-3530400.zip` has no
  dots, so the `grep -oP '\d+\.\d+\.\d+'` never matched and the fallback did
  `minor = (v % 1000000) / 1000`, printing **3.530.400** instead of 3.53.4.
  The packed format is `XYYZZPP`; the decoder now handles it correctly.

- `SQLITE_MAX_EXPR_DEPTH=1000` was removed - that is already the default.

### Added - the build

- **Parallel sorter.** `SQLITE_MAX_WORKER_THREADS=4` and
  `SQLITE_DEFAULT_WORKER_THREADS=2`. Both were implicitly 0, which disabled
  parallel sorting entirely. Large `CREATE INDEX` and `ORDER BY` get faster on
  a multi-core phone.
- `SQLITE_ENABLE_SORTER_REFERENCES` - less memory when sorting wide rows.
- `SQLITE_ENABLE_SNAPSHOT`, `SQLITE_ENABLE_RBU`.
- `HAVE_MALLOC_USABLE_SIZE=1` - bionic has it.
- `SQLITE_TEMP_STORE=2` instead of `3`. Three forces temp tables into memory
  unconditionally and ignores `PRAGMA temp_store`, which can OOM the process
  on a large temp table.
- `SQLITE_ENABLE_STMT_SCANSTATUS` is now **opt-in** (`WITH_SCANSTATUS=1
  ./build.sh`). It adds counters to every `sqlite3_step()` whether you use
  `.scanstats` or not.
- Hardening and packaging: `-Wl,-z,relro`, `-Wl,-z,now`,
  `-Wl,-z,common-page-size=16384` alongside the existing `max-page-size` for
  16 KB page devices.

- **`build.sh` now verifies its own output.** After linking it reads the
  compile-option list back out of the binary and asserts that every expected
  option is present and that `SECURE_DELETE` is absent, checks the ELF
  architecture, PIE status, 16 KB segment alignment and the `NEEDED` library
  list, and refuses to finish if anything is off. It also writes `SHA256SUMS`,
  auto-detects the NDK from `ANDROID_NDK_HOME`/`ANDROID_NDK_ROOT`, and can
  install straight into a module tree with `--install DIR`, bumping
  `module.prop` for you.

### Fixed - the tools

- **`sqlite3-tool backup` used `cp`.** The comment claimed it used SQLite's
  online backup API; the code ran `wal_checkpoint(FULL)` and then copied the
  file. That writes to the source (so it fails on a read-only database) and is
  not atomic - a concurrent writer produces a corrupt backup. It now uses
  `.backup`, which is the real online backup API, and verifies the result with
  `integrity_check` before reporting success.
- **`sqlite3-tool restore` copied `-wal` and `-shm` from the backup.** A stale
  `-shm` next to a restored database is at best useless and at worst harmful.
  They are now deleted at the destination instead.
- **Neither tool set a busy timeout.** Both called `sqlite3.real` directly,
  bypassing the wrapper, so the first query against any live database returned
  `database is locked` immediately. Every command now sets one
  (`SQLITE3_BUSY_MS`, default 5000).
- **Table names were interpolated into SQL unquoted.** A table named
  `weird "quoted" name` broke every row count. Identifiers and string literals
  are now escaped properly.
- **Colours never worked.** Both scripts tested `[ "$(tput colors)" -ge 8 ]`,
  but Android's toybox has no `tput`, so the test always failed silently and
  the whole colour block was dead. They use `TERM` now, and honour `NO_COLOR`.
- **`sqlite3-doctor` ran `dd` twice** and threw the first result away
  (`MAGIC=$(dd ...)` was assigned and never used). The header check is a single
  `head -c 15` now.
- `sqlite3-doctor` always exited 0. It now exits 1 when it finds problems, so
  it can be used in a script.

### Added - the tools

- `sqlite3-tool biggest <db> [n]` - largest tables and indexes on disk via
  `dbstat`. This is the part of `sqlite3_analyzer` people actually want;
  `sqlite3_analyzer` itself needs TCL to build and was never shipped, though
  `customize.sh` checked for it.
- `sqlite3-tool compile-options [filter]` - see exactly how your `sqlite3` was
  built.
- `sqlite3-tool version`.
- `sqlite3-doctor --quick` (skip `integrity_check` and row counts) and
  `--full`. Row counts are skipped automatically on databases over 256 MB
  unless `--full` is given, so the doctor no longer takes minutes by surprise.
- Both tools honour `SQLITE3_BIN`, which also makes them testable against any
  sqlite3 build.

### Changed - the wrapper

`/system/bin/sqlite3` injected nine PRAGMAs. Five of them just repeated a
compile-time default that already applies to every connection, and the rest are
reset the moment you run `.open` inside the shell, because that creates a new
connection. Only two are worth setting: `busy_timeout`, which has no
compile-time equivalent, and `mmap_size`, which is scaled to the device.
The rest are gone, along with a fork per invocation. `SQLITE3_NO_WRAPPER=1`
bypasses it entirely.

The `.open` caveat is now documented rather than silently not working.

### Other

- `customize.sh` now refuses to install a broken package instead of installing
  it and failing later. It aborts if `sqlite3` or `sqlite3.real` is missing from
  the zip, and aborts if the shipped binary will not execute on the device
  (wrong architecture or corrupt file), printing `uname -m` and
  `ro.product.cpu.abi` so the report is actionable. `sqldiff`, `sqlite3-tool`
  and `sqlite3-doctor` are treated as optional and only warn. It also warns when
  `module.prop` and the binary disagree about the version - the signature of a
  package assembled from mismatched parts - and when the build has
  `SECURE_DELETE` on. The architecture check reads `ro.product.cpu.abi` as well
  as `uname -m`, and the dead `sqlite3_analyzer` branch is gone.
- `service.sh` rebuilds `module.prop` with a read loop instead of `sed -i`, and
  only when the status text actually changed.
- `uninstall.sh` no longer tries to delete `/.sqliterc-full` in the filesystem
  root - nothing ever created it.
- `files/sqliterc-full` documents which PRAGMAs are already compiled in, so it
  no longer suggests setting things that are set.
- The WebUI no longer requests Google Fonts (it fails on a device with no
  network), uses `viewport-fit=cover` with safe-area padding, and its flag
  table now matches the binary.

---

## v3.53.4

- Updated SQLite to version 3.53.4.
- Includes the latest upstream bug fixes and stability improvements.

---

## v3.53.3

> SQLite 3.53.3 - 2026-06-26

Bugfix patch release. No new features.

Fixes for problems in 3.53.0 / 3.53.1 / 3.53.2.

---

**SQLite source info:**
- `SQLITE_SOURCE_ID`: `2026-06-26 20:14:12 d4c0e51e4aeb96955b99185ab9cde75c339e2c29c3f3f12428d364a10d782c62`
- `SHA3-256 (sqlite3.c)`: `28e484abdaa43630e34040ef6ed92be973a1ad54107803d8af5145b889c23ed7`

---

## v3.53.2-r1 - 2026-06-13

### SQLite
- Updated to **SQLite 3.53.2** (2026-06-03)

### New binaries
- **`sqldiff`** - official SQLite diff tool; outputs SQL to transform one database into another. Supports `--schema`, `--table`, `--summary`, `--transaction` and `--vtab` flags. Built from the same source with identical compile flags.

### New scripts
- **`sqlite3-doctor`** - full database diagnostics in one command. Checks file validity, WAL state, page info, freelist/fragmentation, `integrity_check`, `quick_check`, foreign key violations and table stats. Outputs a color-coded report with a summary at the end.
- **`sqlite3-tool`** - helper wrapper with 13 ready-to-use commands: `integrity`, `vacuum`, `analyze`, `optimize`, `wal-checkpoint`, `tables`, `indexes`, `schema`, `size`, `info`, `backup`, `restore`, `doctor`. Backup is WAL-aware: runs `wal_checkpoint(FULL)` and copies `-wal`/`-shm` files automatically.

### Build
- Added `build.sh` - fully automated build script. Drop the two SQLite zip archives (`sqlite-amalgamation-*.zip` and `sqlite-src-*.zip`) in the working directory and run `./build.sh`. Extracts sources, builds all binaries and writes results to `android-module/`. No manual steps required for future version updates.
- Added `SQLITE_ENABLE_STMTVTAB` and `SQLITE_ENABLE_BYTECODE_VTAB` compile flags (were missing in previous builds).

### Help page (`index.html`)
- Added **Tools** section with dedicated pages for `sqldiff`, `sqlite3-doctor` and `sqlite3-tool`.
- Added **Tools** tab to mobile navigation.
- Updated section numbering (Verify → 16, Uninstall → 17).

### Module
- `customize.sh` - updated to set permissions for all new binaries. Each binary is optional: if absent from the zip it is silently skipped, so older zips remain compatible.
- `uninstall.sh` - updated to clean up temp files created by `sqlite3-doctor` and `sqlite3-tool`.

---

## v3.53.2 - 2026-06-03

### Initial Release

- SQLite 3.53.2 built from official amalgamation source
- Android NDK, API 21+, ARM64 target (`-march=armv8-a`)
- PIE binary with `-fstack-protector-strong` and LLD linker
- 16 KB page alignment for Android 15+ compatibility (`-Wl,-z,max-page-size=16384`)

**Wrapper architecture:**
- `sqlite3` is a shell script wrapper; `sqlite3.real` is the compiled binary
- Adaptive `mmap_size` detection from `/proc/meminfo` at startup (64 / 128 / 256 MB)
- Session PRAGMAs injected via `-cmd` - no `$HOME` or `.sqliterc` dependency

**Session defaults applied automatically:**
- `cache_size = -20000` (~20 MB page cache)
- `temp_store = MEMORY`
- `busy_timeout = 5000`
- `synchronous = NORMAL`
- `wal_autocheckpoint = 500`
- `foreign_keys = ON`
- `recursive_triggers = ON`
- `analysis_limit = 1000`

**Extensions enabled:**
- FTS4 (includes FTS3) + FTS3 Parenthesized Queries + FTS5
- JSON1, RTREE, GEOPOLY
- SESSION + PREUPDATE HOOK + DESERIALIZE + UNLOCK NOTIFY
- DBSTAT, DBPAGE, BYTECODE, STMTVTAB, CARRAY virtual tables
- MATH FUNCTIONS, PERCENTILE, STAT4
- API ARMOR, STMT SCAN STATUS, NORMALIZED SQL, SOUNDEX, and more

**Deployed files:**
- `/system/bin/sqlite3` - wrapper script
- `/system/bin/sqlite3.real` - compiled binary
- `/data/local/.sqliterc-full` + `/.sqliterc-full` - full reference config
- `uninstall.sh` - removes all deployed files on uninstall
