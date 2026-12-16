"""Compare checked and direct color on private Xvfb screens or Metal offscreen targets."""
from hashlib import sha256
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

from damage import approach
from flight import direct_draws, require


def retired(frames):
    return tuple(i for i, row in enumerate(frames, 1) if row.startswith("STIKH"))


def snapshot(file):
    # XWD header is big endian even with a little-endian TrueColor image.
    data = file.read_bytes()
    header = struct.unpack_from(">25I", data)
    require(header[1:6] == (7, 2, 24, 1920, 1080) and header[11:14] == (32, 7680, 4),
            "expected 1080p XWD TrueColor")
    offset = header[0]+12*header[19]
    pixels = data[offset:offset+7680*1080]
    require(len(pixels) == 7680*1080, "truncated framebuffer")
    return sha256(pixels).hexdigest()


def render(directory, host, source, mode, frames, options, redraws=None, batches=None, adapter=None):
    file = directory / "Xvfb_screen0"
    command = ["xvfb-run", "-a", "-s", f"-screen 0 1920x1080x24 -fbdir {directory}",
               host, source, mode, *options]
    hashes = []
    transcript = []
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True) as viewer:
        try:
            for frame in frames:
                viewer.stdin.write(frame)
                viewer.stdin.flush()
                while True:
                    line = viewer.stdout.readline()
                    require(line, "window lost before frame receipt")
                    transcript.append(line)
                    if line.startswith("rendered=" if options else "verified="):
                        break
                # Present can still be queued. Hold this input until the
                # independent server image settles on two identical samples.
                deadline = time.monotonic()+3
                while True:
                    time.sleep(.05)
                    first = snapshot(file)
                    time.sleep(.05)
                    if first == snapshot(file):
                        break
                    require(time.monotonic() < deadline, "unstable Xvfb image")
                hashes.append(first)
            viewer.stdin.close()
            transcript.extend(viewer.stdout)
            require(viewer.wait(timeout=5) == 0, "viewer failed")
        finally:
            if not viewer.stdin.closed:
                viewer.stdin.close()
            print("".join(transcript))
    report = "".join(transcript)
    if adapter is not None:
        require(flight_adapter(report,"vk")==adapter,"changed presentation device")
    require(f"PASS {len(frames)} submissions" in report and not re.search("VUID-|SYNC-HAZARD|Validation Error", report),
            "incomplete or invalid window run")
    if options:
        if redraws is None:
            redraws = [row.startswith("STIKR1") for row in frames]
        direct_draws(report.splitlines(), redraws, ground=mode.startswith(("flight-contact", "flight-low")),
                     withdrawn=retired(frames), shadows=not mode.startswith("flight-off"), batches=batches)
    return hashes


def metal(host, source, mode, frames, direct, redraws=None, batches=None):
    return offscreen(host,source,mode,frames,direct,"metal",redraws,batches)


def flight_adapter(report, device):
    driver = r" driver=[0-9]+" if device=="vk" else ""
    receipts = re.findall(r"^flight_adapter=[0-9a-f]{64}"+driver+"$",report,re.M)
    require(len(receipts)==1,"missing or ambiguous flight device")
    invalid = sha256(bytes(16 if device=="vk" else 8)).hexdigest()
    require(invalid not in receipts[0],"missing flight device identity")
    return receipts[0]


def offscreen(host, source, mode, frames, direct, device, redraws=None, batches=None, adapter=None):
    result = run_offscreen(host, source, mode, frames, direct, device)
    return check_offscreen(result, mode, frames, direct, device, redraws, batches, adapter)


