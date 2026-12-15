"""Exercise real, unlocked Metal drawables after a six-second idle."""
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

from flight import direct_draws, require


def check(text, expected):
    print(text)
    require("Metal API Validation Enabled" in text and "window=1" in text and
            "PASS 5 submissions, Metal presentation callbacks verified" in text and
            not re.search("FAIL |Metal Validation|MTLDebug", text), "incomplete window run")
    direct_draws(text.splitlines(), [False, False, True, False, False], ground=True)
    frames = [tuple(map(int, row)) for row in re.findall(
        r"^rendered=\d+ input=(\d+) run=(\d+) branch=(\d+) operation=(\d+) tick=(\d+)", text, re.M)]
    require(frames == expected, "a retry changed the accepted flight")
    times = presentation_times(text,5)
    require(times[1]-times[0]>5.9 and times[3]-times[2]>5.9, "missing idle interval")


def presentation_times(text, count):
    """Require ordered display feedback for every submission, including retries."""
    pixels = re.search(r"screen_backing=(\d+x\d+) internal=(\d+x\d+)",text)
    startup = [dict(field.split("=") for field in line.split()) for line in text.splitlines()
               if line.startswith("startup=")]
    require(pixels and f"target={pixels[2]} window=1" in text and 1<=len(startup)<=3 and
            f"PASS {count} submissions, Metal presentation callbacks verified" in text,
            "missing display geometry or callbacks")
    for index,row in enumerate(startup):
        shown = float(row["host_seconds"])
        require(int(row["startup"])==index and row["drawable_px"]==pixels[2] and
                (not index or int(row["drawable"])>int(startup[index-1]["drawable"])) and
                math.isfinite(shown) and (shown>0 if index==len(startup)-1 else shown==0),
                "invalid startup feedback")
    first = float(startup[-1]["host_seconds"])
    times = []
    last = int(startup[-1]["drawable"])
    retries = 0
    discarded = 0
    for line in text.splitlines():
        if not line.startswith(("presented=", "unpresented=")):
            continue
        fields = dict(word.split("=") for word in line.split())
        drawable = int(fields["drawable"])
        shown = float(fields["host_seconds"])
        require(drawable>last and math.isfinite(shown), "invalid drawable")
        last = drawable
        if "unpresented" in fields:
            discarded += 1
            retries += 1
            require(int(fields["unpresented"])==len(times)+1 and shown==0 and retries<=6,
                    "invalid discarded attempt")
        else:
            require(int(fields["presented"])==len(times)+1 and shown>0 and
                    shown>(times[-1] if times else first), "missing display observation")
            times.append(shown)
            retries = 0
    require(len(times)==count and not retries, "incomplete presentation history")
    print(f"discarded={discarded}", "retry path observed" if discarded else "retry coverage inconclusive")
    return times


def main(producer, host, asset):
    commands = "1 step 0 0 0 0.2\n2 pause\n3 redraw\n4 reset\n5 step 0 0 0 0.2\n"
    rows = subprocess.check_output([producer,"--final-east","--view"], input=commands,
                                   text=True, timeout=10).splitlines(True)
    expected = [(0,1,1,1,0),(1,1,1,2,1),(3,1,1,2,1),(4,2,1,3,0),(5,2,1,4,1)]
    require([tuple(map(int, row.split()[1:6])) for row in rows]==expected, "wrong source trace")
    with tempfile.TemporaryDirectory() as root:
        log = Path(root)/"frames.log"
        with log.open("w") as output, subprocess.Popen(
                [host,asset,"flight-low-north","--resume-window"], stdin=subprocess.PIPE,
                stdout=output, stderr=subprocess.STDOUT, env=dict(os.environ, MTL_DEBUG_LAYER="1"),
                text=True) as child:
            try:
                for i, row in enumerate(rows,1):
                    child.stdin.write(row)
                    child.stdin.flush()
                    limit = time.monotonic()+12
                    while not re.search(f"^presented={i} ",log.read_text(),re.M):
                        require(child.poll() is None and time.monotonic()<limit, log.read_text())
                        time.sleep(.03)
                    if i in (1,3):
                        time.sleep(6)
                child.stdin.close()
                require(child.wait(timeout=5)==0, log.read_text())
            finally:
                if child.poll() is None:
                    child.kill()
        check(log.read_text(), expected)


if __name__=="__main__":
    main(*sys.argv[1:])
