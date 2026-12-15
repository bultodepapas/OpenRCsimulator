"""VQ-04b-S11. Exercise raw receipt admission and the two device hosts."""
from hashlib import sha256
from io import StringIO
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

if __package__:
    from . import native_capture as capture
else:
    import native_capture as capture

require = capture.require


def controls(tape):
    digest, session = "c"*64, "b"*32
    words = ["SHELTER1",digest,session,"metal",b"M1/123".hex(),b"AGX/360".hex(),"2560","1600",
             "a"*64,capture.TAPE,"pcf","shelterLight","1","1"]
    lines = [" ".join(words)]
    views = capture.expected_views(tape,2560,1600)
    for j,(i,v) in enumerate(capture.VIEWS*2):
        phase = "W" if j<19 else "M"
        pose, camera = views[j%19]
        depth = 2 if i in (12,13) else 4
        eye = 6 if i==13 else 8
        begin = j*10_000_000
        end = begin+(8_000_000 if phase=="W" else 1_000_000)
        lines.append(f"SHELTER1_ROW {phase} {j+1} {i} {v} {pose} {camera} 1 {depth} {eye} {begin} {end}")
    lines.extend(["SHELTER1_END 38","PASS 38 submissions, offscreen, display unmeasured"])
    def read(log, err="Metal API Validation Enabled"):
        return capture.read_capture("\n".join(log),err,digest,session,"pcf",1,1,tape)
    row = read(lines)
    require(row["context"]["warmup"]==19 and row["warmup_span_ns"]==188000000 and
            row["measured_span_ns"]==181000000 and len(row["samples"])==19 and
            all(r["frame_ms"]==1 and r["completion"]==20+i for i,r in enumerate(row["samples"])),
            "warmup or inspection gaps leaked into the measured distribution")

    def reject(log, reason, err="Metal API Validation Enabled"):
        try:
            read(log,err)
        except ValueError as error:
            require(reason in str(error),f"wrong rejection: {error}")
            return
        raise ValueError("accepted damaged capture")

    for line,field,wrong,reason in (
            (0,1,"0"*64,"declaration"), (0,2,"0"*32,"session"), (0,4,b"M1/0".hex(),"registry"),
            (0,8,"bad","shaders"), (0,9,"0"*64,"tape"), (0,10,"hard","mode"),
            (0,11,"noShadow","fragment"), (0,12,"2","window"),
            (1,1,"M","early"), (20,1,"W","late"), (21,2,"20","reordered"),
            (20,3,"1","reordered"), (20,4,"1","reordered"), (1,5,"f"*64,"pose"),
            (20,6,views[1][1],"camera"), (20,7,"0","filter"), (20,8,"0","draw"),
            (20,9,"6","draw"), (20,10,"1","overlapping"), (20,11,"190000000","empty")):
        changed = lines.copy()
        tokens = changed[line].split()
        tokens[field] = wrong
        changed[line] = " ".join(tokens)
        reject(changed,reason)
    for log in (lines[1:],lines[:-1],lines[:8]+lines[9:],lines[:8]+lines[7:]):
        reject(log,"incomplete")
    reject(lines,"validation","")
    reject(lines,"validation","Metal API Validation Enabled\nMTLDebug error")
    direct = lines.copy()
    direct[0] = lines[0].replace("shelterLight","shelterPresent")+" direct bgra8-srgb 0"
    def read_direct(log):
        return capture.read_capture("\n".join(log),"Metal API Validation Enabled",digest,session,
                                    "pcf",1,1,tape,"direct")
    require(read_direct(direct)["context"]["timer"]==capture.pairs.DIRECT_TIMER,"wrong direct clock")
    for log,reason in [(lines,"fragment"),([*direct[:1],"audit=1",*direct[1:]],"copy"),
                       ([direct[0].replace("direct ","audit-direct "),*direct[1:]],"path")]:
        try:
            read_direct(log)
        except ValueError as error:
            require(reason in str(error),f"wrong direct rejection: {error}")
        else:
            raise ValueError("accepted direct readback or substituted program")
    timed = direct.copy()
    timed[0] = direct[0].replace(" direct "," timing ")
    require(capture.read_capture("\n".join(timed),"",digest,session,"pcf",1,1,tape,"timing")
            ["context"]["renderer"]==capture.pairs.TIMING, "misidentified timing route")
    buffered_controls(tape,digest,session,timed)
    vk = timed[0].split()
    vk[3:8] = ["vk",(b"discrete/adapter/"+b"d"*16).hex(),b"driver/1".hex(),"1920","1080"]
    vk[11],vk[-1] = "lit_present","3"
    probed = [" ".join(vk)]
    images = capture.expected_views(tape,1920,1080)
    for j,fields in enumerate(map(str.split,lines[1:-2])):
        fields[5:7] = images[j%19]
        t = int(fields[10])
        probed.append(" ".join(fields)+f" {t} {t+1000} {t+3000} {t+5000}")
    probed.extend(lines[-2:])
    probed[-1] = probed[-1].replace("offscreen","presentation queued")
    def timing(log, errors=""):
        return capture.read_capture("\n".join(log),errors,digest,session,"pcf",1,1,tape,"timing")
    sample = timing(probed)["samples"][0]
    require(sample["acquire_ns"]==1000 and sample["present_ns"]==2000 and sample["frame_ms"]==1,
            "changed wall interval or lost FIFO calls")
    for error,change in [("Khronos validation active with synchronization",None),("",-1),("",-3)]:
        damaged = probed.copy()
        if change:
            tokens = damaged[1].split()
            tokens[change] = "9000000"
            damaged[1] = " ".join(tokens)
        try:
            timing(damaged,error)
        except ValueError as exc:
            require(("validation" if error else "FIFO") in str(exc),f"wrong timing rejection: {exc}")
        else:
            raise ValueError("accepted invalid timing evidence")
    print("PASS observed warmup, FIFO intervals, frame boundaries, identities, pass counts and malformed receipts")


