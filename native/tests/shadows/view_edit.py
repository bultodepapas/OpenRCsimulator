"""Join pause-only camera and sun edits to accepted flight and wreck keys."""
import subprocess
import sys

from flight import require
from replay_trace import identity, replay
from window_pair import offscreen


def trace(program, commands):
    result = subprocess.run([program, "--final-east", "--articulated", "--incidents", "--replay-view"],
                            input=commands, text=True, capture_output=True, check=True, timeout=15)
    rows = result.stdout.splitlines()
    require(replay(program, identity(program), result.stderr, rows) == rows, "view replay diverged")
    require(all(len(row)+1 <= 512 for row in rows), "oversized publication")
    return rows, result.stderr.splitlines()


def scenarios(program):
    script = ("C1 redraw high\nC2 pause\nC3 redraw wide\nC4 redraw wide\nC5 redraw high\n"
              "C6 redraw high\nC7 redraw wide-high\nC8 redraw\nC9 redraw\nB10 redraw high\n"
              "C11 redraw wide extra\nC12 save\nC13 redraw high\nC14 restore\nC15 redraw\n")
    intact, history = trace(program, script)
    require([int(row.split()[1]) for row in intact] == [0,3,4,5,6,7,8,9,13,14,15] and
            [row.split()[-1] for row in intact if row.startswith("STIKR2 ")] == list("wwhhbh") and
            all(row.split()[2:6] == ["1","1","1","0"] for row in intact[:9]) and
            all(row.split()[2:6] == ["1","2","2","0"] for row in intact[9:]), "wrong paused pose")
    outcomes = {int(row.split()[2]): row.split()[4] for row in history if row.startswith("STIKC1_ROW ")}
    require([outcomes[i] for i in (1,10,11)] == ["redraw_unavailable","redraw_unavailable","invalid"],
            "unpaused, blocked or malformed redraw accepted")
    require(any(row.startswith("STIKB1 ") for row in history), "missing pending-write replay")
    # Keep the impact and all 42 visual releases out of the viewer. The first
    # edited redraw must recover the full transfer at the held age by itself.
    crash = ("C1 step 0 -0.8 0 0.2\n"+"H\n"*281+"V\n"*84+
             "C2 pause\nC3 save\nC4 redraw high\nC5 redraw high\nC6 redraw\nC7 redraw wide\n"
             "C8 reset\nC9 restore\nC10 redraw wide-high\nC11 redraw high\nC12 redraw\n")
    full, log = trace(program, crash)
    control, baseline = trace(program, crash.replace("redraw wide-high","redraw").replace(
        "redraw high","redraw").replace("redraw wide","redraw"))
    physical = lambda lines: [s for s in lines if s.startswith(("STIKSTATE1 ", "STIKE1"))]
    require(physical(log) == physical(baseline) and len(full)==len(control), "changed flight or damage")
    wreck = [full[0], *full[-9:]]
    require([s.split()[6] for s in wreck[1:]] ==
            ["s42:h","s42:h","s42","s42:w","reset","r42","r42:b","r42:h","r42"], "wrong release age")
    for edited, plain in zip(full, control):
        fields = edited.split()
        fields[6] = fields[6].split(":")[0]
        require(fields == plain.split(), "view changed an endpoint")
    return intact, wreck


def cpu(reader, asset, intact, wreck):
    def run(mode, rows):
        return subprocess.run([reader, asset, mode], input="\n".join(rows)+"\n", text=True,
                              capture_output=True, check=True, timeout=20).stdout
    report = run("--view-edits", intact)
    require(report.count("view_edit=wide-high")==1 and report.count("view_edit=high")==2,
            "lost or stale completion")
    invalid = [wreck[2].replace("s42:h",bad) for bad in ("s42:","s42:x","s42:ww","s41:h","s961:h")]
    # The mesh-only reader takes one initial installation, then wrecks only.
    # Independently join the restored branch without receiving its reset.
    checked = run("--mesh-floor", wreck[:2]+["reject "+row for row in invalid]+wreck[2:5])
    checked += run("--mesh-floor", [wreck[0], *wreck[6:]])
    require(checked.count("visual_frame=42")==8 and checked.count("view_edit=")==5, "lost wreck edit")


def device(host, asset, api, intact, wreck):
    def pair(mode, rows, reuse):
        frames = [s+"\n" for s in rows]
        checked = offscreen(host, asset, mode, frames, False, api)
        direct = offscreen(host, asset, mode, frames, True, api, reuse)
        require(checked == direct, "stale map on direct redraw")
        return direct

    for mode in ("flight", "flight-off", "flight-low-north", "flight-station-north"):
        colors = pair(mode, intact, [i in (3,5,8,11) for i in range(1,12)])
        require(len(set(colors))==4 and colors[0]==colors[6]==colors[7]==colors[9]==colors[10]
                and colors[1]==colors[2] and colors[3]==colors[4]==colors[8], "wrong paused view")
    for mode in ("flight-low-mesh-north", "flight-station-north"):
        colors = pair(mode, wreck, [i==3 for i in range(1,11)])
        require(len(set(colors))==5 and colors[0]==colors[5] and colors[1]==colors[2]==colors[8]
                and colors[3]==colors[6]==colors[9], "wrong wreck view or restore")


if __name__ == "__main__":
    producer, target, source, *api = sys.argv[1:]
    cases = scenarios(producer)
    if api:
        device(target, source, api[0], *cases)
    else:
        cpu(target, source, *cases)
    print("PASS paused camera and sun, replay, skipped impact, held and restored wreck")
