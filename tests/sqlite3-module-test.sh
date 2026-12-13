#!/system/bin/sh
# sqlite3-module-test.sh - functional test suite for sqlite3-android-arm64-only
# Part of nikakvo/sqlite3-android-arm64-only
#
# Tests the installed module end to end: the binary and its compile options,
# the sqlite3 wrapper, sqldiff, sqlite3-tool, sqlite3-doctor and, on a phone,
# the module installation itself. Run it after every new build.
#
# On the phone (Termux cannot execute scripts from /sdcard):
#   cp /sdcard/Download/sqlite3-module-test.sh ~/
#   su -c 'sh /data/data/com.termux/files/home/sqlite3-module-test.sh'
#
# The full log is written to /sdcard/Download/sqlite3-module-test.log.
#
# Environment:
#   BIN_DIR   directory holding sqlite3, sqlite3.real, sqldiff, sqlite3-tool
#             and sqlite3-doctor (default /system/bin)
#   WORK      scratch directory (default /data/local/tmp/sqlite3-test.<pid>).
#             It must not exist yet, or be empty, or be a scratch directory
#             of an earlier run; anything else is refused, never deleted.
#   LOG       log file (default /sdcard/Download/sqlite3-module-test.log)
#   KEEP=1    keep the scratch directory
#   VERBOSE=1 print the output of every passing test too
#
# Tests for features of a newer SQLite than the binary under test are
# reported as SKIP, so the same suite can check an older build too.
#
# Exit status: 0 if every test passed, 1 otherwise.

SUITE_VERSION="1.3"
MOD_ID="sqlite3-arm64-only"

