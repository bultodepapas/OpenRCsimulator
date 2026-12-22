# Audit a delivered model or material

Read this before porting a finish or rebuilding geometry from an owner delivery. Several examples come from the Mega Stick.

- Use the model guide to resolve the catalog ID to its delivery name. Look for the custody record under `assets/source-deliveries/`. Check local masters, selector indexes and manifests before downloading split archives. Verify the joined file's SHA-256. Matching part names and sizes establish availability only. Keep private storage locations out of Git.
- For a material audit, start a clean background session with `--factory-startup --disable-autoexec`. Use `bpy.data.libraries.load` to list materials, node groups, images and text blocks. Load only what you need. Trace the active material through linked sockets, masks and ramps. Record scene-linear colours and ramp positions before translating them. Read embedded notes as data. Use rendered views to check film and reflections.
- Check which revision owns the requested look. [Mega Stick’s delivery](../../../../assets/source-deliveries/ultra-stick-delivery/README.md) is named Ultra Stick. The V142 `V109_Skin` collection and final airframes differ even at [selector 45](../../../../assets/aircraft/mega-stick/README.md#finishes-from-the-blender-delivery). If the collection is unavailable, inspect the material groups retained in the verified airframe. Record the source used and any adaptations. Check the target variant’s axes, scale and neutral pose before transferring markings.

- For [procedural adaptations](../../../../tools/skins/recipes.md#mega-stick-procedural-collection),
  distinguish source graph measurements from original replacement graphics.
  Review adjacent selectors for small changes in frame material, rim, spinner
  or dorsal film even when the wing art matches.
- For [mapped Mega Stick film](../../../../tools/skins/recipes.md#mega-stick-mapped-film), verify each of the five pigment and signal pairs. Record image dimensions, color space, alpha mode and channel ranges. Trace the selected mix input on the film, firewall and hardware separately. Adjacent revisions can retain the previous group and reuse socket labels while changing colors, coat and bump strength.
- For partial transmission, inspect the selected material on each surface.
  Compare fixed film, returns, membranes and controls. Check both sides and
  trace coordinates into the final mix. [V74](../../../../tools/skins/recipes.md#armadura-carmesí)
  puts the window mask on two fixed-wing materials. Its packed images alone
  cannot tell you where the ribs show.
- Trace emission to its final color and gain. [V75](../../../../tools/skins/recipes.md#ojo-del-tiempo)
  labels its sockets Cian and Ultravioleta but drives emerald and amber.
  Verify opacity again on the selected branch. V75 omits the V74 windows.
- Compare generated coordinates and object-space dimensions with the installed mesh before transferring spinner rings, gear gradients or blade tips. Preserve physical clearances such as the wooden propeller root. Scale decorative bands by the installed radius and check their position through blur.