def run_offscreen(host, source, mode, frames, direct, device, timeout=40):
    require(device in ("vk","metal"),"unknown graphics API")
    result = subprocess.run([host, source, mode, "--audit-direct" if direct else "--audit"],
                            input="".join(frames), env=dict(os.environ, MTL_DEBUG_LAYER="1") if device=="metal" else None,
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    print(result.stdout, flush=True)
    return result


def check_offscreen(result, mode, frames, direct, device, redraws=None, batches=None, adapter=None):
    apple = device=="metal"
    report = result.stdout
    if adapter is not None:
        require(flight_adapter(report,device)==adapter,"changed flight device")
    marker = "Metal API Validation Enabled" if apple else "Khronos validation active with synchronization"
    require(result.returncode == 0 and marker in report and
            f"PASS {len(frames)} submissions, offscreen, display unmeasured" in report and
            not re.search("Metal Validation|MTLDebug|VUID-|SYNC-HAZARD|Validation Error", report),
            f"invalid {device} audit")
    size = re.search(r"target=(\d+)x(\d+) window=0", report)
    require(size and (size.groups()==("1920","1080") or (apple and size.groups()==("2560","1600"))),
            "unexpected target")
    tag = "rendered" if direct else "verified"
    poses = re.findall(r"^(verified|rendered)=(\d+) input=(\d+) run=(\d+) branch=(\d+) operation=(\d+) tick=(\d+)",
                       report,re.M)
    require(poses==[(tag,str(i),*row.split()[1:6]) for i,row in enumerate(frames,1)],
            "wrong flight audit path or pose")
    if "-mesh" in mode:
        receipts = [s for s in report.splitlines() if s.startswith(tag+"=")]
        require(["floor=mesh" in s.split() for s in receipts]==["roster=wreck" in s.split() for s in receipts]
                and any("floor=mesh" in s.split() for s in receipts), "missing mesh floor evidence")
    if mode=="flight-contact-mesh" and not direct:
        comparisons = re.findall(r"tile_reference_errors=(\d+).* ground_errors=(\d+)", report)
        require(len(comparisons)==len(frames) and all(int(tile)>2*int(ground) for tile,ground in comparisons),
                "missing runway projection improvement")
    count = int(size[1])*int(size[2])*4
    samples = re.findall(r"^audit=(\d+) bytes=(\d+) bgra_sha256=([0-9a-f]{64})$", report, re.M)
    require([(int(i), int(n)) for i, n, _ in samples] == [(i, count) for i in range(1,len(frames)+1)],
            "missing color evidence")
    if direct:
        if redraws is None:
            redraws = [row.startswith("STIKR1") for row in frames]
        direct_draws(report.splitlines(), redraws, mode.startswith(("flight-contact", "flight-low")),
                     count, withdrawn=retired(frames), shadows=not mode.startswith("flight-off"), batches=batches)
    return [digest for _, _, digest in samples]


def compare(checked, direct):
    require(checked == direct and len(checked) >= 15, "direct output differs from checked output")
    require(len(set(direct)) >= 5 and direct[1] != direct[2] and direct[4] == direct[5] and
            direct[7] == direct[8] == direct[12] == direct[13] and
            direct[0] == direct[6] == direct[9] == direct[14] and
            direct[11] not in direct[:11],
            "missing strike, unstable hold or stale reset")


def club(producer, host, source, apple):
    # Material-only control. Translate an identical pose over the runway
    # edges and the rough. These synthetic sites are not flight evidence.
    initial = subprocess.check_output([producer, "--final-east", "--view"], input="", text=True,
                                      timeout=10).split()
    require(initial[0] == "STIKW1" and len(initial) == 36, "missing Club initialization")
    frames = [" ".join(initial)+"\n"]
    for i, (north,east) in enumerate(((15,50),(9,12),(15,-30),(9999.714,-9999.973)),1):
        fields = ["STIKW1",str(i),"1","1",str(i+1),str(i),"step",str(north),str(east),*initial[9:33]]
        frames.append(" ".join(fields)+"\n")
    frames += ["STIKR1 5 1 1 5 4\n", "STIKW1 6 2 1 6 0 reset "+" ".join(initial[7:33])+"\n"]
    for mode in ("flight", "flight-off", "flight-low-north"):
        def draw(fast):
            if apple:
                return metal(host,source,mode,frames,fast)
            with TemporaryDirectory() as scratch:
                return render(Path(scratch),host,source,mode,frames,["--present"] if fast else [])
        checked, direct = draw(False), draw(True)
        require(checked == direct and len(set(direct)) == 5 and direct[0]==direct[-1] and direct[4]==direct[5],
                "Club surface moved on hold, failed to move with the field or differed across paths")
        print("PASS paired Club images", mode, *direct)


def main():
    producer, host, source, *modes = sys.argv[1:]
    if modes in (["club"], ["club","metal"]):
        return club(producer, host, source, len(modes)==2)
    frames = approach(producer)
    if modes == ["metal"]:
        # Two consecutive references to the same reset depth.
        _, request, run, branch, op, tick, kind, *_ = frames[-1].split()
        require(kind == "reset", "expected reset")
        frames.extend(f"STIKR1 {int(request)+i} {run} {branch} {op} {tick}\n" for i in (1, 2))
        for mode in ("flight", "flight-contact", "flight-low", "flight-off"):
            checked = metal(host, source, mode, frames, False)
            direct = metal(host, source, mode, frames, True)
            compare(checked, direct)
            require(direct[14] == direct[15] == direct[16], "lost reset depth")
            print("PASS 17 paired Metal images", mode, *direct)
        return
    require(modes in ([], ["flight-contact"], ["flight-low"], ["flight-off"]), "unexpected viewer")
    mode = modes[0] if modes else "flight"
    with TemporaryDirectory() as scratch:
        root = Path(scratch)
        left, right = root/"checked", root/"direct"
        left.mkdir()
        right.mkdir()
        checked = render(left, host, source, mode, frames, [])
        direct = render(right, host, source, mode, frames, ["--present"])
    compare(checked, direct)
    print("PASS 15 paired Xvfb images", *direct)


if __name__ == "__main__":
    main()
