"""Rebuild car contact sounds from retained CC0 recordings with the AUD-15 filters."""
import argparse
import json
from pathlib import Path

import miniaudio
import numpy as np

from import_landing_gear import RATE, ROOT, _impact, _loop, sha, wav_bytes

INPUT = ROOT / 'research/audio/RCV-51'
OUTPUT = ROOT / 'app/assets/audio/cars'
# name, input, start, duration, crossfade (zero for one-shots), high-pass, low-pass, RMS
CUTS = [
    ('grass', 'grass', 3.15, 5.1, .46, 1550, 7100, .047),
    ('dirt', 'loose', 3.2, 4.2, .38, 115, 6800, .053),
    ('spray', 'wet', 20.23, 2.38, .29, 860, 6400, .047),
    ('mud', 'mud', 7.16, 2.94, .29, 120, 4300, .05),
    ('resonance', 'rcrail', .57, 1.19, 0, 80, 2400, .092),
    ('rail', 'drag', 1.32, .475, 0, 105, 7500, .088),
    ('wire', 'wire', 1.353, .88, 0, 125, 6600, .084),
    ('wood', 'oak', 0, .225, 0, 70, 6600, .094),
    ('shell', 'shell', 0, .202, 0, 75, 7200, .093),
    ('suspension', 'jump', .054, .67, 0, 80, 6100, .092),
    ('stones', 'stone', .321, .56, 0, 110, 6500, .087),
    ('rubber', 'tire', .078, .426, 0, 190, 6300, .085),
    ('entry1', 'peludo-splash1', .622, .67, 0, 90, 7600, .092),
    ('entry2', 'peludo-splash2', .658, .72, 0, 90, 7600, .092),
]


def build(check):
    if np.__version__ != '2.4.6' or miniaudio.__version__ != '1.71':
        raise RuntimeError('Install tools/audio/requirements-recordings.txt')
    sources = json.loads((INPUT / 'sources.json').read_text())
    for name, key, start, length, overlap, high, low, rms in CUTS:
        path = ROOT / sources[key]['path']
        if sha(path.read_bytes()) != sources[key]['sha256']:
            raise ValueError(f'Unexpected source bytes in {path}')
        decoded = miniaudio.decode_file(str(path), output_format=miniaudio.SampleFormat.FLOAT32,
                                        nchannels=1, sample_rate=RATE)
        samples = np.asarray(decoded.samples, dtype=np.float64)
        edit = dict(source=key, start_s=start, duration_s=length, crossfade_s=overlap,
                    highpass_hz=high, lowpass_hz=low, target_rms=rms, peak_cap=.69,
                    fade_in_s=.012 if key == "rcrail" else .0008, fade_out_s=.052)
        clip = (_loop if overlap else _impact)(samples, edit)
        if key == 'loose':
            # Keep the dirt crunch present without a single pebble dominating each lap.
            clip = .28 * np.tanh(clip / .115)
        raw, pcm = wav_bytes(clip)
        out = OUTPUT / (name + '.wav')
        if not np.isfinite(clip).all() or np.max(np.abs(pcm)) > .70 or np.std(pcm) < .01:
            raise ValueError(f'Invalid signal in {out}')
        if overlap and abs(pcm[-1] - pcm[0]) > np.quantile(np.abs(np.diff(pcm)), .999):
            raise ValueError(f'Loop discontinuity in {out}')
        if check:
            if out.read_bytes() != raw:
                raise ValueError(f'Outdated {out}')
        else:
            out.write_bytes(raw)
        print(f'{name:12} {len(pcm) / RATE:.3f}s  RMS {np.std(pcm):.4f}  peak {np.max(np.abs(pcm)):.4f}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    build(parser.parse_args().check)
