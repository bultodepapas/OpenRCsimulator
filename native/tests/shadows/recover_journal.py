"""Verify a synchronized prefix. This never supplies a successful flight footer."""
from pathlib import Path
import sys

from flight import require
from replay_trace import history, match_publications, regenerate


def recover(program, digest, data, report=None, *, observed_through_seal=None, publications=None):
    """Optionally require receipt through the last publication in the sealed prefix."""
    # Ignore an unterminated line and any unsealed tail. Never skip a damaged
    # batch in the middle to resume at a later synchronization marker.
    complete = data.split(b"\n")[:-1]
    require(complete and complete[0].startswith(b"STIKJ2 "), "missing journal header")
    binding = "STIKBUILD1 "+complete[0][len(b"STIKJ2 "):].decode("ascii")
    header = binding.split()
    require(len(header)==8, "invalid journal header")
    profile, installation, kind = header[4:7]
    count = end = decisions = 0
    for index,line in enumerate(complete[1:],1):
        if line.startswith(b"STIKC1_ROW "):
            decisions += 1
        if line.startswith(b"STIKJ2_SYNC "):
            require(decisions>count and line==f"STIKJ2_SYNC {decisions}".encode() and
                    complete[index-1].startswith(b"STIKC1_ROW ") and
                    complete[index-1].split()[3:4] in ([b"command"],[b"held"],[b"visual"],[b"initialize"]),
                    "invalid journal boundary")
            end, count = index, decisions
    require(end, "no synchronized decisions")
    prefix = [line.decode("ascii") for line in complete[1:end] if not line.startswith(b"STIKJ2_SYNC ")]
    require(not any(line.startswith("STIKJ") for line in prefix), "unexpected journal header or seal")
    regenerated, poses, rows = regenerate(program,digest,[
        binding, f"STIKC1 {profile} {installation} {kind} {count}", *prefix])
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
    if observed_through_seal is not None:
        match_publications(poses,rows,observed_through_seal)
    if publications is not None:
        publications.extend(poses)
    return count, int(rows[-1][8]), len(data)-sum(len(line)+1 for line in complete[:end+1])


if __name__=="__main__":
    program, digest, path = sys.argv[1:]
    count, operation, tail = recover(program,digest,Path(path).read_bytes())
    print(f"PREFIX ONLY: {count} decisions through operation {operation}, {tail} unsealed bytes")
