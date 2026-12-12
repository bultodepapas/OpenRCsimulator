"""Weekly report publisher with a durable intent ledger and reconcile-before-create.

Follows research/telemetry/publication.py: intent is committed before any remote write, an
unknown create outcome is never retried blindly, and any related-but-different issue or a
duplicate stops with review_required. Only urllib is used for HTTP; the token is never printed.
"""
from __future__ import annotations

from dataclasses import dataclass
from hashlib import sha256
import json
import re
import socket
import urllib.error
import urllib.request
from urllib.parse import urlparse

from . import report as report_mod
from .contract import ContractError

MAX_PAGES = 50
PER_PAGE = 100
MAX_RESPONSE = 16 * 1024 * 1024


def canonical_repository(value):
    if not isinstance(value, str) or not re.fullmatch(r"[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}", value):
        raise ContractError("destination")
    return value.lower()


def canonical_author(value):
    if not isinstance(value, str) or not re.fullmatch(r"[A-Za-z0-9-]{1,100}(?:\[bot\])?", value):
        raise ContractError("publication_author")
    return value.lower()


def _normalize(text):
    # GitHub may normalize line endings and trailing whitespace; nothing else is tolerated.
    return text.replace("\r\n", "\n").rstrip() if isinstance(text, str) else None


class GitHubError(Exception):
    """Fixed category: 'timeout', 'network', 'status_<code>' or 'invalid_response'."""


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def graphql_endpoint(api_base):
    parsed = urlparse(api_base)
    local = parsed.scheme == "http" and parsed.hostname in ("127.0.0.1", "localhost")
    if (not (parsed.scheme == "https" or local) or not parsed.hostname
            or parsed.username is not None or parsed.password is not None or parsed.query or parsed.fragment):
        raise ContractError("github_api")
    base = api_base.rstrip("/")
    return (base.removesuffix("/v3") if parsed.path.rstrip("/") == "/api/v3" else base) + "/graphql"


