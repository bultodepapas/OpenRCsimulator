"""VQ-04b-S11, 0.2. Short, serialized offscreen turnaround diagnostic."""
from contextlib import redirect_stdout
from hashlib import sha256
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
from threading import Timer
from time import perf_counter_ns

from flight import direct_draws, require
from replay_trace import identity
from weather import DIGEST
from window_pair import flight_adapter, offscreen

MODES = {"A": "flight-off-north", "B": "flight-north"}
ORDER = ("AA", "AB", "BA", "AB", "BA")
FIRST, LAST = 95, 414  # End just before the same-tick propeller replacement.


def poses(producer):
    commands = "".join(f"{i} step 0 -0.29 0 0.2\n" for i in range(1,LAST+1))
    run = subprocess.run([producer,"--final-east","--view"], input=commands, text=True,
                         capture_output=True, check=True, timeout=20)
    rows = run.stdout.splitlines(keepends=True)
    require(len(rows)==LAST+1 and " refused " not in run.stderr, "incomplete east final")
    for i,row in enumerate(rows):
        require(row.split()[:7]==["STIKW1",str(i),"1","1",str(i+1),str(i),"step" if i else "initialize"]
                and row.endswith("\n"), "changed flight interval")
    return rows


def check(report, mode, device, target, adapter, count):
    require(flight_adapter(report,device)==adapter and
            re.findall(r"^device=.+ mode=(\S+) ",report,re.M)==[mode] and
            re.findall(r"\btarget=(\d+x\d+) window=0",report)==[target], "changed device, mode or output")
    require(report.splitlines()[-1]==f"PASS {count} submissions, offscreen, display unmeasured" and
            not re.search(r"coalesced=|verified=|audit=|validation active|Metal API Validation|FAIL|VUID-|SYNC-HAZARD",report),
            "invalid offscreen run")
    lines = report.splitlines()
    direct_draws(lines,[False]*count,shadows=mode==MODES["B"])
    require(lines.count("shadow_maps=0 shadow_bytes=0 camera_depth=D32F")==int(mode==MODES["A"]),
            "wrong Off allocation")
    stamps = [line for line in lines if line.startswith("rendered=")]
    require(len(stamps)==count,"incomplete flight")
    for i,line in enumerate(stamps):
        require(line.startswith(f"rendered={i+1} input={i} run=1 branch=1 operation={i+1} tick={i} "
                                f"strike=0 weather_v3={DIGEST} "), "wrong completed pose")
    return sha256("\n".join(stamps).encode()).hexdigest()


