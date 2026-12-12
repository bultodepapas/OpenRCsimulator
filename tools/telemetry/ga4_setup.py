"""Register the WEB-17 website event definitions on the explicitly selected Google Analytics property.

Run `python tools/telemetry/ga4_setup.py plan --property ID` with the dashboard's read-only
configuration. For `apply --property ID`, supply a separate operator OAuth access token with
https://www.googleapis.com/auth/analytics.edit in OPENRC_GA4_SETUP_ACCESS_TOKEN. The operator
needs edit access to the property. Keep this short-lived token out of the dashboard and shell history.

Apply uses a durable local journal. Reuse the same state directory and operator host for retries.
If a create cannot be confirmed, rerun apply to reconcile. A still-absent definition with a previous
attempt needs operator review of GA Admin's change history. If the operator establishes that it
was never created, they can register the missing definition in Admin and rerun with the same journal.

API reference: https://developers.google.com/analytics/devguides/config/admin/v1/rest/v1beta
"""
from __future__ import annotations

import argparse
from contextlib import closing
import http.client
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import urllib.error
import urllib.parse
import urllib.request

import ga4


EDIT_SCOPE = "https://www.googleapis.com/auth/analytics.edit"
OPERATOR_TOKEN_ENV = "OPENRC_GA4_SETUP_ACCESS_TOKEN"
FIELDS = {"customDimensions": "parameterName", "customMetrics": "parameterName", "keyEvents": "eventName"}
DEFINITIONS = {
    "customDimensions": [
        {"parameterName": name, "displayName": name.replace("_", " ").capitalize(), "scope": "EVENT"}
        for name in ga4.EXPECTED_DIMENSIONS
    ],
    "customMetrics": [{"parameterName": "metric_value", "displayName": "Metric value",
                       "scope": "EVENT", "measurementUnit": "STANDARD"}],
    "keyEvents": [{"eventName": "download_request", "countingMethod": "ONCE_PER_EVENT"}],
}


class SetupError(Exception):
    pass


