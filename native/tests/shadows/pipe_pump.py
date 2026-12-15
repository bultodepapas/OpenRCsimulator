"""Keep pumping through idle input, a partial pose and EOF."""
import subprocess
import sys

from flight import require


def main(program, asset):
    with subprocess.Popen([program, asset], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True) as child:
        try:
            def wait_for_pump():
                for _ in range(3):
                    require(child.stdout.readline().startswith("pump "), "blocked window or early pose")
            wait_for_pump()
            child.stdin.write("STIKA1 0 1 1")
            child.stdin.flush()
            wait_for_pump()
            child.stdin.write(" 1 0 initialize 0 0 -45 1 0 0 0 0 0 0 0 0.5 0 0 0 0 0\n")
            output, _ = child.communicate(timeout=6)
            require(child.returncode==0 and output.splitlines().count("accepted")==1,
                    "missing or duplicate pose")
        finally:
            if child.poll() is None:
                child.kill()
    truncated = subprocess.run([program,asset], input="STIKA1 0 1", text=True,
                               capture_output=True, timeout=5)
    require(truncated.returncode==1 and "invalid airborne" in truncated.stderr and
            "accepted" not in truncated.stdout, "accepted truncated pose")


if __name__=="__main__":
    main(*sys.argv[1:])
