#!/usr/bin/env python3
"""BG-05/09. Independent attitude passage and geometric wake sensitivity for ft-card-v5 through v7.

Run with the big-gasser-123 directory produced by research/flight-test/run.py.
The card integrates body p at 240 Hz. Here the lower-rate attitude samples
bracket the first upright bank passage. No control authority is inferred.
"""
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODEL = ROOT / 'app/data/aircraft/big_gasser_123.json'
GEOMETRY = ROOT / 'assets/aircraft/big-gasser-123/geometry.json'
STEP_S = 0.25  # _roll_rate in research/flight-test/flight_test.gd


def exposure(geometry):
    """Neutral plane at the hinge root. Sweep, swirl and wake distortion are unresolved."""
    x, y, z = geometry['articulations']['aileron_left_hinge']['rest_translation']
    hub_x, hub_y, hub_z = geometry['thrust']['rest_translation']
    radius = geometry['thrust']['propeller_diameter']['value'] / 2
    # End of the moving film in original Blender metres, from the BG-00 audit.
    tip = .5135 * geometry['dimensions']['source_scale']
    root, offset, downstream = abs(x - hub_x), abs(y - hub_y), hub_z - z
    if not 0 < root < tip or downstream <= 0 or radius <= 0:
        raise ValueError('unexpected wing or propeller geometry')
    contracted = radius / math.sqrt(1 + downstream / math.hypot(downstream, radius))
    for label, extent in [('ideal', contracted), ('disk', radius), ('disk +10%', 1.1 * radius)]:
        edge = math.sqrt(max(0., extent**2 - offset**2))
        overlap = max(0., min(tip, edge) - root)
        yield label, extent, overlap, overlap / (tip - root)


def passage(rows, side):
    """Reject undersampling, wrong commands and ambiguous near-vertical attitudes."""
    if len(rows) < 2 or rows[0]['t_s'] != 0. or side not in (-1, 1):
        raise ValueError('missing start or invalid direction')
    previous = rows[0]
    trim = previous['cmd_roll']
    command = max(-1., min(1., trim + side))
    bank = 0.
    for row in rows[1:]:
        dt = row['t_s'] - previous['t_s']
        delta = math.remainder(row['roll_deg'] - previous['roll_deg'], 360.)
        if not 0 < dt <= .051 or not abs(delta) < 90 or not abs(row['pitch_deg']) < 80:
            raise ValueError('cannot unwrap this attitude history')
        # Logged commands describe the preceding integration interval.
        expected = command if row['t_s'] > STEP_S else trim
        if not math.isclose(row['cmd_roll'], expected, abs_tol=1e-6):
            raise ValueError('expected a sustained signed full-aileron step')
        current = bank + side * delta
        if current >= 360:
            fraction = (360 - bank) / (current - bank)
            def at(key):
                return previous[key] + fraction * (row[key] - previous[key])
            return dict(elapsed_s=at('t_s') - STEP_S, bracket_s=dt,
                        height_lost_m=rows[0]['alt_m'] - at('alt_m'), pitch_deg=at('pitch_deg'))
        previous, bank = row, current
    raise ValueError('incomplete roll')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('card', type=Path)
    card = parser.parse_args().card
    identity = hashlib.sha256(MODEL.read_bytes()).hexdigest()
    profile = json.loads((card / 'profile.json').read_bytes())
    if profile['format'] not in ('ft-card-v5', 'ft-card-v6', 'ft-card-v7') or (
            profile['aircraft'], profile['aircraft_input_sha256']) != ('big-gasser-123', identity):
        raise ValueError('wrong card or aircraft revision')
    for label, radius, length, fraction in exposure(json.loads(GEOMETRY.read_bytes())):
        print(f'{label:10s} radius {radius:.4f} m, direct overlap {length*1000:.1f} mm ({fraction:.1%})')
    # The low and high stations follow measured stall speed and Vmax.
    rows = profile['results']['roll_rate']['table']
    speeds = sorted({round(row['speed_mps']) for row in rows})
    if len(speeds) != 3 or any({row['direction'] for row in rows if round(row['speed_mps']) == speed}
                               != {'left', 'right'} for speed in speeds):
        raise ValueError('expected three paired roll stations')
    for speed in speeds:
        for direction, side in [('left', -1), ('right', 1)]:
            path = card / f'roll_rate_{speed}mps_{direction}.csv'
            lines = path.read_text(encoding='utf8').splitlines()
            if f'# aircraft_input_sha256: "{identity}"' not in lines:
                raise ValueError(f'stale trace {path}')
            reader = csv.DictReader(line for line in lines if not line.startswith('#'))
            rows = [{k: float(row[k]) for k in ('t_s', 'speed_mps', 'pitch_deg', 'roll_deg', 'alt_m', 'cmd_roll')}
                    for row in reader]
            result = passage(rows, side)
            print(f"{direction:5s} {rows[0]['speed_mps']:.2f} m/s, "
                  f"upright {result['elapsed_s']:.3f} s (bracket {result['bracket_s']:.3f} s), "
                  f"lost {result['height_lost_m']:.1f} m, pitch {result['pitch_deg']:+.1f} deg")


if __name__ == '__main__':
    main()
