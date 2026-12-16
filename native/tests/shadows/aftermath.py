"""Exercise delayed Stik releases, including missed draws and branch changes."""
import base64
import math
from pathlib import Path
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory, TemporaryFile
from threading import Timer
import time

from flight import direct_draws, require
from incidents import outcomes
from recover_journal import recover
from replay_trace import identity, replay
from window_pair import offscreen, render


# Visible groups sampled from Wreck._process at 120 Hz on the runway C4 pair.
MASKS = [8,8,8,131864,230168,230174,236318,237342,237406,245758]+[262142]*33
STEP = "1 step 0 -0.29 0 0.2\n"


def contact_control(samples, frame, group, reference, ground):
    # Godot 4.8 beta 2, compare_impact.gd at 240 Hz. Guard the first
    # divergent rotations and ground roster through 350 ms independently.
    def rows(age):
        return (line.split() for line in samples[age][1].splitlines())

    bodies = {int(row[0]): row for row in rows(frame)}
    q = tuple(map(float, bodies[group][28:32]))
    norm = math.hypot(*q)
    require(len(q)==4 and abs(norm-1)<1e-5, "invalid motion quaternion")
    cosine = abs(sum(x*y for x,y in zip(q,reference)))/(norm*math.hypot(*reference))
    require(cosine>=math.cos(math.radians(1)), f"group {group} drift exceeded two degrees at frame {frame}")
    hits = {int(row[0]) for row in rows(-1) if row[33]=="1"}
    require(hits==ground, f"wrong ground contacts at 350 ms: {hits}")


def scripted(program):
    digest = identity(program)
    start = "C"+STEP+"H\n"*801
    # Save halfway between frames 3 and 4. Exactly 77 slots remain
    # until the release deadline on each branch.
    hold = start+"V\n"*7+"C2 save\nC3 pause\nC4 redraw\n"
    end = hold+"C5 resume\n"+"V\n"*77
    restore = end+"C6 pause\nC7 redraw\nC8 reset\nC9 restore\nC10 redraw\n"
    args = [program,"--runway","--breakup","--incidents","--replay-view"]
    result = subprocess.run(args, input=restore+"C11 resume\n"+"V\n"*(1920-7)+"C12 reset\n",
                            capture_output=True, text=True, timeout=15, check=True)
    wire = result.stdout.splitlines()
    require(replay(program,digest,result.stderr,wire)==wire, "release replay diverged")
    require(result.stderr.count("STIKSTATE1 ")==805 and result.stderr.count(" visual present ")==999,
            "release changed physics or clock")
    poses = [s for s in wire if s.startswith(("STIKD","STIKV","STIKR"))]
    hit,restored = poses[:45],poses[45:]
    require(hit[3].replace("STIKV4 1 ","STIKV4 4 ")==hit[4] and
            hit[-2].replace("STIKV4 5 ","STIKV4 7 ")==hit[-1] and
            restored[0].startswith("STIKV4 9 2 2 804 801 r3 27157 ") and
            restored[1]==restored[0].replace("STIKV4 9 ", "STIKV4 10 "), "hold lost the current age")
    return args, (hold,end+"V\n"*(2*(960-42)),restore), wire[0], hit[:4]+hit[5:-1], restored[:1]+restored[2:], hit[4], wire[-1]


