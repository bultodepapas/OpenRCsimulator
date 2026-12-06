"""Check the committed sky table and translated shader formulas; no GPU emulation."""
import itertools
import json
import math
import struct
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]) if len(sys.argv) == 2 else Path(__file__).resolve().parents[4]
rows = json.loads((ROOT / "app/data/sky/sky_table.json").read_text())["rows"]

def f32(value):
    return struct.unpack("<f", struct.pack("<f", value))[0]

def length(values):
    return f32(math.sqrt(sum(f32(x*x) for x in values)))

def unit_look(azimuth, elevation):
    azi, ele = map(math.radians, (azimuth, elevation))
    return tuple(map(f32, (math.cos(azi)*math.cos(ele), math.sin(ele), math.sin(azi)*math.cos(ele))))

def evaluate(rgb, ray, light, k, height):
    horizontal = max(length((ray[0], ray[2])), f32(1e-4))
    light_x, light_z = f32(light[0] + f32(1e-6)), light[2]
    length_xz = length((light_x, light_z))
    dot = f32(f32(f32(ray[0]/horizontal)*f32(light_x/length_xz)) +
              f32(f32(ray[2]/horizontal)*f32(light_z/length_xz)))
    power = f32(max(dot, 0.0)**f32(k))
    elevation = max(f32(math.asin(max(-1.0,min(ray[1],1.0)))),0.0)
    decay = f32(math.exp(f32(-elevation/f32(height))))
    return tuple(f32(f32(c*power)*decay) for c in rgb)

def guarded(rgb, ray, light, k, height):
    if all(c == 0 for c in rgb):
        return (0.,0.,0.)
    return evaluate(rgb, ray, light, k, height)

def bit_pattern(rgb):
    return struct.pack("<fff", *rgb)

rays = [unit_look(az, el) for az,el in itertools.product(range(-180,181,15),(-90,-30,-1,0,1,15,45,90))]
rays.extend(((0.,0.,0.),(0.,1.,0.),(0.,-1.,0.),(1e-20,1.,0.)))
lights = [unit_look(az,0) for az in range(0,360,45)]
zero = (0.,0.,0.)
tiny = (f32(2**-126),0.,0.)
darkest = tuple(map(f32, rows[0]["lobe"]))
row = next(r for r in rows if r["elevation_deg"] == -6)
shapes = [(8.,1.5708),(row["lobe_k"],math.radians(row["lobe_height_deg"]))]
cases = 0
for ray,light,rgb,shape in itertools.product(rays,lights,[zero,tiny,darkest,(0.,0.,0.4),(0.5,0.25,0.1)],shapes):
    before = evaluate(rgb, ray, light, *shape)
    after = guarded(rgb, ray, light, *shape)
    assert bit_pattern(before) == bit_pattern(after)
    cases += 1
print("translated finite cases with identical RGB binary32 encodings", cases)
print("LUT rows", len(rows), "shape ranges", [(min(r[key] for r in rows), max(r[key] for r in rows)) for key in ("lobe_k","lobe_height_deg")])
print("dim raw LUT RGB preserved on axis", guarded(darkest,(1.,0.,0.),(1.,0.,0.),*shapes[0]))
assert guarded(tiny,(1.,0.,0.),(1.,0.,0.),*shapes[0]) == tiny
assert all(x == 0 for x in (-0.,0.,-0.))
assert not all(x == 0 for x in (float("nan"),0.,0.))
for offset in (0,30,45,90):
    ray = unit_look(offset,-3.)
    light = (1.,0.,0.)
    old = evaluate((1.,1.,1.),ray,light,*shapes[0])[0]
    canon = evaluate((1.,1.,1.),ray,light,*shapes[1])[0]
    print(f"-6 degree sun; {offset} degree bearing offset: old={old:.8g}, canonical={canon:.8g}")
