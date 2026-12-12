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

## Reproduce the five effects

**UI-FS-07 · 12 December 2026** · [Implementation sequence](../plans/aircraft-effects.md) · [Source revision 85d76d58](https://github.com/bultodepapas/OpenRCsimulator/tree/85d76d58df62cda03c6a272957e5cdd9d213c0de)

These tests isolate numerical decisions before engine integration. Run the [three mesh probes and the native checks](../../research/aircraft-effects/) from the repository root. The Python probes share the existing [stock paint reader](../../tools/skins/build_vehicle_paints.py#L421-L450). Keep the scripts together. The checks read the Midnight GLB identified above, verify its SHA-256 and build no replacement asset.

```bash
python3 -B research/aircraft-effects/lens_probe.py
python3 -B research/aircraft-effects/bay_probe.py
python3 -B research/aircraft-effects/anchor_probe.py
(
    set -eu
    d=$(mktemp -d)
    trap 'rm -rf "$d"' EXIT
    c++ -std=c++17 -Wall -Wextra -Werror -pedantic -O2 research/aircraft-effects/check_effects.cpp -o "$d/check_effects"
    "$d/check_effects"
)
```

Observed on Linux x86-64 with GCC 14.2.0, Python 3.12.16, NumPy 2.3.5 and Pillow 13.0.0. This is a source analysis environment. Repeat on the project’s [pinned visual versions](../../app/tests/requirements-visual.txt) before adopting any of these probes as a CI gate. A changed mesh digest requires review of the inputs and masks. Do not replace expected values automatically.

The [header](../../research/aircraft-effects/effect_reference.hpp) uses scalar doubles and integer ticks. The [driver](../../research/aircraft-effects/check_effects.cpp) exercises all five independently. It prints E1 through E5 and returns zero on success. A failed check names the first violated condition and exits nonzero. The same checks passed with address and undefined behavior sanitizers at `-O1 -g -fno-omit-frame-pointer -no-pie -fsanitize=address,undefined -fno-sanitize-recover=all`. LeakSanitizer could not inspect this runner, so that pass used `ASAN_OPTIONS=detect_leaks=0`. Leak coverage remains open.

### E1 Rotor and sampling

[Probe](../../research/aircraft-effects/lens_probe.py) · [Design](../plans/aircraft-effects.md#e1-sun-eater)

The outer-half indexed blade mean gives a source plane at Z = −455.9741 mm. At that plane 696 alloy triangles intersect. After applying the stock transverse ratio, the outermost crossing is 65.436 mm from the axis. A 380.993 mm tip radius divided into [36 rings](../../app/render/propeller_blur.gd#L30) would round that cut up to 74.082 mm, leaving 8.646 mm to inspect. These numbers describe the blade plane. The cowl insert candidate is 90.974 mm farther aft.

Project the 3,980 triangles of the right tip at 1080p, 50° vertical FOV, head-on. For lip radius R and focal length f in pixels, place the lip at distance `0.134 f / R` in meters. Project each source vertex (x,y,z) to `f × (x,y) / (distance + 0.365 + z)` about the optical center. Count inner-image pixel centers that sample any projected tip triangle, once per pixel, over a 16 × 16 grid of subpixel translations. The two curves share identical inputs. No occlusion, filtering or extra wings are painted into this comparison.

| R in px | Original mean hits | Original offsets with no hits | Hermite mean hits | Hermite offsets with no hits |
| ---: | ---: | ---: | ---: | ---: |
| 18 | 0.8164 | 59/256 | 1.6836 | 0/256 |
| 24 | 1.5703 | 2/256 | 3.2852 | 0/256 |
| 32 | 3.0898 | 0/256 | 6.6094 | 0/256 |
| 48 | 8.4141 | 0/256 | 17.8594 | 0/256 |

The Hermite alternative increased the sampling opportunities, with sampled inner slopes from 7.001 to 33.255. At 18 px a single surviving hit can still shimmer. Compare 32/24 px entry and exit against 24/18 in motion. The native test covers 15,000 intervals, control inverse, join slopes, a sheared projection and an invalid view. A successful lookup does not show whether the pilot can recognize a wing or whether either design survives a moving propeller.

### E2 Chamber and motion

[Probe](../../research/aircraft-effects/bay_probe.py) · [Design](../plans/aircraft-effects.md#e2-reactor-green)

Clip the neutral core triangles against the four YZ bounds and find the closest absolute X over the surviving polygons. Check all other primitive bounds separately. Coordinates are in model millimeters, right, up and aft.

| Region | X | Y | Z | Intersecting triangles | Smallest absolute X | X clearance |
| --- | --- | --- | --- | ---: | ---: | ---: |
| Fluid cell | ±84 | 8…128 | −20…340 | 858 | 94.649 | 10.649 |
| Allowance | ±88 | 4…132 | −24…344 | 947 | 90.207 | 2.207 |

No other primitive bounds overlapped this YZ rectangle in the neutral source. X clearance measures a single direction. It gives no guarantee about articulation or seal thickness. On a 2 mm grid, all 11,041 broadside lines hit both walls. Of those, 11,037 had two distinct depths, three had four and one had six after rounding to 0.0001 mm. At (Y,Z) = (94,42) mm, the six layers are near −123.418, −123.377, −123.352, 123.333, 123.384 and 123.393 mm. Use this point to detect incomplete cuts. Moving the view under the cockpit or down toward the wings introduces additional obstructions.

The box reference checks seven analytic sections and 2,880 solve-and-evaluate round trips over 360 angles and eight fills. Symmetry repeats some spans. The round trips exercise numerical consistency. The known volumes independently check the formula. Neither test qualifies tapered cells. A separate pitch fixture uses 0.060 m depth, 0.360 m length, 9.80665 m/s² and damping ratio 0.35. Apply braking on intervals 1 through 120 and integrate angular rate before angle. At 0.30 g the unconstrained end rise reaches 72.080 mm, wets the roof for 59 ticks (84–142) and first becomes negative at 197. The 0.25 g control peaks at 59.661 mm. This is a reproducible animation target. It supplies no fuel or flight dynamics.

### E3 to E5 placement

[Anchor probe](../../research/aircraft-effects/anchor_probe.py) · [Flock](../plans/aircraft-effects.md#e3-the-last-white-bird) · [Diorama](../plans/aircraft-effects.md#e4-the-pilot-inside) · [Storm](../plans/aircraft-effects.md#e5-private-thunderstorm)

| Probe | Observed in the source | Check after import |
| --- | --- | --- |
| E3 · 53 × 25 vertical lines per panel | Highest of the two paint surfaces on the left was 1,085 wing and 240 tip. On the right it was 1,325 wing and zero tip. Whole upward faces entirely contained in the search box numbered three and one respectively. | At X = −925 and Z = 215 mm, filtering to wing first selects a surface 72.942 mm below the upper tip paint. Verify the first visible hit against all parts in each pose. |
| E4 · 2,509 lines through a 280 × 130 mm oval | One core intersection on each flank per line. Center at X = ±114.1505 mm. A best-fit plane leaves −7.544…+3.672 mm residual on the left and −7.707…+3.673 mm on the right. | The frame must follow the curved body. Verify parallax, both viewpoints and canopy clearance independently. |
| E5 · canopy frame and upper core | Rear frame Z = 729.312 mm. Between Z = 730 and 1,200 mm, 521 vertices higher than 280 mm cluster at Z = 988.034…1,012.079 mm with peak Y = 372.336 mm. Core roof at X = 0 and Z = 850 mm reaches Y = 252.074 mm. | Sweep the branch and cloud geometry over actual posed controls. Static vertex bounds cannot prove clearance. |

**E3 timing.** The scalar reference checks the gather, reversal, forced dive and rearm. For every integer return age 1…360 and each of eight rows it checks available motion and reverse docking order. For a partially released row at peel fraction u, evaluate the maximum at normalized return time `(1−u)/(6−5u)`. The largest additional outward travel was 0.05504 of full excursion. Position and relative velocity are continuous at the reversal. Swept collision and flock appearance need actual paths.

**E4 timing.** Two three-tick contacts ran across the 1,024 s clock wrap with frames grouping 12, 8, 4, 2 and 1 ticks. Each lag retained the rise and fall of both contacts. Tests also checked simultaneous lag edges, a duplicate with an invalid height, gap handling, a full 26-entry queue, overflow refusal and a copied pending pair presented at fractions 0.999999 and 1. This tests delivery in memory. A persisted restore, a seek and long synchronous capture still need integration tests.

**E5 timing.** Tests reject a 239-interval climb, exact 3 m/s, missing gain, a gap or invalid speed. They distinguish a canceled pulse from its cooldown and check 143/144 ticks of lifetime. The uniform slab gives the same linear color within 10⁻⁸ at 1, 2, 6, 8 and 32 steps. It does not test a heterogeneous density field or display exposure.

**Fault checks.** On separate disposable copies, each mutation caused a nonzero exit. Reducing history to 481 failed the interpolation bracket. Cutting the queue to 24 failed capacity. Allowing the cooldown one tick early, gathering at 47 ticks, reversing the restoring sign or changing the second lens knot each failed its own check. These faults are absent from the committed source.

## Second pass on all nine finishes

**UI-FS-07 · 12 December 2026.** [Five selected effects](../plans/aircraft-effects.md) · [Four original finishes](../plans/earned-aircraft-finishes.md) · [Five further design trials](twenty-impossible-skins-2026-12-12.md#five-more-prototype-briefs) · [Research code](../../research/aircraft-effects/)

Reproduce from the repository root. The Python tests use the same Midnight source and visual dependencies as above. For the shader test use Linux, Mesa with a surfaceless EGL display, `libEGL.so.1` and `libGLESv2.so.2`. Keep the stock paint reader and GLB available. The other six Python probes work independently of EGL. Compile the three standalone C++17 drivers outside the tree.

```bash
(
    export EGL_PLATFORM=surfaceless LIBGL_ALWAYS_SOFTWARE=1
    set -eu
    for probe in lens_probe bay_probe anchor_probe oblique_probe rail_probe concept_probe check_shaders; do
      python3 -B "research/aircraft-effects/$probe.py"
    done
    d=$(mktemp -d)
    trap 'rm -rf "$d"' EXIT
    for name in check_effects check_chamber check_timeline; do
      c++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic "research/aircraft-effects/$name.cpp" -o "$d/$name"
      "$d/$name"
    done
)
```

### What rendered

[check_shaders.py](../../research/aircraft-effects/check_shaders.py) compiles [effect_math.glsl](../../research/aircraft-effects/effect_math.glsl) and [finish_math.glsl](../../research/aircraft-effects/finish_math.glsl) into fragment programs. Draw one full-screen triangle into each 256 × 1 RGBA8 buffer, disable dithering, then read it back. The CPU computes the reference independently of the shader. The run used llvmpipe, LLVM 19.1.7 and OpenGL ES 3.2 Mesa 25.0.7-2+deb13u1. **22 strips, 5,632 diagnostic pixels.** Ordinary channels allow one code unit. Higher precision checks pack two bytes per value and test the decoded result. Compare before artistic lighting.

| Work | Samples | Result on this runner |
| --- | ---: | --- |
| E1 | 8 strips | Two yaw signs, depth, four directions including both sides of the five knots, near and UV guards. Max packed position error 0.01683 px on a 1920 × 1080 reference. Max packed source depth error 0.03783 mm. Limits 0.5 px and 0.1 mm. |
| E2 | 1 strip | Slanted and horizontal fills, parallel misses, camera inside a box and a finite end stop. Length and attenuation matched rounded reference bytes. |
| E3 | 1 strip | A row interrupting halfway, one seated and a free peel. Rounded reference matched. |
| E4 | 3 strips | Two depths, opposite slopes, relief on either side of the local plane, a vertical miss and rejected rays. Matched reference bytes. Actual flank frame construction remains an import test. |
| E5 | 1 strip | Red and blue layers with changing optical depths plus eight uniform subdivisions over a backing. Rounded reference matched. |
| F2 and F3 | 3 strips | Gold angular response matched rounded reference. The backing shift, relative spread and absolute prism angles were within one code unit. |
| F4 and F5 | 4 strips | Synthetic traveling wave, 8 s and 16 s loops, full and half periods. Max normalized error on neighboring ticks was 0.00001171 and 0.00000872 respectively against a 0.00003 limit. |
| F6 | 1 strip | Same signed-distance bank at opposite heat values. Coverage and masked radiance matched rounded reference. |

These pixels isolate arithmetic. They contain no loaded aircraft, art textures, Godot materials, screen copy, depth reconstruction, actual app clock upload or post-processing. They establish neither photorealism nor frame cost. Port the narrowest tested function first and retain the same test inputs. Capture with the pinned engine on each supported path before deciding whether to ship. A software renderer cannot certify the RTX 3090, Apple Silicon or Intel integrated graphics.

### Sun Eater at oblique angles

The [oblique probe](../../research/aircraft-effects/oblique_probe.py) uses the original, untwisted analytic curve and 2,025 left and 2,437 right source vertices with absolute X at least 1.30 m. This is a geometric control. The shader strips above use the alternate Hermite curve. Neither result establishes visible coverage behind the propeller.

| 1080p, vertical FOV 50° | Endpoint minor radius B | Center derivative J | Max affine error |
| --- | ---: | ---: | ---: |
| 4.8 m head-on | 32.328 px | 32.328 px | <0.000001 px |
| 3.7 m, +40° | 32.893 px | 32.128 px | 96.709 px |
| 3.7 m, −40° | 31.397 px | 32.128 px | 149.395 px |
| 3 m, +40° | 40.795 px | 39.624 px | 142.940 px |

The full plane lookup recovered the target positions within 10⁻⁸ px in double precision in all six views, including shifted and resized controls. At ±40° a fresh 32 px entry test using B gives different decisions. J gives the same decision. At 3 m the linear estimate reaches 587.453 px horizontally. Near tip samples start at 593.472 and extend to 658.789 px. The full +14.4 source reaches 972.769 px from center, outside the frame. Comparing depth at the destination would reject all 2,437 near-side vertices and accept a synthetic pole 50 mm in front of each of 2,025 far-side source points. Using the local angle for the horizon accumulates up to 7.612° error. The screen bearing follows one complete clockwise turn. These findings determine the [E1 port order](../plans/aircraft-effects.md#e13-bend-the-actual-field).

### Reactor Green volume

[check_chamber.cpp](../../research/aircraft-effects/check_chamber.cpp) clips and caps each fixture at ten fills including empty, full and near-empty. Ten prescribed and 256 seeded directions give **2,660 cuts per shape** plus three separate corner and edge controls. Check cap orientation, matching opposite edges, strictly increasing heights and volume. The rectangular reference uses BoxCut. The taper uses two-point Gaussian quadrature on cross-sections split at plane and edge crossings. The measured maximum absolute errors in fill fraction were 1.02318 × 10⁻¹² and 1.16945 × 10⁻¹² respectively.

The 168 × 120 × 360 mm box holds 7.2576 L. Halving the aft width and height makes a synthetic 4.2336 L frustum. With wet side `z ≤ h`, the middle cut gives 37/56 of total volume and the 60% point is −21.7767 mm. Both fixtures reached six rim vertices and 16 closed triangles. This bounds these fixtures only. Test actual welded chambers and float render coordinates separately. The 40-step search and dynamic containers belong in the offline comparison.

### Three flights across a pause

[check_timeline.cpp](../../research/aircraft-effects/check_timeline.cpp) drives [the reference state](../../research/aircraft-effects/effect_reference.hpp) through a pause at accepted tick 245,760 with three seconds before and eight after. Display rates were 20, 30, 59, 60, 120 and 360 fps. Save and restore here mean copying state in memory.

- The flock on both banks launched at −25 ticks, turned at +61, docked at +147 and rearmed at +267. Upright zero and invalid attitude remain distinct.
- Three short contacts produced six edges in each inset. At tick zero **relative to the pause**, the first inset lifted off while the second landed. Repeating the held view consumed nothing twice. The test repeats with origin 2⁵³+1. A separate overflow invalidates delivery at tick 494. The first 240-tick pair returns at tick 735.
- The storm ignited at −12 and +1,669. Cancellation on the held tick suppressed the first pulse immediately and preserved cooldown. A second cancellation before crossing suppressed the new crest.

All three C++ drivers also passed the address and undefined behavior sanitizer configuration above with leak detection disabled. Persisted restore, production capture and motion quality still need the engine.

### Diamond optics

The CPU comparison uses [Peter’s diamond dispersion fit](https://refractiveindex.info/?shelf=main&book=C&page=Peter) at wavelengths 0.64, 0.55 and 0.46 μm. The shader stores corresponding indices 2.4114732, 2.4229513 and 2.4423915. These are three samples for a visual approximation.

```text
n² = 1 + 0.3306 λ²/(λ² − 0.1750²) + 4.3356 λ²/(λ² − 0.1060²)
backing_offset = depth × sin(i) / sqrt(n² − sin²(i))
minimum_deviation = 2 asin(n sin(A/2)) − A
```

At i = 60° and 8 mm depth, the red and blue offsets differ by **44.615 μm**. At 2.5 m and 1080p with 50° vertical FOV the simple transverse scale gives 0.02067 px before additional foreshortening. At a 20° prism apex the minimum-deviation difference is **0.6784°**. Those two values are CPU calculations. The angular result informs a three-direction highlight trial on a small bevel. It does not predict a fixed number of colored pixels. Inspect actual facet orientation, roughness, HDR response and source contrast in [F3](../plans/earned-aircraft-finishes.md#f3-diamond-and-the-transparency-decision).

### Further concepts and failure tests

[concept_probe.py](../../research/aircraft-effects/concept_probe.py) exercises a rotating aperture, world-space eye alignment, a note with separate entry and release bands, and interpolated slice rotations. All inputs are synthetic. [rail_probe.py](../../research/aircraft-effects/rail_probe.py) uses the actual neutral Midnight source. It separates five supporting primitives from 52 possible obstructions. Results below are in millimetres.

| Side | Portal to portal | To tip apex | Last center absolute X | First 60 mm of arc advances X by | Chord across 60 mm at apex | Minimum sampled vertical gaps to paint and other parts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Left | 2,452.885 | 1,226.377 | 433.584 | 53.779 | 57.480 | 3.138 and 6.248 |
| Right | 2,452.800 | 1,226.382 | 433.590 | 53.780 | 57.490 | 3.989 and 6.387 |

The centerline and offsets ±15 mm are witnesses only. The comparison route 30 mm forward jumps 85.729 and 86.133 mm. The selected path interpolates only the two missing stations at each fold. The minimum vertical gaps do not establish swept clearance for the train.

**Ten deliberate failures.** Disposable edits each failed a check. The six graphics faults were a changed lens slope, ignored card relief, double flow speed, unmasked heat, a missing prism apex subtraction and a repeated sample in place of the next tick. The four concept faults removed the eye socket, removed all slice delays, ignored invalid RPM during lock and shortened the train by one carriage interval. All edits were confined to temporary copies.
