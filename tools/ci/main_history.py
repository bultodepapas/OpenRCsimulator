"""Read-only annotation of recent main push outcomes, never an admission input."""
from datetime import datetime, timezone
import json
import os
import subprocess


def api(path):
    result = subprocess.run(["gh", "api", f"repos/{os.environ['GITHUB_REPOSITORY']}/actions/{path}"],
                            check=True, capture_output=True, timeout=10)
    return json.loads(result.stdout)


def latest_full(runs, jobs):
    required = {"CI required", "Godot visual captures", "Godot app (integration 0)",
                "Release builds (Windows, Linux, macOS)", "NK-4 Windows package qualification"}
    failure = None
    probes = 0
    for run in sorted(runs, key=lambda r: r["run_number"], reverse=True):
        if run["conclusion"] == "failure" and failure is None:
            failure = run
        if run["conclusion"] != "success":
            continue
        if probes >= 5:
            break
        probes += 1
        if required <= {j["name"] for j in jobs(run["id"]) if j["conclusion"] == "success"}:
            return run, failure
    return None, failure


def main():
    run_id = int(os.environ["GITHUB_RUN_ID"])
    runs = api("workflows/ci.yml/runs?branch=main&event=push&per_page=100")["workflow_runs"]
    current = next((r for r in runs if r["id"] == run_id), None)
    if current:
        start = datetime.fromisoformat(current["created_at"].replace("Z", "+00:00"))
        now = datetime.now(timezone.utc)
        print(f"Seconds since push run creation at this step: {(now - start).total_seconds():.0f}")
        for job in api(f"runs/{run_id}/jobs?per_page=100")["jobs"]:
            if job["name"] == "ci-fixtures" and job["started_at"]:
                runner = datetime.fromisoformat(job["started_at"].replace("Z", "+00:00"))
                print(f"Seconds since fixture runner start: {(now - runner).total_seconds():.0f}")
    green, failure = latest_full([r for r in runs if r["id"] != run_id],
                                 lambda rid: api(f"runs/{rid}/jobs?per_page=100")["jobs"])
    for label, run in (("Latest confirmed full main success", green), ("Newer main failure", failure)):
        detail = f"[{run['head_sha'][:12]}]({run['html_url']})" if run else "none confirmed in sample"
        print(f"- {label} — {detail}")


if __name__ == "__main__":
    main()