class GitHub:
    def __init__(self, api_base, token, timeout=15.0):
        self.endpoint = graphql_endpoint(api_base)
        self._token = token
        self.timeout = timeout
        self._opener = urllib.request.build_opener(_NoRedirect)

    def _request(self, payload):
        data = json.dumps(payload).encode("utf-8")
        request = urllib.request.Request(self.endpoint, data=data, method="POST", headers={
            "Authorization": f"Bearer {self._token}", "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "openrc-telemetry-publisher",
            "Content-Type": "application/json"})
        try:
            with self._opener.open(request, timeout=self.timeout) as response:
                status, raw = response.status, response.read(MAX_RESPONSE + 1)
        except urllib.error.HTTPError as exc:
            exc.close()
            raise GitHubError(f"status_{exc.code}") from None
        except (socket.timeout, TimeoutError):
            raise GitHubError("timeout") from None
        except (urllib.error.URLError, OSError, ValueError):
            # http.client errors (RemoteDisconnected etc.) are OSError subclasses.
            raise GitHubError("network") from None
        if len(raw) > MAX_RESPONSE:
            raise GitHubError("invalid_response")
        return status, raw

    def _graphql(self, query, variables):
        status, raw = self._request({"query": query, "variables": variables})
        try:
            reply = json.loads(raw)
            if status == 200 and isinstance(reply, dict) and not reply.get("errors") and isinstance(reply.get("data"), dict):
                return reply["data"]
        except (ValueError, UnicodeError):
            pass
        raise GitHubError("invalid_response")

    def verify_target(self, target, label):
        """Return the label node ID only for the approved private repository and authenticated actor."""
        query = """query Target($id: ID!, $label: String!) {
          viewer { id login }
          node(id: $id) { ... on Repository { id nameWithOwner visibility label(name: $label) { id } } }
        }"""
        data = self._graphql(query, {"id": target.repository_id, "label": label})
        repo, viewer = data.get("node"), data.get("viewer")
        if not isinstance(repo, dict) or not isinstance(viewer, dict):
            raise GitHubError("invalid_response")
        if (repo.get("id") != target.repository_id or repo.get("visibility") != "PRIVATE"
                or str(repo.get("nameWithOwner")).lower() != target.repository
                or viewer.get("id") != target.actor_id or str(viewer.get("login")).lower() != target.author):
            raise ContractError("publication_target_changed")
        label_node = repo.get("label")
        if not isinstance(label_node, dict) or not isinstance(label_node.get("id"), str) or not label_node["id"]:
            raise GitHubError("missing_label")
        return label_node["id"]

    def list_issues(self, repository_id, max_pages=MAX_PAGES):
        """Discover ordinary issues on the immutable target, returning partial evidence on failure."""
        query = """query Issues($id: ID!, $after: String, $limit: Int!) {
          node(id: $id) { ... on Repository { visibility issues(first: $limit, after: $after) {
            nodes { number title body user: author { login ... on Node { id } } }
            pageInfo { endCursor hasNextPage }
          } } }
        }"""
        issues, cursor = [], None
        for _ in range(max_pages):
            try:
                data = self._graphql(query, {"id": repository_id, "after": cursor, "limit": PER_PAGE})
                repo = data["node"]
                if repo["visibility"] != "PRIVATE":
                    return issues, False
                page = repo["issues"]
                rows, info = page["nodes"], page["pageInfo"]
                if not isinstance(rows, list) or not all(
                    isinstance(row, dict) and type(row.get("number")) is int and row["number"] > 0
                    and isinstance(row.get("body"), str) and isinstance(row.get("title"), str)
                    and "user" in row and (row["user"] is None or isinstance(row["user"], dict)) for row in rows
                ):
                    return issues, False
                issues.extend(rows)
                if info["hasNextPage"] is False:
                    return issues, True
                nxt = info["endCursor"]
                if info["hasNextPage"] is not True or not isinstance(nxt, str) or not nxt or nxt == cursor:
                    return issues, False
                cursor = nxt
            except (GitHubError, KeyError, TypeError):
                break
        return issues, False

    def create_issue(self, repository_id, title, body, label_id):
        query = """mutation Create($input: CreateIssueInput!) {
          createIssue(input: $input) { issue { number title body repository { id visibility }
            user: author { login ... on Node { id } } } }
        }"""
        payload = {"title": title, "body": body, "repositoryId": repository_id, "labelIds": [label_id]}
        try:
            data = self._graphql(query, {"input": payload})
            issue = data["createIssue"]["issue"]
            if issue["repository"] != {"id": repository_id, "visibility": "PRIVATE"}:
                return "created", None  # preserve the attempt and require human review
            return "created", issue
        except GitHubError as error:
            category = str(error)
            if category.startswith("status_"):
                code = int(category[7:])
                if 400 <= code < 500 and code != 408:
                    return "rejected", None
        except (KeyError, TypeError):
            pass
        return "unknown", None


@dataclass(frozen=True)
class Target:
    repository: str
    repository_id: str
    author: str
    actor_id: str

    def approval_digest(self, content_digest, endpoint):
        binding = ["private-weekly-issue-v1", "PRIVATE", endpoint, self.repository, self.repository_id,
                   self.author, self.actor_id, content_digest]
        return sha256(json.dumps(binding, separators=(",", ":")).encode()).hexdigest()


@dataclass
class Result:
    outcome: str
    message: str
    issue_number: int | None = None

    @property
    def exit_code(self):
        return {"dry_run": 0, "published": 0, "noop": 0, "digest_mismatch": 2, "not_closed": 2,
                "config_error": 2, "review_required": 3, "unknown": 4, "pending": 4, "rejected": 5}[self.outcome]


def _issue_view(issue, target):
    """Normalized fields of a remote issue, or None for anything that is not an ordinary issue."""
    if not isinstance(issue, dict) or "pull_request" in issue:
        return None
    number, user = issue.get("number"), issue.get("user")
    login = user.get("login") if isinstance(user, dict) else None
    try:
        author = canonical_author(login)
    except ContractError:
        return None
    if type(number) is not int or number <= 0 or author != target.author or user.get("id") != target.actor_id:
        return None
    return {"number": number, "title": issue.get("title"), "body": issue.get("body")}


