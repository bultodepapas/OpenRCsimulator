"""SQLite storage: a short-lived raw database and a separate ID-free aggregate database.

The raw file holds batches and session/seq dedup keys for at most 48 hours and must never be
backed up. The aggregate file never contains a session_id or batch_id.
"""
from __future__ import annotations

from contextlib import contextmanager
from datetime import date, datetime, timedelta, timezone
import os
from pathlib import Path
import sqlite3
import threading

from .audience import COUNTRIES
from .contract import ContractError

RAW_TTL = 48 * 3600
AGGREGATE_DAYS = 180


class StorageUnavailable(Exception):
    """Storage cannot durably commit right now (maps to HTTP 503)."""


def utc_day(unix):
    return datetime.fromtimestamp(int(unix), tz=timezone.utc).strftime("%Y-%m-%d")


class _Conflict(Exception):
    """Internal: overlapping session/seq; aborts the transaction."""


class _Db:
    """One lazily opened connection guarded by a lock; reconnects after an error."""

    pragmas = ()
    schema = ""
    incremental_vacuum = False

    def __init__(self, path, *, read_only=False):
        self.path = Path(path)
        self.read_only = read_only
        self._conn = None
        self._lock = threading.RLock()

    def _connect(self):
        if self.read_only:
            conn = sqlite3.connect(f"{self.path.resolve().as_uri()}?mode=ro", uri=True, timeout=5.0,
                                   isolation_level=None, check_same_thread=False)
            try:
                self._verify(conn)
            except (sqlite3.Error, StorageUnavailable):
                conn.close()
                raise
            return conn
        self.path.parent.mkdir(parents=True, exist_ok=True)
        fresh = not self.path.exists()
        conn = sqlite3.connect(str(self.path), timeout=5.0, isolation_level=None, check_same_thread=False)
        try:
            if self.incremental_vacuum:
                # Must precede the first table so freed pages can be released later.
                conn.execute("PRAGMA auto_vacuum=INCREMENTAL")
            conn.execute("PRAGMA journal_mode=WAL")
            for pragma in self.pragmas:
                conn.execute(pragma)
            conn.executescript(self.schema)
            self._verify(conn)
        except (sqlite3.Error, StorageUnavailable):
            conn.close()
            raise
        if fresh:
            try:
                os.chmod(self.path, 0o600)
            except OSError:
                pass
        return conn

    def _verify(self, conn):
        """Run after the schema script; a store may refuse a file from an older layout."""

    def _get(self):
        if self._conn is None:
            self._conn = self._connect()
        return self._conn

    def close(self):
        with self._lock:
            if self._conn is not None:
                try:
                    self._conn.close()
                finally:
                    self._conn = None

    @contextmanager
    def connection(self):
        """Locked connection; any sqlite error drops it and raises StorageUnavailable."""
        with self._lock:
            try:
                yield self._get()
            except (sqlite3.Error, OSError):
                self.close()
                raise StorageUnavailable("storage") from None

    @contextmanager
    def read_snapshot(self):
        """Keep successive reads on one committed SQLite view."""
        with self.connection() as conn:
            conn.execute("BEGIN")
            try:
                yield
            finally:
                if self._conn is conn:  # a failed query may already have closed the connection
                    conn.execute("ROLLBACK")

    @contextmanager
    def transaction(self):
        with self._lock:
            try:
                conn = self._get()
                conn.execute("BEGIN IMMEDIATE")
                try:
                    yield conn
                except BaseException:
                    conn.execute("ROLLBACK")
                    raise
                conn.execute("COMMIT")
            except (sqlite3.Error, OSError):
                self.close()
                raise StorageUnavailable("storage") from None