BIN_DIR="${BIN_DIR:-/system/bin}"
[ -d /data/local/tmp ] && DEF_WORK="/data/local/tmp/sqlite3-test.$$" || DEF_WORK="${TMPDIR:-/tmp}/sqlite3-test.$$"
WORK="${WORK:-$DEF_WORK}"
# The scratch directory is wiped before and after the run. Only ever wipe a
# directory this suite created: it carries this marker file. With a WORK such
# as /data/local/tmp, version 1.0 would have deleted everything in it.
MARKER=".sqlite3-module-test-scratch"
case "$WORK" in
    '' | / | /data | /data/local | /data/local/tmp | /sdcard | /sdcard/ | /system | /system/* | /tmp | "${HOME:-/}")
        echo "Refusing to use WORK=$WORK as the scratch directory" >&2; exit 1 ;;
esac
if [ -d "$WORK" ] && [ ! -f "$WORK/$MARKER" ] && [ -n "$(ls -A "$WORK" 2>/dev/null)" ]; then
    echo "WORK=$WORK exists and is not empty; not deleting it. Use a new directory." >&2
    exit 1
fi
if [ -z "${LOG:-}" ]; then
    if [ -d /sdcard/Download ] && [ -w /sdcard/Download ]; then
        LOG=/sdcard/Download/sqlite3-module-test.log
    else
        LOG="${TMPDIR:-/tmp}/sqlite3-module-test.log"
    fi
fi

WRAP="$BIN_DIR/sqlite3"
REAL="$BIN_DIR/sqlite3.real"
DIFF="$BIN_DIR/sqldiff"
TOOL="$BIN_DIR/sqlite3-tool"
DOC="$BIN_DIR/sqlite3-doctor"

# The tools look for /system/bin/sqlite3.real; point them at the tested one.
export SQLITE3_BIN="$REAL"
export NO_COLOR=1
unset SQLITE3_NO_WRAPPER

RESULTS="$WORK/.results"

# ── Framework ─────────────────────────────────────────────────────────────────
pass() { echo "PASS" >> "$RESULTS"; printf '  [PASS] %s\n' "$1"; }
fail() {
    echo "FAIL" >> "$RESULTS"
    printf '  [FAIL] %s\n' "$1"
    [ -z "$2" ] || printf '%s\n' "$2" | head -n 15 | sed 's/^/           | /'
}
skip() { echo "SKIP" >> "$RESULTS"; printf '  [SKIP] %s\n' "$1"; }
section() { printf '\n== %s\n' "$1"; }

# t_eq <description> <expected> <actual>
t_eq() {
    if [ "$2" = "$3" ]; then
        pass "$1"
        [ "${VERBOSE:-0}" = "1" ] && printf '%s\n' "$3" | sed 's/^/           | /'
    else
        fail "$1" "expected: [$2]
got:      [$3]"
    fi
}

# t_has <description> <needle> <haystack>
t_has() {
    case "$3" in
        *"$2"*) pass "$1" ;;
        *) fail "$1" "missing: [$2]
in:      [$3]" ;;
    esac
}

# t_rc <description> <expected-rc> <command...>
t_rc() {
    _d="$1"; _want="$2"; shift 2
    _out=$("$@" 2>&1); _got=$?
    if [ "$_got" = "$_want" ]; then pass "$_d"
    else fail "$_d" "exit status $_got, wanted $_want
$_out"
    fi
}

# q <sql...> - run SQL on an in-memory database with the raw binary
q() { "$REAL" -batch :memory: "$@" 2>&1; }

# at_least <x.y.z> - is the binary under test at least that SQLite version?
SQLV=""
vnum() { printf '%s\n' "$1" | awk -F. '{printf "%d", $1 * 1000000 + $2 * 1000 + $3}'; }
at_least() { [ -n "$SQLV" ] && [ "$(vnum "$SQLV")" -ge "$(vnum "$1")" ]; }

# ── Test groups ───────────────────────────────────────────────────────────────
test_files() {
    section "Files"
    for f in sqlite3 sqlite3.real sqldiff sqlite3-tool sqlite3-doctor; do
        if [ -x "$BIN_DIR/$f" ]; then pass "$f is present and executable"
        else fail "$f is present and executable" "$BIN_DIR/$f"
        fi
    done
    [ -x "$REAL" ] || { fail "cannot continue without sqlite3.real"; return 1; }
    V=$("$REAL" --version 2>&1)
    case "$V" in
        3.*) SQLV=$(printf '%s' "$V" | cut -d' ' -f1); pass "sqlite3.real runs: $SQLV" ;;
        *) fail "sqlite3.real runs" "$V"; return 1 ;;
    esac
}

test_compile_options() {
    section "Compile options"
    OPTS=$(q "PRAGMA compile_options;")
    for o in THREADSAFE=1 USE_URI OMIT_LOAD_EXTENSION DQS=3 LIKE_DOESNT_MATCH_BLOBS \
             TEMP_STORE=2 DEFAULT_MEMSTATUS=0 DEFAULT_CACHE_SIZE=-16000 STMTJRNL_SPILL=-1 \
             DEFAULT_WAL_SYNCHRONOUS=1 DEFAULT_SYNCHRONOUS=1 DEFAULT_FOREIGN_KEYS \
             DEFAULT_MMAP_SIZE=268435456 MAX_MMAP_SIZE=1099511627776 \
             MAX_WORKER_THREADS=4 DEFAULT_WORKER_THREADS=2 ENABLE_SORTER_REFERENCES \
             ENABLE_FTS3_PARENTHESIS ENABLE_FTS4 ENABLE_FTS5 ENABLE_RTREE ENABLE_GEOPOLY \
             ENABLE_STAT4 ENABLE_MATH_FUNCTIONS ENABLE_PERCENTILE ENABLE_OFFSET_SQL_FUNC \
             ENABLE_SESSION ENABLE_PREUPDATE_HOOK ENABLE_SNAPSHOT ENABLE_RBU \
             ENABLE_UNLOCK_NOTIFY ENABLE_DBSTAT_VTAB ENABLE_DBPAGE_VTAB ENABLE_STMTVTAB \
             ENABLE_BYTECODE_VTAB ENABLE_CARRAY ENABLE_COLUMN_METADATA ENABLE_NORMALIZE \
             ENABLE_EXPLAIN_COMMENTS ENABLE_UNKNOWN_SQL_FUNCTION ENABLE_NULL_TRIM \
             ENABLE_API_ARMOR SOUNDEX ENABLE_UPDATE_DELETE_LIMIT; do
        # DEFAULT_FOREIGN_KEYS is reported with or without "=1" depending on version
        if printf '%s\n' "$OPTS" | grep -qx -e "$o" -e "$o=1"; then pass "has $o"
        else fail "has $o"
        fi
    done
    for o in SECURE_DELETE FAST_SECURE_DELETE OMIT_JSON OMIT_DESERIALIZE; do
        if printf '%s\n' "$OPTS" | grep -qx "$o"; then fail "does not have $o"
        else pass "does not have $o"
        fi
    done
}

test_defaults() {
    section "Connection defaults (compile-time)"
    t_eq "foreign_keys = 1"        "1"      "$(q 'PRAGMA foreign_keys;')"
    t_eq "secure_delete = 0"       "0"      "$(q 'PRAGMA secure_delete;')"
    t_eq "synchronous = 1 (NORMAL)" "1"     "$(q 'PRAGMA synchronous;')"
    t_eq "cache_size = -16000"     "-16000" "$(q 'PRAGMA cache_size;')"
    t_eq "threads = 2"             "2"      "$(q 'PRAGMA threads;')"
    t_eq "busy_timeout = 0 without wrapper" "0" "$(q 'PRAGMA busy_timeout;')"
    D="$WORK/defaults.db"
    "$REAL" "$D" "CREATE TABLE t(x);" >/dev/null 2>&1
    t_eq "mmap_size = 256 MB on a file database" "268435456" "$("$REAL" "$D" 'PRAGMA mmap_size;' 2>&1)"
}

test_features() {
    section "SQL features"
    t_eq "FTS5" "hello world" "$(q "CREATE VIRTUAL TABLE t USING fts5(c); INSERT INTO t VALUES('hello world'),('bye'); SELECT c FROM t WHERE t MATCH 'hel*';")"
    t_eq "FTS5 bm25 + highlight" "[hello] world" "$(q "CREATE VIRTUAL TABLE t USING fts5(c); INSERT INTO t VALUES('hello world'); SELECT highlight(t,0,'[',']') FROM t WHERE t MATCH 'hello' ORDER BY bm25(t);")"
    t_eq "FTS4 enhanced query syntax" "hello world" "$(q "CREATE VIRTUAL TABLE t USING fts4(c); INSERT INTO t VALUES('hello world'); SELECT c FROM t WHERE t MATCH 'hello AND (world OR earth)';")"
    t_eq "FTS3 table" "1" "$(q "CREATE VIRTUAL TABLE t USING fts3(c); INSERT INTO t VALUES('abc'); SELECT count(*) FROM t WHERE t MATCH 'abc';")"
    t_eq "R-Tree" "1" "$(q "CREATE VIRTUAL TABLE g USING rtree(id,a,b); INSERT INTO g VALUES(1,0,10); SELECT id FROM g WHERE a<=5 AND b>=5;")"
    t_eq "Geopoly" "A" "$(q "CREATE VIRTUAL TABLE z USING geopoly(name); INSERT INTO z(name,_shape) VALUES('A','[[0,0],[1,0],[1,1],[0,1],[0,0]]'); SELECT name FROM z WHERE geopoly_contains_point(_shape,0.5,0.5);")"
    t_eq "JSON" "1" "$(q "SELECT json_extract('{\"a\":1}','\$.a');")"
    t_eq "JSONB" "1" "$(q "SELECT jsonb('{\"a\":1}') ->> '\$.a';")"
    t_eq "json_each" "3" "$(q "SELECT count(*) FROM json_each('[1,2,3]');")"
    t_eq "math functions" "1.0" "$(q 'SELECT round(ln(exp(1)),6);')"
    t_eq "percentile / median" "2.0" "$(q 'SELECT median(column1) FROM (VALUES(1),(2),(9));')"
    t_eq "percentile()" "5.0" "$(q 'SELECT percentile(column1,50) FROM (VALUES(1),(5),(9));')"
    t_eq "soundex" "R163" "$(q "SELECT soundex('Robert');")"
    t_eq "window functions" "1|2|3" "$(q "SELECT group_concat(r,'|') FROM (SELECT row_number() OVER (ORDER BY x) r FROM (SELECT 3 x UNION SELECT 1 UNION SELECT 2));")"
    t_eq "RETURNING" "7" "$(q 'CREATE TABLE a(x); INSERT INTO a VALUES(7) RETURNING x;')"
    t_eq "UPSERT" "2" "$(q 'CREATE TABLE a(k PRIMARY KEY,v); INSERT INTO a VALUES(1,1); INSERT INTO a VALUES(1,1) ON CONFLICT(k) DO UPDATE SET v=v+1; SELECT v FROM a;')"
    t_has "STRICT tables reject bad types" "cannot store TEXT value in INTEGER column" \
        "$(q "CREATE TABLE a(x INTEGER) STRICT; INSERT INTO a VALUES('abc');")"
    t_eq "generated columns" "4" "$(q 'CREATE TABLE a(x, y AS (x*2)); INSERT INTO a(x) VALUES(2); SELECT y FROM a;')"
    t_eq "DELETE ... ORDER BY ... LIMIT" "2,3" "$(q 'CREATE TABLE a(x); INSERT INTO a VALUES(1),(2),(3); DELETE FROM a ORDER BY x LIMIT 1; SELECT group_concat(x) FROM a;')"
    t_eq "UPDATE ... ORDER BY ... LIMIT" "1,2,30" "$(q 'CREATE TABLE a(x); INSERT INTO a VALUES(1),(2),(3); UPDATE a SET x=x*10 ORDER BY x DESC LIMIT 1; SELECT group_concat(x) FROM a;')"
    t_eq "double-quoted string literal (DQS=3)" "abc" "$(q 'SELECT "abc";')"
    t_eq "dbstat" "1" "$(q 'CREATE TABLE a(x); SELECT count(*)>0 FROM dbstat;')"
    t_eq "sqlite_dbpage" "1" "$(q 'CREATE TABLE a(x); SELECT count(*)>0 FROM sqlite_dbpage;')"
    t_eq "bytecode()" "1" "$(q "SELECT count(*)>0 FROM bytecode('SELECT 1');")"
    t_eq "sqlite_stmt" "1" "$(q 'SELECT count(*)>0 FROM sqlite_stmt;')"
    # $carray_primes is a test binding built into the sqlite3 shell
    t_eq "carray()" "26" "$(q 'SELECT count(*) FROM carray($carray_primes);')"
    t_eq "sqlite_offset()" "1" "$(q 'CREATE TABLE a(x); INSERT INTO a VALUES(1); SELECT sqlite_offset(x)>0 FROM a;')"
    t_eq "LIKE does not match BLOBs" "0" "$(q "SELECT x'616263' LIKE 'abc';")"
    t_has "load_extension is compiled out" "no such function: load_extension" "$(q "SELECT load_extension('x');")"
    t_has "EXPLAIN comments" "r[" "$(q '.explain off' 'EXPLAIN SELECT 1;')"
    t_eq "STAT4 fills sqlite_stat4" "1" "$(q 'CREATE TABLE a(x); CREATE INDEX i ON a(x); INSERT INTO a SELECT value%10 FROM generate_series(1,200); ANALYZE; SELECT count(*)>0 FROM sqlite_stat4;')"
    SESS=$(q '.help session')
    t_has ".session is available (SESSION)" ".session" "$SESS"
}

test_sqlite_3_54() {
    section "SQLite 3.54.0 features"
    if ! at_least 3.54.0; then
        skip "SQLite $SQLV is older than 3.54.0"
        return 0
    fi
    # Date and time: "weekday -N" moves back to weekday N (0 = Sunday) unless
    # the date already is one; "end of" goes to the last moment of the unit.
    # 2026-10-09 is a Friday.
    t_eq "date: weekday -1 (back to Monday)" "2026-10-05" "$(q "SELECT date('2026-10-09','weekday -1');")"
    t_eq "date: weekday -5 on a Friday stays" "2026-10-09" "$(q "SELECT date('2026-10-09','weekday -5');")"
    t_eq "date: end of month (leap year)" "2024-02-29" "$(q "SELECT date('2024-02-10','end of month');")"
    t_eq "date: end of month" "2026-02-28" "$(q "SELECT date('2026-02-10','end of month');")"
    t_eq "date: end of day" "2026-10-09 23:59:59" "$(q "SELECT datetime('2026-10-09 10:00','end of day');")"
    t_eq "date: end of year" "2026-12-31" "$(q "SELECT date('2026-10-09','end of year');")"

    # format()/printf(): %J renders a JSON string literal, %j the same
    # without the surrounding quotes.
    t_eq "format('%J')" '"a\"b"' "$(q "SELECT format('%J', 'a\"b');")"
    t_eq "format('%j')" 'x\"y' "$(q "SELECT format('%j', 'x\"y');")"
    t_eq "format('%J') builds valid JSON" "1" \
        "$(q "SELECT json_valid(format('{\"k\":%J}', 'q\"'||char(10)||char(9)||'\\'));")"

    # Query planner changes: same results, less work.
    t_eq "UNION ... LIMIT 1" "1" "$(q 'SELECT count(*) FROM (SELECT 1 UNION SELECT 2 LIMIT 1);')"
    t_eq "IN (SELECT DISTINCT ...)" "1" "$(q 'SELECT 3 IN (SELECT DISTINCT value FROM generate_series(1,5));')"
    t_eq "expr OR TRUE / expr OR FALSE" "3|1" \
        "$(q 'CREATE TABLE a(x); INSERT INTO a VALUES(1),(2),(3); SELECT (SELECT count(*) FROM a WHERE x=5 OR TRUE)||"|"||(SELECT count(*) FROM a WHERE x=2 OR FALSE);')"
    t_eq "UPDATE keeps an expression index correct" "ok|Z" \
        "$(q "CREATE TABLE t(a,b); CREATE INDEX i ON t(lower(a)); INSERT INTO t VALUES('X',1),('Y',2);" \
             "UPDATE t SET b=b+1; UPDATE t SET a='Z' WHERE b=3;" \
             "SELECT (SELECT integrity_check FROM pragma_integrity_check)||'|'||(SELECT a FROM t WHERE lower(a)='z');")"
    t_has "ALTER TABLE refuses a column named rowid" "rowid" \
        "$(q 'CREATE TABLE t(x);' 'ALTER TABLE t ADD COLUMN rowid INT;')"
    t_has "new limits: schema, trigger_steps" "trigger_steps" "$(q '.limit')"

    # CLI output options
    t_eq ".mode --rowcount on" "1
2
(2 rows)" "$(q '.mode list --rowcount on' 'SELECT 1 UNION SELECT 2;')"
    t_eq ".mode --ifmt / --fpfmt" "00000042|3.142" "$(q '.mode list --ifmt %08d --fpfmt %.3f' 'SELECT 42, 3.14159;')"
    t_eq "column modes show the header with no rows" "a
-" "$(q '.mode column' 'SELECT 1 AS a WHERE 0;')"

    # diskused(): the sqlite3_analyzer replacement, built into the shell.
    DU="$WORK/du.db"
    "$REAL" "$DU" "CREATE TABLE plain(id INTEGER PRIMARY KEY, v); CREATE INDEX plain_v ON plain(v);" \
        "INSERT INTO plain(v) SELECT randomblob(200) FROM generate_series(1,500);" >/dev/null 2>&1
    t_eq "diskused() SQL function" "1" "$("$REAL" "$DU" "SELECT diskused('main') LIKE '%Pages in the database%';" 2>&1)"
    OUT=$("$WRAP" -readonly "$DU" .diskused 2>&1)
    t_has ".diskused through the wrapper, read-only" "PLAIN_V" "$OUT"
    PAGES=$(printf '%s\n' "$OUT" | sed -n 's/^Pages in the database\.*  *\([0-9][0-9]*\).*/\1/p')
    t_eq ".diskused page count = PRAGMA page_count" "$("$REAL" "$DU" 'PRAGMA page_count;' 2>&1)" "$PAGES"
    t_eq ".diskused leaves the database unchanged" "ok|2" \
        "$("$REAL" "$DU" "SELECT (SELECT integrity_check FROM pragma_integrity_check)||'|'||(SELECT count(*) FROM sqlite_schema);" 2>&1)"
}

