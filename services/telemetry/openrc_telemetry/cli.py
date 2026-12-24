"""Command line: serve, purge, rollup, report, publish. Messages are fixed categories only."""
from __future__ import annotations

import argparse
from contextlib import closing
from datetime import datetime, timedelta, timezone
import json
import logging
import os
from pathlib import Path
import sys
import time

from .config import Config, ReleasePatterns
from .contract import ContractError, load_contracts
from .publisher import GitHub, publish
from .report import check_release, material
from .rollup import eligibility_window, run_rollup
from .storage import RAW_TTL, AggStore, RawStore, StorageUnavailable, utc_day

PURGE_RETRY_S = 15


def _parser():
    parser = argparse.ArgumentParser(prog="openrc_telemetry", description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    serve = sub.add_parser("serve", help="run the ingress service")
    serve.add_argument("--host", default="127.0.0.1")
    serve.add_argument("--port", type=int, default=8787)
    purge = sub.add_parser("purge", help="delete raw rows older than 48 h and aggregates older than 180 days")
    purge.add_argument("--scheduled", action="store_true",
                       help="purge six minutes ahead of expiry for the independent five-minute timer")
    rollup = sub.add_parser("rollup", help="roll up one closed UTC day")
    rollup.add_argument("--day", required=True, help="YYYY-MM-DD, or 'yesterday'")
    rollup.add_argument("--if-missing", action="store_true", help="skip a committed day with complete table coverage")
    report = sub.add_parser("report", help="render the deterministic weekly report")
    report.add_argument("--week", required=True, help="YYYY-Www")
    report.add_argument("--release", required=True)
    report.add_argument("--freeze", action="store_true", help="seal a closed ISO week before digest review")
    report.add_argument("--format", choices=("markdown", "json"), default="markdown")
    pub = sub.add_parser("publish", help="reconcile-then-create the weekly GitHub issue")
    pub.add_argument("--week", required=True)
    pub.add_argument("--release", required=True)
    pub.add_argument("--repo", required=True, help="owner/name")
    pub.add_argument("--approved-digest", required=True)
    pub.add_argument("--repository-id", help="independently approved private repository node ID")
    pub.add_argument("--actor-id", help="independently approved authenticated publisher node ID")
    pub.add_argument("--reviewed-target", help="private target digest from the reviewed dry run")
    group = pub.add_mutually_exclusive_group()
    group.add_argument("--dry-run", action="store_true", help="default: print only")
    group.add_argument("--execute", action="store_true", help="perform the remote write")
    group.add_argument("--reconcile-only", action="store_true", help="recover a ledger without creating any issue")
    insights = sub.add_parser("insights", help="weekly operator insights with per-cell suppression (TELEM-16/17)")
    insights.add_argument("--week", required=True, help="YYYY-Www")
    insights.add_argument("--release", required=True)
    insights.add_argument("--floor", type=int, default=20, help="cell floor in session-days; 20 public, >= 10 private")
    insights.add_argument("--format", choices=("markdown", "json"), default="markdown")
    sub.add_parser("status", help="operator status: releases, raw age, today's ingest counters, last rollup")
    check = sub.add_parser("check-release", help="exit 0 only if this receiver accepts batches from the tag")
    check.add_argument("tag")
    source = check.add_mutually_exclusive_group(required=True)
    source.add_argument("--client-schema", metavar="FILE", help="batch.schema.json from the release tag, or - for stdin")
    source.add_argument("--admission-only", action="store_true", help="check only the tag and canonical example")
    return parser


def purge_margin_s(config):
    """How much earlier than 48 h serve's own purge cuts: with one purge per interval, no raw row outlives 48 h."""
    return int(config.purge_interval_s) + 60


def purge_once(config, now, raw=None, agg=None, margin_s=0):
    raw = raw or RawStore(config.raw_path, config.max_raw_bytes)
    agg = agg or AggStore(config.aggregates_path)
    # Automatic cleanup runs ahead of the boundary so the oldest UTC date cannot age out between timers.
    raw_result = raw.purge(now, RAW_TTL - margin_s)
    agg_result = agg.purge(now + margin_s)
    return {**raw_result, **agg_result, "raw_checkpoint_busy": raw_result["checkpoint_busy"],
            "checkpoint_busy": raw_result["checkpoint_busy"] or agg_result["aggregate_checkpoint_busy"]}


def _automatic_purge(config, raw, agg):
    result = purge_once(config, time.time(), raw, agg, purge_margin_s(config))
    if result["checkpoint_busy"]:
        logging.getLogger("openrc_telemetry").warning("purge category=checkpoint_busy")
        return False
    return True


def _purge_loop(config, raw, agg, stop, delay):
    """Background retention inside serve; an external hourly purge remains a second line of defence."""
    while not stop.wait(delay):
        try:
            complete = _automatic_purge(config, raw, agg)
        except StorageUnavailable:
            logging.getLogger("openrc_telemetry").warning("purge category=storage_unavailable")
            complete = False
        delay = config.purge_interval_s if complete else PURGE_RETRY_S


def _serve(config, args):
    import threading
    import uvicorn
    from .ingress import create_app
    if not config.releases:
        print("warning: OPENRC_TELEMETRY_RELEASES is empty; every batch will be rejected (422)", file=sys.stderr)
    app = create_app(config)
    stop = threading.Event()
    complete = _automatic_purge(config, app.state.raw, app.state.aggregates)
    delay = config.purge_interval_s if complete else PURGE_RETRY_S
    threading.Thread(target=_purge_loop, args=(config, app.state.raw, app.state.aggregates, stop, delay),
                     name="telemetry-purge", daemon=True).start()
    try:
        # Access logs would record addresses and paths; proxy headers are handled by the app itself. Concurrency is
        # bounded and the app limits body read time, so stalled clients cannot hold the service. The shutdown limit
        # keeps a stalled client from delaying a restart.
        uvicorn.run(app, host=args.host, port=args.port, access_log=False, log_level="warning",
                    server_header=False, proxy_headers=False, timeout_keep_alive=5, limit_concurrency=200,
                    timeout_graceful_shutdown=10)
    finally:
        stop.set()
    return 0


def status_report(config, now, raw=None, agg=None):
    """ID-free operator status. `retention_ok` is false if any raw row is past its 48-hour deadline."""
    raw = raw or RawStore(config.raw_path, config.max_raw_bytes)
    agg = agg or AggStore(config.aggregates_path)
    today = utc_day(now)
    yesterday = utc_day(now - 86400)
    oldest, newest = raw.oldest_receipt(), raw.newest_receipt()
    return {
        "releases": sorted(config.releases), "suspended_releases": sorted(config.suspended_releases),
        "suspend_all": config.suspend_all, "trust_proxy": config.trust_proxy,
        "raw_batches": raw.count(),
        "oldest_raw_age_h": None if oldest is None else round((now - oldest) / 3600, 2),
        "last_accepted_age_s": None if newest is None else int(now - newest),
        "retention_ok": oldest is None or now - oldest < RAW_TTL,
        "ingest_today": agg.ingest_counts(today), "ingest_yesterday": agg.ingest_counts(yesterday),
        "rollup_yesterday": agg.day_statuses(yesterday),
    }


def _status(config):
    result = status_report(config, time.time())
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["retention_ok"] else 1


def check_release_tag(config, tag, example=None, *, client_schema_bytes=None):
    """(ok, message). The tag must match the client's release pattern, be allowlisted and not suspended, and the
    canonical example batch carrying it must pass this receiver's full ingest validation. The example sits beside
    the schema directory (research/telemetry/examples, or /app/examples in the container)."""
    example = Path(example) if example else Path(config.schema_dir).parent / "examples" / "batch.json"
    try:
        check_release(tag)
    except ContractError:
        return False, "tag does not match the client release pattern (vX.Y.Z, optional -alpha/-beta/-rc and number)"
    allowed, suspended = ReleasePatterns(config.releases), ReleasePatterns(config.suspended_releases)
    if config.suspend_all or tag in suspended:
        return False, "tag is suspended (410): its clients would stop"
    if tag not in allowed:
        return False, "tag is not in OPENRC_TELEMETRY_RELEASES: its batches would be rejected (422)"
    if not example.is_file():
        return False, "example batch not found beside the schema directory"
    payload = json.loads(example.read_text(encoding="utf-8"))
    payload["build"]["release_id"] = tag
    body = json.dumps(payload, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    try:
        contracts = load_contracts(config.schema_dir)
        contracts.validate_ingest(body, allowed)
    except ContractError as error:
        return False, f"example batch with this tag is refused: {error}"
    if client_schema_bytes is not None:
        from .preflight import check_catalogue
        return check_catalogue(contracts, allowed, tag, payload, client_schema_bytes)
    return True, "accepted"


def _check_release(config, args):
    schema = None
    if args.client_schema:
        try:
            schema = sys.stdin.buffer.read() if args.client_schema == "-" else Path(args.client_schema).read_bytes()
        except OSError:
            print("refused: unable to read tagged client schema", file=sys.stderr)
            return 2
    ok, message = check_release_tag(config, args.tag, client_schema_bytes=schema)
    if ok and args.admission_only:
        message += " (tag admission only; catalogue unverified)"
    print(f"{'ok' if ok else 'refused'}: {args.tag} {message}", file=sys.stdout if ok else sys.stderr)
    return 0 if ok else 2


def _purge(config, scheduled=False):
    result = purge_once(config, time.time(), margin_s=360 if scheduled else 0)
    print(json.dumps(result, sort_keys=True))
    if result["checkpoint_busy"]:
        print("warning: WAL checkpoint was blocked by a reader; rerun purge", file=sys.stderr)
        return 1
    return 0


def _rollup(config, args):
    now = time.time()
    day = args.day
    if day == "yesterday":
        day = (datetime.fromtimestamp(now, tz=timezone.utc).date() - timedelta(days=1)).isoformat()
    agg = AggStore(config.aggregates_path)
    if args.if_missing:
        start, end = eligibility_window(day)
        with agg.read_snapshot():
            expected = agg.rollup_commits().get(day)
            tables = {}
            for key in agg.day_statuses(day):
                release, table = key.split("/", 1)
                tables.setdefault(release, set()).add(table)
            if len(tables) == expected and all(names == {"gpu", "vehicle", "cells"} for names in tables.values()):
                return 0
        if now < start.timestamp() or now >= end.timestamp():
            state = "pending" if now < start.timestamp() else "missed"
            print(f"{state}: {day} has no complete rollup; eligible {start.isoformat()} to {end.isoformat()}", file=sys.stderr)
            return 2
    contracts = load_contracts(config.schema_dir)
    raw = RawStore(config.raw_path, config.max_raw_bytes)
    try:
        results = run_rollup(contracts, raw, agg, day, now, config.releases)
    except ContractError as error:
        if str(error) == "day_not_eligible":
            try:
                start, end = eligibility_window(day)
                print(f"refused: {day} can be rolled up from {start.isoformat()} until {end.isoformat()} only",
                      file=sys.stderr)
            except ContractError:
                print("refused: day must be YYYY-MM-DD", file=sys.stderr)
        else:
            print(f"refused: {error}", file=sys.stderr)
        return 2
    for release, table, status in results:
        print(f"{day} {release} {table}: {status}")
    return 0


def _report(config, args):
    contracts = load_contracts(config.schema_dir)
    agg = AggStore(config.aggregates_path)
    if args.freeze:
        from .report import freeze_week
        check_release(args.release)
        freeze_week(agg, args.week, time.time())
    title, body, digest = material(contracts, agg, args.week, args.release)
    if args.format == "json":
        print(json.dumps({"title": title, "body": body, "digest": digest}, ensure_ascii=False, indent=2))
    else:
        sys.stdout.write(body)
        print(f"title: {title}", file=sys.stderr)
        print(f"digest: {digest}", file=sys.stderr)
    return 0


def _insights(config, args):
    from .insights import material as insights_material
    agg = AggStore(config.aggregates_path)
    with closing(agg), agg.read_snapshot():
        title, body, digest, data = insights_material(agg, args.week, args.release, args.floor)
    if args.format == "json":
        print(json.dumps({"title": title, "digest": digest, "body": body, "data": data}, ensure_ascii=False,
                         indent=2, sort_keys=True))
    else:
        sys.stdout.write(body)
        print(f"title: {title}", file=sys.stderr)
        print(f"digest: {digest}", file=sys.stderr)
    return 0


def _publish(config, args):
    contracts = load_contracts(config.schema_dir)
    agg = AggStore(config.aggregates_path)
    token = os.environ.get("GITHUB_TOKEN", "")
    execute = args.execute or args.reconcile_only
    github = GitHub(config.github_api, token) if (execute and token) else None
    result = publish(agg, contracts, week=args.week, release=args.release, repository=args.repo,
                     approved_digest=args.approved_digest, execute=execute, now=time.time(),
                     releases=ReleasePatterns(config.releases), bot_author=config.bot_author, label=config.issue_label,
                     github=github, repository_id=args.repository_id, actor_id=args.actor_id,
                     reviewed_target=args.reviewed_target, reconcile_only=args.reconcile_only, api_base=config.github_api)
    print(f"{result.outcome}: {result.message}")
    return result.exit_code


def main(argv=None):
    args = _parser().parse_args(argv)
    config = Config.from_env()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s", stream=sys.stderr)
    try:
        if args.command == "serve":
            return _serve(config, args)
        if args.command == "purge":
            return _purge(config, args.scheduled)
        if args.command == "rollup":
            return _rollup(config, args)
        if args.command == "report":
            return _report(config, args)
        if args.command == "insights":
            return _insights(config, args)
        if args.command == "status":
            return _status(config)
        if args.command == "check-release":
            return _check_release(config, args)
        return _publish(config, args)
    except ContractError as error:
        print(f"refused: {error}", file=sys.stderr)
        return 2
    except StorageUnavailable:
        print("error: storage unavailable", file=sys.stderr)
        return 1
