"""Submit one rendered checked bench job to the local queue and wait for it."""
import json
import subprocess
import sys
import time
from pathlib import Path

W = Path(r"D:\OpenRC\scratch\home-switch-s5s8")
PY = r"D:\OpenRC\tools\python312\tools\python.exe"
CTL = r"D:\OpenRC\scratch\home-switch-s5s8\base\tools\testqueue\testctl.py"


def ctl(*args, timeout=900, arm="base"):
    client = str(W / arm / "tools" / "testqueue" / "testctl.py")
    done = subprocess.run([PY, client, *args], capture_output=True, text=True, timeout=timeout)
    return done.returncode, done.stdout.strip(), done.stderr.strip()


def main():
    command = sys.argv[1]
    if command == "snapshot":
        name, imports = sys.argv[2], len(sys.argv) > 3 and sys.argv[3] == "imports"
        args = ["snapshot", "--source", str(W / sys.argv[4]), "--out", str(W / name)]
        began = time.time()
        code, out, err = ctl(*(args + (["--imports"] if imports else [])), timeout=1800)
        print("snapshot", name, "rc", code, "%.0fs" % (time.time() - began), out[-300:], err[-600:])
        return code
    if command == "submit":
        snap, script, timeout = sys.argv[2], sys.argv[3], int(sys.argv[4])
        options = {"script": "res://tests/%s.gd" % script, "headless": False, "workload": "performance",
                   "timeout": timeout, "require": ["BENCH DONE"]}
        code, out, err = ctl("submit", "--preset", "checked", "--owner", "home-switch-s5s8-20261216",
                             "--snapshot", str(W / snap), "--options", json.dumps(options),
                             arm="cand" if "cand" in snap else "base")
        print("submit rc", code, err[-400:])
        if code:
            print(out[-800:])
            return code
        ticket = json.loads(out)
        (W / ("handle-%s-%s.json" % (snap, script))).write_text(out, encoding="utf-8")
        print("job", ticket["job"])
        return 0
    if command in ("status", "wait", "result"):
        job = sys.argv[2]
        extra = ["--timeout", sys.argv[3]] if command == "wait" else ["--json"]
        code, out, err = ctl(command, job, *extra, timeout=int(sys.argv[3]) + 60 if command == "wait" else 120)
        if command == "result":
            try:
                data = json.loads(out)
                slim = {k: data.get(k) for k in ("state", "reason", "reason_code", "exit_code", "started_at", "finished_at")}
                verdict = data.get("verdict") or {}
                checked = verdict.get("checked") or {}
                slim["verdict"] = {k: verdict.get(k) for k in ("ok", "complete")}
                slim["checked"] = {k: checked.get(k) for k in ("ok", "complete", "exit_code", "counts", "missing_text", "elapsed_seconds", "log")}
                slim["import"] = (verdict.get("import_verdict") or {}).get("ok")
                print(json.dumps(slim, indent=1)[:3000])
            except Exception as error:
                print("unparsed", error, out[-1500:])
        else:
            print(command, "rc", code, out[-1200:], err[-400:])
        return code
    return 2


if __name__ == "__main__":
    sys.exit(main())