test_sqlite_3_55() {
    section "SQLite 3.55.0 features"
    if ! at_least 3.55.0; then
        skip "SQLite $SQLV is older than 3.55.0"
        return 0
    fi
    # .if / .elseif / .else / .endif with capable(): scripts that adapt to
    # what the build has (compile options, functions, modules, VFS).
    printf '%s\n' ".if capable('fts5')" ".print fts5" ".else" ".print none" ".endif" \
        ".if capable('nonsense')" ".print wrong" ".elseif capable('dbstat')" ".print dbstat" ".endif" > "$WORK/if.sql"
    t_eq ".if / .elseif / .else with capable()" "fts5
dbstat" "$("$REAL" -batch :memory: < "$WORK/if.sql" 2>&1)"
    t_eq "capable(): options, modules, functions, unknown" "1|1|1|1|0" \
        "$(q "SELECT capable('ENABLE_FTS5')||'|'||capable('fts5')||'|'||capable('dbstat')||'|'||capable('generate_series')||'|'||capable('nonsense');")"
    t_eq "capable('unsafe') is 0 in safe mode" "1|0" \
        "$(q "SELECT capable('unsafe');")|$("$REAL" -batch -safe :memory: "SELECT capable('unsafe');" 2>&1)"

    # .safe: safe mode from inside a script, cannot be undone.
    t_has ".safe blocks .shell" "safe mode" "$(q '.safe' '.shell echo x')"
    t_has ".safe blocks ATTACH" "safe mode" "$(q '.safe' "ATTACH '$WORK/att.db' AS x;")"
    t_eq  "... and nothing was created" "" "$(ls "$WORK/att.db" 2>/dev/null)"
    t_eq  ".safe still allows normal SQL" "6" "$(q '.safe' 'SELECT 1+2+3;')"
    R="$WORK/rec.db"
    "$REAL" "$R" "CREATE TABLE t(x); INSERT INTO t VALUES(1);" >/dev/null 2>&1
    t_eq ".recover output starts with .safe" ".safe" "$("$REAL" -batch -readonly "$R" .recover 2>/dev/null | grep -m 1 -x '\.safe')"

    # Test scripts: .testcase / .check (new --regexp, --not), -v, --runtests.
    printf '%s\n' ".testcase a1" "SELECT 'abc123';" ".check --regexp [0-9]+" \
        ".testcase a2" "SELECT 'x';" ".check --not y" > "$WORK/ok.sql"
    printf '%s\n' ".testcase b1" "SELECT 1;" ".check 2" > "$WORK/bad.sql"
    t_eq ".check --regexp / --not pass (-v)" "2 tests run with 0 errors" \
        "$("$REAL" -batch -v :memory: < "$WORK/ok.sql" 2>&1 | tail -n 1)"
    t_rc ".check failure gives exit status 1" 1 sh -c "\"$REAL\" -batch :memory: < \"$WORK/bad.sql\""
    OUT=$(cd "$WORK" && "$WRAP" --runtests ok.sql bad.sql 2>&1); RC=$?
    t_eq "--runtests through the wrapper: exit status 1 (one failure)" "1" "$RC"
    t_has "--runtests: per-script and total counts" "tests     3   errors     1   scripts     2" "$OUT"

    # SQLITE_LIMIT_CTES, new limit against hostile SQL.
    t_has ".limit lists ctes" "ctes" "$(q '.limit')"
    t_has "a lowered ctes limit is enforced" "too many CTEs" \
        "$(q '.limit ctes 1' 'WITH a AS (SELECT 1), b AS (SELECT 2) SELECT * FROM a, b;')"

    # Planner: a partial index can be a covering index.
    t_has "partial index used as a covering index" "COVERING INDEX i" \
        "$(q 'CREATE TABLE t(a,b,c); CREATE INDEX i ON t(a) WHERE b=5;' 'EXPLAIN QUERY PLAN SELECT a FROM t WHERE b=5 AND a>0;')"
    t_eq "JSON5: keyword as an unquoted label" '{"Infinity":1}' "$(q "SELECT json('{Infinity:1}');")"
    t_eq "printf('%#08x') counts 0x in the width" "0x0000ff" "$(q "SELECT printf('%#08x', 255);")"
    t_has "RENAME COLUMN refuses a column in a USING join" "appears in a USING clause" \
        "$(q 'CREATE TABLE t(id,x); CREATE TABLE u(id,y); CREATE VIEW v AS SELECT x FROM t JOIN u USING(id);' 'ALTER TABLE t RENAME COLUMN id TO k;')"

    # Stronger checks. A partial index whose WHERE clause was changed in the
    # schema holds rows it should not: 3.54 called that "ok".
    PI="$WORK/partial-index.db"
    rm -f "$PI"
    "$REAL" "$PI" "CREATE TABLE t(a); INSERT INTO t SELECT value FROM generate_series(1,10); CREATE INDEX i ON t(a) WHERE a>5;" \
        ".dbconfig defensive off" "PRAGMA writable_schema=ON;" \
        "UPDATE sqlite_master SET sql = replace(sql, 'a>5', 'a>8') WHERE name = 'i';" >/dev/null 2>&1
    t_has "integrity_check finds surplus entries in a partial index" "wrong # of entries in index i" \
        "$("$REAL" "$PI" 'PRAGMA integrity_check;' 2>&1)"
    # A WITHOUT ROWID table whose key collation was changed: rows out of order.
    WR="$WORK/without-rowid.db"
    rm -f "$WR"
    "$REAL" "$WR" "CREATE TABLE w(k TEXT PRIMARY KEY, v) WITHOUT ROWID; INSERT INTO w VALUES('B',1),('a',2),('C',3);" \
        ".dbconfig defensive off" "PRAGMA writable_schema=ON;" \
        "UPDATE sqlite_master SET sql = replace(sql, 'k TEXT PRIMARY KEY', 'k TEXT COLLATE NOCASE PRIMARY KEY') WHERE name = 'w';" >/dev/null 2>&1
    t_has "quick_check finds out-of-order WITHOUT ROWID keys" "not in PRIMARY KEY order" \
        "$("$REAL" "$WR" 'PRAGMA quick_check;' 2>&1)"
}

