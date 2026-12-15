"""Separate the displayed first-contact pose from the sealed impact endpoint."""
import base64
import hashlib
import math
import struct
import subprocess
import sys

from flight import require
from replay_trace import history, identity, replay


# Fractions and prepared core bounds checked against compare_impact.gd.
CASES = (
    ("runway",801,-.29,7,.1837827705431,39099,.04619128,1.34009671),
    ("soft",801,-.29,8,.1933476516833,165296,.08588794,1.34008408),
    ("final-east",281,-.8,9,.4632610816059,176002,.12946588,1.40318561),
    ("final-west",419,-.29,9,.3303192833008,176002,.13074309,1.06180727),
    ("final-east",838,-.09,9,1.,176002,.08784941,.68416506),
)


def installation(initial):
    return base64.b64encode(bytes.fromhex(initial.split()[7][1:])[112:136]).decode("ascii")


def tagged(fields,installation=""):
    header,_,run,branch,op,tick,action,code,strike,data,_ = fields
    key = " ".join((header[-1],run,branch,op,tick,action[0],code,str(int(strike,16)),installation+data[1:]))
    return " ".join([*fields[:-1],hashlib.sha256(key.encode("ascii")).hexdigest()[:8]])


def sample(program,case,articulated=False):
    profile,ticks,pitch,version,fraction,*_ = case
    script = (f"C1 step 0 {pitch} 0 0.2\n"+"H\n"*ticks+"V\n"*84+
              "C2 pause\nC3 save\nC4 redraw\nC5 reset\nC6 restore\nC7 redraw\n")

    def run(policy):
        return subprocess.run([program,"--"+profile,policy,"--incidents","--replay-view"],
                              input=script,capture_output=True,text=True,timeout=25,check=True)

    baseline = run("--breakup")
    mode = "articulated" if articulated else "crossing"
    test = run("--"+mode)
    wire = test.stdout.splitlines()
    require([s.replace("axes-"+mode,"axes-breakup") for s in history(test.stderr)]==history(baseline.stderr),
            "display choice changed the solver, incident or clock history")
    require(replay(program,identity(program),test.stderr,wire)==wire,"crossing replay diverged")
    packets = [s for s in wire if s.startswith(("STIKD","STIKV"))]
    controls = [s for s in baseline.stdout.splitlines() if s.startswith(("STIKD","STIKV"))]
    if articulated:
        version = "ABC"[version-7]
    require(len(packets)==len(controls)==46 and packets[0].startswith(f"STIKD{version} ") and
            all(s.startswith(f"STIKV{version} ") for s in packets[1:]), "missing crossing frames")
    for i,(packet,control) in enumerate(zip(packets,controls)):
        fields,old = packet.split(),control.split()
        require(len(packet)+1<=512 and packet==tagged(fields,installation(wire[0]) if articulated else "") and fields[1:9]==old[1:9],
                "unbound or changed classification")
        payload = base64.b64decode(fields[9][1:],validate=True)
        endpoint = base64.b64decode(old[9][1:],validate=True)
        if articulated:
            if i:
                require(payload==initial, "articulation changed during release, redraw or restore")
                continue
            initial = payload
            axes = struct.unpack(">6d",endpoint[56:104])+struct.unpack(">6d",endpoint[136:184])
            previous = wire[wire.index(packet)-1].split()
            phase = bytes.fromhex(previous[7][1:])[104:112]
            require(previous[6] in ("step","strike") and payload[168:176]==phase,
                    "propeller advanced on the stopping step")
            require(payload[:48]==struct.pack(">12f",*axes) and payload[48:104]==endpoint[:56] and
                    payload[176:]==endpoint[184:] and
                    abs(struct.unpack_from(">d",payload,160)[0]-fraction)<1e-10,
                    "lost moving parts, impact phase or contact state")
            continue
        require(payload[:56]==endpoint[:56] and payload[120:152]==endpoint[104:136] and
                payload[152:]==endpoint[160:], "detected pose, phase, gear or impact inputs changed")
        if i:
            expected = initial if i<44 else initial[:120]+bytes(8)+initial[128:]
            require(payload==expected, "stale display crossing or restored phase")
            continue
        initial = payload
        values = struct.unpack(">15d",payload[:120])
        require(abs(values[14]-fraction)<1e-10, "different crossing fraction")
        if fraction==1:
            require(values[:7]==values[7:14] and (int(fields[7])>>10)&31==0, "incorrect gear fallback")
        else:
            require(math.dist(values[:3],values[7:10])>.03 and values[3:7]!=values[10:14],
                    "lost substep displacement or rotation")
    return wire[0],packets