class RequestError(SetupError):
    def __init__(self, status=None):
        self.status = status
        super().__init__(f"Admin API returned HTTP {status}" if status else "Admin API response unavailable")


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def admin_request(method, url, token, headers, body=None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    request = urllib.request.Request(url, data=data, method=method, headers={
        **headers, "Authorization": "Bearer " + token, "Content-Type": "application/json",
        "Accept": "application/json"})
    try:
        with urllib.request.build_opener(_NoRedirect()).open(request, timeout=ga4.TIMEOUT_S) as result:
            reply = json.load(result)
    except urllib.error.HTTPError as exc:
        exc.close()
        raise RequestError(exc.code) from None
    except (ValueError, OSError, http.client.HTTPException):
        raise RequestError() from None
    if not isinstance(reply, dict):
        raise RequestError()
    return reply


def _property(property_id):
    if not re.fullmatch(r"[1-9][0-9]{0,19}", property_id):
        raise SetupError("--property needs a positive numeric Google Analytics property ID")
    return "properties/" + property_id


def list_resources(parent, collection, request):
    rows, seen_tokens, seen_names = [], set(), set()
    params = {"pageSize": 200}
    collection_name = parent + "/" + collection
    while True:
        url = ga4.ADMIN_API + "/" + collection_name + "?" + urllib.parse.urlencode(params)
        page = request("GET", url)
        if not isinstance(page, dict) or set(page) - {collection, "nextPageToken"}:
            raise SetupError(f"unexpected {collection} list response")
        items = page.get(collection, [])
        if not isinstance(items, list):
            raise SetupError(f"invalid {collection} list response")
        for row in items:
            name = row.get("name") if isinstance(row, dict) else None
            if not isinstance(name, str) or not re.fullmatch(
                    re.escape(collection_name) + r"/[A-Za-z0-9_-]+", name) or name in seen_names:
                raise SetupError(f"invalid or duplicate resource in {collection} list")
            seen_names.add(name)
            rows.append(row)
        token = page.get("nextPageToken", "")
        if token == "":
            return rows
        if not isinstance(token, str) or token in seen_tokens:
            raise SetupError(f"invalid {collection} pagination")
        seen_tokens.add(token)
        params["pageToken"] = token


def verify_stream(parent, request):
    streams = list_resources(parent, "dataStreams", request)
    matches = [s for s in streams if s.get("type") == "WEB_DATA_STREAM" and
               isinstance(s.get("webStreamData"), dict) and
               s["webStreamData"].get("measurementId") == ga4.MEASUREMENT_ID]
    if len(matches) != 1:
        raise SetupError(f"expected exactly one web stream for {ga4.MEASUREMENT_ID} on {parent}")


def is_registered(collection, wanted, rows):
    key = FIELDS[collection]
    label = wanted[key]
    matching = [row for row in rows if row.get(key) == label]
    if any(not isinstance(row.get(key), str) or not row[key] for row in rows):
        raise SetupError(f"incomplete {collection} inventory")
    # Display names are editable. An operator's label on the right parameter is fine,
    # but the label we would register cannot belong to another parameter.
    if "displayName" in wanted and any(
            str(row.get("displayName", "")).casefold() == wanted["displayName"].casefold()
            and row[key] != label for row in rows):
        raise SetupError(f"display name conflict for {label}")
    if not matching:
        return False
    fields = set(wanted) - {"displayName"}
    if len(matching) != 1 or any(matching[0].get(k) != wanted[k] for k in fields):
        raise SetupError(f"conflicting definition for {label}")
    if matching[0].get("restrictedMetricType") or "defaultValue" in matching[0]:
        raise SetupError(f"conflicting restrictions or default value for {label}")
    return True


def inventory(parent, request):
    verify_stream(parent, request)
    rows = {collection: list_resources(parent, collection, request) for collection in DEFINITIONS}
    result = {}
    for collection, definitions in DEFINITIONS.items():
        for wanted in definitions:
            name = wanted[FIELDS[collection]]
            if "parameterName" in wanted:
                other = "customMetrics" if collection == "customDimensions" else "customDimensions"
                if any(row.get("parameterName") == name for row in rows[other]):
                    raise SetupError(f"parameter {name} is registered under {other}")
            result[name] = is_registered(collection, wanted, rows[collection])
    return result


def run(property_id, request, state_dir=None):
    """A missing state_dir means plan. GET confirms all nine definitions before apply reports success."""
    parent = _property(property_id)
    before = inventory(parent, request)
    result = {"property": property_id, "measurementId": ga4.MEASUREMENT_ID,
              "mode": "plan" if state_dir is None else "apply",
              "definitions": {k: "present" if ok else "missing" for k, ok in before.items()}}
    if state_dir is None or all(before.values()):
        return result
    state_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Autocommit the claim before POST, including across process/power loss. Confirmed
    # claims also stay in the journal in case an API read temporarily omits a resource.
    with closing(sqlite3.connect(state_dir / "ga4-setup.sqlite3", isolation_level=None)) as db:
        db.execute("PRAGMA synchronous=FULL")
        db.execute("CREATE TABLE IF NOT EXISTS attempts "
                   "(property TEXT, name TEXT, PRIMARY KEY(property, name))")
        for collection, definitions in DEFINITIONS.items():
            for wanted in definitions:
                name = wanted[FIELDS[collection]]
                if before[name]:
                    continue
                live = list_resources(parent, collection, request)
                if is_registered(collection, wanted, live):
                    result["definitions"][name] = "present"
                    continue
                claim = db.execute("INSERT OR IGNORE INTO attempts VALUES (?, ?)", (property_id, name))
                if claim.rowcount != 1:
                    raise SetupError(f"{name}: previous create is unconfirmed. Check GA Admin change history "
                                     "and rerun with the same state directory")
                try:
                    request("POST", f"{ga4.ADMIN_API}/{parent}/{collection}", wanted)
                except RequestError as exc:
                    if exc.status in (400, 401, 403, 404, 429):
                        # Google rejected this request, e.g. an expired credential or quota.
                        db.execute("DELETE FROM attempts WHERE property=? AND name=?", (property_id, name))
                        raise
                    # A timeout, conflict or server error can follow a committed create.
                if not is_registered(collection, wanted, list_resources(parent, collection, request)):
                    raise SetupError(f"{name}: create unconfirmed. Rerun with the same state directory")
                result["definitions"][name] = "confirmed"
    if not all(inventory(parent, request).values()):
        raise SetupError("the final property inventory is incomplete")
    return result


def credentials(apply):
    token = os.environ.get(OPERATOR_TOKEN_ENV, "").strip()
    if token:
        if apply and token == os.environ.get("OPENRC_GA4_ACCESS_TOKEN", "").strip():
            raise SetupError("apply needs a separate operator credential")
        if not re.fullmatch(r"[A-Za-z0-9._~+/=-]+", token):
            raise SetupError(f"invalid access token supplied through {OPERATOR_TOKEN_ENV}")
        project = os.environ.get("OPENRC_GA4_QUOTA_PROJECT")
        return token, {"x-goog-user-project": project} if project else {}
    if apply:
        raise SetupError(f"apply requires a separate {EDIT_SCOPE} token in {OPERATOR_TOKEN_ENV}")
    try:
        return ga4.access_token()
    except ga4.GA4Error:
        raise SetupError("plan needs the dashboard read-only configuration or a separate setup token") from None


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("mode", choices=("plan", "apply"))
    parser.add_argument("--property", required=True, help="expected numeric GA4 property ID")
    parser.add_argument("--state-dir", type=Path,
                        default=Path.home() / ".openrc" / "ga4-setup",
                        help="durable operator directory for apply receipts (default: ~/.openrc/ga4-setup)")
    args = parser.parse_args(argv)
    try:
        _property(args.property)
        token, headers = credentials(args.mode == "apply")

        def request(method, url, body=None):
            return admin_request(method, url, token, headers, body)

        result = run(args.property, request, args.state_dir if args.mode == "apply" else None)
    except SetupError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    except (OSError, sqlite3.Error, ValueError):
        print("Could not complete GA4 setup. Check the local journal and credential configuration.", file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