test_heavy() {
    section "Workload"
    H="$WORK/heavy.db"
    "$REAL" "$H" "PRAGMA journal_mode=WAL;" \
        "CREATE TABLE t(id INTEGER PRIMARY KEY, a TEXT, b REAL);" \
        "INSERT INTO t(a,b) SELECT hex(randomblob(16)), random()%1000 FROM generate_series(1,100000);" \
        "CREATE INDEX t_a ON t(a);" "CREATE INDEX t_b ON t(b);" >/dev/null 2>&1
    t_eq "100k rows + 2 indexes (parallel sorter)" "100000" "$("$REAL" "$H" 'SELECT count(*) FROM t INDEXED BY t_a;' 2>&1)"
    t_eq "integrity_check on the result" "ok" "$("$REAL" "$H" 'PRAGMA integrity_check;' 2>&1)"
    t_eq "ORDER BY over 100k rows" "100000" "$("$REAL" "$H" 'SELECT count(*) FROM (SELECT a FROM t NOT INDEXED ORDER BY a DESC, b);' 2>&1)"
    t_eq "VACUUM" "ok" "$("$REAL" "$H" 'VACUUM;' 'PRAGMA quick_check;' 2>&1)"
    # Temporary files on disk (temp_store=FILE). SQLite 3.54.0 opens them with
    # O_TMPFILE where the file system supports it, else falls back to a named
    # file: either way the sort must finish and leave nothing behind.
    TD="$WORK/tmpfiles"
    mkdir -p "$TD"
    t_eq "on-disk temp files (temp_store=FILE)" "20000" \
        "$(cd "$TD" && SQLITE_TMPDIR="$TD" "$REAL" :memory: 'PRAGMA temp_store=FILE;' \
            'CREATE TEMP TABLE x(a); INSERT INTO x SELECT randomblob(500) FROM generate_series(1,20000);' \
            'SELECT count(*) FROM (SELECT a FROM x ORDER BY a);' 2>&1)"
    t_eq "... and no temp files are left behind" "" "$(ls -A "$TD")"
}

test_wrapper() {
    section "sqlite3 wrapper"
    W="$WORK/wrap.db"
    "$REAL" "$W" "CREATE TABLE t(x); INSERT INTO t VALUES(1),(2);" >/dev/null 2>&1
    t_eq "output has no PRAGMA noise" "2" "$("$WRAP" "$W" 'SELECT count(*) FROM t;' 2>&1)"
    t_eq "busy_timeout = 5000" "5000" "$("$WRAP" "$W" 'PRAGMA busy_timeout;' 2>&1)"
    RAM=$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo)
    if   [ "$RAM" -lt 3145728 ];  then M=67108864
    elif [ "$RAM" -lt 6291456 ];  then M=134217728
    elif [ "$RAM" -lt 12582912 ]; then M=268435456
    else M=536870912
    fi
    t_eq "mmap_size scaled to RAM ($((RAM / 1024)) MB -> $((M / 1048576)) MB)" "$M" "$("$WRAP" "$W" 'PRAGMA mmap_size;' 2>&1)"
    t_eq "-mmap 0 caps the wrapper" "0" "$("$WRAP" -mmap 0 "$W" 'PRAGMA mmap_size;' 2>&1)"
    t_eq "SQL from stdin" "2" "$(echo 'SELECT count(*) FROM t;' | "$WRAP" "$W" 2>&1)"
    t_eq "-json" '[{"x":1},
{"x":2}]' "$("$WRAP" -json "$W" 'SELECT x FROM t;' 2>&1)"
    # CSV rows end in CRLF (RFC 4180)
    t_eq "-csv -header" "x
1
2" "$("$WRAP" -csv -header "$W" 'SELECT x FROM t;' 2>&1 | tr -d '\r')"
    t_eq "-readonly still reads" "2" "$("$WRAP" -readonly "$W" 'SELECT count(*) FROM t;' 2>&1)"
    t_has "-readonly blocks writes" "readonly" "$("$WRAP" -readonly "$W" 'INSERT INTO t VALUES(3);' 2>&1)"
    t_eq "-safe works after the wrapper's dot-commands" "2" "$("$WRAP" -safe "$W" 'SELECT count(*) FROM t;' 2>&1)"
    t_has "-safe still blocks .shell" "safe mode" "$("$WRAP" -safe "$W" '.shell echo x' 2>&1)"
    t_rc  "SQL error gives a non-zero exit status" 1 "$WRAP" "$W" 'SELECT nope FROM t;'
    # Regression: with SQL in a -cmd, the shell exits after that -cmd when
    # -bail is given, so the user's statement silently never ran (rc 0).
    t_rc  "-bail: SQL error gives a non-zero exit status" 1 "$WRAP" -bail "$W" 'SELECT nope FROM t;'
    "$WRAP" -bail "$W" 'INSERT INTO t VALUES(3);' >/dev/null 2>&1
    t_eq  "-bail: the statement really runs" "3" "$("$REAL" "$W" 'SELECT count(*) FROM t;' 2>&1)"
    "$REAL" "$W" 'DELETE FROM t WHERE x=3;' >/dev/null 2>&1
    t_eq  "-bail: busy_timeout still set" "5000" "$("$WRAP" -bail "$W" 'PRAGMA busy_timeout;' 2>&1)"
    t_eq  ".open keeps the RAM-scaled mmap_size" "$M" "$("$WRAP" :memory: ".open $W" 'PRAGMA mmap_size;' 2>&1)"
    t_eq  "a larger PRAGMA mmap_size is capped" "$M" "$("$WRAP" "$W" 'PRAGMA mmap_size=1099511627776;' 2>&1)"
    t_eq  "a larger -mmap raises the ceiling" "1073741824" "$("$WRAP" -mmap 1073741824 "$W" 'PRAGMA mmap_size;' 2>&1)"
    t_eq "--version passes through" "$("$REAL" --version)" "$("$WRAP" --version 2>&1)"
    # The wrapper reads MemTotal with shell builtins only (no awk since 1.2).
    t_eq "mmap tier works with no PATH at all (no awk exec)" "$M" "$(PATH=/nonexistent "$WRAP" "$W" 'PRAGMA mmap_size;' 2>&1)"
    t_eq "SQLITE3_NO_WRAPPER=1 bypasses it" "0" "$(SQLITE3_NO_WRAPPER=1 "$WRAP" "$W" 'PRAGMA busy_timeout;' 2>&1)"
    printf '.output /dev/null\nPRAGMA cache_size=-2000;\n.output stdout\n' > "$WORK/rc"
    t_eq "-init file runs, wrapper values still apply" "-2000|5000" "$("$WRAP" -init "$WORK/rc" "$W" 'SELECT (SELECT cache_size FROM pragma_cache_size)||"|"||(SELECT timeout FROM pragma_busy_timeout);' 2>&1)"
    "$WRAP" "$W" .dump > "$WORK/dump.sql" 2>&1
    rm -f "$WORK/dump.db"
    "$WRAP" "$WORK/dump.db" < "$WORK/dump.sql" >/dev/null 2>&1
    t_eq ".dump round trip" "2" "$("$WRAP" "$WORK/dump.db" 'SELECT count(*) FROM t;' 2>&1)"

    # A second connection holds the write lock for 2 s. Without a busy timeout
    # the raw binary fails at once; through the wrapper the write waits.
    L="$WORK/lock.db"
    "$REAL" "$L" "PRAGMA journal_mode=WAL;" "CREATE TABLE t(x);" >/dev/null 2>&1
    "$REAL" "$L" "BEGIN IMMEDIATE;" "INSERT INTO t VALUES(1);" ".shell sleep 2" "COMMIT;" >/dev/null 2>&1 &
    LPID=$!
    sleep 1
    t_has "raw binary: 'database is locked' while a writer holds the lock" "locked" "$("$REAL" "$L" 'INSERT INTO t VALUES(2);' 2>&1)"
    t_eq  "wrapper: waits for the lock and writes" "" "$("$WRAP" "$L" 'INSERT INTO t VALUES(3);' 2>&1)"
    wait "$LPID"
    "$REAL" "$L" "BEGIN EXCLUSIVE;" "INSERT INTO t VALUES(4);" ".shell sleep 2" "COMMIT;" >/dev/null 2>&1 &
    LPID=$!
    sleep 1
    t_rc  "sqlite3-tool waits for an exclusive lock" 0 "$TOOL" integrity "$L"
    wait "$LPID"
    "$REAL" "$L" "DELETE FROM t WHERE x=4;" >/dev/null 2>&1
    t_eq  "both writes that should land did" "1,3" "$("$REAL" "$L" 'SELECT group_concat(x) FROM (SELECT x FROM t ORDER BY x);' 2>&1)"
}