def live(program, root):
    digest = identity(program)
    path = root/"release.journal"
    observed = []
    with TemporaryFile(mode="w+t") as log, subprocess.Popen(
            [program,"--runway","--breakup","--journal",str(path),"--timed-view"],
            stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=log,text=True) as child:
        def send(command):
            child.stdin.write(command)
            child.stdin.flush()

        def until(prefix):
            while True:
                line = child.stdout.readline()
                require(line.endswith("\n"), "lost release stream")
                observed.append(line.rstrip("\n"))
                if line.startswith(prefix):
                    return line.split()[6]

        # Cover blocking reads as well as process exit.
        deadline = Timer(30,child.kill)
        deadline.start()
        try:
            until("STIKG1 0 ")
            send(STEP)
            until("STIKV4 1 ")
            send("2 pause\n3 redraw\n")
            age = until("STIKV4 3 ")
            time.sleep(.1)
            send("4 redraw\n5 resume\n6 pause\n7 resume\n8 pause\n9 redraw\n10 resume\n")
            require(until("STIKV4 4 ")==age and int(age[1:])<41, "hold advanced or arrived too late")
            require(until("STIKV4 9 ")=="s"+str(int(age[1:])+1), "lost fractional clock on pause")
            while int(until("STIKV4 10 ")[1:])<48:
                pass
            # Delay the reader across several slots. The clock can publish
            # again before it reads EOF, even after stdin closes.
            time.sleep(.04)
            child.stdin.close()
            for line in child.stdout:
                require(line.endswith("\n"), "truncated release stream")
                observed.append(line.rstrip("\n"))
            require(child.wait(timeout=10)==0, "live producer failed")
        finally:
            deadline.cancel()
            deadline.join()
            if child.poll() is None:
                child.kill()
        log.seek(0)
        trace = log.read()
    # Live output can coalesce. The replay must still contain frame 48.
    poses = replay(program,digest,trace,observed)
    require(any(s.startswith("STIKV4 10 ") and s.split()[6]=="s48" for s in poses),
            "missing release frame in replay")
    require(recover(program,digest,path.read_bytes(),trace)==(len(outcomes(trace)),802,0), "wrong release seal")


def soft_motion(program, profile, last):
    digest = identity(program)
    elevator,ticks = {"--soft":("-0.29",801), "--final-east":("-0.8",281)}[profile]
    script = f"C1 step 0 {elevator} 0 0.2\n"+"H\n"*ticks+"V\n"*(2*last)
    result = subprocess.run([program,profile,"--breakup","--incidents","--replay-view"],
                            input=script,capture_output=True,text=True,timeout=15,check=True)
    wire = result.stdout.splitlines()
    replay(program,digest,result.stderr,wire)
    return wire[0],wire[-(last+1):]


def recovery(reader,asset,frames):
    wire = "".join(frames)
    subprocess.run([reader,asset,"--recovery"],input=wire,text=True,check=True,timeout=30)
    result = subprocess.run([reader,asset,"--completions"],input=wire,text=True,check=True,
                            capture_output=True,timeout=30)
    lines = result.stdout.splitlines()
    direct_draws(lines,[False]*5+[True,False],batches=[5,14,14,5,14,14,5])
    receipts = [dict(word.split("=") for word in line.split()) for line in lines if line.startswith("rendered=")]
    require(len(receipts)==7 and all(int(receipt["rendered"])==i and
            [receipt[k] for k in ("input","run","branch","operation","tick")]==frame.split()[1:6]
            for i,(receipt,frame) in enumerate(zip(receipts,frames),1)), "stale completion replaced a receipt")
    late = subprocess.run([reader,asset,"--delayed"],input=wire,text=True,check=True,
                          capture_output=True,timeout=30)
    draws = [dict(word.split("=") for word in line.split()) for line in late.stdout.splitlines()
             if line.startswith("submitted=")]
    require([(int(row["submitted"]),int(row["depth_source"]),int(row["caster_draws"])) for row in draws]
            ==[(1,1,5),(2,2,14),(6,6,14),(7,7,5)], "held redraw reused unconfirmed depth")
    print("PASS rejected delayed, future and duplicate completions across reset and restore")


