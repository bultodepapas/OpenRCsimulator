"""VQ-04b-S11. Freeze and run paired, single-slot shelter diagnostics."""
import argparse
from array import array
from hashlib import sha256
from heapq import nlargest
import json
import os
from pathlib import Path
import platform
import re
import secrets
import struct
import subprocess
import sys

if __package__:
    from . import native_pairs as pairs
else:
    import native_pairs as pairs

require = pairs.require
TAPE = "9ae46f9216665f7b1a4041b629812acc127973cad256aa01c9a6aae9bc808db4"
VIEWS = [(i, view) for i in range(16) for view in range(2 if i==0 else 3 if i==1 else 1)]
N = len(VIEWS)
MODES = ("off", "hard", "pcf")
ADAPTERS = ("cpu", "discrete", "integrated", "virtual", "apple")
DIGEST = re.compile("[a-f0-9]{64}")
TIMER = "steady-ns/prepare-to-completion/checked-copies"
CHECKED = "shelter-checked-api-v1"
ROUTES = {pairs.DIRECT:"direct", pairs.TIMING:"timing", pairs.BUFFERED:"buffered", CHECKED:"checked"}
STALL_NS = {"33.333":33333000,"50":50000000,"100":100000000}


def host_identity():
    system, _, release, version, machine, cpu = platform.uname()
    if system=="Darwin":
        def sysctl(key):
            return subprocess.check_output(["/usr/sbin/sysctl","-n",key],text=True,timeout=5).strip()
        cpu, version, token = map(sysctl,("machdep.cpu.brand_string","kern.osversion","kern.bootsessionuuid"))
    elif system=="Linux":
        models = {s.partition(":")[2].strip() for s in Path("/proc/cpuinfo").read_text().splitlines()
                  if s.startswith(("model name","Hardware"))}
        cpu = ", ".join(sorted(models)) or cpu
        token = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
    elif system=="Windows":
        import winreg
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE,r"HARDWARE\DESCRIPTION\System\CentralProcessor\0") as key:
            cpu = winreg.QueryValueEx(key,"ProcessorNameString")[0].strip()
        token = platform.node()
    else:
        raise ValueError("unsupported host")
    require(all(map(pairs.named,(machine,cpu,release,version,token))), "incomplete host identity")
    return f"{system} {release} {version} / {machine} / {cpu} / {sha256(token.encode()).hexdigest()}"


def file_digest(path):
    digest = sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1048576),b""):
            digest.update(block)
    return digest.hexdigest()


def variant(mode, build, shader):
    require(mode in MODES, "unsupported shelter mode")
    return dict(mode=mode, build=build, shader=shader, passes=["eye"] if mode=="off" else ["depth","eye"])


