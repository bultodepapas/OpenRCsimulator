# Pilot-relative tree and world-space prop

These two raw JSON inputs exercise the custom-field scenery loader at `d2203ae6201db9bfaed8649d77181bb6d54869f0`. A single tree offset of `(300, 400, 0)` metres from a pilot at `(10, 0, 0)` places the tree at world north/east `(310, 400)`. A standard `round_bale` is centered at exactly that world point. The current placement validator compares the bale with `(300, 400)` and therefore sees 10 m of clearance. A custom layout must be explicitly selected to reach this production path. The bundled Club layout and its zero pilot offset are unaffected. [Custom layout policy](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery.gd#L90-L102)

`field.json` uses the complete required v1 root, two uniquely named surfaces, a designated runway, and a quantity of kind `derived` for tree offsets. The point lies on the 0.25 m grid and its pilot-relative radius is 500 m, inside the accepted 250–1,500 m range. The world-space 15 m tree envelope occupies north 295–325 and east 385–415 inside the rough surface's ±1,000 m bounds. The tree lies 270 m north of the runway center, beyond the required 56 m. The fixture omits the optional flight cues and rotorcraft pad. There is no rotorpad surface. [Field input and runway checks](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/data/field_loader.gd#L217-L266) · [Field offset normalization and world-space envelope](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/data/field_loader.gd#L989-L1054)

`scenery.json` supplies all ten required profile quantities and one `instances` group in the `countryside` zone. Its center is clear of the runway, approach corridor and flight box. Its horizontal radius from the stock prefab is 0.8485281467437744 m. With the authored 3 m clearance, the loader tests squared distance against 14.81116889627907 m². The primary mismatch is 100 m² versus 0 m². The ordinary collision world positions both the tree trunk and the bale capsule using the same world north/east, and tree rendering places its local transform below a parent at the pilot's position. [Scenery offsets](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery_loader.gd#L154-L160) · [Query](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery_loader.gd#L330-L342) · [Tree world](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/collision_world.gd#L301-L330) · [Bale world](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/collision_world.gd#L382-L392) · [Render hierarchy](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/render/treeline.gd#L107-L162)

| Pilot north | Bale north | Loader distance (m) | World-center distance (m) | Expected existing result |
|---:|---:|---:|---:|---|
| 10 | 310 | 10 | 0 | Accepted, co-located proxies |
| 10 | 300 | 0 | 10 | Refused for tree clearance |
| 0 | 300 | 0 | 0 | Refused for tree clearance |
| 0 | 310 | 10 | 10 | Accepted, separated proxies |

The sources, JSON values, required keys and numeric inequalities were checked statically. No Godot execution was performed by the fixture author. `verify.gd` is a separate behavioral characterization for an admitted, fully imported pinned project. It applies the two original public validators for all four cases, compares the exact refused error, and inspects `tree:trees:0000:trunk` and `equipment:bales:00:bale` at the accepted collision-world boundary. It intentionally expects current behavior. A future coordinate fix would need a separate change and updated expectations. It does not participate in the timing candidate.

The checked-runner form from the project root is shown below. Set `fixture_dir` to the absolute directory containing the three files.

```sh
python3 tools/godot/run_checked.py --timeout 90 --require-text 'tree-offset fixture failures=0' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$fixture_dir/verify.gd" -- "$fixture_dir/field.json" "$fixture_dir/scenery.json"
```