def rigid_recovery(program, reader, asset, policy):
    digest = identity(program)
    args = [program,"--runway",policy,"--incidents","--replay-view"]
    # Rigid recovery with a missed impact and two snapshots after all releases.
    script = ("C"+STEP+"H\n"*801+"V\n"*84+"C2 pause\nC3 save\nC4 redraw\nC5 resume\n"+
              "V\n"*156+"C6 pause\nC7 redraw\nC8 reset\nC9 restore\nC10 redraw\nC11 reset\n")
    recovered = subprocess.run(args,input=script,capture_output=True,text=True,check=True,timeout=15)
    replay(program,digest,recovered.stderr,recovered.stdout.splitlines())
    wires = [s for s in recovered.stdout.splitlines(True) if int(s.split()[1]) in (0,4,7,8,9,10,11)]
    recovery(reader,asset,wires)
    if policy=="--articulated":
        subprocess.run([reader,asset,"--mesh-recovery"],input="".join(wires),text=True,check=True,timeout=30)
        # Continue the restored wreck through rest. Keep the complete
        # visual queue, plus all control boundaries, for the two readers.
        tape = script.removesuffix("C11 reset\n")+"C11 resume\n"+"V\n"*(1920-84)+"C12 reset\n"
        run = subprocess.run(args,input=tape,capture_output=True,text=True,check=True,timeout=15)
        replay(program,digest,run.stderr,run.stdout.splitlines())
        dense = [s for s in run.stdout.splitlines(True)
                 if s.startswith(("STIKD","STIKV")) or s.split()[1] in ("0","8","12")]
        subprocess.run([reader,asset,"--visual-backlog"],input="".join(dense),text=True,check=True,timeout=45)


