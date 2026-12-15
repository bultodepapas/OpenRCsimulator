"""Exercise the local pilot clock and command expiry without a window."""
import subprocess
import sys
import time

from flight import require


def main(producer):
    def now():
        if sys.platform=="win32":
            return time.perf_counter_ns()
        return time.clock_gettime_ns(time.CLOCK_MONOTONIC)

    command = [producer, "--soft", "--keyboard", "--pilot-view"]
    # Stop consuming poses. Even with a full pipe the held order must expire.
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, text=True) as child:
        try:
            require(child.stdout.readline().startswith("STIKS1 0 "), "no initial sample")
            child.stdin.write(f"{now()} 1 keys 2\n")
            child.stdin.flush()
            require(child.stdout.readline().startswith("STIKS1 1 1 1 2 1 step "), "no first step")
            require(child.wait(timeout=3)==1 and "pilot window stopped polling" in child.stderr.read(),
                    "continued after losing window")
        finally:
            if child.poll() is None:
                child.kill()

    for stamp in (0, now()-2_000_000_000, now()+20_000_000_000):
        test = subprocess.run(command, input=f"{stamp} 1 keys 2\n", capture_output=True,
                              text=True, timeout=5)
        require(test.returncode==2 and len(test.stdout.splitlines())==1, "invalid timestamp accepted")
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, text=True) as child:
        try:
            require(child.stdout.readline().startswith("STIKS1 0 "), "no initial sample")
            child.stdin.write(f"{now()} 1 keys 2\n")
            # Poll while output is stalled. Preserve the current ID and command.
            for _ in range(6):
                child.stdin.write(f"{now()} poll\n")
                child.stdin.flush()
                time.sleep(.2)
            child.stdin.write(f"{now()} 2 keys 0\n{now()} 3 pause\n")
            out, err = child.communicate(timeout=5)
            last = out.splitlines()[-1].split()
            require(child.returncode==0 and not err and last[:4]==["STIKS1","2","1","1"] and
                    int(last[5])>=240 and int(last[4])==int(last[5])+1 and
                    all(row.split()[1]=="1" for row in out.splitlines()[:-1]), "broken window pulse")
        finally:
            if child.poll() is None:
                child.kill()
    print("PASS window polling, expired requests and stalled output")


if __name__ == "__main__":
    main(sys.argv[1])