def _classify(issues, title, body, key, target, known_number):
    """(exact_numbers, related_conflict) following publication.matches/related."""
    marker = f"<!-- openrc-telemetry:{key} -->"
    exact, related = set(), False
    for issue in issues:
        view = _issue_view(issue, target)
        if view is None:
            user = issue.get("user") if isinstance(issue, dict) else None
            if isinstance(issue, dict) and "pull_request" not in issue:
                same_identity = (not isinstance(user, dict) or user.get("id") == target.actor_id
                                 or str(user.get("login")).lower() == target.author)
                same_report = (issue.get("number") == known_number or issue.get("title") == title
                               or (isinstance(issue.get("body"), str) and marker in issue["body"]))
                if same_identity and same_report:
                    related = True
            continue
        if view["title"] == title and _normalize(view["body"]) == _normalize(body):
            exact.add(view["number"])
        elif (view["number"] == known_number or view["title"] == title or
              (isinstance(view["body"], str) and marker in view["body"])):
            related = True
    return exact, related


def _concurrent_result(agg, repo, key, now, observed_number=None):
    current = agg.get_publication(repo, key)
    if current and current["state"] == "review_required":
        return Result("review_required", "earlier review_required is sticky; resolve manually")
    if current and current["state"] == "published":
        if observed_number is not None and observed_number != current["issue_number"]:
            agg.mark_publication_review(current, now)
            return Result("review_required", "different issue numbers observed; stopped for review")
        return Result("noop", "already published", current["issue_number"])
    return Result("pending", "publication changed during this run; rerun to reconcile")


