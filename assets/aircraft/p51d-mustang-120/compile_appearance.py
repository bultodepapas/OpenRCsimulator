"""Compile the P-51D finish parameters (appearance.json) into a dependency-free Godot constant.

The shader that draws them lives in app/aircraft/p51d_skin_surface.gdshaderinc. Run --check to detect a stale copy.
"""
import argparse
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TARGET = ROOT / 'app/aircraft/p51d_appearance.gd'


def validate(d):
    assert d['kind'] == 'estimated' and d['source'] and d['purpose']
    assert all(re.fullmatch(r'#[0-9a-f]{6}', c) for c in d['colors'].values())
    m = d['metal']
    lo, hi = m['roughness_range']
    assert 0.4 <= m['metallic'] <= 1.0 and 0.1 <= lo < hi <= 0.6 and 0 <= m['tone_variation'] <= 1
    lo, hi = m['wing_roughness_range']
    assert 0.3 <= m['wing_metallic'] <= 1.0 and 0.1 <= lo < hi <= 0.6 and 0 <= m['mottle'] <= 0.1
    p = d['panel_lines']
    assert 0 < p['width_m'] <= 0.004 and 0 < p['darkening'] <= 1 and 0 < p['rivet_radius_m'] < p['rivet_pitch_m'] / 4 and 0 <= p['rivet_darkening'] <= 0.5
    f = d['fuselage']
    assert f['major_z_m'] == sorted(f['major_z_m']) and len(f['major_z_m']) <= 8 and 0.05 < f['pitch_m'] < 0.5
    assert list(f['dividers_zy_m']) == ['firewall', 'cabin', 'tail', 'cowl_upper', 'cowl_lower', 'longeron_upper', 'longeron_lower'], 'p51d_finish.gd reads them in this order'
    assert len(f['joints_zy_m']) <= 12 and len(f['covers_zy_m']) <= 4 and all(len(r) == 4 for r in [*f['dividers_zy_m'].values(), *f['joints_zy_m'], *f['covers_zy_m']])
    assert len(f['filter_plate_zy_m']) == 4 and len(f['filter_holes']) == 3 and abs(f['filter_tilt_deg']) < 45
    s = f['fasteners']
    assert 0 < s['radius_m'] < s['row_offset_m'] < 0.01 and list(s['divider_spacing_m']) == list(f['dividers_zy_m']) and len(s['joint_spacing_m']) == len(f['joints_zy_m'])
    assert all(p == 0 or 0.015 < abs(p) < 0.1 for p in [*s['divider_spacing_m'].values(), *s['joint_spacing_m']])
    w = d['wing']
    assert 0.03 < w['rib_pitch_m'] < 0.3 and all(0 < c < 0.79 for c in w['spar_chord_fractions']), 'spars stay ahead of the aileron hinge (0.79 chord)'
    assert len(w['joint_spans_m']) == 3 and w['joint_spans_m'] == sorted(w['joint_spans_m']) and 0 < w['joint_chord_fraction'] < 0.6
    for r in (w['gun_bay_span_chord'], w['tank_door_span_chord']):
        assert r[0] < r[1] and 0 < r[2] < r[3] < 0.79
    assert len(w['servo_covers_span_z_m']) == 4 and all(0.01 < h < 0.06 for h in w['servo_cover_half_m'] + d['tail']['servo_cover_half_m'])
    assert 0 < d['tail']['stab_joint_chord_fraction'] < 0.5 and len(d['tail']['fin_joint_zy_m']) == 4
    assert 0.03 < d['tail']['pitch_m'] < 0.3 and 0 < d['tail']['spar_fraction'] < 0.65


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    data = json.loads((HERE / 'appearance.json').read_text())
    validate(data)
    output = '# Generated from assets/aircraft/p51d-mustang-120/appearance.json; edit that source.\n'
    output += '# Finish parameters only (artistic estimate); p51d_finish.gd hands them to the skin shaders.\nextends RefCounted\n\nconst DATA := '
    output += json.dumps(data, ensure_ascii=False, indent='\t') + '\n'
    if args.check:
        assert TARGET.read_text() == output, 'Stale appearance data: run compile_appearance.py'
        print('P-51 appearance source/runtime: identical')
    else:
        TARGET.write_text(output)
        print(TARGET.relative_to(ROOT))


if __name__ == '__main__':
    main()
