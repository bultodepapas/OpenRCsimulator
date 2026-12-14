"""Same-tick propeller replacement, missed incident, checkpoint and recovery."""
import os
import re
import subprocess
import sys

from flight import require


def approach(producer):
    with subprocess.Popen([producer, "--soft", "--view"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as owner:
        try:
            frames = [owner.stdout.readline()]
            serial = 0

            def send(command):
                nonlocal serial
                serial += 1
                owner.stdin.write(f"{serial} {command}\n")
                owner.stdin.flush()

            def read(kind):
                row = owner.stdout.readline()
                fields = row.split()
                require(fields[1] == str(serial) and fields[6] == kind, f"bad {kind} at {serial}")
                return row

            send("restore")
            require(owner.stderr.readline() == "1 refused 1 1 1 invalid\n", "accepted absent checkpoint")
            # Steer using only the last published quaternion. Deliberately
            # leave out the second strike and all the intervening poses.
            for pitch, limit, event in ((0, 4800, 4708), (-.05, 2417, 2411)):
                row = frames[-1]
                for tick in range(1, limit+1):
                    send(f"step {-1.5*float(row.split()[11])} {pitch} 0 0")
                    if tick == event+1:
                        broken = read("strike")
                        require(broken.split()[7:-1] == row.split()[7:-1] and
                                int(broken.split()[-1]) == event, "strike moved the aircraft")
                        if not pitch:
                            frames.append(broken)
                    row = read("step")
                    if tick in (event, limit) or (not pitch and tick == event+1):
                        frames.append(row)
                if not pitch:
                    send("save")
                    send("pause")
                    send("redraw")
                    frames.append(owner.stdout.readline())
                    send("reset")
                    frames.append(read("reset"))
                    send("restore")
                    frames.append(read("restore"))
                    send("redraw")
                    frames.append(owner.stdout.readline())
                else:
                    require(row.startswith("STIKH2 ") and row.endswith(" 2411\n"), "lost strike at impact")
                    send("step 0 0 0 0")
                    stopped = serial
                    send("restore")
                    frames.append(read("restore"))
                    send("redraw")
                    frames.append(owner.stdout.readline())
                    require(frames[-2].split()[5:] == frames[7].split()[5:], "changed damaged checkpoint")
                send("reset")
                frames.append(read("reset"))
            owner.stdin.close()
            require(owner.wait(timeout=5) == 0, "soft session failed")
            refusals = [line.split() for line in owner.stderr if " refused " in line]
            require(len(refusals) == 1 and refusals[0][:2] == [str(stopped), "refused"] and
                    refusals[0][-1] == "gear_limit", "missing stopped refusal")
            return frames
        finally:
            if owner.poll() is None:
                owner.kill()


def main():
    producer, host, source, device = sys.argv[1:]
    frames = approach(producer)
    env = os.environ.copy()
    if device == "metal":
        env["MTL_DEBUG_LAYER"] = "1"

    def render(rows):
        process = subprocess.run([host, source, "flight"], input="".join(rows), text=True,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=60)
        result = process.stdout
        print(result)
        require(process.returncode == 0 and
                not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", result),
                "damage view failed")
        if device == "metal":
            require("Metal API Validation Enabled" in result, "no Metal validation")
        return result

    result = render(frames)
    require("PASS 15 submissions" in result and result.count("held=") == 1 and
            re.search(r"held=gear_limit .* tick=2417 point=2 .* strike=2411 action=", result),
            "missing terminal or stale propeller")
    expected = [0, 0, 4708, 4708, 4708, 4708, 0, 4708, 4708, 0, 0, 2411, 4708, 4708, 0]
    require([int(v) for v in re.findall(r"verified=.* strike=(\d+)", result)] == expected,
            "wrong visible damage history")
    counts = re.findall(r"eye_px=(\d+) shadow_px=(\d+)", result)
    require(len(counts) == len(expected) and
            all(int(a) > int(b) for a, b in zip(counts[1], counts[2])) and
            counts[4] == counts[5] and counts[7] == counts[8] == counts[12] == counts[13] and
            counts[11] == ("0", "0") and "tick=2417 strike=2411 roster=withdrawn" in result and
            counts[0] == counts[6] == counts[9] == counts[-1], "stale eye or light pass")

    # Synthetic camera clipping control. Lower an accepted endpoint by
    # 35 mm and skip the strike. Keep the same light and all GPU limits.
    lowered = frames[3].split()
    lowered[9] = str(float(lowered[9]) + .035)
    result = render([frames[0], frames[1], " ".join(lowered) + "\n"])
    require("PASS 3 submissions" in result and "tick=4709 strike=4708" in result, "gap recovery failed")


if __name__ == "__main__":
    main()
