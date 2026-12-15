"""Kill the producer with a stalled reader and verify its independent prefix."""
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory, TemporaryFile
from threading import Timer
import time

from flight import require
from moving_session import drive
from recover_journal import recover
from replay_trace import identity, replay
from weather import DIGEST as FINAL_WEATHER


def interrupted_impact(program, digest, root, profile, operation, parts):
    journal = root/(profile+".journal")
    args = [program,profile,"--impact","--journal",str(journal),"--timed-view"]
    decisions = operation+1  # The next held step is refused at the guard.
    seal = f"STIKJ2_SYNC {decisions}\n".encode()
    with subprocess.Popen(args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE) as child:
        try:
            require(child.stdout.readline().endswith(b"\n"), "missing launch")
            child.stdin.write(b"1 step 0 -0.29 0 0.2\n")
            child.stdin.flush()
            deadline = time.monotonic()+12
            while not journal.read_bytes().endswith(seal):
                require(child.poll() is None and time.monotonic()<deadline, "missing impact seal")
                time.sleep(.02)
        finally:
            child.kill()
        _,err = child.communicate(timeout=5)
        require(child.returncode and b"STIKC1_END" not in err, "unexpected clean impact exit")
    data = journal.read_bytes()
    marker = f"STIKF1 {operation} 2 1 {parts}".encode()
    require(data.count(marker)==1 and recover(program,digest,data)==(decisions,operation,0),
            "lost impact census")
    count,last,tail = recover(program,digest,data[:data.index(marker)+len(marker)-1])
    require(count<operation and last<operation and tail>0, "partial transfer accepted")
    try:
        recover(program,digest,data.replace(marker,marker[:-1]+b"0"))
    except ValueError:
        return
    raise ValueError("corrupt fragment census accepted")


def interrupted_restore(program, digest, root):
    """Keep input open so the paused producer cannot drain on EOF."""
    journal = root/"restore.journal"
    args = [program,"--runway","--breakup","--journal",journal,"--timed-view"]
    with TemporaryFile(mode="w+t") as trace, subprocess.Popen(
            args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=trace,text=True) as owner:
        deadline = Timer(25,owner.kill)
        deadline.start()
        try:
            received,frames,saved,later = drive(owner,stop_at_restore=True)
            while True:
                data = journal.read_bytes()
                count = data.count(b"STIKC1_ROW ")
                seal = f" {b'10 redraw'.hex()}\nSTIKJ2_SYNC {count}\n".encode()
                if data.endswith(seal):
                    break
                require(owner.poll() is None,"missing restored redraw seal")
                time.sleep(.02)
            require(owner.poll() is None,"producer ended before interruption")
            owner.kill()
            require(owner.wait(timeout=5)!=0,"unexpected clean restore exit")
        finally:
            deadline.cancel()
            deadline.join()
            if owner.poll() is None:
                owner.kill()
        trace.seek(0)
        require("STIKC1_END" not in trace.read() and not owner.stdout.read() and
                journal.read_bytes()==data,"unexpected footer, publication or tail")
    require(len(frames)==6 and frames[-1].startswith(f"STIKV4 10 2 2 804 801 r{saved} ") and
            later>saved,"missing restored wreck")
    require(recover(program,digest,data,observed_through_seal=received)==(count,804,0),"wrong restored prefix")
    earlier,_,ignored = recover(program,digest,data[:-1])
    require(earlier<count and ignored>0,"accepted torn restore seal")
    # A current endpoint cannot excuse an old branch in the middle of the stream.
    samples = [line.rstrip("\n") for line in frames]
    stale = samples[:4]+[samples[1],samples[-1]]
    require(recover(program,digest,data,observed_through_seal=samples)==(count,804,0),"lost selected redraw")
    corrupt = data.replace(b"STIKF1 804 0 0 3",b"STIKF1 804 0 0 1")
    for raw,observed,reason in (
            (data,stale,"lost, reordered or changed observed pose"),
            (data,samples[:-1],"missing session boundary"),
            (data[:-1],samples,"missing session boundary"),
            (corrupt,samples,"different recovered decision, incident or state")):
        try:
            recover(program,digest,raw,observed_through_seal=observed)
        except ValueError as error:
            require(str(error)==reason,f"unexpected restore failure: {error}")
            continue
        raise ValueError("accepted stale pose, unsealed endpoint or corrupt restored roster")
    print(f"PASS interrupted moving restore through operation 804, {count} decisions, frames {saved}/{later}")


