"""Exercise first-impact ownership from sealed states through checked and direct draws."""
import base64
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

from flight import require
from incident_session import main as connected
from window_pair import metal, render


def source(program, profile, steps):
    commands = ["step 0 -0.29 0 0.2"]*steps+["save","pause","redraw","reset","restore","redraw","reset"]
    request = "".join(f"{i} {cmd}\n" for i,cmd in enumerate(commands,1))

    def run(*options):
        return subprocess.run([program,profile,*options,"--incidents","--view"],input=request,
                              capture_output=True,check=True,text=True,timeout=20)

    control, test = run(), run("--impact")
    def states(log):
        return [line for line in log.splitlines() if line.startswith("STIKSTATE1 ")]
    require(states(test.stderr)==states(control.stderr), "impact presentation changed a committed state")
    rows = test.stdout.splitlines()
    broken = profile!="--runway"
    op = steps+1+int(broken)
    parts = 1 if broken else 3
    original = control.stdout.splitlines()
    require(rows[:op-1]==original[:op-1] and len(rows)==op+5, "changed active pose or publication count")
    hits = [line for line in rows if line.startswith("STIKX")]
    require(hits==[rows[-6],rows[-3]], "missing transfer or restored wreck")
    markers = [line for line in test.stderr.splitlines() if line.startswith("STIKF1 ")]
    expected = [f"STIKF1 {op} 2 1 {parts}",f"STIKF1 {op+2} 0 0 {parts}"]
    if not broken:
        expected.insert(0,f"STIKF1 {op} 1 2 3")
    require(markers==expected, "incorrect detach or restored ownership")
    for index,line in enumerate(hits):
        fields = line.split()
        require(fields[0]==("STIKX3" if broken else "STIKX1") and len(line)+1<=512 and
                fields[6:11]==["restore" if index else "step","hull_contact","24" if broken else "21",
                               str(parts),"0" if index else "2"] and fields[11].startswith("@") and
                fields[12:]==(["415"] if broken else []), "incorrect impact packet")
        payload = base64.b64decode(fields[11][1:],validate=True)
        words = struct.unpack(">32d" if broken else ">30d",payload)
        state = states(test.stderr)[int(fields[4])-1].split()
        values = struct.unpack(">56d",bytes.fromhex(state[-1]))
        require(words[:7]==values[13:16]+values[19:23] and words[11]==values[43] and
                words[20:23]==values[47:50] and words[-7:-1]==values[16:19]+values[23:26] and
                words[-1]==(values[15]-values[2])/(1.0/240) and int(state[2])==steps,
                "terminal payload disagrees with sealed body, gear or velocity")
        require((words[13]==0 and not any(words[17:20]))==bool(index),
                "wrong impact or restored phase")
        if broken:
            require(.12<words[22]<.15, "lost nose overtravel")
    print(f"PASS {profile} terminal and restored poses, masks and immutable solver history")
    # Deliver no previous motion at all. Reset is the only intact recovery.
    return "\n".join([rows[0],*rows[-6:]])+"\n"


def device_test(program, host, asset, device, option):
    connected(program,host,asset,device,option,policy="--impact")
    west = source(program,"--final-west",419)
    checked(host,asset,device,west,"-north",1)
    if device=="metal" or sys.platform=="linux":
        paired(host,asset,device,west.splitlines(keepends=True))
    # On this steep rigid dive the north projection hides the entire strut.
    # The other orientation retains the required independent depth witness.
    checked(host,asset,device,source(program,"--runway",801),"",3)


def paired(host,asset,device,frames):
    def draw(rows,direct):
        if device=="metal":
            return metal(host,asset,"flight-north",rows,direct)
        with TemporaryDirectory() as scratch:
            return render(Path(scratch),host,asset,"flight-north",rows,["--present"] if direct else [])

    pixels = draw(frames,False)
    require(pixels==draw(frames,True) and pixels[0]==pixels[3]==pixels[6] and
            pixels[1]==pixels[2]!=pixels[0] and pixels[4]==pixels[5]!=pixels[0],
            "impact, hold or reset image differs across paths")
    # Counterfactual control. Omit the strike operation and retain both
    # parts at the exact same endpoint. The image must detect this change.
    intact = frames[1].split()
    intact[4],intact[9],intact[12] = "420","3","0"
    control = draw([frames[0]," ".join(intact)+"\n"],True)
    require(control[0]==pixels[0] and control[1]!=pixels[1], "stale blades invisible to impact comparison")
    print("PASS paired impact, redraw, restored checkpoint and reset",*pixels)


def checked(host,asset,device,wire,axis,parts,expected=None):
    env = os.environ.copy()
    if device=="metal":
        env["MTL_DEBUG_LAYER"] = "1"
    eyes = []
    for mode in ("flight"+axis,"flight-off"+axis):
        result = subprocess.run([host,asset,mode],input=wire,text=True,timeout=75,env=env,
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        text = result.stdout
        print(text)
        validation = "Metal API Validation Enabled" if device=="metal" else "Khronos validation active with synchronization"
        require(result.returncode==0 and "PASS 7 submissions" in text and validation in text and not re.search(
            "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug",text), "unchecked device")
        frames = [line for line in text.splitlines() if line.startswith("verified=")]
        require(len(frames)==7 and [i for i,row in enumerate(frames) if "roster=wreck" in row]==[1,2,4,5]
                and all(f"fragments={parts} cursor=2" in frames[i] for i in (1,2))
                and all(f"fragments={parts} cursor=0" in frames[i] for i in (4,5)), "wrong fragment lifetime")
        if expected:
            require(all(expected in frames[i] for i in (1,2,4,5)), "wrong prepared wreck groups")
        pixels = [(int(a),int(b)) for a,b in re.findall(r"eye_px=(\d+) shadow_px=(\d+)",text)]
        require(len(pixels)==7 and pixels[1]==pixels[2] and pixels[4]==pixels[5] and
                pixels[0]==pixels[3]==pixels[6] and pixels[1]!=pixels[0] and
                all(a>0 and (b==0 if "off" in mode else b>0) for a,b in pixels),
                "missing wreck, stale actor or shadow work in Off")
        eyes.append([a for a,_ in pixels])
    require(eyes[0]==eyes[1], "Off changed the visible roster")


if __name__=="__main__":
    if len(sys.argv)==2:
        for direction in ("--final-east","--final-west","--runway"):
            source(sys.argv[1],direction,801 if direction=="--runway" else 419)
    else:
        device_test(*sys.argv[1:])
