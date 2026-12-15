"""Verify a synchronized prefix. This never supplies a successful flight footer."""
from pathlib import Path
import sys

from flight import require
from replay_trace import history, regenerate


def recover(program, digest, data, report=None):
    # Ignore an unterminated line and any unsealed tail. Never skip a damaged
    # batch in the middle to resume at a later synchronization marker.
    complete = data.split(b"\n")[:-1]
    require(complete and complete[0].startswith(b"STIKJ1 "), "missing journal header")
    header = complete[0].decode("ascii").split()
    require(len(header)==4, "invalid journal header")
    count = end = decisions = 0
    for index,line in enumerate(complete[1:],1):
        if line.startswith(b"STIKC1_ROW "):
            decisions += 1
        if line.startswith(b"STIKJ1_SYNC "):
            require(decisions>count and line==f"STIKJ1_SYNC {decisions}".encode() and
                    complete[index-1].startswith(b"STIKC1_ROW ") and
                    complete[index-1].split()[3:4] in ([b"command"],[b"held"],[b"visual"],[b"initialize"]),
                    "invalid journal boundary")
            end, count = index, decisions
    require(end, "no synchronized decisions")
    prefix = [line.decode("ascii") for line in complete[1:end] if not line.startswith(b"STIKJ1_SYNC ")]
    regenerated, _, rows = regenerate(program,digest,[" ".join(["STIKC1",*header[1:],str(count)]),*prefix])
    if report is not None:
        require(history(report)==regenerated, "journal differs from completed session")

    # The exit report groups by stream. Compare the original interleaving,
    # including both removal ordinals and the separate same-tick strike.
    events = {}
    for line in regenerated:
        if line.startswith("STIKE1_ROW "):
            events.setdefault(line.split()[5],[]).append(line)
        if line.startswith("STIKF1 "):
            events.setdefault(line.split()[1],[]).append(line)
    states = iter(line for line in regenerated if line.startswith("STIKSTATE1 "))
    expected = []
    for line in regenerated:
        if line.startswith("STIKB1 "):
            expected.append(line)
        if line.startswith("STIKC1_ROW "):
            row = line.split()
            if row[4]=="commit":
                expected.extend(events.pop(row[8],[]))
                expected.append(next(states))
            expected.append(line)
    require(expected==prefix and not events and next(states,None) is None,
            "different recovered decision, incident or state")
    return count, int(rows[-1][8]), len(data)-sum(len(line)+1 for line in complete[:end+1])


if __name__=="__main__":
    program, digest, path = sys.argv[1:]
    count, operation, tail = recover(program,digest,Path(path).read_bytes())
    print(f"PREFIX ONLY: {count} decisions through operation {operation}, {tail} unsealed bytes")
