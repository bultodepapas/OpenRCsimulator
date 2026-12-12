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
