"""POSIX endpoint trace and synthetic display-clock controls."""
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryFile

from flight import require
from window_clock import join, now


def collect(program):
    # Send one command per slot. No physical controller or display.
    with TemporaryFile(mode="w+") as trace, subprocess.Popen(
            [program, "--soft", "--timed-view"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=trace, text=True) as owner:
        try:
            launch = owner.stdout.readline()
            sent = now()
            rows = [launch] + owner.communicate("1 step 0 0 0 .3\n2 pause\n3 redraw\n4 reset\n",
                                                 timeout=5)[0].splitlines()
            trace.seek(0)
            events = trace.read().splitlines()
            require(owner.returncode == 0, "timed stream failed")
        finally:
            if owner.poll() is None:
                owner.kill()
    require([line.split()[0] for line in rows] == ["STIKS1","STIKS1","STIKR1","STIKS1"],
            "wrong clocked display sequence")
    keys = [tuple(map(int, row.split()[1:6])) for row in rows]
    require(keys == [(0,1,1,1,0), (1,1,1,2,1), (3,1,1,2,1), (4,2,1,3,0)], "wrong timed poses")
    return events, keys, sent


def main():
    events, poses, sent = collect(Path(sys.argv[1]).resolve())
    require(len(events)==7 and int(events[-1].split()[-1]) <= now(), "wrong source clock")
    first = int(events[0].split()[-1])
    end = int(events[-1].split()[-1])
    # A synthetic offset keeps the presentation values small and well separated.
    offset = first-1_000_000_000
    times = [1.] + [(end-offset)/1e9+x for x in (.025,.5,.6)]
    bounds = [(offset,offset+1000)]*3
    require(first <= sent, "late initialization")
    # Use a synthetic submission time within the recorded launch-to-command gap.
    command = int(events[1].split()[-1])
    require(sent <= command and first+1000 <= command, "lost first command")
    sent = max(sent, first+1000)
    result = join(events,poses,times,bounds,sent)
    require(result["samples"]==1 and result["age_p95_ms"]==result["age_max_ms"] and
            abs(result["redraw_age_ms"]-result["age_max_ms"]-475)<.001,
            "redraw acquired a new endpoint")

    def reject(records=events, clocks=bounds, shown=times):
        try:
            join(records,poses,shown,clocks,sent)
        except (ValueError, KeyError):
            return
        raise ValueError("invalid clock join accepted")

    reject(records=events[:2]+events[3:])
    reject(records=events+[events[-1]])
    reject(records=events[:-1]+[events[-1].replace("endpoint_ns 4 2", "endpoint_ns 4 1")])
    reject(records=events[:1]+[events[1].rsplit(" ",1)[0]+" 1"]+events[2:])
    reject(clocks=bounds+[(offset+100001,offset+100002)])
    reject(clocks=[])
    reject(shown=[1.,1.]+times[2:])
    reject(shown=times[:-1])
    print("PASS endpoint time, held redraw, reset and rejected timing traces")


if __name__ == "__main__":
    main()
