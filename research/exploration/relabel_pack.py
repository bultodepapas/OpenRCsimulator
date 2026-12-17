"""MGS-17: bring an exported airframe pack's labels and covering filing up to date without the master (pure Python).

    python3 research/exploration/relabel_pack.py <pack.json> [--check]

Labels come from glossary.pack_labels (as the exporter writes them); the wing's covering film (Ala_fija_Der/Izq,
also under the biplane's "BIP · " prefix) is filed as covering, as export_airframe_pack.WING_FILM does. Run
relayout_pack.py afterwards: a film no longer hosts small parts. --check exits 1 if anything would change.
"""

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from glossary import pack_labels  # noqa: E402

WING_FILM = re.compile(r"(^|· )Ala_fija_(Der|Izq)$")  # export_airframe_pack.WING_FILM


def main():
    args = sys.argv[1:]
    path = Path(args[0])
    pack = json.loads(path.read_text(encoding="utf-8"))
    before = [(p["label"], p["system"]) for p in pack["parts"]]
    for row in pack["parts"]:
        if WING_FILM.search(row["source_name"]):
            row["system"] = "covering"
    pack_labels(pack["parts"])
    after = [(p["label"], p["system"]) for p in pack["parts"]]
    changed = sum(1 for a, b in zip(before, after) if a != b)
    labels = [p["label"] for p in pack["parts"]]
    if len(labels) != len(set(labels)):
        raise SystemExit("duplicate labels after relabelling")
    print("RELABEL %s: %d of %d parts changed" % (path.name, changed, len(after)))
    if "--check" in args:
        sys.exit(1 if changed else 0)
    path.write_text(json.dumps(pack, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
