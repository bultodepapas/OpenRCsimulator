"""Exercise the 512-byte live runway envelope and its ordinary pose decoder."""
import os
import re
import struct
import subprocess
import sys

from flight import require


def main():
    producer, host, source, device = sys.argv[1:]
    commands = "1 step 0.25 0.12 -0.2 0.45\n2 pause\n3 save\n4 reset\n5 restore\n"

    def capture(profile, mode):
        test = subprocess.run([producer, profile, mode], capture_output=True, text=True,
                              input=commands, check=True, timeout=10)
        require("refused" not in test.stderr, "unexpected runway refusal")
        return test.stdout.splitlines()

    def show(rows, reject=False):
        env = os.environ.copy()
        if device == "metal":
            env["MTL_DEBUG_LAYER"] = "1"
        test = subprocess.run([host,source,"flight"], input="\n".join(rows)+"\n", text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=30)
        report = test.stdout
        print(report)
        require(test.returncode==int(reject) and not re.search(
            "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug",report), "runway host failure")
        if reject:
            require("invalid airborne Stik transaction" in report and "submitted=" not in report,
                    "accepted malformed payload")
            return
        if device=="metal":
            require("Metal API Validation Enabled" in report, "no Metal validation")
        require(f"PASS {len(rows)} submissions" in report, "missing runway frame")
        return [line[line.index(" pose="):] if line.startswith("submitted=") else line
                for line in report.splitlines() if line.startswith(("submitted=", "verified="))]

    for profile in ("--runway","--soft"):
        decimal = capture(profile,"--view")
        live = capture(profile,"--live-view")
        require(len(decimal)==len(live)==4,"lost step, reset or restore")
        for original, packed in zip(decimal,live):
            a,b = original.split(),packed.split()
            require(len(packed)+1 <= 512 and b[7].startswith("@") and a[:7]==b[:7] and a[30:]==b[8:],
                    "invalid compact runway header")
            require(struct.pack(">23d", *map(float,a[7:30])).hex()==b[7][1:], "changed binary64 pose")
        require(show(decimal)==show(live), "changed raster after packing")
    token = live[0].split()[7]
    for bad in (token[:-1], token+"0", "@x"+token[2:], "@7ff8000000000000"+token[17:]):
        show([live[0].replace(token,bad)], True)
    print("PASS 512-byte live runway, binary64 pose, matched raster and malformed packets")


if __name__ == "__main__":
    main()
