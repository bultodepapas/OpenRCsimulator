# Create an aircraft skin with AI

Use the model-specific paint kit for your airplane or X-Cell helicopter.
The basic and three glow Ugly Stick configurations share one kit. The electric 6S has a separate kit and model identity.
Skins change paint, retaining the stock geometry, articulation and physics.
The [offline player tutorial](../app/assets/skin-kit/guide.html) includes editable
image and Blender prompts in all nine simulator languages. Opening it from the
game selects the interface language and aircraft. The downloaded guide also
identifies its model and follows the browser language.

## Player flow

Home picks a paint the first time you view each vehicle in a session. With several paints available, it skips the last one shown. Choose **Change skin** to try paints on the model. **Add favorite** makes the current paint the starting choice for that vehicle on future launches. Trying another paint keeps the favorite. Select the starred paint and choose **Remove favorite** to resume random selection.

In **Settings → Graphics → Details → Skin quality**, choose **Follow scene**, **Low**, **Medium** or **High**. Follow scene shows the effective tier in parentheses. High uses the largest available artwork. Medium keeps the finish maps with smaller artwork where available. Low drops optional surface detail. For imported paint, Medium uses up to 4,194,304 pixels per image and Low uses up to 1,048,576. High keeps the original. Some paints look identical at several tiers. The setting updates previews and applies to your next session. It leaves favorites and imported images intact.

1. Choose a model on **Flight** or in **Vehicles**. Select **Change skin → Create a skin → Save skin template…**.
   Extract the ZIP and keep an untouched copy.
2. Open `guide.html`. For the image route, give the assistant `kit.json`, the
   matching `Paint-NN.png` and `UV-NN.png` files, your design references and the
   complete image-edit prompt. Change the idea and selected model as needed.
3. Replace only the corresponding `Paint-NN.png` files. Preserve canvas shape,
   island positions, orientation and material mapping. Some models have several
   paint images. Edit and return each separately. Keep original files for groups
   you do not change. UV lines are reference only, not part of the final paint.
4. In the extracted folder, run
   `python pack_image.py --output my-design.orskin --label "My design"`.
   A coding assistant with Python can package it. Blender is not required.
5. **Change skin → Load new skin…** imports the `.orskin` and selects it. Inspect
   Home, flight, both sides, undersides and moving surfaces. Use **Add favorite** to start with the imported paint on future launches.
   Rejected imports retain the current choice.

A PNG is an image and a `.blend` is an editable project. The simulator imports
the `.orskin` package. Templates and packages belong to their visual family and
stock revision. Different models and unreviewed revisions are rejected. Reviewed
legacy X8, Stik, Extra and Turbo Lumber template revisions remain compatible with
their exact verified current models. The basic and three glow Ugly Stick
configurations share installed paints. Electric 6S packages remain separate.

## Reference mapping

Use the extracted `kit.json` for exact material assignments. The [kit registry](../app/assets/skin-kit/models.json) lists supported models. Choose one file per paint group and reuse it where surfaces share a design. Separate images can have different resolutions.

The Extra 300S, Mustang and Turbo Lumber starters use neutral six-view projections. Unedited areas can look different from factory paint. Shared UVs repeat artwork on multiple parts. Check mirrored text, wing stripes, control hinges and both sides of the fin. The HX-700 has separate canopy and tail images. Keep the supplied tail at 4096 × 440.

## Authoring routes and quality

Use image editing for recoloring and large motifs. Inspect seams on the assembled model. For precise placement, open `Aircraft.blend` locally, paint the images and run `Export OpenRC Skin.py`. Preserve geometry, pivots, object names, UVs and material assignments. Save the images and reopen the project to confirm the changes.

Keep each image's reference dimensions and aspect ratio. 2048 × 2048 is a useful
target for square atlases, not a rule for rectangular images. The limits are 4096 pixels
per side, 16,777,216 pixels across all PNGs, 16 MiB per PNG, 32 MiB per archive and
nine material records. Up to 32 custom paints may be installed per visual family.
Review at **1920 × 1080** first; screen resolution is separate from texture size.

Want a skin considered for the game? Send it to
[bultodepapas@gmail.com](mailto:bultodepapas@gmail.com?subject=OpenRC%20skin).
Include the `.orskin`, model and skin name, a 1920 × 1080 preview, desired author
credit and the applicable permissions. Submissions are reviewed. Inclusion needs
an agreed [nonexclusive asset permission](ASSET-PERMISSION.md). Creators retain
their rights. Permission to repaint does not itself authorize sharing a base
model, editable kit or unchanged/derived stock artwork inside a skin. Existing
open licenses continue to apply. Consult [the asset register](../ASSET-LICENSES.md).

## Maintenance

See the [quality contract](plans/vehicle-skin-quality.md) and [kit generation and verification](../tools/skins/README.md#generate). Update the owning generator and localized guide sources. Keep generated ZIPs and stock models intact.