def buffered_controls(tape, digest, session, timed):
    # Two warmup cycles and one measured cycle. A 200 ms pause after
    # the first measured completion must only affect the loop timeline.
    header = timed[0].replace("1 1 timing ","2 1 buffered ")
    rows = [header,*timed[1:20]]
    for seq in range(20,58):
        phase = "W" if seq<=38 else "M"
        begin = (seq-1)*10**7+(200000000 if seq>=40 else 0)
        rows.append(f"T {phase} {seq} {(seq-1)%19} {begin} {begin+1000000}")
    rows.extend(["SHELTER1_END 57","PASS 57 submissions, offscreen, display unmeasured"])

    def read(log):
        return capture.read_capture(StringIO("\n".join(log)),"",digest,session,"pcf",2,1,tape,"buffered")
    row = read(rows)
    require(row["warmup_active_ns"]==171000000 and row["warmup_span_ns"]==371000000 and
            row["measured_active_ns"]==19000000 and row["measured_span_ns"]==381000000 and
            list(row["times"])==[1.0]*19 and not any(row["above_ms"].values()) and
            row["loop"]["above_ms"]=={"33.333":1,"50":1,"100":1} and
            row["loop"]["longest_gap_ns"]==209000000 and row["loop"]["maximum_ns"]==210000000 and
            row["loop"]["views_per_second_1pct_low"]==1e9/210000000, "buffered timing boundaries")
    for line,field,wrong,reason in (
            (0,14,"timing","path"), (19,5,"f"*64,"pose"), (20,1,"M","early"), (39,1,"W","late"),
            (38,2,"37","view"), (39,3,"1","view"), (57,4,"1","interval"), (58,1,"38","incomplete")):
        bad = rows.copy()
        tokens = bad[line].split()
        tokens[field] = wrong
        bad[line] = " ".join(tokens)
        try:
            read(bad)
        except ValueError as exc:
            require(reason in str(exc),f"wrong buffered rejection: {exc}")
        else:
            raise ValueError("accepted damaged buffered receipt")
    for log in (rows[:40],rows[:-1],rows+[rows[-1]],rows[:5]+["audit=1"]+rows[5:]):
        try:
            read(log)
        except ValueError:
            continue
        raise ValueError("accepted missing, extra or copied view")