def cpu(program, reader, asset):
    digest = identity(program)
    args,stops,initial,steps,restored,held,_ = scripted(program)
    rigid_recovery(program,reader,asset,"--breakup")
    for stop in ("",*stops):
        result = subprocess.run(args,input=stop+"V\n",capture_output=True,text=True,timeout=10)
        require(result.returncode==2, "accepted out-of-clock release")

    def measure(rows, launch=initial, mode="--contacts"):
        result = subprocess.run([reader,asset,mode],input="\n".join([launch,*rows])+"\n",
                                text=True,capture_output=True,timeout=30,check=True)
        return [block.split("\n",1) for block in result.stdout.split("verified=")[1:]]

    # No propagation delay is needed for motion. The intact core and
    # the directly released gear still move, including across a restore.
    for profile,elevator,throttle,ticks,grade,mask in (
            ("--final-east","-0.09","0.2",838,0,0),
            ("--final-east","-0.095","0.2",800,1,0),
            ("--soft","-0.05","0",2092,2,256)):
        script = (f"C1 step 0 {elevator} 0 {throttle}\n"+"H\n"*ticks+"V\n"*3+
                  "C2 pause\nC3 save\nC4 redraw\nC5 resume\nV\nC6 restore\nC7 resume\nV\n")
        result = subprocess.run([program,profile,*args[2:]],input=script,capture_output=True,
                                text=True,timeout=15,check=True)
        wire = result.stdout.splitlines()
        replay(program,digest,result.stderr,wire)
        samples = measure(wire[-6:],wire[0])
        poses = [box for _,box in samples]
        require(len(poses)==6 and all(f" severity=C{grade} " in h and
                f" released={mask} visual_frame={f} " in h+" "
                for (h,_),f in zip(samples,(0,1,1,2,1,2))) and
                poses[0]!=poses[1]==poses[2]==poses[4] and poses[1]!=poses[3]==poses[5],
                "motion stopped without pending releases")

    # Both soft variants. At the Club a strike at tick 280 removes the
    # blades before the spinner hit. Only the engine releases at frame 3.
    for profile,masks in (
            ("--soft",[16]*3+[131608,164632,230174,236318,237342,237342,245758]+[262142]*33),
            ("--final-east",[0]*3+[8]*40)):
        launch,poses = soft_motion(program,profile,42)
        samples = measure(poses,launch)
        require(len(samples)==43 and all(f" released={mask} visual_frame={i} " in header+" "
                for i,((header,_),mask) in enumerate(zip(samples,masks))), "soft release divergence")
        if profile=="--soft":
            contact_control(samples,8,1,(.51555747,-.85539114,-.03365094,-.03707020),{4})

    dense = measure(steps)
    require(len(dense)==len(MASKS) and len(restored)==958, "missing release")
    contact_control(dense,4,9,(.63197803,-.77407867,-.02569282,-.02731176),{3,4})
    for frame,(header,boxes) in enumerate(dense):
        require(header.endswith(f"released={MASKS[frame]} visual_frame={frame}") and
                len(boxes.splitlines())==bin(MASKS[frame]).count("1")+1, "wrong release group")
    require(len({box for _,box in dense})==43, "advanced frame reused a moving pose")
    first = [row.split() for row in dense[1][1].splitlines()]
    require([row[0] for row in first]==["0","3"] and all(row[32]=="1" for row in first),
            "missing initial engine/core contact")
    legacy = measure(steps[:2],mode="--probe")
    require([row[:34]+row[36:] for row in first]==[row.split() for row in legacy[1][1].splitlines()]
            and all(int(first[0][k]) & 8 and int(first[1][k]) & 1 for k in (34,35)),
            "partner masks changed the probe or lost a reciprocal hit")

    # Continue after all releases. Restore a half slot at one second,
    # lose the whole prefix on a second reader and finish at eight seconds.
    script = ("C"+STEP+"H\n"*801+"V\n"*241+"C2 save\nC3 pause\nC4 redraw\nC5 resume\nV\n"
              "C6 restore\nC7 redraw\nC8 resume\n"+"V\n"*(1920-241))
    result = subprocess.run(args,input=script,capture_output=True,text=True,timeout=20,check=True)
    wire = result.stdout.splitlines()
    replay(program,digest,result.stderr,wire)
    late = [s for s in wire if s.startswith("STIKV") and s.split()[6][1:] in ("120","121","959","960")]
    poses = [box for _,box in measure(late)]
    require(len(poses)==8 and poses[0]==poses[1]==poses[3]==poses[4] and
            poses[0]!=poses[2]==poses[5] and poses[5]!=poses[6]==poses[7] and
            poses[-1]==measure(late[-1:])[0][1], "late restore or sleep changed the wreck")
    for line in poses[-1].splitlines():
        values = list(map(float,line.split()))
        require(not any(values[12:18]) and values[3]>=-.002, "wreck did not settle above the ground")
        require(not any(values[34:36]), "sleeping wreck replayed an earlier contact")
    # A carried member's visible mesh can touch the floor before its own
    # collision box. At rest this regression was no longer visible.
    falling = [s for s in wire if s.startswith("STIKV") and s.split()[6] in ("s76","r124")]
    airborne = measure(falling)
    require(len(airborne)==2 and all(float(line.split()[3])>=-2e-6
            for _,boxes in airborne for line in boxes.splitlines()), "visible wreck crossed the floor")
    # Deliver only selected full endpoints, including a redraw after a lost impact.
    for sparse in ([held,steps[9],steps[-1]], [restored[0],restored[6],restored[39]]):
        samples = measure(sparse)
        require([box for _,box in samples]==[dense[i][1] for i in (3,9,42)], "dropped release changed placement")
    prefix, payload = steps[4].split("@")
    raw = base64.b64decode(payload)
    changed_energy = prefix+"@"+base64.b64encode(raw[:-8]+struct.pack(">d",1.)).decode()
    invalid = [changed_energy,steps[2],steps[3],steps[0], "STIKR1 4 1 1 802 801", steps[4].replace(" s4 "," r4 "),
               *(steps[4].replace(" s4 ",f" s{age} ") for age in ("0","01","961","1000","2x")),
               steps[4].replace(" 27221 "," 27220 "), steps[4].replace("@","@A",1),
               steps[4][:-25]+("B" if steps[4][-25]=="A" else "A")+steps[4][-24:]]
    samples = measure([steps[3],*("reject "+row for row in invalid),held,steps[-1],
                       restored[0],"reject "+steps[-1],restored[39]])
    require([box for _,box in samples]==[dense[i][1] for i in (3,3,42,3,42)], "stale branch or damaged pose")
    with TemporaryDirectory() as root:
        live(program,Path(root))


