# Model from drawings, photos and real parts

Use this page when a model has to match a real object. Each technique says when to use it, what to do and how to check the result. The [P-51D generator](../../../../assets/aircraft/p51d-mustang-120/blender/README.md) is the worked example.

## Collect the evidence

**Use when** you start a model or a new part.

- Enlarge each reference and write down the parts you can name. Later, find each one in your own render from the same side.
- Give each size a source. Use the `kind` labels of the [aircraft contract](../../../../docs/AIRCRAFT_CONTRACT.md), and keep the sizes in a data file that the generator reads.
- Know what each source is good for:

| Source | Good for | Trap |
| --- | --- | --- |
| Dimensioned drawing | Sizes, outlines, sections | Views on one sheet can have different scales |
| Photo | Which parts exist, how they join, finish | Perspective, blur and shadow look like shape |
| Measured model or scan | Curvature between drawn sections | Scan noise; the license may forbid copying |

**Check:** each important size agrees between two sources, or its label says it is an estimate.

## Overlay on a drawing

**Use when** you have a side, top or front view.

1. Scale each view and axis from its own printed dimensions. Use at least three points per view, because two points always fit.
2. Render the model with an orthographic camera, no propeller and a transparent background. Build the mask from the alpha channel.
3. Keep the scale and position fixed in metres. Compare the outlines and write the differences in millimetres.

The [P-51 silhouette tools](../../../../research/p51/p51-02/silhouette/README.md) do all three steps.

**Check:** a size you did not use for scaling, such as the tail span, also agrees.

**Trap:** a score taken after fitting both outlines into the same box hides size and position errors. In our test, a block 10 % too small scored a perfect 1.00 that way and 0.81 at a fixed scale. With alpha ignored, the mask covered the whole picture.

## Match a photo's camera

**Use when** you compare with a photo, before you change any shape.

1. Mark points you can find on both the photo and the model. Choose at least eight, spread in depth as well as across the picture, and set two or three more aside.
2. Leave out the part you are checking. A camera fitted to a wrong part hides its error.
3. Fit the camera position, direction and lens. [fit.py](../../../../research/p51/p51-02/silhouette/photo/fit.py) does this and leaves the model alone.
4. Render from that camera and compare the outline.

**Check:** the points you set aside miss by about as much as the fitted ones. No solved value stops at a limit set in the code.

| Points used (marked to about 3 px) | Error on those points | Error on the points set aside | Worst tenth of cases |
| --- | --- | --- | --- |
| 4 | 1.4 px | 10.6 px | 34 px |
| 6 | 2.8 px | 6.0 px | 11 px |
| 8 | 3.1 px | 5.2 px | 7 px |

A small error on the fitted points therefore proves little. If several views disagree, suspect the camera first. Do not make a part narrower or taller to match one photo.

## Draw smooth surfaces

**Use when** a skin comes from measured points or sections.

- Pass a stiff curve near the points instead of through each one. `Fair` in `p51lib.py` works like a draughtsman's batten and reports its largest distance from the points.
- If one place looks wrong, check the points around it before you add another. One extra point brings ripples back.
- Build one surface through all the sections. Cut doors and panels out of that finished surface, so they close flush.
- Give walls and ducts their thickness along the surface normal. A fixed offset in one direction gets thin where the duct bends.

**Check:** the largest distance from the points stays within the drawing's accuracy, and the reflection stripes run without waves or corners.

## Audit the form

**Use when** a part is ready to show, and again after any later change.

1. Build the shipped file and import it into an empty scene. Judge that copy, not the scene you have open.
2. Look from the front, back, both sides, above, below and behind. Add a close view of each joint and opening.
3. Render [stripes](../../../../assets/aircraft/p51d-mustang-120/blender/audit.py) for smoothness, then mid-grey clay for form. White clay hides shape.
4. Treat a dark patch as a shadow until a second light direction shows it is geometry.
5. Run the checks for [faces, normals and loose parts](headless-blender-python.md#check-every-build).
6. Look at it in the game. The game draws one side of each face and uses its own materials.

**Check:** you can name the picture or number that supports each claim. An unopened render proves nothing.

## Correct without going in circles

**Use when** a review finds errors.

- Write each error as a measurement, for example "the scoop lip is 9 mm too low at the front".
- Work in this order: overall proportions, main surfaces, joints, small parts, materials.
- After a local fix, repeat the whole comparison. Fixes often move a neighbor.
- A correction is closed only when the check passes on the current file. Record that file's hash.
- If two rounds bring no clear gain, stop changing the shape. Look for a wrong source, camera or check.
- For an important model, ask for a review from someone who has not seen the work. Give them the references and renders, not your conclusion.

**Check:** run each new check once on a good part and once on a part with a known error. It should pass the first and fail the second.

## Where this comes from

Our P-51D and Avanti work, plus tests on Blender 5.2.2 (2026-12-25). These public sources report the same lessons from real use. The text here is our own.

- [Blender Kiln](https://github.com/elithril/blender-kiln) (MIT): measured runs where a photo score rose while the real shape got worse.
- [blender-asset-rebuild-skill](https://github.com/yang0w0/blender-asset-rebuild-skill) (all rights reserved, ideas only): points set aside, cameras not fitted to the part under repair.
- [blender-game-skills](https://github.com/majidmanzarpour/blender-game-skills) (MIT): outlines compared at a fixed scale.
- [scan-to-blender-skills](https://github.com/CalebDane7/scan-to-blender-skills) (MIT): named parts, wall thickness, mid grey, corrections tied to the current file.
- [Making guns in Blender](https://tomaytotomato.com/making-guns-in-blender/) (article): blur and shadow traced as shape, and a fix reported while the file on disk was old.
