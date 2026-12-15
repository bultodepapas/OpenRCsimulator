"""Keep the moving parts at contact through delayed release and sparse restore."""
import base64
import struct
import subprocess
import sys

from crossing import CASES, device_test, installation, sample, tagged
from flight import require
from replay_trace import identity, replay


def resume(program, case, expected):
    profile,ticks,pitch,version,*_ = case
    # Save on the last flying tick. The gear case includes a prior strike
    # and three nonzero wheel phases. Reset before restoring the checkpoint.
    command = f"step 0 {pitch} 0 0.2\n"
    script = ("C1 "+command+"H\n"*(ticks-2)+"C2 pause\nC3 save\nC4 reset\nC5 restore\n"
              "C6 resume\nC7 "+command+"H\n")
    result = subprocess.run([program,"--"+profile,"--articulated","--incidents","--replay-view"],
                            input=script,capture_output=True,text=True,check=True,timeout=15)
    wire = result.stdout.splitlines()
    require(replay(program,identity(program),result.stderr,wire)==wire, "checkpoint replay diverged")
    # A pending blade strike can publish between restore and impact.
    start = next(i for i,row in enumerate(wire) if row.split()[6]=="reset")
    flying,reset,restored = wire[start-1:start+2]
    impact = wire[-1]
    require(restored.startswith("STIK"+"GSW"[version-7]+"2 ") and len(restored)+1<=512 and
            restored.split()[7:]==flying.split()[7:] and expected.split()[9]==impact.split()[9],
            "changed flight phases or subsequent impact")
    return flying,reset,restored,impact


def check(program, reader, asset):
    from aftermath import rigid_recovery
    rigid_recovery(program,reader,asset,"--articulated")
    for case in CASES:
        initial, frames = sample(program,case,True)
        neutral, old = sample(program,case)
        require(initial==neutral, "changed installation")
        key = installation(initial)

        def measure(lines, start=initial, mode="--contacts"):
            result = subprocess.run([reader,asset,mode],input="\n".join([start,*lines])+"\n",
                                    text=True,capture_output=True,timeout=30,check=True)
            return [block.split("\n",1)[1] for block in result.stdout.split("verified=")[1:]]

        def change(packet, index, value, sign=True):
            fields = packet.split()
            data = bytearray(base64.b64decode(fields[9][1:]))
            struct.pack_into(">f",data,index*4,value)
            fields[9] = "@"+base64.b64encode(data).decode()
            return tagged(fields,key) if sign else " ".join(fields)

        invalid = [change(frames[0],i,v) for i,v in ((0,91.),(1,float("nan")),(4,1.01),
                   (5,-.36),(6,6.29),(8,float("inf")),(9,-.001),(11,.36))]
        invalid.append(change(frames[0],4,.4,False))
        # A valid new pose cannot replace the same operation during release.
        rows = ["reject "+row for row in invalid]+[frames[0],"reject "+change(frames[1],4,.4),*frames[1:]]
        observed = measure(rows)
        require(len(observed)==46 and observed[42:]==[observed[42]]*4 and
                measure([frames[42],frames[-1]])==[observed[42]]*2, "missed release or lost saved articulation")

        flying,reset,restored,impact = resume(program,case,frames[0])
        # Reader accepts the saved phases only under the new restore format.
        require(measure([flying,reset,restored,impact],mode="--resume-pose")==[observed[0]],
                "wrong impact after flying restore")

        if case[1]==838:
            # Synchronous --view is decimal. Three spinning wheels and
            # nonzero travel take more space than an atomic live update.
            def decimal(row):
                fields = row.split()
                values = struct.unpack(">25d",bytes.fromhex(fields[7][1:]))
                return " ".join([*fields[:7],*(format(v,".17g") for v in values),*fields[8:]])
            require(len(decimal(restored))>512 and
                    measure([flying,reset,decimal(restored),impact],mode="--resume-pose")==[observed[0]],
                    "decimal restore lost the gear pose")

        other = initial.split()
        data = bytearray.fromhex(other[7][1:])
        struct.pack_into(">d",data,112,.001)
        other[7] = "@"+data.hex()
        require(measure(["reject "+frames[0],tagged(frames[0].split(),installation(" ".join(other)))],
                        " ".join(other))!=[observed[0]], "unbound installation datum")

        prepared = measure([old[0],old[42]])
        if case[1] in (419,838):
            # Diagnostic only. Ground placement still uses neutral boxes.
            floor = [float(frame.split()[3]) for frame in (prepared[0],observed[0])]
            print("minimum core height (prepared, articulated) m",floor)
            require(all(0<=value<.35 for value in floor) and floor[1]>floor[0]+.1,
                    "review the compressed-gear floor discrepancy")
        require(prepared!=[observed[0],observed[42]], "prepared geometry reused")
        for a,b in zip(prepared,(observed[0],observed[42])):
            # The render map can change height rounding. Check body motion
            # and contact history independently of visible bounds and map.
            def bodies(text):
                return [row[:2]+row[8:26]+row[27:] for row in map(str.split,text.splitlines())]
            require(bodies(a)==bodies(b), "render articulation changed body dynamics")
        print("PASS articulated",case[:2])


if __name__=="__main__":
    if len(sys.argv)==4:
        check(*sys.argv[1:])
    else:
        device_test(*sys.argv[1:],articulated=True)