def check_pair(host, asset, device, option, frames, reuse, batches, view="flight", adapter=None):
    private = device=="metal" or option=="--color-only"
    if not private and sys.platform!="linux":
        for mode in ([],[option]):
            result = subprocess.run([host,asset,view,*mode],input="".join(frames),text=True,
                                    stderr=subprocess.STDOUT,stdout=subprocess.PIPE,timeout=50,check=True)
            require(f"PASS {len(frames)} submissions" in result.stdout, "missing submissions")
            if mode:
                direct_draws(result.stdout.splitlines(),reuse,ground=view.startswith("flight-low"),batches=batches)
        return None

    def draw(direct):
        if private:
            return offscreen(host,asset,view,frames,direct,device,reuse,batches,adapter)
        with TemporaryDirectory() as scratch:
            return render(Path(scratch),host,asset,view,frames,[option] if direct else [],reuse,batches,adapter)

    checked = draw(False)
    require(checked==draw(True), "checked and direct motion pixels diverged")
    return checked


def device_test(program, host, asset, device, option):
    _,_,initial,steps,restored,held,reset = scripted(program)
    frames = [row+"\n" for row in (initial,steps[0],steps[2],steps[3],held,steps[10],steps[42],
                                    restored[0],restored[39],restored[117],restored[-2],restored[-1],reset)]
    reuse = [False,False,False,False,True,False,False,False,False,False,False,True,False]

    # The fracture faces expand the five original draw ranges to fourteen.
    batches = [5,5,5,5,5,14,14,5,14,14,14,14,5]
    checked = check_pair(host,asset,device,option,frames,reuse,batches)
    if checked is not None:
        require(checked[0]==checked[-1] and checked[1]!=checked[2]
                and checked[3]==checked[4]==checked[7] and checked[5]!=checked[6]==checked[8] and
                checked[8]!=checked[9]!=checked[10]==checked[11] and checked[1]!=checked[5],
                "motion, sleep, hold or restored pixels diverged")

    # At 2x one snapped caster texel can affect ten pixels of the soft
    # wreck. Skip straight to the affected pose to exercise late arrival.
    launch,poses = soft_motion(program,"--soft",27)
    require(poses[27].startswith("STIKV5 ") and poses[27].split()[6]=="s27", "missing soft wreck")
    soft = check_pair(host,asset,device,option,[launch+"\n",poses[27]+"\n"],[False,False],[5,14])
    require(soft is None or soft[0]!=soft[1], "soft wreck reused launch pixels")

    # Inclined faces at impact distinguish snapped coverage from snapped
    # depth. Compare the initial aircraft and the first wreck image.
    for start,impact in ((initial,steps[0]),(launch,poses[0])):
        low = check_pair(host,asset,device,option,[start+"\n",impact+"\n"],
                         [False,False],[5,5],"flight-low")
        require(low is None or low[0]!=low[1], "low-sun impact reused launch pixels")

    # The airframe hides the nose strut at 45 degrees in both headings
    # before engine release. Use a separate low beam to verify its depth.
    launch,poses = soft_motion(program,"--final-east",43)
    require([poses[i].split()[6] for i in (2,43)]==["s2","s43"], "missing Club motion")
    club = check_pair(host,asset,device,option,[s+"\n" for s in (launch,poses[2],poses[43])],
                      [False]*3,[5]*3,"flight-low-north")
    require(club is None or len(set(club))==3, "Club release reused earlier pixels")


if __name__=="__main__":
    if len(sys.argv)==4:
        cpu(*sys.argv[1:])
    else:
        device_test(*sys.argv[1:])
