<p align="center"><img src="sqlite3.png" alt="SQLite3 Arm64 Only"></p>

# SQLite3 Android ARM64 Only

A standalone **max-feature SQLite3 shell** for rooted Android ARM64 devices.

Built from the official SQLite source with the Android NDK and packaged as a Magisk / KernelSU / SukiSU Ultra / APatch module. It replaces only the `sqlite3` command-line shell. Android's `libsqlite.so` is untouched, so apps and the framework keep using the stock library exactly as before.

<img width="300" alt="sqlite3" src="https://raw.githubusercontent.com/nikakvo/sqlite3-android-arm64-only/main/Sqlite3.jpg" />

---

## What you get

- Upstream SQLite, ARM64, NDK-built (API 21+), verified after linking
- **`sqldiff`**, **`sqlite3-tool`** and **`sqlite3-doctor`** alongside the shell
- Nearly every stable SQLite feature compiled in (see below)
- `busy_timeout` of 5 s and a RAM-scaled `mmap_size` on every start
- Parallel sorter, so large `CREATE INDEX` and `ORDER BY` use more than one core
- 16 KB page aligned, PIE, RELRO + BIND_NOW, no extension loading
- Offline help page in the module's WebUI, and a clean uninstall

## What it does differently from a plain SQLite build

| | |
|---|---|
| `UPDATE` / `DELETE … ORDER BY … LIMIT` | works - the parser is regenerated from `sqlite-src`, since the flag alone does nothing with the ready-made amalgamation |
| Double-quoted strings (`DQS=3`) | accepted, so app databases whose views or triggers use `"text"` can be read, written and altered |
| `fdatasync()` on commit | no metadata flush on every sync |
| `malloc_usable_size()` | no 8-byte size header in front of every allocation |
| `secure_delete` | **off** - freed pages are not zero-filled, which saves writes on flash |
| Extension loading | omitted |

---

## Compiled-in extensions

| Category | Extensions |
|---|---|
| Full-text search | FTS4 (with FTS3), FTS5, FTS3 parenthesized queries |
| Geospatial | RTREE, GEOPOLY |
| Sync & bulk | SESSION, PREUPDATE HOOK, SNAPSHOT, RBU, UNLOCK NOTIFY |
| Virtual tables | DBSTAT, DBPAGE, BYTECODE, STMTVTAB, CARRAY |
| Math & stats | MATH FUNCTIONS, PERCENTILE, STAT4, SORTER REFERENCES |
| Developer | API ARMOR, NORMALIZE, COLUMN METADATA, SOUNDEX, UPDATE/DELETE LIMIT, EXPLAIN COMMENTS, OFFSET SQL FUNC, NULL TRIM, UNKNOWN SQL FUNCTION |

> **FTS4 is there for Android's own databases** (contacts, calendar, SMS); FTS5 is an independent engine with BM25 ranking and prefix queries.
>
> **JSON and `sqlite3_deserialize()` work**, but their old flags no longer exist in SQLite, so `sqlite_compileoption_used()` returns 0 for both - test the feature, not the flag.
>
> **`STMT_SCANSTATUS` is opt-in**, since it adds counters to every `sqlite3_step()`. Rebuild with `WITH_SCANSTATUS=1 ./build.sh` if you want `.scanstats`.

### Compile-time defaults

Applied to every connection, including ones made with `.open`:

| Setting | Value |
|---|---|
| `THREADSAFE` | 1 (full mutex serialization) |
| `TEMP_STORE` | 2 - memory, `PRAGMA temp_store` can override |
| `DEFAULT_CACHE_SIZE` | -16000 (~16 MB) |
| `DEFAULT_SYNCHRONOUS` / `DEFAULT_WAL_SYNCHRONOUS` | 1 (NORMAL) |
| `DEFAULT_FOREIGN_KEYS` | 1 (ON) |
| `DEFAULT_MMAP_SIZE` / `MAX_MMAP_SIZE` | 256 MB / 1 TB |
| `MAX_WORKER_THREADS` / `DEFAULT_WORKER_THREADS` | 4 / 2 |
| `DQS` | 3 |

---

## Tools

| Tool | Purpose |
|---|---|
| `sqlite3` | wrapper: sets `busy_timeout` and a RAM-scaled `mmap_size`, then runs `sqlite3.real` |
| `sqlite3.real` | the compiled binary - rebuilt from each upstream SQLite release |
| `sqldiff` | official SQLite tool - diff two databases |
| `sqlite3-tool` | 18 helper commands for inspection and maintenance |
| `sqlite3-doctor` | full diagnostic, exits non-zero on problems |

### sqlite3-tool

```
Inspect:   info · tables · indexes · schema · size · biggest · diskused · doctor
Maintain:  integrity · vacuum · analyze · optimize · wal-checkpoint
Data:      backup · restore · recover
Build:     compile-options · version
```

