"""Replay Godot-observed Stik contacts through the age-zero wreck consumer."""
import base64
from pathlib import Path
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

from flight import require
from impact import checked
from incident_session import main as connected
from replay_trace import history, identity, regenerate
from window_pair import metal, render


# compare_impact.gd on the sealed pairs: profile, tick, packed code, strike,
# north, east, scheduled and directly released group masks (bit zero is core).
cases = (
    ("runway",801,27221,0,34.76616909980831,-.6202178892217675,262142,8),
    ("soft",801,289369,0,34.76620931416382,-.620211616515029,262142,16),
    ("final-east",419,158040,415,15.455569099746599,-121.82229622162906,0,0),
    ("final-west",419,158040,415,14.941708035353427,121.77425258109517,0,0),
    ("runway",2091,2369,0,132.5386627154651,46.038013632948385,0,0),
    ("soft",2092,348,2088,133.18123718982983,45.742276554783565,256,256),
    ("final-east",838,92,829,16.342945738088808,-97.94170652328259,0,0),
)


def source(program, case):
    profile,tick,code,strike,north,east,scheduled,released = case
    step = "step 0 -0.29 0 0.2"
    if tick>2000:
        step = "step 0 -0.05 0 0"
    elif tick==838:
        step = "step 0 -0.09 0 0.2"
    commands = [step]*tick+["save","pause","redraw","reset","restore","redraw","reset"]
    request = "".join(f"{i} {cmd}\n" for i,cmd in enumerate(commands,1))

    def run(policy):
        result = subprocess.run([program,"--"+profile,policy,"--incidents","--view"],
                                input=request,capture_output=True,text=True,timeout=25,check=True)
        rows = result.stdout.splitlines()
        return history(result.stderr), [rows[0],*rows[-6:]]

    original, control = run("--impact")
    trace, rows = run("--breakup")
    require([s.replace("axes-breakup","axes-impact") for s in trace]==original,
            "breakup changed incident, decision or committed state")
    actual, replay, _ = regenerate(program,identity(program),trace)
    require(actual==trace and [s for s in replay if s.startswith("STIKD")]==[rows[1],rows[4]],
            "breakup could not be replayed")
    for i in (1,4):
        hit, old = rows[i].split(), control[i].split()
        require(len(rows[i])+1<=512 and len(hit)==10 and hit[0]==old[0].replace("X","D") and
                hit[1:7]==old[1:7] and hit[5]==str(tick) and hit[7:9]==[str(code if i==1 else code-64),f"{strike:x}"]
                and hit[9].startswith("@"), "incorrect classification, strike or restore cursor")
        payload = base64.b64decode(hit[9][1:],validate=True)
        require(payload[:-16]==base64.b64decode(old[11][1:],validate=True), "changed endpoint")
        if tick==838:
            require(.12<struct.unpack_from(">d",payload,22*8)[0]<.1204, "lost Club travel boundary")
        n,e = struct.unpack(">2d",payload[-16:])
        require(abs(n-north)<1e-10 and abs(e-east)<1e-10, "different contact location")
    expected = (f"severity=C{(code>>7)&7} crossing={((code>>10)&31)-1} "
                f"scheduled={scheduled} released={released}")
    return rows,control,expected


def cpu(program, reader, asset):
    for case in cases:
        rows,_,expected = source(program,case)
        hit = rows[1].split()
        bad = []
        for index,value in ((7,str(int(hit[7])|1<<20)),(7,str(int(hit[7])^1<<15)),(8,"00")):
            fields = hit.copy()
            fields[index] = value
            bad.append(" ".join(fields))
        raw = base64.b64decode(hit[9][1:])
        hit[9] = "@"+base64.b64encode(raw[:-16]+struct.pack(">2d",100.,100.)).decode()
        bad.append(" ".join(hit))
        wire = "\n".join([rows[0],*bad,*rows[1:]])+"\n"
        result = subprocess.run([reader,asset,"--breakup"],input=wire,text=True,
                                capture_output=True,timeout=25,check=True)
        require(result.stdout.count(expected)==4, "wrong transfer or restored groups")
        print("PASS",case[:2],expected)


def device_test(program, host, asset, device, option):
    connected(program,host,asset,device,option,policy="--breakup")
    for case in (cases[0],cases[3],cases[5]):
        rows,control,expected = source(program,case)
        # East lighting hides the strut in the gear-limit and west cases.
        axis = "" if case==cases[0] else "-north"
        checked(host,asset,device,"\n".join(rows)+"\n",axis,1 if case[3] else 3,expected)
        if case!=cases[0] or (device!="metal" and sys.platform!="linux"):
            continue

        def draw(records,direct):
            frames = [row+"\n" for row in records]
            if device=="metal":
                return metal(host,asset,"flight",frames,direct)
            with TemporaryDirectory() as scratch:
                return render(Path(scratch),host,asset,"flight",frames,["--present"] if direct else [])

        pixels = draw(rows,False)
        require(pixels==draw(rows,True) and pixels[0]==pixels[3]==pixels[6] and
                pixels[1]==pixels[2]==pixels[4]==pixels[5]!=pixels[0], "impact, hold or reset changed")
        baseline = draw(control[:2],True)
        require(baseline[0]==pixels[0] and baseline[1]!=pixels[1], "prepared wreck invisible")


if __name__=="__main__":
    if len(sys.argv)==4:
        cpu(*sys.argv[1:])
    else:
        device_test(*sys.argv[1:])
