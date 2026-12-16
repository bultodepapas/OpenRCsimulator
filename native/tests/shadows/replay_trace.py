"""Replay a completed clocked Stik audit with the original standalone producer."""
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import sys

from flight import require
from weather import DIGEST as FINAL_WEATHER


def identity(program):
    return sha256(Path(program).read_bytes()).hexdigest()


def history(text):
    return [line for line in text.splitlines() if line.startswith(("STIKBUILD","STIKE1","STIKC1","STIKSTATE1","STIKB1","STIKF1"))]


def regenerate(program, digest, lines):
    """Feed only command bytes, held attempts and visual slots. Never inject a state or incident."""
    program = Path(program).resolve(strict=True)
    require(identity(program)==digest, "producer identity changed")
    bindings = [line for line in lines if line.startswith("STIKBUILD")]
    require(len(bindings)==1 and lines[0]==bindings[0], "missing, duplicated or misplaced producer identity")
    headers = [line.split() for line in lines if line.startswith("STIKC1 ")]
    require(len(headers)==1 and len(headers[0])==5, "missing or duplicated command header")
    _, profile, installation, kind, count = headers[0]
    require(installation=="1" and re.fullmatch("(axes|keys)(-impact|-breakup|-crossing|-articulated)?",kind) and
            1<=int(count)<=(65536 if profile=="--club" else 8192),
            "invalid replay installation, control or count")
    require(profile in ("--runway","--runway-east","--runway-west","--soft","--soft-east",
                        "--soft-west","--club","--final-east","--final-west"), "unknown installation")
    weather = FINAL_WEATHER if profile.startswith("--final-") else "-"
    require(bindings[0]==f"STIKBUILD1 {digest} nk-stage-rk4 standalone-cpp {profile} {installation} {kind} {weather}",
            "recorded producer identity or configuration changed")
    commands = bytearray()
    pending = {line for line in lines if line.startswith("STIKB1 ")}
    rows = [line.split() for line in lines if line.startswith("STIKC1_ROW ")]
    require(len(rows)==int(count), "incomplete command history")
    for ordinal,row in enumerate(rows,1):
        require(len(row)==13 and int(row[1])==ordinal, "missing or reordered result")
        if row[3]=="command":
            payload = b"" if row[-1]=="-" else bytes.fromhex(row[-1])
            require(len(payload)<=256 and b"\n" not in payload, "invalid command boundary")
            prefix = b"B" if f"STIKB1 {ordinal}" in pending else b"C"
            commands.extend(prefix+payload+b"\n")
        elif row[3]=="visual":
            require(kind.endswith(("-breakup","-crossing","-articulated")) and row[4] in ("wait","present") and row[-1]=="-", "invalid visual update")
            commands.extend(b"V\n")
        elif row[3]=="held":
            commands.extend(b"H\n")
        else:
            require(row[3] in ("initialize","strike"), "unknown decision source")
    states = [line.split() for line in lines if line.startswith("STIKSTATE1 ")]
    commits = [r for r in rows if r[4]=="commit"]
    require(states and len(states)==len(commits), "incomplete solver history")
    for op,(state,commit) in enumerate(zip(states,commits),1):
        require(len(state)==8 and state[1:3]==commit[8:10] and state[1]==str(op) and
                re.fullmatch("[0-9a-f]{896}",state[-1]), "invalid solver snapshot")
    args = [program,profile]
    if kind.startswith("keys"):
        args.append("--keyboard")
    if "-" in kind:
        args.append("--"+kind.split("-")[1])
    result = subprocess.run([*args,"--incidents","--replay-view"], input=commands,
                            capture_output=True, timeout=30)
    require(result.returncode==0, "replay producer rejected the input")
    regenerated = history(result.stderr.decode("ascii"))
    require(regenerated and regenerated[0]==bindings[0], "replay producer identity changed")
    return regenerated, result.stdout.decode("ascii").splitlines(), rows


def replay(program, digest, trace, observed):
    lines = history(trace)
    regenerated, poses, rows = regenerate(program,digest,lines)
    for original,actual in zip(lines,regenerated):
        if original.startswith("STIKSTATE1 ") and original!=actual:
            raise ValueError(f"different solver state at operation {original.split()[1]}")
    require(regenerated==lines, "different decision or incident history")
    match_publications(poses,rows,observed)
    return poses


def match_publications(poses, rows, observed):
    """Check the complete publication schedule and an ordered sample through its last pose."""
    published = [r for r in rows if r[4] in ("commit","redraw","present")]
    require(len(poses)==len(published) and all(pose.split()[1:6]==r[2:3]+r[6:10]
            for pose,r in zip(poses,published)), "unexpected replay publication")
    # Output can coalesce, but every actually received record must survive
    # as an ordered byte-for-byte match, including the final drained endpoint.
    require(observed and observed[0]==poses[0] and observed[-1]==poses[-1], "missing session boundary")
    available = iter(poses)
    for pose in observed:
        require(pose in available, "lost, reordered or changed observed pose")


if __name__=="__main__":
    program, digest, trace, wire = sys.argv[1:]
    data = Path(wire).read_bytes()
    require(data.endswith(b"\n"), "truncated live output")
    observed = data.decode("ascii").splitlines()
    poses = replay(program,digest,Path(trace).read_text(encoding="ascii"),observed)
    print(f"PASS regenerated {len(poses)} publications, matched {len(observed)} observed records")