```sh
su -c '/system/bin/sqlite3-tool info /data/data/com.example/databases/app.db'
su -c '/system/bin/sqlite3-tool backup /data/data/com.example/databases/app.db /sdcard/app.db'
su -c '/system/bin/sqlite3-tool biggest /sdcard/big.db 10'
su -c '/system/bin/sqlite3-tool diskused /sdcard/big.db'
su -c '/system/bin/sqlite3-tool recover /sdcard/broken.db /sdcard/rescued.db'
su -c '/system/bin/sqlite3-tool compile-options WORKER'
```

`backup` and `restore` go through SQLite's online backup API, not `cp`: safe on a live database, no write access needed to the source, owner and SELinux label preserved, verified with `integrity_check` before the destination is replaced - a failed backup leaves the previous copy untouched. `biggest` is a quick top-N list of the largest tables and indexes via `dbstat`. `diskused` prints SQLite's full space report (`.diskused`, which replaced the deprecated `sqlite3_analyzer`): payload, metadata, unused space, fragmentation and overflow pages per table and index. It opens the database read-only, so it is safe on a database an app is using. `recover` rescues what is still readable from a damaged database into a new file with SQLite's `.recover`: the damaged file is only read, an existing destination is never overwritten, the rebuild runs in safe mode and the result is checked with `integrity_check`; it shows the rows of every table in the copy next to the source and names every table, row, index, view or trigger that is not in the copy. A table or index that uses an Android-only collation cannot be rebuilt (on `contacts2.db` the whole `raw_contacts` table), so recover a system app's database only as a last resort. Exit code 0: complete copy; 2: incomplete or not fully comparable; 1: nothing written.

Every command waits up to 5 s on a busy database, refuses files that are not SQLite databases, and shows SQLite's own error when a write fails. Environment: `SQLITE3_BIN`, `SQLITE3_BUSY_MS` (default 5000), `NO_COLOR`.

### sqlite3-doctor

```sh
su -c '/system/bin/sqlite3-doctor [--quick|--full] <database.db>'
```

Header validation, WAL state (a non-empty `-wal` of a database in use is normal; only one above 4 MB is warned about), page and freelist analysis, `integrity_check`, `foreign_key_check` and per-table row counts. On a database with Android-only collations (`LOCALIZED`, `UNICODE`, `PHONEBOOK`) the check runs table by table and names the tables it could not check. A check that cannot run - locked or unreadable database - is reported with SQLite's error and counted as a problem rather than passed over. Row counts are skipped above 256 MB unless `--full`; `--quick` runs `quick_check` instead of `integrity_check` and skips row counts. When only indexes are damaged it suggests `REINDEX`; for other damage it points to `sqlite3-tool recover`. Exits 1 on problems, so it works in scripts.

---

## Wrapper

`/system/bin/sqlite3` is a small shell script: it reads `/proc/meminfo`, picks an `mmap_size` (64 / 128 / 256 / 512 MB by RAM), passes it with `-mmap` and `busy_timeout` with the `.timeout` dot-command, and hands every argument to `sqlite3.real`. No SQL is run through `-cmd`: with `-bail` the SQLite shell exits right after the first SQL `-cmd` and never runs your statement. Everything else is a compile-time default. `SQLITE3_NO_WRAPPER=1` bypasses it.

> PRAGMAs set at startup belong to the connection open at that moment. Running `.open` inside the shell creates a **new** connection with `busy_timeout` back to 0 (`mmap_size` is kept - `-mmap` is process-wide). Run `.timeout 5000` after `.open`, or pass the database on the command line.

## `.sqliterc-full`

An annotated reference config is deployed to `/data/local/.sqliterc-full`: every tunable PRAGMA with notes on what it does and when it is unsafe, all commented out. The module rewrites it at every boot, so copy it before uncommenting anything and load your copy instead.

```sh
su -c '/system/bin/sqlite3 -init /data/local/.sqliterc-full /path/to/database.db'
```

---

## Installation