def check(program,reader,asset):
    for case in CASES:
        initial,frames = sample(program,case)
        def measure(lines):
            result = subprocess.run([reader,asset,"--contacts"],input="\n".join([initial,*lines])+"\n",
                                    text=True,capture_output=True,timeout=30,check=True)
            return [block.split("\n",1)[1] for block in result.stdout.split("verified=")[1:]]

        fields = frames[0].split()
        raw = base64.b64decode(fields[9][1:])
        def mutation(start,*values):
            data = bytearray(raw)
            struct.pack_into(">"+str(len(values))+"d",data,8*start,*values)
            return [*fields[:9],"@"+base64.b64encode(data).decode(),fields[-1]]

        invalid = [" ".join(mutation(10,1.,0.,0.,0.)),tagged(mutation(14,0.)),tagged(mutation(14,1.01)),
                   tagged(mutation(10,0.,0.,0.,0.)),tagged(mutation(9,-5.)),frames[0].replace(" 1 1 1 "," 1 2 1 ")]
        if case[4]==1:
            invalid.append(tagged(mutation(7,struct.unpack_from(">d",raw)[0]+.01)))
        measured = measure([*("reject "+row for row in invalid),*frames])
        # Widest identifiers on a fresh branch. A V restore may arrive
        # without the original impact. Keep the saved fraction and phase.
        if case[3] in (8,9):
            wide = frames[-1].split()
            wide[1:5] = [str(2**64-1)]*4
            tick = 86400*240 if case[3]==9 else 2**64-2
            wide[5] = str(tick)
            if case[3]==9:
                wide[8] = f"{tick-1:x}"
            restored = tagged(wide)
            require(len(restored)+1<=512 and measure(["reject "+restored.ljust(512),restored])==[measured[42]],
                    "wide restore lost its display frame")
        first = measured[0].splitlines()[0].split()
        require(int(first[1])==case[5] and abs(float(first[3])-case[6])<2e-6 and
                abs(float(first[6])-case[7])<2e-6, "wrong prepared core at the displayed pose")
        require(len(measured)==46 and measured[42:]==[measured[42]]*4 and
                measure([frames[42],frames[-1]])==[measured[42]]*2, "missed crossing or restored wreck diverged")
        print("PASS crossing",case[:2],"fraction",case[4])


def device_test(program,host,asset,device,option,articulated=False):
    from aftermath import check_pair
    from incident_session import main as connected

    connected(program,host,asset,device,option,policy="--articulated" if articulated else "--crossing")
    for case,view,batches in ((CASES[0],"flight",14),(CASES[2],"flight-low-north",5)):
        initial,frames = sample(program,case,articulated)
        # Skip all intermediate releases and the reset before restore.
        rows = [s+"\n" for s in (initial,frames[0],frames[42],*frames[43:])]
        images = check_pair(host,asset,device,option,rows,[False,False,False,True,False,True],
                            [5,5,batches,batches,batches,batches],view)
        if images is not None:
            require(len(set(images[:3]))==3 and len(set(images[2:]))==1,
                    "crossing, motion or recovered pixels diverged")


if __name__=="__main__":
    if len(sys.argv)==4:
        check(*sys.argv[1:])
    else:
        device_test(*sys.argv[1:])
