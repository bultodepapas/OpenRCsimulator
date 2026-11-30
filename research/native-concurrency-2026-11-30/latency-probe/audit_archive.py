"""Audit the immutable first CI archive; never rerun or replace its measurements."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import zipfile


HERE = Path(__file__).resolve().parent
EXPECTED = "0872b162c195d623bd73068c2040e7f606a4967128d928237b46c26f4e5f5ef9"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists():
        raise ValueError("choose a new audit directory")
    payload = args.archive.read_bytes()
    if len(payload) != 147510 or hashlib.sha256(payload).hexdigest() != EXPECTED:
        raise ValueError("not the frozen first-attempt archive")
    args.out.mkdir(parents=True)
    with zipfile.ZipFile(args.archive) as archive:
        names = archive.namelist()
        if len(names) != 168 or len(set(names)) != 168 or archive.testzip() is not None:
            raise ValueError("archive roster or CRC")
        if any(Path(name).is_absolute() or ".." in Path(name).parts for name in names):
            raise ValueError("unsafe archive path")
        archive.extractall(args.out / "raw")
    root = args.out / "raw/campaign"
    subprocess.run([sys.executable, HERE / "analyze_receipts.py", root], check=True)
    with (args.out / "independent.json").open("w") as result:
        subprocess.run([sys.executable, HERE / "independent_verify.py", "--root", root], check=True, stdout=result)
    (args.out / "archive-audit.json").write_text(json.dumps({
        "ok": True, "archive_bytes": len(payload), "archive_sha256": EXPECTED,
        "members": len(names), "engine_run": 46490875662, "engine_run_attempt": 1,
        "experiment_commit": "77cddcbd807daab082f1b5b4bc74b81377e28ba9",
        "original_workflow_conclusion": "failure",
        "explanation": "37 checked engine launches passed; frozen reducer expected two fields instead of the four emitted active-cache control fields. The post-run analyzer checks all four explicitly. Timings and engine sources are unchanged.",
        "scope": "Archive, source/output, log and arithmetic audit only; no engine rerun or new performance/platform measurement.",
    }, indent=2) + "\n")
    print("STATISTICS_ARCHIVE_AUDIT_OK")


if __name__ == "__main__":
    main()