def expected_views(tape, width, height):
    """Independently reconstruct one-frame v1 tapes and the four shelter cameras."""
    require(sha256(tape).hexdigest()==TAPE, "unexpected shelter tape")
    def chunk(kind, stride, start, data):
        return struct.pack("<IIQQQ",kind,stride,start,len(data),len(data)//stride)+sha256(data).digest()

    views = []
    for i,v in VIEWS:
        offset = 184+64*i
        first, count = struct.unpack_from("<QQ",tape,offset+48)
        frame = tape[offset:offset+48]+struct.pack("<QQ",0,count)
        triangles = tape[1208+80*first:1208+80*(first+count)]
        manifest = chunk(1,64,184,frame)+chunk(2,80,248,triangles)
        header = tape[:16]+struct.pack("<Q",248+len(triangles))+sha256(manifest).digest()
        pose = sha256(header+manifest+frame+triangles).hexdigest()
        x,y = struct.unpack_from("<dd",frame,24)
        scale = (-1 if v==1 else 1)/(5 if v==2 else 32)
        camera = struct.pack("<4f",4-4*x/y if i==15 else 0,4 if i==15 or v==2 else 0,
                             scale,scale*width/height)
        views.append((pose,sha256(camera).hexdigest()))
    return views


def buffered_window(stream, warmup, measured, first_cycle_ns, last):
    """The first cycle carries the descriptors. Every later stamp references a verified slot."""
    count = N*(warmup+measured)
    active_warmup = first_cycle_ns
    times = array("d")
    active = 0
    completions = array("Q")
    longest_gap = 0
    warm_end = last
    for seq in range(N+1,count+1):
        fields = stream.readline().split()
        require(len(fields)==6, f"incomplete buffered view {seq}")
        tag, phase, stamp, slot, start, end = fields
        require(tag=="T" and stamp==str(seq) and slot==str((seq-1)%N), f"wrong buffered view {seq}")
        begin, end = int(start), int(end)
        require(last<=begin<end<2**63 and end-begin<=3600000000000, f"invalid buffered interval {seq}")
        prior = last
        last = end
        if seq<=warmup*N:
            require(phase=="W","early measurement")
            active_warmup += end-begin
            warm_end = end
        else:
            require(phase=="M","late warmup")
            if not times:
                measured_start = prior = begin
            longest_gap = max(longest_gap,begin-prior)
            completions.append(end-prior)
            duration = end-begin
            active += duration
            times.append(duration/1e6)
    require(stream.readline().strip()==f"SHELTER1_END {count}" and
            stream.readline().strip()==f"PASS {count} submissions, offscreen, display unmeasured" and
            not stream.readline(), "incomplete buffered run")
    def above(values,scale):
        def count(limit):
            return sum(v>limit for v in values)
        return {k:count(ns/scale) for k,ns in STALL_NS.items()}

    tail = nlargest(max(1,len(completions)//100),completions)
    loop = dict(longest_gap_ns=longest_gap,maximum_ns=max(completions),
                views_per_second_1pct_low=1e9*len(tail)/sum(tail),
                above_ms=above(completions,1))
    return dict(times=times, loop=loop, warmup_active_ns=active_warmup, measured_active_ns=active,
                warmup_end_ns=warm_end, measured_span_ns=last-measured_start,
                above_ms=above(times,1e6))


def read_capture(output, errors, plan_hash, session, mode, warmup, measured, source, route="checked", offscreen=False):
    """Validate every completion, including discarded warmup observations."""
    audit = route in ("audit-checked","audit-direct")
    buffered = route=="buffered"
    timing = route=="timing" or buffered
    direct = timing or route in ("direct","audit-direct")
    limit = 100000 if buffered else 4096
    require(mode in MODES and (direct or route=="checked" or audit), "unknown shelter path")
    require((warmup,measured)==(0,1) if audit else 1<=warmup<=limit and 1<=measured<=limit,
            "invalid sampling window")
    count = N*(warmup+measured)
    if buffered:
        lines, records = [], []
        while len(records)<N+1:
            line = output.readline()
            require(line and len(lines)<64,"incomplete buffered descriptors")
            lines.append(line.rstrip())
            if line.startswith("SHELTER"):
                records.append(line.split())
    else:
        lines = output.splitlines()
        records = [s.split() for s in lines if s.startswith("SHELTER")]
        require(len(records)==count+2 and records[-1]==["SHELTER1_END",str(count)] and
                lines[-2]==f"SHELTER1_END {count}" and lines[-1].startswith(f"PASS {count} submissions,"),
                "incomplete shelter run")
        records.pop()
    tag, digest, nonce, backend, raw_device, raw_driver, w, h, shader, tape, actual, fragment, wc, mc, *target = records[0]
    require(tag=="SHELTER1" and digest==plan_hash and nonce==session, "wrong declaration or session")
    require(tape==TAPE and DIGEST.fullmatch(shader) and [wc,mc]==[str(warmup),str(measured)],
            "wrong tape, shaders or window")
    require(backend in ("metal","vk") and mode==actual, "wrong renderer or mode")
    metal = backend=="metal"
    program = ("noShadow","shelterLight") if metal else ("off","lit")
    if direct:
        program = ("noShadowPresent","shelterPresent") if metal else ("off_present","lit_present")
    require(fragment==program[mode!="off"], "wrong fragment program")
    validation = "Metal API Validation Enabled" if metal else "Khronos validation active with synchronization"
    require((validation in errors)==(not timing) and not re.search(r"VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug|[Ee]rror:|[Ww]arning:", errors),
            "missing or failed API validation")
    device = bytes.fromhex(raw_device)
    if metal:
        name, registry = device.decode().rsplit("/",1)
        require(name and registry.isdecimal() and int(registry)>0, "invalid Metal registry ID")
        device = "apple/"+name+"/"+registry
    else:
        require(len(device)>17 and device[-17:-16]==b"/" and any(device[-16:]), "invalid Vulkan device UUID")
        device = device[:-17].decode()+"/"+device[-16:].hex()
        require(device.partition("/")[0] in ADAPTERS[:-1], "unsupported Vulkan adapter")
    driver = bytes.fromhex(raw_driver).decode()
    require(pairs.named(driver) and "/" in driver, "invalid driver identity")
    size = w+"x"+h
    require(size=="1920x1080" or (metal and size=="2560x1600"), "unsupported resolution")
    require(not offscreen or (not metal and route!="checked"), "explicit offscreen requires Vulkan direct capture")
    window = not (metal or offscreen)
    ending = "presentation queued" if window else "offscreen"
    require(not window if buffered else lines[-1]==f"PASS {count} submissions, {ending}, display unmeasured",
            "wrong output target")
    drawable = size if window else "offscreen"
    output_target = "presentation-queued-unmeasured" if window else "offscreen"
    context = dict(backend=backend, device=device, driver=driver, renderer=CHECKED,
                   internal=size, drawable=drawable, output=output_target, aa="1x", timer=TIMER, tape=tape,
                   content=TAPE, quality="shelter-default", warmup=warmup*N)
    if route=="checked":
        require(not target, "wrong capture path")
    else:
        require(len(target)==3 and target[0]==route and
                (target[1]=="bgra8-srgb" or (not metal and target[1]=="bgra8-unorm")) and
                (target[2].isdecimal() and int(target[2])>0 if window else target[2]=="0"),
                "wrong capture path or format")
        context.update(renderer=pairs.BUFFERED if buffered else pairs.TIMING if timing else pairs.DIRECT,
                       timer=pairs.DIRECT_TIMER, format=target[1],
                       presentation="fifo/"+target[2] if window else "offscreen")
        if audit:
            context.update(renderer=route,timer="excluded-color-audit")
        if mode=="off":
            require(lines.count("shadow_maps=0 shadow_bytes=0 camera_depth=D32F")==1, "unconfirmed Off allocations")
    copies = [line for line in lines if line.startswith("audit=")]
    require(len(copies)==(N if audit else 0), "unexpected color copy count")
    views = expected_views(source,int(w),int(h))
    samples = []
    last = 0
    first_cycle_ns = 0
    for seq, fields in enumerate(records[1:],1):
        tag, phase, stamp, index, view, pose, camera, flag, depth, eye, begin, end, *calls = fields
        i, v = VIEWS[(seq-1)%N]
        require(tag=="SHELTER1_ROW" and [stamp,index,view]==[str(seq),str(i),str(v)],
                "missing or reordered completion")
        require((pose,camera)==views[(seq-1)%N], "pose or camera changed")
        require(flag==str(int(mode=="pcf")) and eye==("6" if i==13 else "8") and
                depth==("0" if mode=="off" else "2" if i in (12,13) else "4"), "wrong filter or draw counts")
        begin, end = int(begin), int(end)
        require(last<=begin<end<2**63 and end-begin<=3600000000000, "overlapping or empty completion")
        last = end
        fifo = {}
        if window and direct and not audit:
            require(len(calls)==4, "missing FIFO intervals")
            a0,a1,p0,p1 = map(int,calls)
            require(begin<=a0<=a1<=p0<=p1<=end, "invalid FIFO intervals")
            fifo.update(acquire_ns=a1-a0, present_ns=p1-p0)
        else:
            require(not calls,"unexpected FIFO intervals")
        if audit:
            require(phase=="M","wrong audit phase")
            prefix = f"audit={seq} bytes={int(w)*int(h)*4} bgra_sha256="
            require(copies[seq-1].startswith(prefix) and DIGEST.fullmatch(copies[seq-1][len(prefix):]),
                    "invalid color receipt")
            continue
        if seq==1:
            first = begin
        if seq<=warmup*N:
            require(phase=="W", "early measurement")
            first_cycle_ns += end-begin
            warm_end = end
            continue
        require(phase=="M", "late warmup")
        if not samples:
            measured_start = begin
        passes = {"eye":seq}
        if depth!="0":
            passes["depth"] = seq
        samples.append(dict(frame=[seq,pose,camera], completion=seq, passes=passes, frame_ms=(end-begin)/1e6,**fifo))
    if audit:
        return dict(context=context, shader=shader, colors=[line[-64:] for line in copies])
    if buffered:
        data = buffered_window(output,warmup,measured,first_cycle_ns,last)
        data["warmup_span_ns"] = data.pop("warmup_end_ns")-first
        return dict(context=context,shader=shader,**data)
    return dict(context=context, shader=shader, samples=samples, warmup_span_ns=warm_end-first,
                measured_span_ns=last-measured_start)


def execute(args, label, plan_hash, mode, warmup, measured, expected_build, route="checked", offscreen=False):
    """Retain original streams even if the process is interrupted or fails."""
    root = args.out/label
    root.mkdir()
    session = secrets.token_hex(16)
    host = host_identity()
    require(file_digest(args.program)==expected_build and file_digest(args.tape)==TAPE, "changed executable or tape")
    audit = route.startswith("audit-")
    flag = route if audit else "samples" if route=="checked" else route+"-samples"
    if offscreen:
        flag += "-offscreen"
    window = "" if audit else f"{warmup},{measured},"
    option = f"--{flag}={window}{plan_hash},{session}"
    command = [str(args.program),str(args.tape),mode,option]
    save(root/"command.json",command)
    with (root/"stdout").open("xb") as out, (root/"stderr").open("xb") as err:
        timing = route in ("timing","buffered")
        env = dict(os.environ, MTL_DEBUG_LAYER="0" if timing else "1")
        if timing:
            require(not any(env.get(k) for k in ("VK_INSTANCE_LAYERS","VK_LOADER_LAYERS_ENABLE")),
                    "externally forced Vulkan layers")
        result = subprocess.run(command, stdout=out, stderr=err, timeout=args.timeout,env=env)
    save(root/"status.json",result.returncode)
    require(result.returncode==0, f"failed {label} with status {result.returncode}")
    require(file_digest(args.program)==expected_build and file_digest(args.tape)==TAPE, "changed inputs during capture")
    with (root/"stdout").open() as stream:
        row = read_capture(stream if route=="buffered" else stream.read(),(root/"stderr").read_text(),
                           plan_hash,session,mode,warmup,measured,args.tape.read_bytes(),route,offscreen)
    if route=="buffered":
        row.pop("times")
        row.pop("loop")
        row["streams"] = {key:file_digest(root/key) for key in ("stdout","stderr")}
    row["context"].update(host=host, power=args.power, clocks=args.clocks, monitors=args.monitors)
    row.update(plan_sha256=plan_hash, session=session, success=True,
               variant=variant(mode,expected_build,row.pop("shader")))
    return row


def save(path, value):
    path.write_text(json.dumps(value,indent=2,allow_nan=False)+"\n",encoding="utf-8")


def prepare(args):
    direct = args.direct or args.timing or args.buffered
    limit = 100000 if args.buffered else 4096
    total = args.measure+(args.warmup if args.buffered else 0)
    require(args.a!=args.b and 1<=args.warmup<=limit and 1<=args.measure<=limit and
            3<=args.pairs<=999 and (args.pairs+1)*total*N<=(12000000 if args.buffered else 1000000),
            "invalid capture schedule")
    build = file_digest(args.program)
    require(not args.vk_offscreen or (direct and args.device_class!="apple"),
            "--vk-offscreen requires a direct Vulkan path")
    require(not args.buffered or args.vk_offscreen or args.device_class=="apple",
            "buffered Vulkan requires --vk-offscreen")
    if direct:
        probe = execute(args,"reference-A","0"*64,args.a,0,1,build,"audit-checked",args.vk_offscreen)
    else:
        probe = execute(args,"discovery","0"*64,args.a,1,1,build)
    require(probe["context"]["device"].partition("/")[0]==args.device_class, "unexpected adapter class")
    a = probe["variant"]
    b = variant(args.b,build,a["shader"])
    size = map(int,probe["context"]["internal"].split("x"))
    views = expected_views(args.tape.read_bytes(),*size)
    frames = [[args.warmup*N+j+1,*views[j%N]] for j in range(N if args.buffered else args.measure*N)]
    plan = dict(schema="openrc.shadow.pairs.v1", channel="frame_ms", A=a, B=b,
                context=dict(probe["context"], warmup=args.warmup*N), frames=frames,
                changes=[k for k in pairs.VARIANT if a[k]!=b[k]],
                pairs=[["control","AA"]]+[[str(k+1),"BA" if k%2 else "AB"] for k in range(args.pairs)])
    if direct:
        other = execute(args,"reference-B","0"*64,args.b,0,1,build,"audit-checked",args.vk_offscreen)
        require(other["context"]==probe["context"] and other["variant"]==b, "substituted reference")
        plan["context"].update(renderer=pairs.TIMING if args.timing else pairs.DIRECT,timer=pairs.DIRECT_TIMER)
        plan["reference"] = {"A":probe["colors"], "B":other["colors"]}
        if args.buffered:
            plan.update(schema="openrc.shadow.cycles.v1",cycles=args.measure)
            plan["context"]["renderer"] = pairs.BUFFERED
    pairs.schedule(plan)
    save(args.out/"plan.json",plan)
    return dict(status="prepared",plan_sha256=file_digest(args.out/"plan.json"),context=plan["context"])


def validate_plan(plan, tape):
    pairs.schedule(plan)
    warmup, wr = divmod(plan["context"]["warmup"],N)
    measured, mr = divmod(len(plan["frames"]),N)
    buffered = plan["context"]["renderer"]==pairs.BUFFERED
    require(not wr and not mr and (buffered or (1<=warmup<=4096 and 1<=measured<=4096)) and
            plan["channel"]=="frame_ms" and any(order=="AA" for _,order in plan["pairs"]),
            "expected complete shelter cycles and A/A control")
    if buffered:
        require(plan["context"]["internal"] in ("1920x1080","2560x1600"),"wrong target size")
        measured = plan["cycles"]
        views = expected_views(tape,*map(int,plan["context"]["internal"].split("x")))
        require(plan["frames"]==[[warmup*N+i+1,*view] for i,view in enumerate(views)],"wrong buffered schedule")
    a,b = plan["A"],plan["B"]
    require(a["mode"]!=b["mode"] and all(arm==variant(arm["mode"],a["build"],a["shader"])
                                          for arm in (a,b)), "unsupported variant change")
    return warmup, measured


def buffered_reader(plan, digest, root, tape, loops):
    """Recheck retained process streams. A JSON summary alone cannot supply timings."""
    warmup, measured = validate_plan(plan,tape)
    offscreen = plan["context"]["backend"]=="vk"
    sessions = set()
    require({p.name for p in root.glob("arm-*")}=={f"arm-{i+1:04}" for i in range(2*len(plan["pairs"]))},
            "missing or extra process directory")

    def completed(folder, session):
        require((folder/"status.json").read_bytes().strip()==b"0", f"failed {folder.name}")
        require(re.fullmatch("[a-f0-9]{32}",session) and session not in sessions,"invalid or reused session")
        sessions.add(session)

    for arm in ("A","B"):
        folder = root/("audit-"+arm)
        audit = pairs.decode((folder/"observations.json").read_bytes())
        completed(folder,audit["session"])
        expected = dict(plan["context"],warmup=0,renderer="audit-direct",timer="excluded-color-audit")
        require(audit["plan_sha256"]==digest and audit["success"] is True and audit["context"]==expected
                and audit["variant"]==plan[arm] and audit["colors"]==plan["reference"][arm],
                f"substituted audit {arm}")
        check = read_capture((folder/"stdout").read_text(),(folder/"stderr").read_text(),digest,
                             audit["session"],plan[arm]["mode"],0,1,tape,"audit-direct",offscreen)
        require(check["colors"]==audit["colors"] and check["shader"]==plan[arm]["shader"] and
                all(expected[key]==value for key,value in check["context"].items()), f"changed audit {arm}")

    def read(index, run):
        folder = root/f"arm-{index:04}"
        completed(folder,run["session"])
        require(pairs.decode((folder/"observations.json").read_bytes())==run and
                run["streams"]=={key:file_digest(folder/key) for key in ("stdout","stderr")},
                f"changed arm {index} streams or observations")
        with (folder/"stdout").open() as stream:
            row = read_capture(stream,(folder/"stderr").read_text(),run["plan_sha256"],run["session"],
                               run["variant"]["mode"],warmup,measured,tape,"buffered",offscreen)
        loops.append(row.pop("loop"))
        times = row.pop("times")
        shader = row.pop("shader")
        context = row.pop("context")
        require(shader==run["variant"]["shader"] and
                all(run["context"][key]==value for key,value in context.items()) and
                all(run[key]==value for key,value in row.items()), f"changed arm {index} summary")
        return times
    return read


def analyze_buffered(root, tape, stats, scratch):
    raw = (root/"plan.json").read_bytes()
    plan = pairs.decode(raw)
    require(plan["context"]["renderer"]==pairs.BUFFERED,"expected buffered plan")
    records = (root/"runs.json").read_bytes()
    loops = []
    reader = buffered_reader(plan,sha256(raw).hexdigest(),root,tape,loops)
    report = pairs.analyze(raw,records,stats,reader,scratch)
    if report["status"]=="rejected":
        return report
    apple = plan["context"]["backend"]=="metal"
    warm, measure, count = (30,120,5) if apple else (10,60,3)
    short = [i for i,row in enumerate(pairs.decode(records),1)
             if row["warmup_active_ns"]<warm*10**9 or row["measured_active_ns"]<measure*10**9]
    report.update(timer=pairs.DIRECT_TIMER,renderer=pairs.BUFFERED,samples_per_arm=plan["cycles"]*N,
                  warmup_views=plan["context"]["warmup"],completion_intervals=loops,
                  duration_check=dict(warmup_seconds=warm,measured_seconds=measure,minimum_pairs=count,
                                      short_arms=short,met=not short and len(plan["pairs"])-1>=count))
    return report


def collect(args):
    raw = args.plan.read_bytes()
    (args.out/"plan.json").write_bytes(raw)
    digest = sha256(raw).hexdigest()
    plan = pairs.decode(raw)
    tape = args.tape.read_bytes()
    warmup, measured = validate_plan(plan,tape)
    a = plan["A"]
    require(args.stats.is_file(), "missing pair reducer")
    require(plan["context"]["renderer"] in ROUTES, "unsupported renderer")
    route = ROUTES[plan["context"]["renderer"]]
    direct = route!="checked"
    offscreen = plan["context"]["backend"]=="vk" and plan["context"]["output"]=="offscreen"
    audits = {}
    if direct:
        # Full display copies use separate processes before the timed launches.
        for arm in ("A","B"):
            check = execute(args,"audit-"+arm,digest,plan[arm]["mode"],0,1,a["build"],"audit-direct",offscreen)
            save(args.out/("audit-"+arm)/"observations.json",check)
            expected_context = dict(plan["context"],warmup=0,renderer="audit-direct",timer="excluded-color-audit")
            require(check["context"]==expected_context and check["variant"]==plan[arm],
                    "substituted direct audit")
            for seq,(expected,actual) in enumerate(zip(plan["reference"][arm],check["colors"]),1):
                require(expected==actual, f"direct color mismatch in {arm} view {seq}")
            audits[arm] = check["colors"]
    runs = []
    for pair, order in plan["pairs"]:
        for arm in order:
            label = f"arm-{len(runs)+1:04}"
            row = execute(args,label,digest,plan[arm]["mode"],warmup,measured,a["build"],route,offscreen)
            if direct:
                row["audit"] = audits[arm]
            row.update(pair=pair,arm=arm, fallback=(row["context"]["device"]!=plan["context"]["device"] or
                                                    row["variant"]!=plan[arm]))
            save(args.out/label/"observations.json",row)
            require(row["context"]==plan["context"] and row["variant"]==plan[arm] and
                    (route=="buffered" or [s["frame"] for s in row["samples"]]==plan["frames"]),f"substituted {label}")
            runs.append(row)
    save(args.out/"runs.json",runs)
    if route=="buffered":
        return analyze_buffered(args.out,tape,args.stats.resolve(),args.out)
    report = pairs.analyze(raw,(args.out/"runs.json").read_bytes(),args.stats.resolve(),scratch=args.out)
    report.update(timer=plan["context"]["timer"], renderer=plan["context"]["renderer"],
                  samples_per_arm=N*measured, warmup_views=N*warmup)
    return report


def capture_arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("program",type=Path)
    parser.add_argument("tape",type=Path)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--timeout",type=int,default=300)
    for name in ("power","clocks","monitors"):
        parser.add_argument("--"+name,required=True)
    actions = parser.add_subparsers(required=True)
    probe = actions.add_parser("prepare")
    probe.set_defaults(action=prepare)
    paths = probe.add_mutually_exclusive_group()
    paths.add_argument("--direct",action="store_true",help="audit final colors separately and keep API validation enabled")
    paths.add_argument("--timing",action="store_true",help="validate color audits only, request direct timing without API validation")
    paths.add_argument("--buffered",action="store_true",help="time repeated offscreen cycles and defer interval logging")
    probe.add_argument("--vk-offscreen",action="store_true",help="render Vulkan into a private image without a display")
    probe.add_argument("--device-class",choices=ADAPTERS,required=True)
    probe.add_argument("--a",choices=MODES,required=True)
    probe.add_argument("--b",choices=MODES,required=True)
    probe.add_argument("--warmup",type=int,required=True)
    probe.add_argument("--measure",type=int,required=True)
    probe.add_argument("--pairs",type=int,default=3)
    run = actions.add_parser("collect")
    run.set_defaults(action=collect)
    run.add_argument("--plan",type=Path,required=True)
    run.add_argument("--stats",type=Path,required=True)
    return parser.parse_args()


def main():
    replay = sys.argv[1:2]==["replay"]
    if replay:
        parser = argparse.ArgumentParser(description="Recheck a buffered shelter result without running the device")
        parser.add_argument("results",type=Path)
        for name in ("tape","stats","out"):
            parser.add_argument("--"+name,type=Path,required=True)
        args = parser.parse_args(sys.argv[2:])
    else:
        args = capture_arguments()
    args.out.mkdir()
    try:
        if replay:
            report = analyze_buffered(args.results,args.tape.read_bytes(),args.stats.resolve(),args.out)
        else:
            args.program = args.program.resolve(strict=True)
            args.tape = args.tape.resolve(strict=True)
            require(args.timeout>0, "invalid process timeout")
            require(all(map(pairs.named,(args.power,args.clocks,args.monitors))), "missing operator context")
            report = args.action(args)
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, IndexError, TypeError, OverflowError) as error:
        report = dict(status="rejected",exclusions=[str(error)])
    save(args.out/"report.json",report)
    print(report["status"],*report.get("exclusions",[]))
    return int(report["status"]=="rejected")


if __name__=="__main__":
    sys.exit(main())