def main(program, root):
    digest = identity(program)
    interrupted_impact(program,digest,root,"--final-east",421,1)
    interrupted_impact(program,digest,root,"--runway",802,3)
    interrupted_restore(program,digest,root)
    journal = root/"live.journal"
    args = [program,"--final-east","--journal",str(journal),"--timed-view"]
    with subprocess.Popen(args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE) as live:
        try:
            require(live.stdout.readline().startswith(b"STIKW1 0 "), "missing initial pose")
            deadline = time.monotonic()+5
            while not journal.read_bytes().endswith(b"STIKJ2_SYNC 1\n"):
                require(live.poll() is None and time.monotonic()<deadline, "missing initial seal")
                time.sleep(.02)
            live.stdin.write(b"1 restore\n2 save\n3 step 0 -0.29 0 0.2\n")
            live.stdin.flush()
            deadline = time.monotonic()+10
            while True:
                data = journal.read_bytes()
                if b" held hull_contact " in data and data.endswith(b"STIKJ2_SYNC 424\n"):
                    break
                require(live.poll() is None and time.monotonic()<deadline, "missing durable terminal")
                time.sleep(.02)
        finally:
            live.kill()
        _,err = live.communicate(timeout=5)
        require(live.returncode and b"STIKC1_END" not in err, "unexpected clean exit")
    data = journal.read_bytes()
    require(recover(program,digest,data)==(424,421,0), "wrong terminal prefix")
    require(recover(program,digest,data+b"torn")==(424,421,4), "accepted torn tail")
    truncated = data[:-1]
    count,operation,ignored = recover(program,digest,truncated)
    require(count<424 and operation<=421 and ignored>0, "accepted partial seal")
    header,body = data.split(b"\n",1)
    require(header==f"STIKJ2 {digest} nk-stage-rk4 standalone-cpp --final-east 1 axes {FINAL_WEATHER}".encode(),
            "missing interrupted capture identity")
    for invalid in (body, header+b"\n"+data, b"STIKJ1 --final-east 1 axes\n"+body,
                    data.replace(digest.encode(),b"0"*64), data.replace(FINAL_WEATHER.encode(),b"0"*64),
                    data.replace(b"strike 1 0 2",b"strike 1 0 1"),
                    data.replace(b"SYNC 424",b"SYNC 420"),
                    data.replace(b"STIKSTATE1 1 ",b"STIKSTATE1 2 "),
                    data.split(b"STIKJ2_SYNC")[0]):
        try:
            recover(program,digest,invalid)
        except ValueError:
            continue
        raise ValueError("invalid prefix accepted")
    duplicate = subprocess.run(args,input=b"",capture_output=True,timeout=5)
    require(duplicate.returncode==1 and b"cannot create Stik journal" in duplicate.stderr and
            journal.read_bytes()==data, "overwrote previous recording")
    clean = root/"clean.journal"
    result = subprocess.run([program,"--soft","--keyboard","--journal",str(clean),"--timed-view"],
                            input="1 keys 2\n2 pause\n3 restore\n4 reset\n",
                            text=True,capture_output=True,timeout=5)
    require(result.returncode==0 and recover(program,digest,clean.read_bytes(),result.stderr)==(5,3,0),
            "missing final drain")
    try:
        recover(program,digest,data,result.stderr)
    except ValueError as error:
        require("differs from completed session" in str(error), "wrong substituted-session failure")
    else:
        raise ValueError("unrelated recording matched")
    replay(program,digest,result.stderr,result.stdout.splitlines())

    # Expiry must still terminate the owner. A diagnostic prefix survives,
    # without upgrading a stale pilot channel into a completed session.
    pilot = root/"pilot.journal"
    with TemporaryFile() as log, subprocess.Popen(
            [program,"--soft","--keyboard","--journal",str(pilot),"--pilot-view"],
            stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=log) as child:
        try:
            require(child.stdout.readline().startswith(b"STIKS1 0 "), "missing pilot launch")
            now = time.perf_counter_ns() if sys.platform=="win32" else time.clock_gettime_ns(time.CLOCK_MONOTONIC)
            child.stdin.write(f"{now} 1 keys 2\n".encode())
            child.stdin.flush()
            require(child.wait(timeout=5)==1, "pilot did not expire")
        finally:
            if child.poll() is None:
                child.kill()
        log.seek(0)
        report = log.read()
    require(b"pilot window stopped polling" in report and b"STIKC1_END" not in report,
            "incorrect pilot expiry")
    count,operation,ignored = recover(program,digest,pilot.read_bytes())
    require(count==operation and count>2 and not ignored, "lost expired pilot history")
    print("PASS interrupted journal, refused restore, lost poses, strike, terminal, drain and pilot expiry")


if __name__=="__main__":
    with TemporaryDirectory() as tmp:
        main(sys.argv[1],Path(tmp))