1. Download the latest `.zip` from [Releases](https://github.com/nikakvo/sqlite3-android-arm64-only/releases)
2. Install via **Magisk**, **KernelSU**, **SukiSU Ultra** or **APatch**
3. Reboot
4. Verify:

```sh
su -c '/system/bin/sqlite3 --version'
su -c '/system/bin/sqlite3-tool version'
echo "SELECT sqlite_compileoption_used('SECURE_DELETE');" | su -c '/system/bin/sqlite3 :memory:'   # 0
```

The installer stops if the package is incomplete or the shipped binary will not execute on your device, rather than installing something that fails later.

| Requirement | Details |
|---|---|
| Architecture | ARM64 only |
| Root manager | Magisk · KernelSU · SukiSU Ultra · APatch |
| Android (Magisk) | 6.0+ (API 23+) |
| Android (KernelSU / SukiSU) | 12+ |
| WebUI | needs a manager that renders `webroot` (KernelSU, SukiSU, APatch, MMRL) |

---

## Building

Linux or WSL. Under WSL, work in the Linux home (`~/`), not under `/mnt/c`.

```sh
sudo apt install build-essential unzip zip
# put sqlite-amalgamation-XYYZZPP.zip and the matching sqlite-src-XYYZZPP.zip next to build.sh
export ANDROID_NDK_HOME=/path/to/android-ndk
./build.sh                                    # -> ./android-module/
./build.sh --module                           # + the complete flashable zip, in /mnt/d/moduls if it exists
./build.sh --module --out /path/to/dir        # ... or in another folder
./build.sh --install /path/to/module --zip    # use a local module tree instead
./build.sh --help                             # all options
```

| Variable | Effect |
|---|---|
| `API=21` | minimum Android API level |
| `WITH_UPDATE_LIMIT=0` | leave out `UPDATE`/`DELETE … LIMIT`. On by default, which regenerates `sqlite3.c` from `sqlite-src` and needs `cc` and `make` |
| `WITH_SCANSTATUS=1` | enable `.scanstats` |
| `SKIP_HOST_TEST=1` | skip the functional test on the build machine |

Optional: a `SHA3SUMS` file next to the archives, one `<sha3-256>  <file name>` line per archive, with the hashes from the [download page](https://www.sqlite.org/download.html). When it is there, a missing or different hash stops the build.

Key flags - the full list, with what each one does, is in the module's help page:

```
-O2 -march=armv8-a -fPIE -pie -fuse-ld=lld
-fstack-protector-strong -ffunction-sections -fdata-sections
-Wl,--gc-sections -Wl,--as-needed -Wl,--strip-all
-Wl,-z,relro -Wl,-z,now -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384
```

### The build verifies itself

Nothing is written to `android-module/` until the staged binaries pass every check:

- **Archives**: both come from the same SQLite check-in (`SQLITE_SOURCE_ID`), and match `SHA3SUMS` when that file is present.

- **Compile options** read back out of the binary and checked against the flag list - missing, wrong-valued, and unwanted options (`SECURE_DELETE`, …) all fail the build.
- **Platform flags** leave no trace in the option list, so it checks that the binary really imports `malloc_usable_size()`, `fdatasync()` and `localtime_r()`.
- **ELF**, both binaries: AArch64, PIE, BIND_NOW, RELRO, stripped, 16 KB aligned segments, no libraries besides `libc.so`, `libm.so`, `libdl.so`.
- **Functional test**: the same sources and SQLite flags built for the host and run through FTS5, FTS4, R-Tree, Geopoly, JSON, math, percentile, dbstat, double-quoted strings, `DELETE … LIMIT` and `sqldiff`.

- **Module test suite**: `tests/sqlite3-module-test.sh` run against that host build through the module's own wrapper, `sqlite3-tool` and `sqlite3-doctor` (295 tests). Needs `--module`, `--install DIR`, or the scripts next to `build.sh`.

It then writes `SHA256SUMS` and `BUILDINFO` (SQLite source ID, NDK revision, API level, defines).

Worth knowing before you edit the flag list: most SQLite options are tested with `#ifdef`, not by value, so `-DSQLITE_SECURE_DELETE=0` **enables** secure delete. If you don't want a feature, leave the flag out entirely - the verification step exists to catch exactly this.

## Testing on the phone

After installing a new release, run the same suite on the device. Termux cannot execute scripts from `/sdcard`, so copy it first:

```sh
cp /sdcard/Download/sqlite3-module-test.sh ~/
su -c 'sh /data/data/com.termux/files/home/sqlite3-module-test.sh'
```

It checks the binary, every compile option, the SQL features, the wrapper (including waiting on a locked database), `sqldiff`, both tools and the installation itself (permissions, SELinux label, `module.prop`, `.sqliterc-full`). The log goes to `/sdcard/Download/sqlite3-module-test.log`; the exit status is 0 only when everything passed.

---

## Module Info

| Property | Value |
|---|---|
| Module ID | `sqlite3-arm64-only` |
| Author | Tears Burn |
| Architecture | ARM64 |
| Build type | Standalone max-feature shell |

[Changelog](CHANGELOG.md) · [SQLite](https://www.sqlite.org/) · Android NDK

*Intended for developers, power users, database inspection, forensic analysis, and advanced Android maintenance workflows.*

## License

The module's scripts, WebUI and build tooling are [MIT](LICENSE).
SQLite itself, and the `sqlite3` / `sqldiff` binaries built from it, are in the [public domain](https://sqlite.org/copyright.html).
