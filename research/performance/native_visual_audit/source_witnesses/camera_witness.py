"""Render-free, source-guarded geometric witnesses. Run from the repository root."""
import json
import math
import re
from pathlib import Path

def read(name):
    return Path(name).read_text(encoding="utf-8")

def dot(a, b):
    return sum(x * y for x, y in zip(a, b))

def orthogonal_up(up, forward):
    rejection = [y - x * dot(up, forward) for y, x in zip(up, forward)]
    length = math.sqrt(dot(rejection, rejection))
    return [v / length for v in rejection]

def elevation_forward(elevation_deg, azimuth_deg):
    elevation = math.radians(elevation_deg)
    azimuth = math.radians(azimuth_deg)
    return [math.cos(elevation) * math.sin(azimuth), math.sin(elevation),
            -math.cos(elevation) * math.cos(azimuth)]

pilot = read("app/render/pilot_camera.gd")
math_source = read("app/render/camera/camera_math.gd")
magnifier = read("app/render/camera/magnifier.gd")
quad = read("app/vehicles/multirotor/multirotor_camera.gd")
assert "direction.cross(Vector3.UP).is_zero_approx()" in pilot
assert "camera.look_at(target, Vector3.UP)" in pilot
assert 'fallback_up := Vector3.FORWARD' in math_source
assert 'absf(forward.dot(Vector3.UP)) < 0.999 else fallback_up' in math_source
assert 'CameraMath.look_basis(at, target)' in magnifier
assert 'if line.length() > 0.01 and absf(line.normalized().dot(Vector3.UP)) < 0.999:' in quad
assert 'return {eye = target + back * CHASE_BACK_M + Vector3.UP * CHASE_UP_M, aim = target + Vector3.UP * CHASE_AIM_UP_M}' in quad
assert '2.0 * atan(0.5 * PILOT_FRAME_M / distance)' in quad
assert 'const VIEWS := ["fpv", "chase", "pilot"]' in quad
assert '_magnifier.update(_camera, pose.pos' in read("app/main.gd")
assert 'view.update(drawn, visual.fpv_mount_frd' in read("app/vehicles/multirotor/multirotor_scene.gd")
def quad_constant(name):
    return float(re.search(r"^const " + name + r" := ([0-9.]+)$", quad, re.MULTILINE).group(1))

main_up = [0, 1, 0]
north_up = [0, 0, -1]
magnifier_rows = []
for elevation, azimuth in [(87, 0), (89, 0), (89, 90), (89, 180), (89, 270)]:
    f = elevation_forward(elevation, azimuth)
    inset_up = main_up if abs(dot(f, main_up)) < .999 else north_up
    d = dot(orthogonal_up(main_up, f), orthogonal_up(inset_up, f))
    magnifier_rows.append(dict(elevation_deg=elevation, azimuth_deg=azimuth,
                               main_inset_up_dot=d, disagreement_deg=math.degrees(math.acos(max(-1, min(1, d))))))

chase_elevation = math.degrees(math.atan2(quad_constant('CHASE_AIM_UP_M') - quad_constant('CHASE_UP_M'), quad_constant('CHASE_BACK_M')))
quad_range = 30
pilot_vfov = min(quad_constant('PILOT_VFOV_MAX_DEG'), max(quad_constant('PILOT_VFOV_MIN_DEG'), math.degrees(2*math.atan(quad_constant('PILOT_FRAME_M') / (2*quad_range)))))
old_elevation = 87.4
new_elevation = 89.9
assert math.sin(math.radians(old_elevation)) < .999
assert math.sin(math.radians(new_elevation)) > .999
print(json.dumps(dict(evidence='Source-guarded numerical geometry. No engine, images, or timings.',
                      magnifier=magnifier_rows,
                      multirotor=dict(cone_half_angle_deg=math.degrees(math.acos(.999)),
                                     slant_range_m=quad_range, pilot_vertical_fov_deg=pilot_vfov,
                                     chase_elevation_deg=chase_elevation,
                                     switch_to_pilot_zenith_error_deg=90-chase_elevation,
                                     previous_pilot_elevation_deg=old_elevation,
                                     new_target_elevation_deg=new_elevation,
                                     center_offset_at_1080_px=540*math.tan(math.radians(new_elevation-old_elevation))/math.tan(math.radians(.5*pilot_vfov)))),
                 indent=2))
