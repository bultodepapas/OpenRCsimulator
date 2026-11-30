"""Offline sRGB oracle, mask bounds and lossless reference witnesses. No renderer."""
from hashlib import sha256
from io import BytesIO
from pathlib import Path
import json
import sys
import subprocess

from PIL import Image, ImageStat

REPO = str(Path(sys.argv[1])) if len(sys.argv) > 1 else str(Path(__file__).resolve().parents[4])
REV = '1d93f9075'
BASE = 'docs/research/landscape-upgrade/'
FILES = {
    'highway': ('LU-28/captures/plain_highway.png', 'ee1f6b9ff18825a8263cfe55972e2e8a0eb1ec73a95abb1b0ef135a0bd286cc8',
                {'median': (608,274,612,276), 'road': (608,288,612,290)}),
    'shore': ('LU-22-R2/accepted/lake_shore.png', '195e74263d47109c9f207cb611037528b5e3cbaa5b9d5d8a0e473cd4cd74383c',
              {'exposed': (300,333,380,351), 'sky': (320,30,370,44), 'waterline_land': (305,298,315,303)}),
    'close': ('LU-22-R2/accepted/bank_detail.png', 'da7f89418d2892674a8c9b584449698a9b8e16f138bb30b0012dc5b7a0f74422',
              {'waterline_land': (305,99,315,105), 'inland': (305,113,315,120), 'turf': (260,240,310,265)}),
}


def blob(path):
    return subprocess.check_output(['git', '-C', REPO, 'show', f'{REV}:{path}'])


def decode(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def encode(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1.0 / 2.4) - 0.055


def luma(rgb):
    return sum(a * b for a, b in zip(rgb, (0.2126, 0.7152, 0.0722)))


def blend(a, b, w):
    return [x * (1 - w) + y * w for x, y in zip(a,b)]


def smooth(lo, hi, x):
    t = min(1.0, max(0.0, (x - lo) / (hi - lo)))
    return t * t * (3 - 2 * t)


encoded = {'median': [0.29, 0.34, 0.19], 'dry': [0.40, 0.36, 0.29], 'wet': [0.27, 0.29, 0.25]}
linear = {k: list(map(decode, v)) for k, v in encoded.items()}
worst = [(0.0, 0.0)] * 3
for i in range(65537):
    w = i / 65536
    gl = blend(encoded['dry'], encoded['wet'], w)
    rd = blend(linear['dry'], linear['wet'], w)
    for j in range(3):
        delta = 255 * (encode(rd[j]) - gl[j]); worst[j] = max(worst[j], (delta, w))
    if i and any(new > old for new, old in zip(rd, previous)):
        raise ValueError('non-monotone bank channel')
    previous = rd

result = {'revision': REV, 'working_linear': linear, 'wet_dry_luma_ratio': luma(linear['wet']) / luma(linear['dry']),
          'mid_mix_linear': blend(linear['dry'], linear['wet'], .5), 'peak_codes_and_wetness_sampled': worst,
          'wet_at_shoreline_minmax': [smooth(-1.8, .6, s * .6 * .28) for s in (-1,1)],
          'min_wet_if_earth_one': smooth(-1.8,.6,-.7-.72*.6), 'max_earth_if_wet_zero': smooth(-5.,-.7,-1.8+.72*.6),
          'historic_RGB_display_code_witnesses': {}}

for scene, (path, expected, boxes) in FILES.items():
    data = blob(BASE + path)
    assert sha256(data).hexdigest() == expected
    im = Image.open(BytesIO(data)).convert('RGB')
    assert im.size == (1280, 720)
    records = {'sha256': expected}
    for k, box in boxes.items():
        r = ImageStat.Stat(im.crop(tuple(v*2 for v in box)))
        records[k] = {'box_at_640x360': box, 'mean': r.mean, 'stddev': r.stddev, 'weighted_mean_display_codes': luma(r.mean)}
    result['historic_RGB_display_code_witnesses'][scene] = records
print(json.dumps(result, indent=2))
