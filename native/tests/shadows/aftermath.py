"""Exercise delayed Stik releases, including missed draws and branch changes."""
import base64
from pathlib import Path
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory, TemporaryFile
import time

from flight import direct_draws, require
from recover_journal import recover
from replay_trace import identity, replay
from window_pair import metal, render


# Visible groups sampled from Wreck._process at 120 Hz on the runway C4 pair.
MASKS = [8,8,8,131864,230168,230174,236318,237342,237406,245758]+[262142]*33
STEP = "1 step 0 -0.29 0 0.2\n"


def scripted(program):
    start = "C"+STEP+"H\n"*801
    # Save halfway between frames 3 and 4. Exactly 77 slots remain
    # both on the original branch and on the paused restored branch.
    hold = start+"V\n"*7+"C2 save\nC3 pause\nC4 redraw\n"
    end = hold+"C5 resume\n"+"V\n"*77
    restore = end+"C6 pause\nC7 redraw\nC8 reset\nC9 restore\nC10 redraw\n"
    args = [program,"--runway","--breakup","--incidents","--replay-view"]
    result = subprocess.run(args, input=restore+"C11 resume\n"+"V\n"*77+"C12 reset\n",
                            capture_output=True, text=True, timeout=15, check=True)
    wire = result.stdout.splitlines()
    require(replay(program,identity(program),result.stderr,wire)==wire, "release replay diverged")
    require(result.stderr.count("STIKSTATE1 ")==805 and result.stderr.count(" visual present ")==81,
            "release changed physics or clock")
    poses = [s for s in wire if s.startswith(("STIKD","STIKV","STIKR"))]
    hit,restored = poses[:45],poses[45:]
    require(hit[3].replace("STIKV4 1 ","STIKV4 4 ")==hit[4] and
            hit[-2].replace("STIKV4 5 ","STIKV4 7 ")==hit[-1] and
            restored[0].startswith("STIKV4 9 2 2 804 801 r3 27157 ") and
            restored[1]==restored[0].replace("STIKV4 9 ", "STIKV4 10 "), "hold lost the current age")
    return args, (hold,end,restore), wire[0], hit[:4]+hit[5:-1], restored[:1]+restored[2:], hit[4], wire[-1]


def live(program, root):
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
                observed.append(line.rstrip())
                if line.startswith(prefix):
                    return line.split()[6]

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
            while until("STIKV4 10 ")!="s42":
                pass
            child.stdin.close()
            require(child.wait(timeout=10)==0, "live producer failed")
        finally:
            if child.poll() is None:
                child.kill()
        log.seek(0)
        trace = log.read()
    digest = identity(program)
    replay(program,digest,trace,observed)
    require(recover(program,digest,path.read_bytes(),trace)==(896,802,0), "wrong release seal")


def cpu(program, reader, asset):
    args,stops,initial,steps,restored,held,_ = scripted(program)
    for stop in ("",*stops):
        result = subprocess.run(args,input=stop+"V\n",capture_output=True,text=True,timeout=10)
        require(result.returncode==2, "accepted out-of-clock release")

    def measure(rows, launch=initial):
        result = subprocess.run([reader,asset,"--probe"],input="\n".join([launch,*rows])+"\n",
                                text=True,capture_output=True,timeout=30,check=True)
        return [block.split("\n",1) for block in result.stdout.split("verified=")[1:]]

    # Both soft variants. At the Club a strike at tick 280 removes the
    # blades before the spinner hit. Only the engine releases at frame 3.
    for profile,elevator,ticks,masks in (
            ("--soft","-0.29",801,[16]*3+[131608,164632,230174,236318,237342,237342,245758]+[262142]*33),
            ("--final-east","-0.8",281,[0]*3+[8]*40)):
        script = f"C1 step 0 {elevator} 0 0.2\n"+"H\n"*ticks+"V\n"*84
        result = subprocess.run([program,profile,*args[2:]],input=script,capture_output=True,
                                text=True,timeout=15,check=True)
        wire = result.stdout.splitlines()
        replay(program,identity(program),result.stderr,wire)
        samples = measure(wire[-43:],wire[0])
        require(len(samples)==43 and all(f" released={mask} visual_frame={i} " in header+" "
                for i,((header,_),mask) in enumerate(zip(samples,masks))), "soft release divergence")

    dense = measure(steps)
    require(len(dense)==len(restored)+3==len(MASKS), "missing release")
    for frame,(header,boxes) in enumerate(dense):
        require(header.endswith(f"released={MASKS[frame]} visual_frame={frame}") and
                len(boxes.splitlines())==bin(MASKS[frame]).count("1")+1, "wrong release group")
    # Deliver only selected full endpoints, including a redraw after a lost impact.
    for sparse in ([held,steps[9],steps[-1]], [restored[0],restored[6],restored[-1]]):
        samples = measure(sparse)
        require([box for _,box in samples]==[dense[i][1] for i in (3,9,42)], "dropped release changed placement")
    prefix, payload = steps[4].split("@")
    raw = base64.b64decode(payload)
    changed_energy = prefix+"@"+base64.b64encode(raw[:-8]+struct.pack(">d",1.)).decode()
    invalid = [changed_energy,steps[2],steps[3],steps[0], "STIKR1 4 1 1 802 801", steps[4].replace(" s4 "," r4 "),
               *(steps[4].replace(" s4 ",f" s{age} ") for age in ("0","01","43","2x")),
               steps[4].replace(" 27221 "," 27220 "), steps[4].replace("@","@A",1),
               steps[4][:-25]+("B" if steps[4][-25]=="A" else "A")+steps[4][-24:]]
    samples = measure([steps[3],*("reject "+row for row in invalid),held,steps[-1],
                       restored[0],"reject "+steps[-1],restored[-1]])
    require([box for _,box in samples]==[dense[i][1] for i in (3,3,42,3,42)], "stale branch or damaged pose")
    with TemporaryDirectory() as root:
        live(program,Path(root))


def device_test(program, host, asset, device, option):
    _,_,initial,steps,restored,held,reset = scripted(program)
    frames = [row+"\n" for row in (initial,steps[0],steps[2],steps[3],held,steps[10],steps[42],
                                    restored[0],restored[-1],reset)]
    reuse = [False,False,True,False,True,False,True,False,False,False]

    # The fracture faces expand the five original draw ranges to fourteen.
    batches = [5,5,5,5,5,14,14,5,14,5]
    if device!="metal" and sys.platform!="linux":
        for mode in ([],[option]):
            result = subprocess.run([host,asset,"flight",*mode],input="".join(frames),text=True,
                                    stderr=subprocess.STDOUT,stdout=subprocess.PIPE,timeout=50,check=True)
            require("PASS 10 submissions" in result.stdout, "missing submissions")
            if mode:
                direct_draws(result.stdout.splitlines(),reuse,batches=batches)
        return

    def draw(direct):
        if device=="metal":
            return metal(host,asset,"flight",frames,direct,reuse,batches)
        with TemporaryDirectory() as scratch:
            return render(Path(scratch),host,asset,"flight",frames,[option] if direct else [],reuse,batches)

    checked = draw(False)
    require(checked==draw(True) and checked[0]==checked[9] and checked[1]==checked[2]
            and checked[3]==checked[4]==checked[7] and checked[5]==checked[6]==checked[8] and
            checked[1]!=checked[5], "release, hold or restored pixels diverged")


if __name__=="__main__":
    if len(sys.argv)==4:
        cpu(*sys.argv[1:])
    else:
        device_test(*sys.argv[1:])
