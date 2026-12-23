# Club race ground

Builds the drone race ground at the front right of the pilot station: the permanent course, its props and its lights ([DR-42](../../../docs/plans/drone-racing.md)).

| File | What it makes |
| --- | --- |
| [venue.json](../../../app/data/race/venue.json) | Edit this to move a prop or change the course. It names the course file and lists every prop with its place and heading |
| [build_props.py](build_props.py) | The prop models (`app/assets/scenery/race_venue/*.glb`), in Blender |
| [bake_ground.py](bake_ground.py) | Mown line, worn soil and chalk; the light of masts, arch and pylons (gates light the ground in the shader); the course map screen and arch banner; `bake.json` |

```sh
blender --background --factory-startup --python tools/scenery/race_venue/build_props.py -- --out /abs/dir --preview
python3 tools/scenery/race_venue/bake_ground.py    # numpy, scipy, Pillow; about 20 s
```

**After you change the course or `venue.json`,** run `bake_ground.py` again. [test_race_venue.gd](../../../app/tests/test_race_venue.gd) fails until you do, and also when a prop stands in the flying line.

**After you change a prop's shape,** update its solid boxes in [race_venue.gd](../../../app/scenery/race_venue.gd). The same test compares them with the drawn model.

**Recorded flights** rebuild the race ground from its record version. Once a build with the race ground has shipped, moving a solid needs a new version and the old file kept beside it.
