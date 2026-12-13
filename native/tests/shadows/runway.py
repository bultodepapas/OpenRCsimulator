"""Drive an independent pilot using the last accepted orientation, then score touchdown."""
import os
import re
import subprocess
import sys

from flight import require


def approach(producer):
    # Pilot inputs only. Preserve complete endpoints across intentional frame gaps.
    with subprocess.Popen([producer, "--runway", "--view"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, text=True) as owner:
        try:
            records = {}
            contacts = []
            for tick in range(5401):
                row = owner.stdout.readline()
                values = row.split()
                require(values[:6] == f"STIKG1 {tick} 1 1 {tick+1} {tick}".split() and len(values) == 30,
                        f"missing accepted endpoint at {tick}")
                touching = tuple(i for i, d in enumerate(values[-3:]) if float(d) > 0)
                if touching and (not contacts or contacts[-1] != touching):
                    contacts.append(touching)
                    records[tick] = row
                if tick in (0, 4400, 4500, 4550, 4600, 4650, 4693, 4707, 4720, 4800, 5400):
                    records[tick] = row
                if tick < 5400:
                    owner.stdin.write(f"{tick+1} step {-1.5*float(values[11])} 0 0 0\n")
                    owner.stdin.flush()
            # A terminal endpoint updates status without a draw. Skip the
            # intermediate dive snapshots and require recovery on a clean run.
            owner.stdin.write("5401 reset\n")
            owner.stdin.flush()
            records[5401] = owner.stdout.readline()
            for request in range(5402, 6187):
                owner.stdin.write(f"{request} step 0 -0.29 0 0.3\n")
                owner.stdin.flush()
                terminal = owner.stdout.readline()
            require(terminal.startswith("STIKH1 6186 2 1 6187 785 step hull_contact 21 "), "missed impact")
            records[6186] = terminal
            owner.stdin.write("6187 reset\n")
            owner.stdin.flush()
            records[6187] = owner.stdout.readline()
            owner.stdin.close()
            require(owner.wait(timeout=5) == 0, "runway session failed")
        finally:
            if owner.poll() is None:
                owner.kill()
    require(contacts[:3] == [(2,), (1, 2), (0, 1, 2)] and touching == (0, 1, 2),
            f"wrong wheel sequence {contacts}")
    return records


def main():
    producer, host, source, device = sys.argv[1:]
    records = approach(producer)
    env = os.environ.copy()
    if device == "metal":
        env["MTL_DEBUG_LAYER"] = "1"
    process = subprocess.run([host, source, "flight"], input="".join(records.values()),
                             text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             env=env, timeout=60)
    result = process.stdout
    print(result)
    require(process.returncode == 0 and f"PASS {len(records)-1} submissions" in result, "runway view failed")
    require(result.count("held=") == 1 and
            "held=hull_contact input=6186 run=2 branch=1 operation=6187 tick=785 point=21 " in result,
            "viewer missed terminal notice")
    verified = [line for line in result.splitlines() if line.startswith("verified=")]
    expected = [f"verified={i} input={t} run=1 branch=1 operation={t+1} tick={t}"
                for i, t in enumerate(records, 1) if t <= 5400]
    expected.append(f"verified={len(expected)+1} input=5401 run=2 branch=1 operation=5402 tick=0")
    expected.append(f"verified={len(expected)+1} input=6187 run=3 branch=1 operation=6188 tick=0")
    require(verified == expected, "lost or reordered runway frame")
    require(not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", result), "GPU validation failed")
    if device == "metal":
        require("Metal API Validation Enabled" in result, "no Metal validation")


if __name__ == "__main__":
    main()