test_sqldiff() {
    section "sqldiff"
    A="$WORK/a.db"; B="$WORK/b.db"
    rm -f "$A" "$B"
    "$REAL" "$A" "CREATE TABLE t(id INTEGER PRIMARY KEY, v); INSERT INTO t VALUES(1,'a'),(2,'b');" >/dev/null 2>&1
    "$REAL" "$B" "CREATE TABLE t(id INTEGER PRIMARY KEY, v); INSERT INTO t VALUES(1,'a'),(2,'B'),(3,'c');" >/dev/null 2>&1
    t_eq "--summary" "t: 1 changes, 1 inserts, 0 deletes, 1 unchanged" "$("$DIFF" --summary "$A" "$B" 2>&1)"
    "$DIFF" "$A" "$B" > "$WORK/patch.sql" 2>&1
    "$REAL" "$A" < "$WORK/patch.sql" >/dev/null 2>&1
    t_eq "diff applied -> databases identical" "" "$("$DIFF" "$A" "$B" 2>&1)"
    t_rc "missing file is an error" 1 "$DIFF" "$A" "$WORK/nope.db"
}

test_tool() {
    section "sqlite3-tool"
    T="$WORK/tool.db"
    rm -f "$T"
    "$REAL" "$T" "CREATE TABLE \"we\"\"ird t'able\"(x); INSERT INTO \"we\"\"ird t'able\" VALUES(1),(2),(3);" \
        "CREATE TABLE plain(id INTEGER PRIMARY KEY, v); CREATE INDEX plain_v ON plain(v);" \
        "INSERT INTO plain(v) SELECT randomblob(200) FROM generate_series(1,500);" >/dev/null 2>&1

    OUT=$("$TOOL" info "$T" 2>&1)
    t_has "info: journal mode" "Journal mode:    delete" "$OUT"
    t_has "info: 2 tables" "Tables:          2" "$OUT"
    OUT=$("$TOOL" tables "$T" 2>&1)
    t_has "tables: quoted name counted" "we\"ird t'able" "$OUT"
    t_has "tables: row count" "3 rows" "$OUT"
    t_has "tables: 500 rows" "500 rows" "$OUT"
    t_has "indexes" "plain_v" "$("$TOOL" indexes "$T" 2>&1)"
    t_has "schema <table> includes its index" "CREATE INDEX plain_v ON plain(v);" "$("$TOOL" schema "$T" plain 2>&1)"
    t_rc  "schema <missing table> fails" 1 "$TOOL" schema "$T" nope
    t_has "size" "Page count:" "$("$TOOL" size "$T" 2>&1)"
    t_has "biggest (dbstat)" "plain" "$("$TOOL" biggest "$T" 3 2>&1)"
    if at_least 3.54.0; then
        OUT=$("$TOOL" diskused "$T" 2>&1); RC=$?
        t_eq  "diskused exit status" "0" "$RC"
        t_has "diskused: report per index" "PLAIN_V" "$OUT"
        t_has "diskused: quoted table name" "WE\"IRD T'ABLE" "$OUT"
        t_rc  "diskused <unknown schema> fails" 1 "$TOOL" diskused "$T" nope
        t_rc  "diskused refuses a bad schema name" 1 "$TOOL" diskused "$T" "x;y"
    else
        t_has "diskused on SQLite $SQLV says it needs 3.54.0" "3.54.0" "$("$TOOL" diskused "$T" 2>&1)"
    fi
    t_rc  "integrity" 0 "$TOOL" integrity "$T"
    t_rc  "analyze" 0 "$TOOL" analyze "$T"
    t_rc  "optimize" 0 "$TOOL" optimize "$T"
    "$REAL" "$T" "DELETE FROM plain WHERE id > 100;" >/dev/null 2>&1
    t_has "vacuum shrinks the file" "VACUUM complete" "$("$TOOL" vacuum "$T" 2>&1)"
    t_has "wal-checkpoint on a rollback-journal db" "Not in WAL mode" "$("$TOOL" wal-checkpoint "$T" 2>&1)"
    "$REAL" "$T" "PRAGMA journal_mode=WAL;" >/dev/null 2>&1
    t_has "wal-checkpoint in WAL mode" "Checkpoint complete" "$("$TOOL" wal-checkpoint "$T" 2>&1)"

    # A live WAL database: a second connection keeps it open (idle) the whole
    # time, like an app does. FULL left the -wal file at its size; TRUNCATE
    # must bring it to 0 bytes even with that connection open.
    V="$WORK/live.db"
    rm -f "$V" "$V-wal" "$V-shm"
    "$REAL" "$V" "PRAGMA journal_mode=WAL;" "CREATE TABLE t(x);" >/dev/null 2>&1
    "$REAL" "$V" "SELECT count(*) FROM t;" ".shell sleep 3" >/dev/null 2>&1 &
    VPID=$!
    sleep 1
    "$REAL" "$V" "INSERT INTO t SELECT randomblob(1000) FROM generate_series(1,100);" >/dev/null 2>&1
    t_eq  "live WAL db: -wal is not empty before the checkpoint" "yes" "$([ -s "$V-wal" ] && echo yes)"
    t_rc  "live WAL db: wal-checkpoint succeeds" 0 "$TOOL" wal-checkpoint "$V"
    t_eq  "live WAL db: -wal truncated to 0 bytes" "0" "$(wc -c < "$V-wal" | tr -d ' ')"
    wait "$VPID"

    # A "|" in a table name, and more than 500 tables (beyond SQLite's
    # compound SELECT limit, so tables/doctor take the per-table fallback).
    PB="$WORK/pipe.db"
    rm -f "$PB"
    "$REAL" "$PB" 'CREATE TABLE "a|b"(x); INSERT INTO "a|b" VALUES(1),(2);' >/dev/null 2>&1
    t_eq  "tables: name with | and its count" "1" "$("$TOOL" tables "$PB" 2>&1 | grep -c '^  a|b  *2 rows$')"
    MANY="$WORK/many.db"
    rm -f "$MANY"
    "$REAL" "$MANY" "SELECT 1;" >/dev/null 2>&1
    i=0
    while [ "$i" -lt 510 ]; do printf 'CREATE TABLE t%03d(x);\n' "$i"; i=$((i + 1)); done > "$WORK/many.sql"
    echo "INSERT INTO t509 VALUES(1),(2),(3);" >> "$WORK/many.sql"
    "$REAL" "$MANY" < "$WORK/many.sql" >/dev/null 2>&1
    OUT=$("$TOOL" tables "$MANY" 2>&1)
    t_eq  "tables: 510 tables listed (fallback path)" "510" "$(printf '%s\n' "$OUT" | grep -c ' rows$')"
    t_eq  "tables: ... with their counts" "1" "$(printf '%s\n' "$OUT" | grep -c '^  t509  *3 rows$')"

    # A user sqliterc must not change what the tools parse. 2.4 read it:
    # with ".mode box" a good database "FAILED" integrity_check.
    RCD="$WORK/xdg"
    mkdir -p "$RCD/sqlite3"
    printf '.headers on\n.mode box\n' > "$RCD/sqlite3/sqliterc"
    t_has "user sqliterc is active for the wrapper" "╭" "$(XDG_CONFIG_HOME="$RCD" "$WRAP" :memory: 'SELECT 1;' 2>&1)"
    t_rc  "user sqliterc: integrity still passes" 0 env XDG_CONFIG_HOME="$RCD" "$TOOL" integrity "$T"
    t_has "user sqliterc: info still plain" "Journal mode:    wal" "$(XDG_CONFIG_HOME="$RCD" "$TOOL" info "$T" 2>&1)"
    t_rc  "user sqliterc: backup still verifies" 0 env XDG_CONFIG_HOME="$RCD" "$TOOL" backup "$T" "$WORK/rc-backup.db"
    t_rc  "user sqliterc: doctor still healthy" 0 env XDG_CONFIG_HOME="$RCD" "$DOC" "$T"

    mkdir -p "$WORK/bk dir"
    t_rc  "backup into a directory (with a space)" 0 "$TOOL" backup "$T" "$WORK/bk dir"
    t_eq  "backup copy is complete" "3" "$("$REAL" "$WORK/bk dir/tool.db" "SELECT count(*) FROM \"we\"\"ird t'able\";" 2>&1)"
    t_rc  "backup to a path with ' and \"" 0 "$TOOL" backup "$T" "$WORK/it's \"q\".db"
    t_rc  "backup refuses source = destination" 1 "$TOOL" backup "$T" "$T"
    t_eq  "... and the source is still intact" "ok" "$("$REAL" "$T" 'PRAGMA integrity_check;' 2>&1)"
    t_eq  "no temporary files left behind" "" "$(find "$WORK" -name '*.sqlite3-tool-*.tmp')"

    "$REAL" "$T" "DELETE FROM plain;" >/dev/null 2>&1
    t_rc  "restore" 0 "$TOOL" restore "$WORK/bk dir/tool.db" "$T"
    t_eq  "restored content is back" "100" "$("$REAL" "$T" 'SELECT count(*) FROM plain;' 2>&1)"
    t_rc  "restore refuses backup = destination" 1 "$TOOL" restore "$T" "$T"

    # recover: rescue a damaged database into a new file.
    RB="$WORK/recover-src.db"
    rm -f "$RB"
    "$REAL" "$RB" "CREATE TABLE t(id INTEGER PRIMARY KEY, x); INSERT INTO t(x) SELECT randomblob(300) FROM generate_series(1,2000); CREATE INDEX t_x ON t(x);" \
        "CREATE TABLE keep(v); INSERT INTO keep VALUES('a'),('b');" >/dev/null 2>&1
    cp "$RB" "$WORK/recover-orig.db"
    # Overwrite pages 4 and 5 with garbage: part of t is lost, keep is not.
    dd if=/dev/urandom of="$RB" bs=4096 seek=3 count=2 conv=notrunc 2>/dev/null
    t_eq  "recover setup: the copy is damaged" "yes" "$([ "$("$REAL" "$RB" 'PRAGMA integrity_check;' 2>&1)" != "ok" ] && echo yes)"
    SUM=$(cksum < "$RB")
    OUT=$("$TOOL" recover "$RB" "$WORK/recovered.db" 2>&1); RC=$?
    t_eq  "recover of a damaged db: exit status 2 (copy written, not proven complete)" "2" "$RC"
    t_has "recover lists the rescued tables" "keep" "$OUT"
    t_has "... and says the copy is not proven complete" "INCOMPLETE or unverified copy" "$OUT"
    t_eq  "recovered copy passes integrity_check" "ok" "$("$REAL" "$WORK/recovered.db" 'PRAGMA integrity_check;' 2>&1)"
    t_eq  "recovered copy: undamaged table complete" "a,b" "$("$REAL" "$WORK/recovered.db" "SELECT group_concat(v) FROM keep;" 2>&1)"
    N=$("$REAL" "$WORK/recovered.db" 'SELECT count(*) FROM t;' 2>&1)
    t_eq  "recovered copy: most of the damaged table (${N} of 2000 rows)" "yes" "$([ "${N:-0}" -gt 1500 ] 2>/dev/null && echo yes)"
    t_eq  "recover leaves the source untouched" "$SUM" "$(cksum < "$RB")"
    t_rc  "recover refuses an existing destination" 1 "$TOOL" recover "$RB" "$WORK/recovered.db"
    t_rc  "recover refuses source = destination" 1 "$TOOL" recover "$RB" "$RB"
    : > "$WORK/empty-r.db"
    t_rc  "recover refuses an empty file" 1 "$TOOL" recover "$WORK/empty-r.db" "$WORK/empty-r-out.db"
    t_rc  "restore the recovered copy over the damaged one" 0 "$TOOL" restore "$WORK/recovered.db" "$RB"
    t_eq  "... the database is healthy again" "ok" "$("$REAL" "$RB" 'PRAGMA integrity_check;' 2>&1)"
    # A healthy database: complete copy, exit 0, indexes/views/triggers kept.
    RH="$WORK/recover-healthy.db"
    rm -f "$RH"
    "$REAL" "$RH" "PRAGMA foreign_keys=OFF; CREATE TABLE a(id INTEGER PRIMARY KEY, v); CREATE TABLE b(x REFERENCES a(id)); INSERT INTO a VALUES(1,'x'); INSERT INTO b VALUES(1),(1); CREATE INDEX bi ON b(x); CREATE VIEW vv AS SELECT * FROM b; CREATE TRIGGER tr AFTER INSERT ON a BEGIN SELECT 1; END;" >/dev/null 2>&1
    OUT=$("$TOOL" recover "$RH" "$WORK/recover-healthy-out.db" 2>&1); RC=$?
    t_eq  "recover of a healthy db: exit status 0" "0" "$RC"
    t_has "... says Complete copy" "Complete copy" "$OUT"
    t_eq  "... schema identical" "$("$REAL" "$RH" .schema 2>&1)" "$("$REAL" "$WORK/recover-healthy-out.db" .schema 2>&1)"
    # Foreign keys: this build has them on by default, and the .recover script
    # switches them off only inside its transaction, where that does nothing.
    # Children of a parent that is missing (AOSP: data -> mimetype) or that
    # cannot be rebuilt (contacts2: raw_contacts, PHONEBOOK) were all dropped.
    RF="$WORK/recover-fk.db"
    rm -f "$RF"
    "$REAL" "$RF" "PRAGMA foreign_keys=OFF; CREATE TABLE p(id INTEGER PRIMARY KEY, name TEXT); CREATE TABLE c(id INTEGER PRIMARY KEY, pid REFERENCES p(id), m REFERENCES missing(x)); INSERT INTO p VALUES(1,'a'),(2,'b'); INSERT INTO c VALUES(1,1,7),(2,2,8),(3,1,9);" >/dev/null 2>&1
    OUT=$("$TOOL" recover "$RF" "$WORK/recover-fk-out.db" 2>&1); RC=$?
    t_eq  "recover: foreign key to a missing table, all rows kept (exit 0)" "0|3" "$RC|$("$REAL" "$WORK/recover-fk-out.db" 'SELECT count(*) FROM c;' 2>&1)"
    # The parent table uses an Android-only collation, so it cannot be rebuilt:
    # its children must still be kept, and the lost table named, exit 2.
    "$REAL" "$RF" ".dbconfig defensive off" "PRAGMA writable_schema=ON;" \
        "UPDATE sqlite_master SET sql = replace(sql, 'name TEXT', 'name TEXT COLLATE PHONEBOOK') WHERE name = 'p';" >/dev/null 2>&1
    OUT=$("$TOOL" recover "$RF" "$WORK/recover-fk2-out.db" 2>&1); RC=$?
    t_eq  "recover: parent table cannot be rebuilt -> exit 2" "2" "$RC"
    t_eq  "... its child rows are all kept" "3" "$("$REAL" "$WORK/recover-fk2-out.db" 'SELECT count(*) FROM c;' 2>&1)"
    t_has "... and the lost table is named with its rows" "TABLES NOT IN THE COPY: p (Android-only collation), 2 rows" "$OUT"
    # Row counts on a damaged database: only the broken table is "?". The
    # fast UNION ALL count printed the tables before the broken one and then
    # failed; 2.6 took that partial result, so later tables were "?" or gone.
    RA="$WORK/recover-abc.db"
    rm -f "$RA"
    "$REAL" "$RA" "CREATE TABLE a(x); CREATE TABLE b(x); CREATE TABLE c(x); INSERT INTO a SELECT value FROM generate_series(1,10); INSERT INTO b SELECT randomblob(500) FROM generate_series(1,100); INSERT INTO c SELECT value FROM generate_series(1,7);" >/dev/null 2>&1
    # b's root page is page 3: overwrite it.
    dd if=/dev/urandom of="$RA" bs=4096 seek=2 count=1 conv=notrunc 2>/dev/null
    OUT=$("$TOOL" tables "$RA" 2>&1)
    t_eq  "tables on a damaged db: every table listed, only the broken one ?" "a 10|b ?|c 7" \
        "$(printf '%s\n' "$OUT" | awk '$NF == "rows" {printf "%s%s %s", sep, $1, $2; sep="|"}')"
    OUT=$("$TOOL" recover "$RA" "$WORK/recover-abc-out.db" 2>&1); RC=$?
    t_eq  "recover: SOURCE counted for the readable tables after the broken one" "c 7 7" \
        "$(printf '%s\n' "$OUT" | awk '$1 == "c" {print $1, $2, $3}')"
    t_has "... and only the broken table is uncountable" "could not be counted in the source, so the copy cannot be compared: b" "$OUT"
    t_eq  "... exit 2" "2" "$RC"
    OUT=$("$DOC" --full "$RA" 2>&1)
    t_eq  "doctor row counts on the damaged db: c still counted" "1" "$(printf '%s\n' "$OUT" | grep -c '^    - c  *7 rows$')"
    t_eq  "no recover temporary files left behind" "" "$(find "$WORK" -name '*.sqlite3-tool-*')"

    printf 'this is not a database, just some text\n' > "$WORK/text.db"
    t_rc  "refuses a non-SQLite file" 1 "$TOOL" info "$WORK/text.db"
    t_rc  "missing file" 1 "$TOOL" info "$WORK/missing.db"
    cp "$T" "$WORK/-dash.db"
    ( cd "$WORK" && t_rc "file name starting with '-'" 0 "$TOOL" integrity "-dash.db" )
    t_has "compile-options filter" "ENABLE_FTS5" "$("$TOOL" compile-options fts5 2>&1)"
    t_has "version" "sqlite3-tool" "$("$TOOL" version 2>&1)"
    t_rc  "unknown command fails" 1 "$TOOL" frobnicate "$T"
    t_rc  "--help" 0 "$TOOL" --help
}