def publish(agg, contracts, *, week, release, repository, approved_digest, execute, now,
            releases, bot_author="", label="telemetry", github=None, repository_id=None, actor_id=None,
            reviewed_target=None, reconcile_only=False, api_base="https://api.github.com"):
    """Recompute, verify the approved digest, record intent, reconcile, then create at most once."""
    repo = canonical_repository(repository)
    report_mod.check_release(release)
    if release not in releases:  # an empty allowlist publishes nothing (fail closed, like ingestion)
        raise ContractError("unapproved_release")
    if not report_mod.week_closed(week, now):
        return Result("not_closed", "Sunday's 47-hour rollup window is still open")
    if report_mod.week_expired(week, now):
        return Result("review_required", "weekly source retention has expired")
    title, body, digest = report_mod.material(contracts, agg, week, release)
    if digest != approved_digest:
        return Result("digest_mismatch", "approved digest differs from the report")
    key = report_mod.report_key(week, release)
    target = None
    if bot_author and repository_id and actor_id:
        target = Target(repo, repository_id, canonical_author(bot_author), actor_id)
    endpoint = github.endpoint if github is not None else graphql_endpoint(api_base)
    if not execute:
        known = agg.get_publication(repo, key)
        state = known["state"] if known else "none"
        approval = target.approval_digest(digest, endpoint) if target else "requires both node IDs and bot author"
        audience = (f"private {target.repository_id} via {endpoint}, actor {target.author} ({target.actor_id})"
                    if target else "unbound")
        return Result("dry_run", f"dry-run: would post to {repo} (intent state: {state}); title: {title!r}; "
                                 f"body bytes: {len(body.encode('utf-8'))}; digest: {digest}; audience: {audience}; "
                                 f"target digest: {approval}")
    if github is None or target is None:
        return Result("config_error", "execute needs a token, bot author and independently pinned repo and actor IDs")
    if target.approval_digest(digest, endpoint) != reviewed_target:
        return Result("digest_mismatch", "private destination and content require a matching reviewed target digest")
    report_mod.freeze_week(agg, week, now)
    # A reducer that already held SQLite's writer lock could commit between preview and freeze.
    title, body, digest = report_mod.material(contracts, agg, week, release)
    if digest != approved_digest:
        return Result("digest_mismatch", "the final rollup changed the report; review the frozen week again")
    intent = agg.get_publication(repo, key)
    if intent is None:
        agg.create_publication(repo, key, digest, title, body, target.author, now, reviewed_target,
                               recovery=reconcile_only)
        intent = agg.get_publication(repo, key)

    if intent["state"] == "review_required":
        return Result("review_required", "earlier review_required is sticky; resolve manually")
    if intent["digest"] != digest or intent["review_digest"] != reviewed_target:
        agg.mark_publication_review(intent, now)
        return Result("review_required", "report digest or publisher changed since the recorded intent")
    if intent["state"] == "published" and not reconcile_only:
        return Result("noop", "already published", intent["issue_number"])
    if reconcile_only and not intent["create_attempts"] and intent["state"] != "published":
        if not agg.update_publication(intent, now, state="unknown", create_attempts=1):
            return _concurrent_result(agg, repo, key, now)
        intent = agg.get_publication(repo, key)
    try:
        github.verify_target(target, label)
    except ContractError:
        agg.mark_publication_review(intent, now)
        return Result("review_required", "the private repository or authenticated publisher changed")
    except GitHubError:
        return Result("pending", "could not verify the private destination and credential")
    if not agg.bind_publication_target(target.repository_id, repo):
        agg.mark_publication_review(intent, now)
        return Result("review_required", "repository ID or name changed; reconcile the original ledger")

    issues, complete = github.list_issues(target.repository_id)
    exact, related = _classify(issues, title, body, key, target, intent["issue_number"])
    if related or len(exact) > 1:
        agg.mark_publication_review(intent, now)
        return Result("review_required", "related or duplicate issue found; stopped for review")
    if not complete:
        return Result("pending", "issue discovery incomplete; rerun to reconcile (no create attempted)")
    try:
        label_id = github.verify_target(target, label)
    except ContractError:
        agg.mark_publication_review(intent, now)
        return Result("review_required", "the private repository or authenticated publisher changed")
    except GitHubError:
        return Result("pending", "could not verify the private repository, label and authenticated publisher")
    if reconcile_only and intent["state"] == "published" and exact != {intent["issue_number"]}:
        agg.mark_publication_review(intent, now)
        return Result("review_required", "restored publication differs from the complete issue inventory")
    if exact:
        number = exact.pop()
        if not agg.update_publication(intent, now, state="published", issue_number=number):
            return _concurrent_result(agg, repo, key, now, number)
        return Result("published", f"reconciled with existing issue #{number}", number)
    if reconcile_only or intent["create_attempts"] > 0:
        return Result("unknown", "a previous create has an unknown outcome and no issue is visible yet; "
                                 "not creating again, rerun later to reconcile")

    # Only the worker that durably claims this revision may send the request.
    if not agg.update_publication(intent, now, state="creating", create_attempts=1):
        return _concurrent_result(agg, repo, key, now)
    claim = {**intent, "revision": intent["revision"] + 1, "state": "creating", "create_attempts": 1}
    outcome, issue = github.create_issue(target.repository_id, title, body, label_id)
    if outcome == "created":
        view = _issue_view(issue, target)
        if view is None or view["title"] != title or _normalize(view["body"]) != _normalize(body):
            agg.mark_publication_review(claim, now)
            return Result("review_required", "created issue does not match the frozen report")
        if not agg.update_publication(claim, now, state="published", issue_number=view["number"]):
            return _concurrent_result(agg, repo, key, now, view["number"])
        return Result("published", f"created issue #{view['number']}", view["number"])
    if outcome == "rejected":
        if not agg.update_publication(claim, now, create_attempts=0):
            return _concurrent_result(agg, repo, key, now)
        return Result("rejected", "GitHub refused the create request; nothing was created")
    if not agg.update_publication(claim, now, state="unknown"):
        return _concurrent_result(agg, repo, key, now)
    return Result("unknown", "create outcome unknown; rerun later to reconcile instead of creating again")
