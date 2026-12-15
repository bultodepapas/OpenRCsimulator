"""VQ-04b-S11. Compare two live incident histories independently of delivery cadence."""
from hashlib import sha256
import re
import sys

from flight import require
from incident_session import main as session
from replay_trace import history, identity


def interval(log):
    """Use the first and last flying tick endpoints. Omit launch, pauses and the reset."""
    timeline = [line.split() for line in log.splitlines() if line.startswith(("endpoint_ns ","input_ns "))]
    require(all(len(row)==8 and 0<int(row[6])<=int(row[7]) for row in timeline) and
            all(int(a[7])<=int(b[7]) for a,b in zip(timeline,timeline[1:])), "invalid session clock")
    inputs = [row[1:6] for row in timeline if row[0]=="input_ns"]
    expected = [["1","1","1","0"]]*6+[["1","1","421","419"]]*4+[["1","2","422","0"]]*2
    require(inputs==[[str(i),*key] for i,key in enumerate(expected,1)], "changed input interval")
    active = [row for row in timeline if row[0]=="endpoint_ns" and row[1]=="6"]
    # The same-tick propeller strike adds an operation without adding a physics tick.
    ticks = [*range(1,416),*range(415,420)]
    require(len(active)==len(ticks) and all(row[2:6]==["1","1",str(i),str(tick)]
            for i,(row,tick) in enumerate(zip(active,ticks),2)), "changed active tick interval")
    elapsed = int(active[-1][7])-int(active[0][7])
    require(elapsed>0,"empty active interval")
    return elapsed


def run(producer, host, asset, device, option, flight):
    log,publications,forwarded,text = session(producer,host,asset,device,option,policy="--impact",flight=flight)
    targets = re.findall(r"^(device=.+) mode=(\S+) ((?:screen|target)=\d+x\d+(?: window=\d+)? depth=D32F)",text,re.M)
    require(len(targets)==1 and targets[0][1]==flight,"wrong flight target")
    rendered = [row for row in text.splitlines() if row.startswith("rendered=")]
    # Wall time and intermediate pipe drops are outcomes. Compare every regenerated
    # pose as well as the smaller set actually forwarded in this scripted test.
    elapsed = interval(log)
    print(f"{flight} ticks=1..419 elapsed_ns={elapsed} sim_wall={418e9/(240*elapsed):.6f}")
    return dict(target=[targets[0][0],targets[0][2]],history=history(log),
                publications=publications,forwarded=forwarded,rendered=rendered)


def compare(a,b):
    for channel in a:
        left,right = a[channel],b[channel]
        require(len(left)==len(right),f"changed {channel} count")
        for i,(x,y) in enumerate(zip(left,right),1):
            require(x==y,f"changed {channel} row {i}")


def main(producer, host, asset, device, option):
    inputs = (producer,host,asset)
    before = tuple(map(identity,inputs))
    off = run(*inputs,device,option,"flight-off-north")
    require(before==tuple(map(identity,inputs)),"changed input between sessions")
    hard = run(*inputs,device,option,"flight-north")
    require(before==tuple(map(identity,inputs)),"changed input during session")
    compare(off,hard)
    for key,rows in off.items():
        print(key,len(rows),sha256("\n".join(rows).encode()).hexdigest())
        altered = rows.copy()
        altered[-1] += "!"
        try:
            compare(off,{**hard,key:altered})
        except ValueError as error:
            require(str(error)==f"changed {key} row {len(rows)}","unrelated mismatch")
        else:
            raise ValueError(f"accepted a different {key}")
    print("PASS matched Off and hard through impact, pause, restore and reset")


if __name__=="__main__":
    main(*sys.argv[1:])