test_doctor() {
    section "sqlite3-doctor"
    G="$WORK/good.db"
    rm -f "$G"
    "$REAL" "$G" "CREATE TABLE p(id INTEGER PRIMARY KEY); CREATE TABLE c(pid REFERENCES p(id)); INSERT INTO p VALUES(1); INSERT INTO c VALUES(1);" >/dev/null 2>&1
    t_rc  "healthy database -> exit 0" 0 "$DOC" "$G"
    t_rc  "--quick -> exit 0" 0 "$DOC" --quick "$G"
    OUT=$("$DOC" "$G" 2>&1)
    t_eq  "full run reads the db once (no separate quick_check)" "" "$(printf '%s\n' "$OUT" | grep 'Running quick_check')"
    t_has "... integrity_check runs" "integrity_check passed" "$OUT"
    t_has "--quick runs quick_check" "quick_check passed" "$("$DOC" --quick "$G" 2>&1)"
    t_eq  "row counts listed" "1" "$(printf '%s\n' "$OUT" | grep -c '^    - p  *1 rows$')"

    # A healthy WAL database held open by another connection (what every app
    # database looks like). 2.3 called the non-empty -wal "unmerged" (exit 1).
    LW="$WORK/livewal.db"
    rm -f "$LW" "$LW-wal" "$LW-shm"
    "$REAL" "$LW" "PRAGMA journal_mode=WAL;" "CREATE TABLE t(x);" >/dev/null 2>&1
    "$REAL" "$LW" "SELECT count(*) FROM t;" ".shell sleep 8" >/dev/null 2>&1 &
    LWPID=$!
    sleep 1
    "$REAL" "$LW" "INSERT INTO t SELECT randomblob(1000) FROM generate_series(1,100);" >/dev/null 2>&1
    OUT=$("$DOC" --quick "$LW" 2>&1); RC=$?
    t_eq  "live WAL db -> exit 0" "0" "$RC"
    t_has "... WAL size shown as info" "normal while the database is in use" "$OUT"
    # More than 4 MB of WAL in one go: warned about, not counted as an issue.
    "$REAL" "$LW" "INSERT INTO t SELECT randomblob(1000) FROM generate_series(1,6000);" >/dev/null 2>&1
    OUT=$("$DOC" --quick "$LW" 2>&1); RC=$?
    t_eq  "large WAL -> still exit 0" "0" "$RC"
    t_has "... and warned about" "Large WAL file" "$OUT"
    wait "$LWPID"

    F="$WORK/fk.db"
    cp "$G" "$F"
    "$REAL" "$F" "PRAGMA foreign_keys=OFF;" "INSERT INTO c VALUES(99);" >/dev/null 2>&1
    OUT=$("$DOC" "$F" 2>&1); RC=$?
    t_eq  "foreign key violation -> exit 1" "1" "$RC"
    t_has "... and it is reported" "Foreign key violations found" "$OUT"

    # A foreign key to a table that does not exist (AOSP contacts2.db:
    # REFERENCES mimetype, table "mimetypes") is a schema quirk, not damage.
    Q="$WORK/fkquirk.db"
    rm -f "$Q"
    "$REAL" "$Q" "PRAGMA foreign_keys=OFF; CREATE TABLE mimetypes(_id INTEGER PRIMARY KEY); CREATE TABLE data(id INTEGER PRIMARY KEY, mimetype_id INTEGER REFERENCES mimetype(_id)); INSERT INTO mimetypes VALUES(1); INSERT INTO data VALUES(1,1),(2,1);" >/dev/null 2>&1
    OUT=$("$DOC" "$Q" 2>&1); RC=$?
    t_eq  "foreign key to a missing table -> exit 0" "0" "$RC"
    t_has "... shown as a schema quirk" "point to a missing table" "$OUT"
    "$REAL" "$Q" "PRAGMA foreign_keys=OFF; CREATE TABLE p(id INTEGER PRIMARY KEY); ALTER TABLE data ADD COLUMN pid REFERENCES p(id); UPDATE data SET pid = 7 WHERE id = 2;" >/dev/null 2>&1
    OUT=$("$DOC" "$Q" 2>&1); RC=$?
    t_eq  "... plus a real violation -> exit 1" "1" "$RC"
    t_has "... the real one is reported" "data -> p: 1 row(s) with no parent" "$OUT"

    C="$WORK/corrupt.db"
    rm -f "$C"
    "$REAL" "$C" "CREATE TABLE t(x); INSERT INTO t SELECT randomblob(300) FROM generate_series(1,2000); CREATE INDEX i ON t(x);" >/dev/null 2>&1
    # Overwrite page 5 with garbage: the header stays valid, the b-tree does not.
    dd if=/dev/urandom of="$C" bs=4096 seek=4 count=1 conv=notrunc 2>/dev/null
    OUT=$("$DOC" "$C" 2>&1); RC=$?
    t_eq  "corrupt database -> exit 1" "1" "$RC"
    t_has "... integrity_check FAILED reported" "FAILED" "$OUT"
    t_has "... and points to sqlite3-tool recover" "sqlite3-tool recover" "$OUT"
    if at_least 3.55.0; then
        # Surplus entries in a partial index: only the index is wrong, so the
        # doctor suggests REINDEX, and REINDEX really fixes it.
        PI="$WORK/doc-partial.db"
        rm -f "$PI"
        "$REAL" "$PI" "CREATE TABLE t(a); INSERT INTO t SELECT value FROM generate_series(1,10); CREATE INDEX i ON t(a) WHERE a>5;" \
            ".dbconfig defensive off" "PRAGMA writable_schema=ON;" \
            "UPDATE sqlite_master SET sql = replace(sql, 'a>5', 'a>8') WHERE name = 'i';" >/dev/null 2>&1
        OUT=$("$DOC" "$PI" 2>&1); RC=$?
        t_eq  "partial index with surplus entries -> exit 1" "1" "$RC"
        t_has "... the index is named" "wrong # of entries in index i" "$OUT"
        t_has "... REINDEX suggested" "REINDEX" "$OUT"
        "$WRAP" "$PI" 'REINDEX;' >/dev/null 2>&1
        t_rc  "... after REINDEX -> exit 0" 0 "$DOC" "$PI"
        WR="$WORK/doc-without-rowid.db"
        rm -f "$WR"
        "$REAL" "$WR" "CREATE TABLE w(k TEXT PRIMARY KEY, v) WITHOUT ROWID; INSERT INTO w VALUES('B',1),('a',2),('C',3);" \
            ".dbconfig defensive off" "PRAGMA writable_schema=ON;" \
            "UPDATE sqlite_master SET sql = replace(sql, 'k TEXT PRIMARY KEY', 'k TEXT COLLATE NOCASE PRIMARY KEY') WHERE name = 'w';" >/dev/null 2>&1
        OUT=$("$DOC" --quick "$WR" 2>&1); RC=$?
        t_eq  "--quick: WITHOUT ROWID keys out of order -> exit 1" "1" "$RC"
        t_has "... reported" "not in PRIMARY KEY order" "$OUT"
    fi

    # Page 1 damaged: no query works. The message must not carry the shell's
    # internal "Error in 6th command line argument:" prefix (2.4 showed it).
    MS="$WORK/malformed.db"
    rm -f "$MS"
    "$REAL" "$MS" "CREATE TABLE t(x); INSERT INTO t VALUES(1);" >/dev/null 2>&1
    printf 'XXXXXXXXXXXXXXXXXXXXXXXX' | dd of="$MS" bs=1 seek=100 conv=notrunc 2>/dev/null
    OUT=$("$DOC" "$MS" 2>&1); RC=$?
    t_eq  "unreadable (malformed) database -> exit 1" "1" "$RC"
    t_has "... SQLite's error shown" "malformed" "$OUT"
    t_eq  "... without the internal argument number" "" "$(printf '%s\n' "$OUT" | grep 'command line argument')"
    t_has "... and points to sqlite3-tool recover" "sqlite3-tool recover" "$OUT"

    printf 'not a db' > "$WORK/text2.db"
    t_rc  "non-SQLite file -> exit 1" 1 "$DOC" "$WORK/text2.db"
    : > "$WORK/empty.db"
    t_rc  "0-byte file -> exit 1" 1 "$DOC" "$WORK/empty.db"
    t_rc  "unknown option -> exit 1" 1 "$DOC" --bogus "$G"
    t_rc  "tool doctor delegates" 0 "$TOOL" doctor "$G"

    # A database with an index on an Android-only collation (PHONEBOOK), like
    # contacts2.db. Made here by renaming a NOCASE index in the schema. A
    # whole-database check cannot run on it; tool 2.4 then called a good backup
    # "failed its own integrity check".
    AC="$WORK/android-coll.db"
    rm -f "$AC"
    "$REAL" "$AC" "CREATE TABLE people(id INTEGER PRIMARY KEY, name TEXT); INSERT INTO people(name) SELECT 'n' || value FROM generate_series(1,200); CREATE INDEX people_name ON people(name COLLATE NOCASE);" \
        "CREATE TABLE other(x); INSERT INTO other SELECT randomblob(300) FROM generate_series(1,2000);" \
        ".dbconfig defensive off" "PRAGMA writable_schema=ON;" \
        "UPDATE sqlite_master SET sql = replace(sql, 'NOCASE', 'PHONEBOOK') WHERE name = 'people_name';" >/dev/null 2>&1
    t_has "android collation: whole check cannot run (setup)" "no such collation sequence: PHONEBOOK" "$("$REAL" "$AC" 'PRAGMA integrity_check;' 2>&1)"
    OUT=$("$TOOL" integrity "$AC" 2>&1); RC=$?
    t_eq  "android collation: tool integrity -> exit 0" "0" "$RC"
    t_has "... names the table it could not check" "people (PHONEBOOK)" "$OUT"
    t_has "... and counts the checked ones" "passed for 1 of 2 tables" "$OUT"
    OUT=$("$TOOL" backup "$AC" "$WORK/android-coll-bk.db" 2>&1); RC=$?
    t_eq  "android collation: backup -> exit 0" "0" "$RC"
    t_has "... says what was not verified" "people (PHONEBOOK)" "$OUT"
    t_eq  "... and the copy is complete" "2000" "$("$REAL" "$WORK/android-coll-bk.db" 'SELECT count(*) FROM other;' 2>&1)"
    t_rc  "android collation: restore -> exit 0" 0 "$TOOL" restore "$WORK/android-coll-bk.db" "$AC"
    OUT=$("$DOC" "$AC" 2>&1); RC=$?
    t_eq  "android collation: doctor -> exit 0" "0" "$RC"
    t_has "... summary says what could not be checked" "could not be checked" "$OUT"
    t_rc  "android collation: doctor --quick -> exit 0" 0 "$DOC" --quick "$AC"
    # A real fault in a table that can be checked must still be found.
    ACB="$WORK/android-coll-bad.db"
    cp "$AC" "$ACB"
    PAGES=$("$REAL" "$ACB" 'PRAGMA page_count;' 2>/dev/null)
    dd if=/dev/urandom of="$ACB" bs=4096 seek=$((PAGES - 2)) count=1 conv=notrunc 2>/dev/null
    OUT=$("$DOC" "$ACB" 2>&1); RC=$?
    t_eq  "android collation + damaged table: doctor -> exit 1" "1" "$RC"
    t_has "... reported as FAILED" "FAILED" "$OUT"
    t_rc  "android collation + damaged table: backup refused" 1 "$TOOL" backup "$ACB" "$WORK/android-coll-bad-bk.db"

    # A file over 2 GB (sparse). mksh does 32-bit arithmetic: tool 2.4 showed a
    # negative size and counted rows on it as if it were small.
    BIG="$WORK/big.db"
    cp "$G" "$BIG"
    if truncate -s 3221225472 "$BIG" 2>/dev/null; then
        OUT=$("$DOC" "$BIG" 2>&1)
        t_has "3 GB file: doctor size" "File size: 3.0 GB" "$OUT"
        t_has "3 GB file: row counts skipped above 256 MB" "Row counts skipped" "$OUT"
        t_has "3 GB file: tool info size" "File size:       3.0 GB" "$("$TOOL" info "$BIG" 2>&1)"
        rm -f "$BIG"
    else
        skip "no truncate to make a 3 GB sparse file"
    fi
}

