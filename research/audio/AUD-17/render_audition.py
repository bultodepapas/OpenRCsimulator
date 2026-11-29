"""Render stereo listening sketches from the AUD-17 authoring library."""
import argparse
import json
from pathlib import Path
import subprocess

import miniaudio
import numpy as np

LIBRARY = Path(__file__).resolve().parents[3] / "app/assets/audio/field-recordings"
RATE = 48000

# Timeline start, source ID, source start, length, RMS dBFS, fade in/out,
# stereo position (None preserves recorded stereo, a pair moves a mono emitter).
TAKES = [
    (0, "bsb_0908", 9, 28, -35, 2, 3, None),
    (2, "inat_1900028", 0, 6.7, -24, 0.15, 0.25, (-0.45, -0.45)),
    (11, "inat_497150", 0, 5.6, -27, 0.2, 0.3, (0.58, 0.58)),
    (20, "inat_1347175", 0, 4.2, -27, 0.1, 0.25, (-0.12, -0.12)),
    (24, "bsb_0904", 35, 27, -31, 3, 4, None),
    (28, "bsb_0908", 40, 19, -29, 3, 4, None),
    (29, "fs_330639", 4, 8, -34, 1.0, 0.6, (-0.55, -0.55)),
    (35, "bsb_1788", 0, 0.75, -27, 0.01, 0.06, (0.49, 0.49)),
    (37.4, "bsb_1791", 0, 1.38, -29, 0.02, 0.08, (0.49, 0.49)),
    (44, "fs_571077", 2, 2.5, -25, 0.55, 0.65, (-0.90, 0.78)),
    (48, "nps_crickets", 2, 27, -33, 3, 3, None),
    (52, "inat_1650956", 0.15, 8.5, -31, 0.8, 1.7, (-0.52, -0.52)),
    (61, "inat_1210136", 0.1, 6.5, -32, 0.9, 1.1, (0.45, 0.45)),
    (68, "fs_662970", 6, 2.0, -27, 0.45, 0.5, (0.91, -0.73)),
]

CLUB_TAKES = [
    (0, "bsb_0869", 26, 39, -39, 1.2, 5, None),
    (0.5, "bsb_2987", 0, 16.3, -30, 0.5, 0.8, None),
    (9.5, "fs_705723", 0, 1.29, -32, 0.01, 0.1, (-0.52, -0.52)),
    (11.8, "bsb_0510", 1, 4.2, -29, 0.25, 0.35, (0.12, 0.48)),
    (15.3, "bsb_1526", 0, 3.8, -27, 0.03, 0.12, (0.50, 0.50)),
    (20.0, "bsb_0189", 0, 24.3, -28, 0.02, 0.8, (0.50, 0.50)),
    (31.8, "bsb_1862", 0, 2.05, -30, 0.03, 0.12, (-0.38, -0.38)),
    (34.4, "fs_761066", 0.1, 4.9, -30, 0.2, 0.35, (-0.38, -0.38)),
    (38.2, "fs_277453", 23, 13.8, -29, 2, 3.5, None),
    (46.2, "fs_180948", 4, 8.8, -31, 1.4, 1.7, (0.40, 0.40)),
]


def render(files, takes, length):
    mix = np.zeros((length * RATE, 2))
    for start, key, offset, seconds, db, attack, release, pan in takes:
        channels = 2 if pan is None else 1
        audio = miniaudio.decode_file(str(files[key]), nchannels=channels, sample_rate=RATE,
                                      output_format=miniaudio.SampleFormat.FLOAT32)
        samples = np.asarray(audio.samples).reshape(-1, channels)
        count = round(seconds * RATE)
        take = samples[round(offset * RATE):round(offset * RATE) + count].astype(np.float64)
        if len(take) != count or not np.isfinite(take).all():
            raise ValueError(f"Incomplete source interval for {key}")
        take -= take.mean(axis=0)
        rms = np.sqrt(np.mean(take ** 2))
        if rms == 0:
            raise ValueError(f"Silent source interval for {key}")
        take *= min(10 ** (db / 20) / rms, 0.58 / np.abs(take).max())
        t = np.arange(count) / RATE
        envelope = np.minimum(1, np.minimum(t / attack, (seconds - t) / release))
        take *= envelope[:, None]
        if pan is not None:
            angle = (np.linspace(*pan, count) + 1) * np.pi / 4
            take = take * np.column_stack((np.cos(angle), np.sin(angle)))
        first = round(start * RATE)
        mix[first:first + count] += take
    if np.max(np.abs(mix)) >= 0.95:
        raise ValueError("Insufficient peak headroom")
    return mix.astype("<f4")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--scene", choices=("field", "club"), default="field")
    args = parser.parse_args()
    takes, length = (CLUB_TAKES, 55) if args.scene == "club" else (TAKES, 75)
    assets = json.loads((LIBRARY / "catalog.json").read_text(encoding="utf-8"))["assets"]
    files = {row["id"]: LIBRARY / row["file"] for row in assets}
    used = {take[1] for take in takes}
    credits = ["OpenRC audition edit. Excerpted, faded, panned and mixed for stereo."]
    for row in assets:
        if row["id"] in used:
            creator = row.get("attribution", row["creator"])
            credits.append(f'{row["title"]} — {creator}. {row["source_page"]} {row["license_url"]}')
    subprocess.run([str(args.ffmpeg), "-nostdin", "-v", "error", "-n", "-f", "f32le",
                    "-ar", str(RATE), "-ac", "2", "-i", "pipe:0", "-c:a", "libvorbis",
                    "-q:a", "6", "-fflags", "+bitexact", "-metadata", f"title=OpenRC {args.scene} ambience audition",
                    "-metadata", "comment=" + "\n".join(credits), str(args.out)],
                   input=render(files, takes, length).tobytes(), check=True)
