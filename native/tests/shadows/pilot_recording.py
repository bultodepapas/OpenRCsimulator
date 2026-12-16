"""Replay the bytes received through the window launcher's actual child pipes."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

from flight import require
from pilot_timeline import source_times
from recover_journal import recover
from replay_trace import identity, replay


def blocked(launcher, program, root, digest):
    journal = root/"quiet.journal"
    reader,writer = os.pipe()
    with os.fdopen(reader,"rb"), os.fdopen(writer,"wb",buffering=0) as sink:
        if sys.platform=="win32":
            # Query the anonymous pipe rather than assuming a buffer size.
            import ctypes
            import msvcrt
            size = ctypes.c_ulong()
            handle = ctypes.c_void_p(msvcrt.get_osfhandle(writer))
            require(ctypes.windll.kernel32.GetNamedPipeInfo(handle,None,ctypes.byref(size),None,None)
                    and size.value and sink.write(b"x"*size.value)==size.value, "cannot fill error pipe")
        else:
            os.set_blocking(writer,False)
            for size in (4096,1):
                try:
                    while True:
                        os.write(writer,b"x"*size)
                except BlockingIOError:
                    pass
            os.set_blocking(writer,True)
        with (root/"quiet.log").open("w") as out:
            result = subprocess.run([launcher,program,"--impact","--journal="+str(journal)],
                                    stdout=out,stderr=sink,timeout=12)
    require(result.returncode==0, "journal depends on stderr reader")
    data = journal.read_bytes()
    count,op,tail = recover(program,digest,data)
    require(b"STIKF1 " in data and count>op>2 and tail==0, "lost journal with blocked diagnostics")


def overflow(program, root, digest):
    journal = root/"limited.journal"
    args = [program,"--soft","--keyboard","--journal-only",str(journal),"--pilot-view"]
    with subprocess.Popen(args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE) as child:
        require(child.stdout.readline().startswith(b"STIKS1 0 "), "missing initial state")
        for i in range(1,257):
            now = time.perf_counter_ns() if sys.platform=="win32" else time.clock_gettime_ns(time.CLOCK_MONOTONIC)
            child.stdin.write(f"{now} {i} reset\n".encode())
            child.stdin.flush()
            require(child.stdout.readline().startswith(f"STIKS1 {i} ".encode()), "missing reset")
        _,err = child.communicate(timeout=5)
    require(child.returncode==1 and b"incomplete Stik incident history" in err and
            recover(program,digest,journal.read_bytes())==(256,256,0), "accepted a partial recording")


def recorded(launcher, program, root, digest, policy, packet):
    journal = root/f"pilot {policy}.journal"
    args = [launcher,program,f"--{policy}-trace","--journal="+str(journal)]
    # The Windows pilot deliberately mutes telemetry on a synchronous pipe.
    output = root/"pilot.log"
    with output.open("w") as log:
        result = subprocess.run(args,stdout=log,stderr=subprocess.PIPE,text=True,timeout=15)
    require(result.returncode==0, "pilot recording failed: "+result.stderr[-256:])
    observed = [line for line in output.read_text().splitlines() if line.startswith("STIK")]
    articulated = policy=="articulated"
    reset = "STIKW1 10 3 1 " if articulated else "STIKW1 4 2 1 "
    require(any(line.startswith(packet+" 3 ") for line in observed) and
            observed[-1].startswith(reset), "missing impact or reset")
    if articulated:
        held,launch,restored,again = (line.split() for line in observed[-5:-1])
        require(held[:4]==["STIKVC","6","1","1"] and launch[:4]==["STIKW1","7","2","1"] and
                restored[:4]==["STIKVC","8","2","2"] and again[:4]==["STIKVC","9","2","2"] and
                held[5]==restored[5] and held[6][0]=="s" and restored[6]=="r"+held[6][1:] and
                restored[2:]==again[2:], "changed keyboard checkpoint or restored age")
    data = journal.read_bytes()
    count,op,tail = recover(program,digest,data,result.stderr)
    header = f"STIKJ2 {digest} nk-stage-rk4 standalone-cpp --final-east 1 keys-{policy} "
    require(data.startswith(header.encode()) and b"STIKF1 " in data and
            count>op and op==int(observed[-1].split()[4]) and tail==0, "incomplete pilot journal")
    poses = replay(program,digest,result.stderr,observed)
    source_times(output.read_text()+result.stderr, poses)
    for option,reason in ((args[-1],"cannot create Stik journal"),("--journal=relative","absolute path"),
                          ("--journal=","absolute path"),("--other","expected --journal")):
        invalid = subprocess.run([*args[:-1],option],capture_output=True,text=True,timeout=8)
        require(invalid.returncode==1 and reason in invalid.stderr and journal.read_bytes()==data,
                "unexpected journal admission or overwrite")
    print("PASS recovered",count,policy,"pilot decisions and matched",len(observed),"delivered records")


def main(launcher, program, root):
    digest = identity(program)
    recorded(launcher,program,root,digest,"impact","STIKX3")
    recorded(launcher,program,root,digest,"breakup","STIKD6")
    recorded(launcher,program,root,digest,"crossing","STIKD9")
    recorded(launcher,program,root,digest,"articulated","STIKDC")
    blocked(launcher,program,root,digest)
    overflow(program,root,digest)


if __name__=="__main__":
    with TemporaryDirectory() as tmp:
        main(*sys.argv[1:],Path(tmp).resolve())