test_module() {
    section "Module installation (phone only)"
    MODDIR="/data/adb/modules/$MOD_ID"
    if [ ! -d "$MODDIR" ]; then
        skip "module not installed at $MODDIR"
        return 0
    fi
    [ -f "$MODDIR/disable" ] && fail "module is not disabled"
    PROPV=$(sed -n 's/^version=//p' "$MODDIR/module.prop" | head -n 1)
    BASE="${PROPV#v}"; BASE="${BASE%%-*}"
    t_eq "module.prop version matches the binary" "$BASE" "$("$REAL" --version | cut -d' ' -f1)"
    DESC=$(grep '^description=' "$MODDIR/module.prop")
    t_has "service.sh status in module.prop" "working)" "$DESC"
    t_eq  "status appears exactly once" "1" "$(printf '%s\n' "$DESC" | grep -o ' (v[0-9.]* working' | wc -l | tr -d ' ')"
    t_eq "module.prop keeps updateJson (last line)" "1" "$(grep -c '^updateJson=' "$MODDIR/module.prop")"
    t_eq "/data/local/.sqliterc-full deployed" "yes" "$([ -f /data/local/.sqliterc-full ] && echo yes)"
    # Not "command -v sqlite3": under su the PATH may still start with Termux's
    # bin, where a Termux sqlite3 package would win and fail this for no reason.
    t_has "/system/bin/sqlite3 is the module's wrapper" "sqlite3.real" "$(cat /system/bin/sqlite3 2>/dev/null)"
    for f in sqlite3 sqlite3.real sqldiff sqlite3-tool sqlite3-doctor; do
        P=$(stat -c '%a' "/system/bin/$f" 2>/dev/null)
        t_eq "/system/bin/$f mode 755" "755" "$P"
    done
    CTX=$(ls -Z /system/bin/sqlite3.real 2>/dev/null | awk '{print $1}')
    t_has "SELinux context of sqlite3.real" "system_file" "$CTX"
    OUT=$("$WRAP" -init /data/local/.sqliterc-full :memory: 'SELECT 42;' 2>&1)
    t_eq "-init .sqliterc-full is silent" "42" "$OUT"
    # A real system database, read-only: proves permissions + busy timeout.
    # Since Android 7 these providers keep their databases in device-encrypted
    # storage (/data/user_de/0); settings.db no longer exists at all (XML).
    LIVE=""
    for d in /data/user_de/0/com.android.providers.telephony/databases/telephony.db \
             /data/user_de/0/com.android.providers.telephony/databases/mmssms.db \
             /data/data/com.android.providers.contacts/databases/contacts2.db \
             /data/data/com.android.providers.telephony/databases/telephony.db; do
        [ -f "$d" ] && { LIVE="$d"; break; }
    done
    if [ -n "$LIVE" ]; then
        t_eq "reads a live system db: ${LIVE##*/}" "ok" "$("$WRAP" -readonly "$LIVE" 'PRAGMA quick_check;' 2>&1)"
    else
        skip "no known system database found to read"
    fi
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
    printf 'sqlite3-module-test v%s - %s\n' "$SUITE_VERSION" "$(date)"
    printf 'BIN_DIR: %s\nWORK:    %s\nkernel:  %s\n' "$BIN_DIR" "$WORK" "$(uname -rm)"
    [ -n "$(getprop ro.product.model 2>/dev/null)" ] && \
        printf 'device:  %s (Android %s)\n' "$(getprop ro.product.model)" "$(getprop ro.build.version.release)"

    test_files || return 0
    test_compile_options
    test_defaults
    test_features
    test_sqlite_3_54
    test_sqlite_3_55
    test_heavy
    test_wrapper
    test_sqldiff
    test_tool
    test_doctor
    test_module
}

# Safe: checked above that WORK is missing, empty, or ours (has the marker).
[ -d "$WORK" ] && rm -rf "$WORK"
mkdir -p "$WORK" || { echo "cannot create $WORK" >&2; exit 1; }
: > "$WORK/$MARKER"
: > "$RESULTS"

main 2>&1 | tee "$LOG"

P=$(grep -c PASS "$RESULTS"); F=$(grep -c FAIL "$RESULTS"); S=$(grep -c SKIP "$RESULTS")
{
    printf '\n========================================\n'
    printf '  %s passed, %s failed, %s skipped\n' "$P" "$F" "$S"
    printf '========================================\n'
    printf 'Log: %s\n' "$LOG"
} | tee -a "$LOG"

if [ "${KEEP:-0}" != "1" ] && [ -f "$WORK/$MARKER" ]; then rm -rf "$WORK"; fi
[ "$F" -eq 0 ]