class RawStore(_Db):
    pragmas = ("PRAGMA synchronous=FULL", "PRAGMA secure_delete=ON", "PRAGMA foreign_keys=ON",
               "PRAGMA busy_timeout=5000")
    incremental_vacuum = True
    schema = """
    CREATE TABLE IF NOT EXISTS batches(
        batch_id TEXT PRIMARY KEY NOT NULL,
        body_sha256 TEXT NOT NULL,
        session_id TEXT NOT NULL,
        receipt_unix INTEGER NOT NULL,
        receipt_day TEXT NOT NULL,
        body BLOB NOT NULL);
    CREATE TABLE IF NOT EXISTS batch_country(
        batch_id TEXT PRIMARY KEY NOT NULL REFERENCES batches(batch_id) ON DELETE CASCADE,
        country TEXT NOT NULL CHECK(country GLOB '[a-z][a-z]')) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS events(
        session_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        batch_id TEXT NOT NULL REFERENCES batches(batch_id) ON DELETE CASCADE,
        PRIMARY KEY(session_id, seq)) WITHOUT ROWID;
    CREATE INDEX IF NOT EXISTS events_batch ON events(batch_id);
    CREATE INDEX IF NOT EXISTS batches_receipt ON batches(receipt_unix);
    CREATE INDEX IF NOT EXISTS batches_day ON batches(receipt_day);
    """

    def __init__(self, path, max_bytes=2 * 1024**3, *, read_only=False):
        super().__init__(path, read_only=read_only)
        self.max_bytes = max_bytes

    def _size(self, conn):
        pages = conn.execute("PRAGMA page_count").fetchone()[0]
        free = conn.execute("PRAGMA freelist_count").fetchone()[0]
        size = conn.execute("PRAGMA page_size").fetchone()[0]
        return (pages - free) * size

    def ingest(self, batch_id, digest, session_id, seqs, body, now, *, country="unknown"):
        """One transaction. Returns 'accepted', 'duplicate' (identical retry) or 'conflict'.

        Country is optional receiver metadata. Only the first accepted receipt can set it.
        """
        try:
            with self.transaction() as conn:
                stored = conn.execute("SELECT body_sha256 FROM batches WHERE batch_id=?", (batch_id,)).fetchone()
                if stored is not None:
                    return "duplicate" if stored[0] == digest else "conflict"
                if self._size(conn) >= self.max_bytes:
                    seqs = tuple(seqs)
                    slots = ",".join("?" for _ in seqs)
                    collision = conn.execute(f"SELECT 1 FROM events WHERE session_id=? AND seq IN ({slots}) LIMIT 1",
                                             (session_id, *seqs)).fetchone()
                    if collision:
                        return "conflict"
                    raise StorageUnavailable("full")
                conn.execute("INSERT INTO batches(batch_id, body_sha256, session_id, receipt_unix, receipt_day, body) "
                             "VALUES(?,?,?,?,?,?)", (batch_id, digest, session_id, int(now), utc_day(now), body))
                if isinstance(country, str) and country in COUNTRIES:
                    conn.execute("INSERT INTO batch_country(batch_id, country) VALUES(?,?)", (batch_id, country))
                try:
                    conn.executemany("INSERT INTO events(session_id, seq, batch_id) VALUES(?,?,?)",
                                     [(session_id, seq, batch_id) for seq in seqs])
                except sqlite3.IntegrityError:
                    raise _Conflict from None  # whole batch rolls back atomically
                return "accepted"
        except _Conflict:
            return "conflict"

    def iter_day(self, day, page=256):
        """(receipt_day, body) pairs in ingestion order, without receiver metadata."""
        for receipt_day, body, _ in self.iter_day_with_country(day, page):
            yield receipt_day, body

    def iter_day_with_country(self, day, page=256):
        """Read original bytes and country together in short pages so no long read blocks the purge checkpoint."""
        # Older read-only files have no country table. A writable open creates it without backfilling.
        with self.connection() as conn:
            have_country = conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' "
                                        "AND name='batch_country'").fetchone()
        country_field = "c.country" if have_country else "NULL"
        join = "LEFT JOIN batch_country c ON c.batch_id=b.batch_id" if have_country else ""
        query = (f"SELECT b.rowid, b.receipt_day, b.body, {country_field} FROM batches b {join} "
                 "WHERE b.receipt_day=? AND b.rowid>? ORDER BY b.rowid LIMIT ?")
        last = 0
        while True:
            with self.connection() as conn:
                rows = conn.execute(query, (day, last, page)).fetchall()
            for _, receipt_day, body, country in rows:
                yield receipt_day, bytes(body), country if country in COUNTRIES else "unknown"
            if len(rows) < page:
                return
            last = rows[-1][0]

    def records_for_day(self, day):
        return list(self.iter_day(day))

    def purge(self, now, ttl=RAW_TTL):
        """Delete records at or past their deadline, then overwrite/free pages. Idempotent."""
        cutoff = int(now) - ttl
        with self.transaction() as conn:
            # Events and receiver country metadata follow through ON DELETE CASCADE (foreign_keys=ON).
            deleted = conn.execute("DELETE FROM batches WHERE receipt_unix <= ?", (cutoff,)).rowcount
        checkpoint = None
        with self.connection() as conn:
            conn.execute("PRAGMA incremental_vacuum")
            checkpoint = conn.execute("PRAGMA wal_checkpoint(TRUNCATE)").fetchone()
        return {"deleted_batches": deleted, "checkpoint_busy": bool(checkpoint and checkpoint[0])}

    def count(self):
        with self.connection() as conn:
            return conn.execute("SELECT count(*) FROM batches").fetchone()[0]

    def oldest_receipt(self):
        with self.connection() as conn:
            return conn.execute("SELECT min(receipt_unix) FROM batches").fetchone()[0]

    def newest_receipt(self):
        with self.connection() as conn:
            return conn.execute("SELECT max(receipt_unix) FROM batches").fetchone()[0]


