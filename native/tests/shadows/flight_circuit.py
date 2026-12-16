"""Long, untimed direct-path replay. Every recorded fourth tick, then hold and reset."""
from hashlib import sha256
from pathlib import Path
import re
import sys

from flight import require
from stik_strut import circuit
from window_pair import check_offscreen, flight_adapter, run_offscreen


COUNT = 4035
MODES = ("flight-contact", "flight-off")


def sequence(tape):
    frames = circuit(tape, range(COUNT))
    initial = frames[0].split(" initialize ")[1]
    frames += ["STIKR1 4035 1 1 16137 16136\n", "STIKA1 4036 2 1 16138 0 reset "+initial]
    return frames


def compare(frames, results, device):
    images = []
    adapter = None
    size = None
    for mode, result in zip(MODES, results):
        report = result.stdout
        require(re.findall(r"\bmode=([^ ]+)", report) == [mode], f"wrong mode for {mode}")
        target = re.findall(r"target=(\d+x\d+) window=0", report)
        require(len(target) == 1 and (size is None or size == target), "changed circuit resolution")
        size = target
        if adapter is None:
            adapter = flight_adapter(report, device)
        hashes = check_offscreen(result, mode, frames, True, device, adapter=adapter)
        require(hashes[-2] == hashes[-3] and hashes[-1] == hashes[0] != hashes[-3],
                f"{mode} hold or reset mismatch")
        flight = hashes[:COUNT]
        repeats = [i for i in range(1, COUNT) if flight[i] == flight[i-1]]
        require(not repeats, f"{mode} repeated image at {repeats[:5]}")
        images.append(flight)
        digest = sha256(b"".join(bytes.fromhex(value) for value in flight)).hexdigest()
        print(f"{mode} target={size[0]} images={len(flight)} unique={len(set(flight))} sha256={digest}")
    require(len(images) == 2, "incomplete circuit pair")
    same = [i for i in range(COUNT) if images[0][i] == images[1][i]]
    require(not same, f"no visible shadow difference at {same[:5]}")
    print(f"PASS {COUNT} circuit pairs plus hold and reset, offscreen only")


def main(host, asset, tape, device):
    require(sha256(Path(asset).read_bytes()).hexdigest() ==
            "a41e47290dbeadd42ccc05076b319d99295ede4cbfa2dd03dfba7ad8c48a8a73", "changed circuit asset")
    frames = sequence(tape)
    results = (run_offscreen(host, asset, mode, frames, True, device, timeout=1800) for mode in MODES)
    compare(frames, results, device)


if __name__ == "__main__":
    main(*sys.argv[1:])
