# Corsair finish references and source checks

**UI-FS-07 · 12 December 2026** · [Build order and visual tests](../plans/earned-aircraft-finishes.md) · [Source revision cf1e9bfb](https://github.com/bultodepapas/OpenRCsimulator/tree/cf1e9bfb4d9d6859efe80ff1daaccff2d8f4105c)

## Reference board

Use the **Gears of War 3** examples to judge how much of a finish reads in one glance. The links are viewing references. Keep all patterns, masks and animation original to the Corsair. The video times come from the [Capturas Gaming chapter index](https://www.youtube.com/watch?v=coiNDpZ5D3g). They do not establish the original renderer's technique.

| Look at | Question for the artist | Application to the F4U |
| --- | --- | --- |
| [Gold / Flaming stills](https://mygears3.weebly.com/gold--flaming.html) · [Full image](https://mygears3.weebly.com/uploads/3/1/7/0/31708919/9008963_orig.jpg) · [Gold at 00:00](https://www.youtube.com/watch?v=coiNDpZ5D3g&t=0s) | How much uninterrupted bright surface survives at thumbnail size? | Let the entire cowl and each gull bend catch light. Confine engraved detail to the tail band. |
| [Team Pulse stills](https://mygears3.weebly.com/team-pulse.html) · [Full image](https://mygears3.weebly.com/uploads/3/1/7/0/31708919/1915166_orig.jpg) · [15:17](https://www.youtube.com/watch?v=coiNDpZ5D3g&t=917s) · [Rainbow at 20:48](https://www.youtube.com/watch?v=coiNDpZ5D3g&t=1248s) | How little colored detail can carry a sense of changing light? | Use short spectral flashes at moving facet boundaries. Keep most of Diamond nearly colorless. |
| [Liquid Metal at 48:14](https://www.youtube.com/watch?v=coiNDpZ5D3g&t=2894s) · [Xbox listing](https://www.xbox.com/en-US/games/store/gears-of-war-3-season-pass/BP0MGTDNQP50/0001) | Does the surface still look alive if the vehicle stops? | Move reflected shapes across fixed embossed seams. Design the current around the inverted gull wing. |
| [Onyx / Flaming stills](https://mygears3.weebly.com/onyx--flaming.html) · [Full image](https://mygears3.weebly.com/uploads/3/1/7/0/31708919/_4131265_orig.jpg) · [Flame at 02:50](https://www.youtube.com/watch?v=coiNDpZ5D3g&t=170s) · [Imulsion at 22:12](https://www.youtube.com/watch?v=coiNDpZ5D3g&t=1332s) | Where does the dark mass interrupt the bright flow? | Split a hot tongue around two black islands. Leave the tips and control boundaries still. |

For the physical appearance, compare [GIA's diamond cut illustrations](https://4cs.gia.edu/interactive-4cs/cut/) for brightness, fire and scintillation and [USGS photography of Kīlauea](https://www.usgs.gov/media/images/active-lava-lake-summit-kilauea-volcano) for a crust broken by narrow incandescent channels. Use [Filament's metal colors](https://google.github.io/filament/main/materials.html) as a starting point for gold. Neither the photographs nor the game images are texture sources.

## What the source mesh proves

At the revision above, [Midnight](../../app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb) is 20,026,424 bytes with SHA-256 `9fa3b86a9b33cdc16eefde328b347bb8af2c4191684f4c7db922acf7ba2c0851`. The source has 14 materials. The four painted groups cover **30 primitives on 28 nodes, 237,877 indexed triangles**. Each has positions, normals, tangents and UV0. All four are opaque. Their common normal, occlusion/roughness/metallic and base color image indices are 0, 1 and 2 respectively. Replace only approved material bindings. Shared image edits can affect other parts.

Run from the repository root. The inspection used Python 3.12.16, NumPy 2.3.5 and Pillow 13.0.0 outside the pinned engine build.

```bash
g=app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb
python3 tools/skins/glb_inspect.py "$g"
for slot in paint_wing paint_body paint_tail paint_wing_tip paint_wing,paint_body,paint_tail,paint_wing_tip
do
    python3 tools/skins/paint_audit.py "$g" "$slot" 2048x2048
done
```

| Group | Primitives | Area in m² | p10 / median px per mm | Mixed bins | Height for 20 px at p10 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Wing | 17 | 4.630 | 0.38 / 0.40 | 4.7% | 53 mm |
| Body | 7 | 2.514 | 0.35 / 0.39 | 5.2% | 57 mm |
| Tail | 4 | 0.991 | 0.39 / 0.40 | 3.6% | 51 mm |
| Tips | 2 | 0.182 | 0.38 / 0.39 | 4.2% | 53 mm |
| All | 30 | 8.317 | 0.37 / 0.40 | 4.7% | 55 mm |

[The audit](../../tools/skins/paint_audit.py) estimates area-weighted texel density. Its mixed-bin warning uses wrapped triangle centers and up/down normals on a 512² grid. Check UV charts and seams separately. At these densities a 2 mm lava vein can occupy less than one texel even before mip selection. Start the main channels at 15–25 mm and the larger facet faces at 50–100 mm. Verify against actual display resolution.

### Four indices need an import check

Walking the active GLB scene and comparing the multiset of **node path and paint material** against [the customization registry](../../app/data/aircraft_customization.json#L235-L411) matches all 30. Including the numeric surface gives **26 matches and four differences**. Both columns use zero-based numbers.

| Node under `F4UCorsair` | Paint | GLB primitive | Registered surface | Raw source at that registered number |
| --- | --- | ---: | ---: | --- |
| `wing_left_fixed` | wing | 2 | 0 | `nav_left` |
| `wing_left_fixed` | wing_tip | 4 | 3 | `gear_inner_coat` |
| `wing_right_fixed` | wing | 1 | 0 | `nav_right` |
| `wing_right_fixed` | wing_tip | 3 | 2 | `gear_inner_coat` |

This is a difference between representations. Its cause and runtime effect remain unverified. Do not edit the registry on this evidence. Inspect each imported surface and its original material before painting. Preserve both sides of the mapping in the test fixture. The [scene import settings](../../app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb.import) and [model builder](../../app/aircraft/imported_model.gd) are part of that test.

Reproduce the source comparison with the Python standard library from the repository root.

```python
import json, struct
from pathlib import Path

b = Path("app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb").read_bytes()
d = json.loads(b[20:20 + struct.unpack_from("<I", b, 12)[0]])
registry = json.loads(Path("app/data/aircraft_customization.json").read_bytes())
family = next(f for f in registry["families"] if f["visual_family"] == "f4u-corsair-250")
expected = [(t["node_path"], t["surface"], "paint_" + s["id"])
            for s in family["paint_slots"] for t in s["targets"] if t["kind"] == "standard_albedo"]
actual = []
def visit(i, prefix=""):
    node = d["nodes"][i]
    path = prefix + node["name"]
    if "mesh" in node:
        for j, p in enumerate(d["meshes"][node["mesh"]]["primitives"]):
            name = d["materials"][p["material"]]["name"]
            if name.startswith("paint_"):
                actual.append((path, j, name))
    for child in node.get("children", []):
        visit(child, path + "/")

for root in d["scenes"][d.get("scene", 0)]["nodes"]:
    visit(root)
assert len(actual) == len(expected) == 30
assert sorted((p, m) for p, _, m in expected) == sorted((p, m) for p, _, m in actual)
print(sorted(set(actual) - set(expected)))
```

## Clock arithmetic

The [flight clock](../../app/render/shader_clock.gd) wraps at 1,024 seconds. The [two-sample flow proposal](../plans/earned-aircraft-finishes.md#f4-one-motion-path) uses 8 s and 16 s periods. The first probe checked only for return after a full period and missed a half-period repeat. The two samplers trade places halfway through a phase cycle, so the corrected inputs are 64 and 32 phase cycles per wrap. This scalar check samples a periodic signal through both warped coordinates over the full wrap. It probes five initial offsets and compares each tick with the same tick one period later.

```python
from math import sin, tau

def signal(t, k, bias):
    p = (k * ((t % 245760) / 245760) + bias) % 1
    q = (p + 0.5) % 1
    x = 1 - abs(2 * p - 1)
    w = x * x * (3 - 2 * x)
    def sample(u):
        return sin(tau * (0.31 + 0.14 * (u - 0.5)))
    return w * sample(p) + (1 - w) * sample(q)

for k in (32, 64):
    for bias in (0, 0.17, 0.499, 0.5, 0.98):
        period = 245760 // (2 * k)
        a = [signal(t, k, bias) for t in range(245760)]
        def difference(dt):
            return max(abs(v - a[(i + dt) % len(a)]) for i, v in enumerate(a))
        assert difference(period) < 1e-12
        assert difference(period // 2) > 0.01
        assert difference(1) < 0.000085
```

The ten binary64 cases passed. Maximum absolute error at the intended period was below 3.3 × 10⁻¹⁵. For each case the maximum half-period difference exceeded 0.038, ruling out the early repeat for this signal. The largest adjacent change was below 0.000085, including the wrap. GPU precision, texture filtering, actual motion, Godot import order, frame cost and user acceptance require their own tests.

## Five effects source checks

**UI-FS-07 · 12 December 2026** · [Five rare aircraft effects](../plans/aircraft-effects.md) · [Source d927e436](https://github.com/bultodepapas/OpenRCsimulator/tree/d927e43668af861f71c4d4483ddd1f7bac646423)

For Sun Eater, I cut two planes normal to model Z through the same Midnight GLB identified above. The [existing reader](../../tools/skins/build_vehicle_paints.py#L421-L450) applies scene transforms. Nose is −Z. The front cowl vertex is at −0.363799 m. The engine reaches −0.416021 m. The authored blades span −0.469333 to −0.436215 m. These are neutral source coordinates.

| Plane in meters | Primitives crossing | Cut triangles | Maximum intersection radius | Decision |
| --- | --- | ---: | ---: | --- |
| −0.365 | Engine face | 192 | 49.003 mm | Try a 52 mm central opening aligned just ahead of the cowl. Check it from oblique views. |
| −0.425 | Rotor alloy | 157 | 50.513 mm | This location cuts the hub and places a ring visibly ahead of the lip. Prefer the first position. |

The [manifest diameter](../../app/data/aircraft_models/f4u-corsair-250.json#L143-L149) is 0.9003021457 m. The [stock propeller input](../../app/data/aircraft/f4u_corsair_250.json#L2005-L2011) is 0.762 m. [Builder scaling](../../app/render/airplane.gd#L369-L381) therefore has an expected transverse ratio of about 0.84638. Use the imported, configured rotor for clearance and blur tests. The cuts cover the source asset only. They do not prove imported geometry, actual blade visibility, depth precision or performance.

Reproduce from the repository root with the Python environment described above.

```python
import sys
from pathlib import Path
import numpy as np
sys.path.insert(0, "tools/skins")
import build_vehicle_paints as kit

g = Path("app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb")
doc, _ = kit.read_glb(g)
assert all("TEXCOORD_0" in p["attributes"] for m in doc["meshes"] for p in m["primitives"])
materials = [m["name"] for m in doc["materials"]]
for z in (-0.365, -0.425):
    print("Plane at", z)
    for node in (n["name"] for n in doc["nodes"] if "mesh" in n):
        for mat, x, _, _, idx in kit.scene_primitives(g, materials, mesh_nodes=[node]):
            tri = x[idx]
            cut = tri[(tri[:,:,2].min(1) <= z) & (tri[:,:,2].max(1) >= z)]
            if node in ("cowl", "engine_face", "propeller_rotor") or len(cut):
                print(node, mat, x[:,2].min(), x[:,2].max(), len(cut))
            if not len(cut):
                continue
            a, b = cut.reshape(-1, 3), np.roll(cut, -1, axis=1).reshape(-1, 3)
            hit = (a[:,2] < z) != (b[:,2] < z)
            a, b = a[hit], b[hit]
            p = a + (b-a) * ((z-a[:,2]) / (b[:,2]-a[:,2]))[:,None]
            print("max edge radius", np.linalg.norm(p[:,:2], axis=1).max())
```

### Arithmetic controls for the five effects

With the [pilot camera projection](../../app/render/pilot_camera.gd#L27-L38), a 134 mm radius at 1080p and 50° vertical FOV spans 24 px at 6.47 m and 18 px at 8.62 m. The Sun Eater polynomial increased across 15,000 sampled intervals. An ideal distant tip lands at 1.193144 reference radii on the inner image. For Reactor Green, a coordinated 60° right turn produced zero lateral and 2 g bellyward apparent down within 10⁻¹² in the center fixture. All 360 cut directions bisected the symmetric sample cloud. In the Pilot Inside fixture, two contacts 37 ticks apart crossed the clock wrap with exact 240 and 480 tick delays at three frame groupings.

These are arithmetic controls. The symmetric point cloud cannot validate the volume of an arbitrary tapered mesh. The 482-slot delay loop also checks the preceding interpolation sample. A 481-slot control overwrites the required t−481 stamp when the latest sample is written first. This checks integer indexing, without running a renderer or contact classifier. None of these checks qualifies a flight build.

```python
from math import pi, cos, sin, sqrt, tan
from itertools import product

for pixels in (24,18):
    print("Lip distance", 0.134 * 1080 / (2*pixels*tan(25*pi/180)))

def b(r):
    if r < 2:
        return 4.8 * (r - 4/r)
    if r >= 2.5:
        return r
    t = 2 * (r - 2)
    return 4.8*t - 2.6*t*t + 0.3*t*t*t

assert all(b(1 + (k+1)/10000) > b(1 + k/10000) for k in range(15000))
a = 1.38889 / 0.134 / 4.8
r = 8 / (sqrt(a*a + 16) + a)
assert abs(b(r) + 1.38889/0.134) < 1e-12
print("Tip radius in lens units", r)
print("Stock transverse prop scale", 0.762 / 0.9003021457332075)

# Right bank. Apparent down in a coordinated turn in world right/up axes.
roll = pi / 3
down = (-sin(roll)/cos(roll), -1)
right = (cos(roll), -sin(roll))
belly = (-sin(roll), -cos(roll))
def dot(a, b):
    return sum(x*y for x,y in zip(a,b))
assert abs(dot(down, right)) < 1e-12 and abs(dot(down, belly)-2) < 1e-12

# Symmetric test bay with equal-volume samples. Split coplanar samples equally.
points = list(product(range(-7,8,2), range(-3,4,2), range(-9,10,2)))
for k in range(360):
    a = pi * k / 180
    n = (cos(a), sin(a), sin(3*a))
    side = [dot(n, p) for p in points]
    assert sum(1 if x < 0 else 0.5 if x == 0 else 0 for x in side) == len(points)/2

# Two delayed events. Write current tick before reading. Include a bounce and clock wrap.
T = 245700
events = [T, T+37]
for fps in (30,60,120):
    ring = [None]*482
    hits = []
    for frame in range(0, T+528, 240//fps):
        for t in range(frame, frame+240//fps):
            ring[t%482] = (t, t in events)
            for lag in (240,480):
                if t >= lag:
                    stamp, contact = ring[(t-lag)%482]
                    assert stamp == t-lag
                    if t > lag:
                        assert ring[(t-lag-1)%482][0] == t-lag-1
                    if contact:
                        hits.append(t)
    assert hits == [T+240,T+277,T+480,T+517]
print("Turn, 360 directions and three presentation schedules passed")
```