class AggStore(_Db):
    pragmas = ("PRAGMA synchronous=FULL", "PRAGMA secure_delete=ON", "PRAGMA foreign_keys=ON",
               "PRAGMA busy_timeout=5000")
    schema = """
    CREATE TABLE IF NOT EXISTS daily_status(
        day TEXT NOT NULL, release_id TEXT NOT NULL, tbl TEXT NOT NULL, status TEXT NOT NULL,
        computed_unix INTEGER NOT NULL, PRIMARY KEY(day, release_id, tbl)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS daily_rollup(
        day TEXT PRIMARY KEY NOT NULL, release_count INTEGER NOT NULL CHECK(release_count >= 0)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS report_freeze(
        singleton INTEGER PRIMARY KEY CHECK(singleton=1), through_day TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS frozen_coverage(
        day TEXT PRIMARY KEY NOT NULL, status TEXT NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS publication_targets(
        repository_id TEXT PRIMARY KEY NOT NULL, repository TEXT NOT NULL UNIQUE) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS daily_gpu(
        day TEXT NOT NULL, release_id TEXT NOT NULL, gpu_family TEXT NOT NULL,
        session_observations INTEGER NOT NULL, interval_sum_us INTEGER NOT NULL,
        rendered_frames INTEGER NOT NULL, excluded_gap_count INTEGER NOT NULL,
        hist0 INTEGER NOT NULL, hist1 INTEGER NOT NULL, hist2 INTEGER NOT NULL, hist3 INTEGER NOT NULL,
        hist4 INTEGER NOT NULL, hist5 INTEGER NOT NULL, hist6 INTEGER NOT NULL, hist7 INTEGER NOT NULL,
        PRIMARY KEY(day, release_id, gpu_family)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS daily_vehicle(
        day TEXT NOT NULL, release_id TEXT NOT NULL, vehicle_id TEXT NOT NULL,
        session_observations INTEGER NOT NULL, activity_summaries INTEGER NOT NULL,
        active_seconds INTEGER NOT NULL, PRIMARY KEY(day, release_id, vehicle_id)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS publications(
        repository TEXT NOT NULL, key TEXT NOT NULL, digest TEXT NOT NULL, title TEXT NOT NULL,
        body TEXT NOT NULL, bot_author TEXT NOT NULL, state TEXT NOT NULL,
        create_attempts INTEGER NOT NULL DEFAULT 0, issue_number INTEGER,
        created_unix INTEGER NOT NULL, updated_unix INTEGER NOT NULL,
        revision INTEGER NOT NULL DEFAULT 0, review_digest TEXT,
        PRIMARY KEY(repository, key)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS ingest_counts(
        day TEXT NOT NULL, category TEXT NOT NULL, count INTEGER NOT NULL,
        PRIMARY KEY(day, category)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS ingress_coverage(
        day TEXT PRIMARY KEY NOT NULL, first_second REAL NOT NULL, last_second REAL NOT NULL,
        interrupted INTEGER NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS daily_cells(
        day TEXT NOT NULL, release_id TEXT NOT NULL, tbl TEXT NOT NULL, dims TEXT NOT NULL,
        sessions INTEGER NOT NULL, metrics TEXT NOT NULL,
        PRIMARY KEY(day, release_id, tbl, dims)) WITHOUT ROWID;
    """
    # hist0..hist7: per-bucket frame-interval counts (upper bounds contract.HISTOGRAM_UPPER_US, in µs).
    HISTOGRAM_COLUMNS = tuple(f"hist{i}" for i in range(8))
    TABLES = {"gpu": ("daily_gpu", ("gpu_family", "session_observations", "interval_sum_us", "rendered_frames",
                                    "excluded_gap_count", *HISTOGRAM_COLUMNS)),
              "vehicle": ("daily_vehicle", ("vehicle_id", "session_observations", "activity_summaries",
                                            "active_seconds"))}

    def _verify(self, conn):
        have = {row[1] for row in conn.execute("PRAGMA table_info(daily_gpu)")}
        if not set(self.TABLES["gpu"][1]) <= have:
            raise StorageUnavailable("aggregates_schema")  # an older layout: there is no migration
        required = {"revision": "INTEGER NOT NULL DEFAULT 0", "review_digest": "TEXT"}
        if not self.read_only and required.keys() - self._publication_columns(conn):
            conn.execute("BEGIN IMMEDIATE")
            try:
                present = self._publication_columns(conn)
                for name, definition in required.items():
                    if name not in present:
                        conn.execute(f"ALTER TABLE publications ADD COLUMN {name} {definition}")
                conn.execute("COMMIT")
            except BaseException:
                conn.execute("ROLLBACK")
                raise

    @staticmethod
    def _publication_columns(conn):
        return {row[1] for row in conn.execute("PRAGMA table_info(publications)")}

    def freeze_week(self, days):
        """Serialize finalization with committing reducers, including an empty or missing day."""
        with self.transaction() as conn:
            conn.execute("INSERT INTO report_freeze(singleton, through_day) VALUES(1,?) "
                         "ON CONFLICT(singleton) DO UPDATE SET through_day=excluded.through_day "
                         "WHERE through_day < excluded.through_day", (days[-1],))
            for day in days:
                conn.execute("INSERT INTO frozen_coverage(day, status) VALUES(?,?) ON CONFLICT DO NOTHING",
                             (day, self.ingress_coverage(day)))

    def report_coverage(self, day):
        with self.connection() as conn:
            if conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='frozen_coverage'").fetchone():
                row = conn.execute("SELECT status FROM frozen_coverage WHERE day=?", (day,)).fetchone()
                if row:
                    return row[0]
            return self.ingress_coverage(day)

    @staticmethod
    def _require_unfrozen(conn, day):
        if conn.execute("SELECT 1 FROM report_freeze WHERE through_day >= ?", (day,)).fetchone():
            raise ContractError("week_frozen")

    @classmethod
    def _flatten(cls, row):
        if "interval_histogram" not in row:
            return row
        histogram = row["interval_histogram"]
        if len(histogram) != len(cls.HISTOGRAM_COLUMNS):
            raise ValueError("histogram")
        return {**row, **dict(zip(cls.HISTOGRAM_COLUMNS, histogram))}

    @classmethod
    def _nest(cls, values):
        row = dict(values)
        if cls.HISTOGRAM_COLUMNS[0] in row:
            row["interval_histogram"] = [row.pop(column) for column in cls.HISTOGRAM_COLUMNS]
        return row

    def put_day(self, day, release_id, table, status, rows, now):
        """Idempotent replace keyed by (day, release_id, table)."""
        sql_table, _ = self.TABLES[table]
        with self.transaction() as conn:
            self._require_unfrozen(conn, day)
            conn.execute(f"DELETE FROM {sql_table} WHERE day=? AND release_id=?", (day, release_id))
            self._insert_day(conn, day, release_id, table, status, rows, now)
            conn.execute("DELETE FROM daily_rollup WHERE day=?", (day,))

    @staticmethod
    def _record_status(conn, day, release_id, table, status, now):
        conn.execute(
            "INSERT INTO daily_status(day, release_id, tbl, status, computed_unix) VALUES(?,?,?,?,?) "
            "ON CONFLICT(day, release_id, tbl) DO UPDATE SET status=excluded.status, "
            "computed_unix=excluded.computed_unix", (day, release_id, table, status, int(now)))

    def _insert_day(self, conn, day, release_id, table, status, rows, now):
        sql_table, columns = self.TABLES[table]
        conn.executemany(
            f"INSERT INTO {sql_table}(day, release_id, {', '.join(columns)}) VALUES(?,?,{','.join('?' * len(columns))})",
            [(day, release_id, *(flat[c] for c in columns)) for flat in map(self._flatten, rows)])
        self._record_status(conn, day, release_id, table, status, now)

    def put_rollup(self, day, releases, now):
        """Replace a closed day, including its completion marker, in one transaction."""
        with self.transaction() as conn:
            self._require_unfrozen(conn, day)
            for table in ("daily_gpu", "daily_vehicle", "daily_cells", "daily_status", "daily_rollup"):
                conn.execute(f"DELETE FROM {table} WHERE day=?", (day,))
            for release_id, (reports, cells) in releases.items():
                for table, report in reports.items():
                    self._insert_day(conn, day, release_id, table, report["status"], report["rows"], now)
                self._insert_cells(conn, day, release_id, cells, now)
            conn.execute("INSERT INTO daily_rollup(day, release_count) VALUES(?,?)", (day, len(releases)))

    def rollup_commits(self):
        """Expected release counts for committed days. Older databases have no markers."""
        with self.connection() as conn:
            if not conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='daily_rollup'").fetchone():
                return {}
            return dict(conn.execute("SELECT day, release_count FROM daily_rollup"))

    def get_day(self, day, release_id, table):
        """(status, rows) or None when the day was never rolled up (missing)."""
        sql_table, columns = self.TABLES[table]
        with self.connection() as conn:
            row = conn.execute("SELECT status FROM daily_status WHERE day=? AND release_id=? AND tbl=?",
                               (day, release_id, table)).fetchone()
            if row is None:
                return None
            rows = conn.execute(
                f"SELECT {', '.join(columns)} FROM {sql_table} WHERE day=? AND release_id=? ORDER BY {columns[0]}",
                (day, release_id)).fetchall()
        return row[0], [self._nest(zip(columns, values)) for values in rows]

    def purge(self, now, days=AGGREGATE_DAYS):
        """Remove aggregate rows older than the 180-day maximum lifetime."""
        today = datetime.fromtimestamp(int(now), tz=timezone.utc).date()
        cutoff = (today - timedelta(days=days)).isoformat()
        deleted = 0
        with self.transaction() as conn:
            for table in ("daily_gpu", "daily_vehicle", "daily_status", "ingest_counts", "ingress_coverage", "daily_cells", "daily_rollup"):
                deleted += conn.execute(f"DELETE FROM {table} WHERE day <= ?", (cutoff,)).rowcount
            self._expire_publication_content(conn, cutoff)
        with self.connection() as conn:
            checkpoint = conn.execute("PRAGMA wal_checkpoint(TRUNCATE)").fetchone()
        return {"deleted_aggregate_rows": deleted, "aggregate_checkpoint_busy": bool(checkpoint and checkpoint[0])}

    # TELEM-20 ingest counters: ID-free (day, fixed category) totals ------------------------

    def add_ingest_counts(self, items, *, coverage=(), uncertain_days=None):
        """Commit terminal counters and the receiver intervals they accompany together."""
        with self.transaction() as conn:
            conn.executemany(
                "INSERT INTO ingest_counts(day, category, count) VALUES(?,?,?) "
                "ON CONFLICT(day, category) DO UPDATE SET count=count+excluded.count", items)
            for day, first, last, interrupted, startup in coverage:
                conn.execute(
                    "INSERT INTO ingress_coverage(day, first_second, last_second, interrupted) VALUES(?,?,?,?) "
                    "ON CONFLICT(day) DO UPDATE SET interrupted=interrupted OR excluded.interrupted "
                    "OR last_second != excluded.first_second OR ?, first_second=min(first_second,excluded.first_second), "
                    "last_second=max(last_second,excluded.last_second)", (day, first, last, interrupted, startup))
            if uncertain_days:
                conn.execute("UPDATE ingress_coverage SET interrupted=1 WHERE day BETWEEN ? AND ?", uncertain_days)

    def ingress_coverage(self, day):
        """Closed-day receiver accounting. Legacy or entirely unobserved dates remain unknown."""
        with self.connection() as conn:
            if not conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='ingress_coverage'").fetchone():
                return "unknown"
            row = conn.execute("SELECT first_second,last_second,interrupted FROM ingress_coverage WHERE day=?",
                               (day,)).fetchone()
            if row is None:
                return "unknown"
            if row != (0, 86400, 0):
                return "partial"
            # A flush spanning midnight can persist a refusal before its day receives a heartbeat.
            interruption = conn.execute(
                "SELECT 1 FROM ingest_counts WHERE day=? AND count>0 AND category IN "
                "('rate_limited','body_timeout','storage_unavailable','internal_unavailable','suspended_all',"
                "'suspended_release','rejected:unapproved_release','rejected:schema') LIMIT 1", (day,)).fetchone()
            return "partial" if interruption else "verified"

    def ingest_counts(self, day):
        with self.connection() as conn:
            rows = conn.execute("SELECT category, count FROM ingest_counts WHERE day=? ORDER BY category",
                                (day,)).fetchall()
        return dict(rows)

    # TELEM-16/17 insight cells: unsuppressed, ID-free daily cells (operator-only; disclosure control at report time)

    def put_cells(self, day, release_id, rows, now):
        """Idempotent replace of one (day, release) set. rows: [(tbl, dims_json, sessions, metrics_json)]."""
        with self.transaction() as conn:
            self._require_unfrozen(conn, day)
            conn.execute("DELETE FROM daily_cells WHERE day=? AND release_id=?", (day, release_id))
            self._insert_cells(conn, day, release_id, rows, now)
            conn.execute("DELETE FROM daily_rollup WHERE day=?", (day,))

    def _insert_cells(self, conn, day, release_id, rows, now):
        conn.executemany("INSERT INTO daily_cells(day, release_id, tbl, dims, sessions, metrics) "
                         "VALUES(?,?,?,?,?,?)", [(day, release_id, *row) for row in rows])
        self._record_status(conn, day, release_id, "cells", "ready" if rows else "no_data", now)

    def get_cells(self, day, release_id):
        with self.connection() as conn:
            return conn.execute("SELECT tbl, dims, sessions, metrics FROM daily_cells WHERE day=? AND release_id=? "
                                "ORDER BY tbl, dims", (day, release_id)).fetchall()

    def cells_status(self, day, release_id):
        with self.connection() as conn:
            row = conn.execute("SELECT status FROM daily_status WHERE day=? AND release_id=? AND tbl='cells'",
                               (day, release_id)).fetchone()
        return row[0] if row else None

    def day_statuses(self, day):
        """{'<release_id>/<table>': status} for one rolled-up day."""
        with self.connection() as conn:
            rows = conn.execute("SELECT release_id, tbl, status FROM daily_status WHERE day=? "
                                "ORDER BY release_id, tbl", (day,)).fetchall()
        return {f"{release}/{table}": status for release, table, status in rows}

    # Publication intents -------------------------------------------------------------------

    _PUB_COLUMNS = ("repository", "key", "digest", "title", "body", "bot_author", "state",
                    "create_attempts", "issue_number")

    def get_publication(self, repository, key):
        with self.connection() as conn:
            columns = self._publication_columns(conn)
            revision = "revision" if "revision" in columns else "0"
            review = "review_digest" if "review_digest" in columns else "NULL"
            row = conn.execute(f"SELECT {', '.join(self._PUB_COLUMNS)}, {revision}, {review} FROM publications "
                               "WHERE repository=? AND key=?", (repository, key)).fetchone()
        return dict(zip((*self._PUB_COLUMNS, "revision", "review_digest"), row)) if row else None

    def bind_publication_target(self, repository_id, repository):
        """Renames and slug reuse require migration of the original ledger before new creates."""
        with self.transaction() as conn:
            conn.execute("INSERT INTO publication_targets(repository_id,repository) VALUES(?,?) "
                         "ON CONFLICT DO NOTHING", (repository_id, repository))
            return conn.execute("SELECT 1 FROM publication_targets WHERE repository_id=? AND repository=?",
                                (repository_id, repository)).fetchone() is not None

    def create_publication(self, repository, key, digest, title, body, bot_author, now, review_digest=None,
                           *, recovery=False):
        with self.transaction() as conn:
            conn.execute(
                "INSERT INTO publications(repository, key, digest, title, body, bot_author, state, "
                "create_attempts, created_unix, updated_unix, review_digest) VALUES(?,?,?,?,?,?,?,?,?,?,?) "
                "ON CONFLICT(repository, key) DO NOTHING",
                (repository, key, digest, title, body, bot_author, "unknown" if recovery else "creating",
                 int(recovery), int(now), int(now), review_digest))

    @staticmethod
    def _expire_publication_content(conn, cutoff):
        """Keep the minimal deduplication record, including all uncertain outcomes."""
        year, week, _ = date.fromisoformat(cutoff).isocalendar()
        conn.execute("DELETE FROM frozen_coverage WHERE day<=?", (cutoff,))
        conn.execute("UPDATE publications SET title='', body='', revision=revision+1 "
                     "WHERE (body!='' OR title!='') AND (date(created_unix, 'unixepoch') <= ? "
                     "OR (key LIKE 'weekly-v2/%' AND substr(key,11,8) <= ?))",
                     (cutoff, f"{year:04d}-W{week:02d}"))

    def update_publication(self, expected, now, **fields):
        """Compare and advance one ledger revision, including the durable pre-POST claim."""
        allowed = {"state", "create_attempts", "issue_number"}
        if not fields or set(fields) - allowed:
            raise ValueError("fields")
        assignments = ", ".join(f"{name}=?" for name in fields)
        with self.transaction() as conn:
            cursor = conn.execute(
                f"UPDATE publications SET {assignments}, updated_unix=?, revision=revision+1 "
                "WHERE repository=? AND key=? AND digest=? AND bot_author=? AND revision=? "
                "AND state=? AND create_attempts=? AND state!='review_required'",
                (*fields.values(), int(now), expected["repository"], expected["key"], expected["digest"],
                 expected["bot_author"], expected["revision"], expected["state"], expected["create_attempts"]))
        return cursor.rowcount == 1

    def mark_publication_review(self, expected, now):
        """Positive conflict evidence for the frozen identity is sticky across later revisions."""
        with self.transaction() as conn:
            conn.execute(
                "UPDATE publications SET state='review_required', updated_unix=?, revision=revision+1 "
                "WHERE repository=? AND key=? AND digest=? AND bot_author=? AND state!='review_required'",
                (int(now), expected["repository"], expected["key"], expected["digest"], expected["bot_author"]))