def arm(host, asset, mode, frames, log):
    # Only one request outstanding. The viewer flushes rendered= after GPU
    # completion. No pipe backlog can remove intermediate poses.
    intervals = []
    with subprocess.Popen([host,asset,mode,"--color-only"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                          env=dict(os.environ, MTL_DEBUG_LAYER="0")) as viewer:
        timer = Timer(60,viewer.kill)
        timer.start()
        try:
            for row in frames:
                receipt = []
                start = perf_counter_ns()
                viewer.stdin.write(row)
                viewer.stdin.flush()
                for line in viewer.stdout:
                    if line.startswith("rendered="):
                        end = perf_counter_ns()
                        log.writelines(receipt)
                        log.write(line)
                        intervals.append([start,end])
                        break
                    receipt.append(line)
                else:
                    log.writelines(receipt)
                    raise ValueError("lost completion")
            viewer.stdin.close()
            log.write(viewer.stdout.read())
            require(viewer.wait(timeout=5)==0,"viewer failed")
        finally:
            timer.cancel()
            if viewer.poll() is None:
                viewer.kill()
    return intervals


def metrics(intervals):
    require(len(intervals)==LAST+1 and all(type(a) is int and type(b) is int and 0<a<b for a,b in intervals) and
            all(x[1]<=y[0] for x,y in zip(intervals,intervals[1:])), "invalid receipt clocks")
    times = sorted((b-a)/1e6 for a,b in intervals[FIRST:])
    return [times[(len(times)*q+99)//100-1] for q in (50,95,99,100)]


def summary(runs):
    require([row[:2] for row in runs]==[[i,letter] for i,pair in enumerate(ORDER) for letter in pair],
            "changed pair schedule")
    require(len({row[2] for row in runs})==1,"changed completed flight")
    statistics = [metrics(row[3]) for row in runs]
    require(all(a[3][-1][1] < b[3][0][0] for a,b in zip(runs,runs[1:])), "reused or overlapping run")
    changes = []
    for i,order in enumerate(ORDER):
        left,right = statistics[2*i:2*i+2]
        delta = [(a-b if order=="BA" else b-a) for a,b in zip(left,right)]
        if i:
            changes.append(delta)
        print(order, *([round(v,6) for v in data] for data in (left,right,delta)))
    print("Median paired changes in per-run p50, p95, p99 and max (Hard minus Off, ms)", [round(median(x),6) for x in zip(*changes)])


def evidence(root):
    # Bind every file, including the successful checked and direct validation
    # outputs, to an external receipt printed only on a complete collection.
    files = ["plan.json", "poses"]
    files += [f"preflight-{key}-{direct}.log" for key in MODES for direct in (False,True)]
    files += [f"{i}-{j}.{suffix}" for i in range(len(ORDER)) for j in range(2) for suffix in ("log","json")]
    require(sorted(p.name for p in root.iterdir())==sorted(files), "unexpected response files")
    return sha256("".join(identity(root/name) for name in files).encode()).hexdigest()


def replay(directory, digest):
    """Repeat the receipt checks and statistics without launching the viewer."""
    root = Path(directory)
    require(evidence(root)==digest, "changed response evidence")
    plan = json.loads((root/"plan.json").read_text())
    require(plan["modes"]==MODES and plan["order"]==list(ORDER) and
            (plan["first"],plan["last"])==(FIRST,LAST) and identity(root/"poses")==plan["poses"],
            "changed response plan or tape")
    for key,mode in MODES.items():
        for direct in (False,True):
            report = (root/f"preflight-{key}-{direct}.log").read_text()
            require(flight_adapter(report,plan["device"])==plan["adapter"], "changed preflight device")
            check_target(report,plan["gpu"],mode,plan["target"])
            pixels = re.findall(r"^audit=\d+ bytes=\d+ bgra_sha256=([0-9a-f]{64})$",report,re.M)
            require(len(pixels)==4 and pixels==plan["images"][key], "changed preflight color")
    require(all(a!=b for a,b in zip(plan["images"]["A"],plan["images"]["B"])), "missing shadow difference")
    runs = []
    for i,pair in enumerate(ORDER):
        for j,key in enumerate(pair):
            name = root/f"{i}-{j}"
            signature = check(name.with_suffix(".log").read_text(),MODES[key],plan["device"],
                              plan["target"],plan["adapter"],LAST+1)
            intervals = json.loads(name.with_suffix(".json").read_text())
            runs.append([i,key,signature,intervals])
    summary(runs)


def check_target(report, gpu, mode, target):
    require(re.findall(r"^device=(.+?)(?: driver=\d+)? mode=(\S+) ",report,re.M)==[(gpu,mode)],
            "wrong preflight GPU or mode")
    require(re.findall(r"\btarget=(\d+x\d+) window=0",report)==[target], "wrong preflight target")


def collect(producer, host, asset, device, target, gpu, out):
    require(device in ("metal","vk") and target in ("1920x1080","2560x1600"), "unknown device or target")
    require(not any(os.environ.get(k) for k in ("MTL_DEBUG_LAYER","VK_INSTANCE_LAYERS","VK_LOADER_LAYERS_ENABLE")),
            "disable validation for timing")
    root = Path(out)
    root.mkdir()
    inputs = [producer,host,asset]
    digests = list(map(identity,inputs))
    frames = poses(producer)
    (root/"poses").write_text("".join(frames))
    sample = [frames[i] for i in (0,FIRST,254,LAST)]
    images = {}
    adapter = None
    for key,mode in MODES.items():
        for direct in (False,True):
            path = root/f"preflight-{key}-{direct}.log"
            with path.open("w") as log, redirect_stdout(log):
                pixels = offscreen(host,asset,mode,sample,direct,device,adapter=adapter)
            report = path.read_text()
            adapter = flight_adapter(report,device)
            check_target(report,gpu,mode,target)
            if direct:
                require(images[key]==pixels,"checked and direct color differ")
            else:
                images[key] = pixels
    require(all(a!=b for a,b in zip(images["A"],images["B"])), "missing shadow difference")
    plan = dict(inputs=digests, adapter=adapter, device=device, gpu=gpu, target=target, poses=identity(root/"poses"),
                order=ORDER, modes=MODES, first=FIRST, last=LAST, images=images)
    (root/"plan.json").write_text(json.dumps(plan,indent=2))
    print(json.dumps(plan),flush=True)
    for i,pair in enumerate(ORDER):
        for j,key in enumerate(pair):
            require(list(map(identity,inputs))==digests,"changed input")
            name = root/f"{i}-{j}"
            with name.with_suffix(".log").open("w") as log:
                intervals = arm(host,asset,MODES[key],frames,log)
            name.with_suffix(".json").write_text(json.dumps(intervals))
            check(name.with_suffix(".log").read_text(),MODES[key],device,target,adapter,len(frames))
    require(list(map(identity,inputs))==digests,"changed input")
    digest = evidence(root)
    replay(root,digest)
    print("response_sha256",digest)


if __name__=="__main__":
    if len(sys.argv)==4 and sys.argv[1]=="--replay":
        replay(sys.argv[2],sys.argv[3])
    elif len(sys.argv)==8:
        collect(*sys.argv[1:])
    else:
        sys.exit("flight_response.py PRODUCER HOST ASSET metal|vk WIDTHxHEIGHT GPU OUT | --replay OUT SHA256")