def device(root, tape, program, stats, backend):
    common = [sys.executable,"-B",capture.__file__,program,tape,"--power","test-only",
              "--clocks","test-only","--monitors","test-only","--out"]
    prepared = root/"discovery"
    # CTest exercises whichever backend is installed. A campaign must
    # explicitly name its target class before the discovery launch.
    digest, nonce = "f"*64, "a"*32
    off = subprocess.run([program,tape,"off",f"--samples=1,1,{digest},{nonce}"],
                         env=dict(os.environ,MTL_DEBUG_LAYER="1"),text=True,capture_output=True,
                         timeout=45,check=True)
    result = capture.read_capture(off.stdout,off.stderr,digest,nonce,"off",1,1,Path(tape).read_bytes())
    adapter = result["context"]["device"].partition("/")[0]
    require(adapter==os.environ.get("SHADOW_TEST_ADAPTER",adapter), "unexpected test adapter")
    require(all(s["passes"]=={"eye":s["completion"]} for s in result["samples"]), "Off drew depth")
    print("Off adapter",result["context"]["device"].rsplit("/",1)[0])
    subprocess.run([*common,prepared,"prepare","--device-class",adapter,"--a","hard","--b","pcf","--warmup","1","--measure","1"],
                   check=True,timeout=45)
    plan = prepared/"plan.json"
    schedule = json.loads(plan.read_bytes())
    require(schedule["context"]["backend"]==backend and schedule["changes"]==["mode"],
            "wrong device or changed depth inventory")
    require(schedule["context"]["output"]==("offscreen" if backend=="metal" else "presentation-queued-unmeasured"),
            "claimed physical output")
    def collect(out, status):
        result = subprocess.run([*common,out,"collect","--plan",plan,"--stats",stats],timeout=180)
        require(result.returncode==status, "unexpected collection status")
        return json.loads((out/"report.json").read_bytes())

    out = root/"pairs"
    report = collect(out,0)
    require(report["status"]=="diagnostic" and report["samples_per_arm"]==19 and
            report["plan_sha256"]==sha256(plan.read_bytes()).hexdigest(), "missing frozen plan")
    runs = json.loads((out/"runs.json").read_bytes())
    require("".join(r["arm"] for r in runs)=="AAABBAAB" and len({r["session"] for r in runs})==8 and
            all(r["warmup_span_ns"]>0 and r["measured_span_ns"]>0 for r in runs), "incorrect arm order or span")
    # A different planned adapter must fail even if its workload and timings look valid.
    schedule["context"]["device"] += "/other"
    plan.write_text(json.dumps(schedule))
    bad = root/"wrong-device"
    excluded = collect(bad,1)
    require(excluded["exclusions"]==["substituted arm-0001"] and "metrics" not in excluded and
            (bad/"arm-0001/stdout").read_bytes() and (bad/"arm-0001/stderr").read_bytes() and
            (bad/"plan.json").read_bytes()==plan.read_bytes(), "lost raw exclusion")
    for mode,cycles in (("off","0,1"),("pcf","1,4097"),("split","1,1")):
        failed = subprocess.run([program,tape,mode,f"--samples={cycles},{'a'*64},{'b'*32}"],
                                capture_output=True,timeout=10)
        require(failed.returncode==1 and b"FAIL" in failed.stderr and b"SHELTER1" not in failed.stdout,
                "invalid native sample request")
    print("PASS frozen shelter control and three alternating pairs, rejected wrong adapter")

    # A separate checked reference and direct audit for every view. Collect
    # only after both agree. Never include either set of copies in timing.
    prepared = root/"reference"
    subprocess.run([*common,prepared,"prepare","--direct","--device-class",adapter,"--a","off",
                    "--b","pcf","--warmup","1","--measure","1"],check=True,timeout=60)
    plan = prepared/"plan.json"
    schedule = json.loads(plan.read_bytes())
    require(schedule["changes"]==["mode","passes"] and
            schedule["context"]["renderer"]==capture.pairs.DIRECT, "wrong direct declaration")
    out = root/"direct"
    report = collect(out,0)
    runs = json.loads((out/"runs.json").read_bytes())
    require(report["status"]=="diagnostic" and report["timer"]==capture.pairs.DIRECT_TIMER and
            len(runs)==8 and all(len(row["samples"])==19 and
            row["audit"]==schedule["reference"][row["arm"]] for row in runs), "missing direct arm")
    for arm in ("A","B"):
        audit = json.loads((out/("audit-"+arm)/"observations.json").read_bytes())
        require("samples" not in audit and audit["colors"]==schedule["reference"][arm],"timed audit")
    runs[0].pop("audit")
    denied = capture.pairs.analyze(plan.read_bytes(),json.dumps(runs).encode(),stats)
    require(denied["status"]=="rejected" and "audit" in denied["exclusions"][0], "accepted unverified colors")
    schedule["reference"]["A"][3] = "f"*64
    plan.write_text(json.dumps(schedule))
    bad = root/"wrong-color"
    excluded = collect(bad,1)
    require(excluded["exclusions"]==["direct color mismatch in A view 4"] and
            (bad/"audit-A/stdout").read_bytes() and not (bad/"arm-0001").exists(),"timed after color mismatch")
    print("PASS direct shelter comparison, rejected modified color before measurement")
    if backend=="vk":
        # Exercise the private image with neither X11 nor Wayland available.
        env = dict(os.environ)
        for name in ("DISPLAY","WAYLAND_DISPLAY"):
            env.pop(name,None)
        def headless(flag,warmup,code=0):
            prefix = "1,1," if warmup else ""
            result = subprocess.run([program,tape,"hard",f"--{flag}-offscreen={prefix}{digest},{nonce}"],
                                    env=env,text=True,capture_output=True,timeout=45)
            require(result.returncode==code, result.stderr)
            if code:
                require("timing requires SHADOW_VK_TESTS=OFF" in result.stderr,"bypassed test validation")
                return
            route = flag.removesuffix("-samples")
            row = capture.read_capture(result.stdout,result.stderr,digest,nonce,"hard",warmup,1,
                                       Path(tape).read_bytes(),route,True)
            require(row["context"]["device"]==schedule["context"]["device"],"substituted offscreen GPU")
            return row
        require(headless("audit-checked",0)["colors"]==headless("audit-direct",0)["colors"],
                "offscreen direct pixels changed")
        require(len(headless("direct-samples",1)["samples"])==19,"missing offscreen completions")
        headless("timing-samples",1,1)
        headless("buffered-samples",1,1)
    else:
        prepared = root/"buffered-plan"
        subprocess.run([*common,prepared,"prepare","--buffered","--device-class",adapter,"--a","off",
                        "--b","hard","--warmup","2","--measure","3"],check=True,timeout=60)
        plan = prepared/"plan.json"
        schedule = json.loads(plan.read_bytes())
        require(len(schedule["frames"])==19 and schedule["cycles"]==3,"expanded buffered plan")
        out = root/"buffered"
        report = collect(out,0)
        require(report["status"]=="diagnostic" and report["samples_per_arm"]==57 and
                report["duration_check"]["short_arms"]==list(range(1,9)) and
                not report["duration_check"]["met"],"qualified a short capture")
        def replay(name, expected):
            result = root/name
            proc = subprocess.run([sys.executable,"-B",capture.__file__,"replay",out,"--tape",tape,
                                   "--stats",stats,"--out",result],timeout=30)
            score = json.loads((result/"report.json").read_bytes())
            require(proc.returncode==expected and (score==report if not expected else
                    score["status"]=="rejected" and "metrics" not in score),"buffered replay mismatch")
        replay("replay",0)
        for name in ("audit-B","arm-0008"):
            stream = out/name/"stdout"
            original = stream.read_bytes()
            stream.write_bytes(original[:-32])
            replay("truncated-"+name,1)
            stream.write_bytes(original)
        schedule["frames"][0][1] = "f"*64
        plan.write_text(json.dumps(schedule))
        denied = root/"bad-cycle"
        require(collect(denied,1)["exclusions"]==["wrong buffered schedule"] and
                not (denied/"audit-A").exists(),"launched with wrong buffered poses")


if __name__=="__main__":
    if len(sys.argv)==2:
        controls(Path(sys.argv[1]).read_bytes())
    else:
        with TemporaryDirectory() as directory:
            device(Path(directory),*sys.argv[1:])
