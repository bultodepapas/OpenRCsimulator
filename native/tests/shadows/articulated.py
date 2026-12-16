"""Keep the moving parts at contact through delayed release and sparse restore."""
import base64
from itertools import product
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


def clearance(initial, crossing, contacts, report, travel):
    # Reconstruct the unlifted model origin from the displayed crossing and
    # installed CG. These cases have no secondary lift on immediate release.
    cg = struct.unpack_from(">3d",bytes.fromhex(initial.split()[7][1:]),112)
    down,w,x,y,z = struct.unpack_from(">5d",crossing,16)
    vertical = (-2*(y*z+w*x),1-2*(x*x+y*y),2*(x*z-w*y))
    origin = -down-sum(a*b for a,b in zip(cg,vertical))
    rows = contacts.splitlines()
    owners,marker,nose = report.partition("nose ")
    if travel is not None and len(rows)==1:
        extended,compressed = map(float,nose.split())
        require(abs(compressed-extended-travel)<2e-6, "wrong nose travel at contact")
        print("nose Y without and with travel (m)",extended,compressed)
    else:
        require(not marker, "unexpected nose control")
    support = owners.splitlines()
    require(len(rows)==len(support)>0, "missing launch support")
    result = {}
    for body,point in zip(rows,support):
        b = list(map(float,body.split()))
        group,role,px,height,pz,lift,floor = map(float,point.split())
        require(group==b[0] and group not in result and b[2]<=px<=b[5] and b[4]<=pz<=b[7]
                and height==b[3] and abs(b[26]-origin-lift)<2e-6, "wrong launch support or correction")
        # Enumerate the eight corners of the active box after any immediate
        # split. It can differ from the box used to lift the intact aircraft.
        corners = product(*zip(b[18:21],b[21:24]))
        bottom = min(b[26]+sum(a*v for a,v in zip(vertical,p)) for p in corners)
        require(abs(floor-bottom)<2e-6, "wrong oriented collision support")
        result[group] = role,height,lift,floor
    return result


def check(program, reader, asset):
    from aftermath import rigid_recovery
    rigid_recovery(program,reader,asset,"--articulated")
    for case in CASES:
        initial, frames = sample(program,case,True)
        neutral, old = sample(program,case)
        require(initial==neutral, "changed installation")
        crossing = base64.b64decode(old[0].split()[9][1:])[56:120]
        live = base64.b64decode(frames[0].split()[9][1:])
        require(crossing==live[104:168],
                "changed displayed position, attitude or crossing time")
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

        def support(packet, contacts, travel=None):
            report, = measure([packet],mode="--clearance")
            return clearance(initial,crossing,contacts,report,travel)

        fixed = support(old[0],prepared[0])
        travel, = struct.unpack_from(">f",live,44)
        posed = support(frames[0],observed[0],travel)
        require({k:v[2:] for k,v in fixed.items()}=={k:v[2:] for k,v in posed.items()},
                "articulation changed launch correction or collision support")
        if case[1] in (419,838):
            # Regression witnesses for the current discrepancy, not target heights.
            role,height,lift,floor = posed[0]
            print("core role, visible Y, lift, box Y (m)",fixed[0],posed[0])
            require(travel>.12 and fixed[0][0]==3 and role==(0 if case[1]==419 else 2) and
                    abs(floor-.015)<2e-6 and -.01<height-lift<0 and height>fixed[0][1]+.1,
                    "review the compressed-gear floor discrepancy")
        require(prepared!=[observed[0],observed[42]], "prepared geometry reused")
        for a,b in zip(prepared,(observed[0],observed[42])):
            # The render map can change height rounding. Check body motion
            # and contact history independently of visible bounds and map.
            def bodies(text):
                return [row[:2]+row[8:26]+row[27:] for row in map(str.split,text.splitlines())]
            require(bodies(a)==bodies(b), "render articulation changed body dynamics")
        # The alternate floor is a visual-only solver. Require the same
        # actual releases, including when the first draw arrives at frame 42.
        mesh = measure(["reject "+old[0],frames[0],"reject "+change(frames[1],4,.4),*frames[1:]],
                       mode="--mesh-floor")
        require(len(mesh)==46 and mesh[42:]==[mesh[42]]*4 and
                measure([frames[42],frames[-1]],mode="--mesh-floor")==[mesh[42]]*2,
                "mesh floor skipped a release or changed on replay")
        def roster(block):
            return [row[:2]+row[8:12]+row[18:25] for row in map(str.split,block.splitlines())]
        require(list(map(roster,mesh))==list(map(roster,observed)),
                "changed mass, centre, collision box or energy allocation")
        low = [min(float(line.split()[3]) for line in frame.splitlines()) for frame in mesh]
        require(abs(low[0])<2e-6 and min(low)>=-2e-6, "mesh did not start on the plane")
        print("PASS articulated",case[:2],"mesh Y at launch and 350 ms",low[0],low[42])


def floor_device(program,host,asset,device):
    from window_pair import offscreen
    for case,view,batches in ((CASES[0],"flight-mesh",14),
                              (CASES[2],"flight-low-mesh-north",5),
                              (CASES[3],"flight-low-mesh-north",5),
                              (CASES[4],"flight-low-mesh-north",5),
                              (CASES[4],"flight-off-mesh",5)):
        initial,frames = sample(program,case,True)
        rows = [row+"\n" for row in (initial,frames[0],*frames[42:])]
        def draw(direct):
            return offscreen(host,asset,view,rows,direct,device,
                             [False,False,False,True,False,True],[5,5]+[batches]*4)
        hashes = draw(False)
        require(hashes==draw(True) and len(set(hashes[:3]))==3 and len(set(hashes[2:]))==1,
                "mesh launch, motion or recovery pixels diverged")


if __name__=="__main__":
    if len(sys.argv)==4:
        check(*sys.argv[1:])
    elif len(sys.argv)==5:
        floor_device(*sys.argv[1:])
    else:
        device_test(*sys.argv[1:],articulated=True)
