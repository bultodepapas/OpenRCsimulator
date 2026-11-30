# Recovered review transcript

Original author working notes captured before the temporary filesystem reset. Terminal output was bounded. Where a truncation marker occurs this is a partial transcript. Use the author's original if recovered. Source paths, hash verification limits and unverified claims remain as recorded.

# Native lens shader review

Source review began at audit merge 33d3947a3. The four inspected lens files retain their main contents at 1d93f9075. No engine or rendered benchmark was run in this role.

## Runner phase

**Candidate for a controlled native comparison.** In app/render/lens/lens_stamp.gdshader, replace the vertex phase assignment with the following expression. Update its comment to describe canvas center measured in fixed runner lengths.

```glsl
phase = dot(MODEL_MATRIX[3].xy, vec2(1.31, 0.77))
        / max(length(MODEL_MATRIX[0].xy), 1e-6);
```

The repository's get-godot.sh pins 4.8-beta2. The official release identifies [upstream commit cafc17a19](https://godotengine.org/article/dev-snapshot-godot-4-8-beta-2/). At that exact commit, the [GLES canvas implementation, lines 239–255](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/shaders/canvas.glsl#L239-L255) constructs an embedded planar affine transform, composes the transposed instance rows, then runs the user vertex code. The [RenderingDevice canvas implementation, lines 204–274](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/canvas.glsl#L204-L274) does the same in the instancing==1 branch. The fetched Git blobs are 6674874b9ba5ba3ed2bf3b76403d9eedde91f1ac and 20453071f8a6c0e8fedf10deeb3ae47cf6ad9b56 respectively. GLSL's matrix subscript selects a column ([spec §5.6](https://registry.khronos.org/OpenGL/specs/gl/GLSLangSpec.4.60.pdf)). The 2D z-basis column has zero x and y. The fourth column holds the affine origin.

The live _add_runner → _add_stamp → _write_stamps path in lens_stack.gd:953–1005 uses a fixed position, size and angle. Each TRANFORM_2D record has full length L = size × logical viewport height, center C = start × height + direction × L/2, and positive x-basis length L. Growth is passed separately in custom.y. The stamp builder generates a stored RNG seed, but the runner uses the custom-data lane holding other stamps' seeds for its growth. The proposed vertex expression realizes positional variation with the existing data. The weights retain the original x:y ratio and produce the original intended position-based phase at an explicitly chosen full reach of 100 canvas pixels. They are artistic parameters.

Writing P = dot((1.31,.77), C)/L gives invariant P for (C,L) scaled together by any positive factor. Growth leaves both C and L fixed. Distinct placements may share the projection, so this is variation, not a unique instance identifier. A uniform translation of a stamp within the lens can change its phase, deliberately. The live MultiMeshInstance2D and CanvasLayer have identity local transforms. If a future feature moves an ancestor while retaining existing drops, that feature should revisit whether it needs a stored phase. Differences between handwritten scalar, CPU float32 transforms, and raster centerline estimates need tolerances.

Run `python3 math/lens_coordinates.py` from this notes directory. Its three stamps, four viewport scales (.5, 1, 2, 4) and four growth values (0, .25, .75, 1) check derived phase against an independently expressed identity based on start position, reach and angle. Two translated equal-size, equal-angle stamps have phases 5.959160867 and 7.797260867 and centerline offsets at half reach of −.737434 and −.262318 runner widths. Baseline phase is zero for both. A bare column swap changes the first stamp's phase from 2.97958 at half scale to 23.83664 at fourfold scale. Positive and negative rotations are covered.

**Required raster discrimination.** Use independent processes, pinned renderer, matching logical-to-physical canvas scale and recorded framebuffer sizes on Compatibility and Forward+. Capture a uniform background, two translated equal-angle/equal-reach runners, one differently rotated runner, and untouched splat/mud/grass/cracked glass/empty regions. Hold event seed, clocks, center, reach, angle, growth, dryness, alpha and backbuffer content. Use repeated PNGs at native resolution. Compare each translated runner in its own local coordinate frame and use a centerline tolerance at most one physical pixel at controlled large size. At growth .25/.75/.9, sample a shared interior prefix sufficiently behind the tip bead. Repeat at each viewport scale; distinct-size raw PNGs cannot be meaningfully tested by hash equality against one another. Require untouched classes and background identical between variants at each matched size. Preserve backend timing samples and any measured regression.

**Geometry limitation.** At the tip, the current runner bead has radius .0348L and the available half width is .06L. At baseline phase 0 and growth .889, the lateral center shift plus bead radius reaches .068676L, outside the quad. At candidate phase 5.95916 and growth .909 it reaches .069582L. Inspect edges for both. This is a preexisting support limit; resolving it may change the visual and raster cost and requires separate treatment. The phase candidate changes vertex arithmetic, with the same instance/buffer count, fragment source, texture samples and draw-path setup. A frame-time improvement is unverified.

## Rain bead support

**Source-confirmed, implementation deferred.** lens_stack.gd:1119–1131 creates a unit quad; drop_pool.gd:254–281 scales its full axes by 2r(1+e) and 2r, then lens_drop.gdshader:38–64 maps local coordinates to |q.x|≤1+e and |q.y|≤1. Its head radial extent is 1+.045 sin(3θ+40s)+.03 sin(5θ+91s). With s=.5 and θ=0, the radial extent is 1.071040262 radii and its x coordinate is e+1.071040262. The point (e+1.05,0) has signed field −.021040262 and lies outside the primitive. The underlying capsule for large e is unioned with the head and cannot remove this witness. At r=32, 2.27 physical pixels of positive-x support extend past the baseline quad at unit canvas scale before antialiasing. Raster coverage is bounded by the submitted triangles ([OpenGL 4.6 §14.6](https://registry.khronos.org/OpenGL/specs/gl/glspec46.core.pdf)).

A conservative experiment can expand the vertices and assign the expanded positions to the local varying, preserving the existing shape and optics wherever the old quad already rasterized.

```glsl
float pad = 0.075 + 1.0 / (max(drop.w, 1.0) * canvas_scale);
VERTEX *= vec2(1.0 + pad / (1.0 + drop.x), 1.0 + pad);
local = VERTEX;
```

The first term bounds contact-line wobble. The second covers the existing smoothstep support. A uniform physical dilation of the nominal capsule bounds its outside AA region. At r=32,e=0,unit scale the candidate quad area grows by 22.38%. At r=2,e=0 the area grows by 148.06%. These are geometric bounds, not GPU fragment counts or timings. Single-drop CPU coarse culling at the viewport rim and fragment cost are material open questions. A real test should include exact .5 seed with both signs of elongation-axis orientation, r=2/32/48, e=0/1.6, centers just outside the viewport, water and static negative-control regions, and dense rain on both renderers. Keep this out of the current implementation unless render and cost evidence justify it.

## Independent compiled-source check

The local official Linux x86-64 executable's SHA-512 matches the pin in app/get-godot.sh, 428dca05774fb1b163d13a362bb00d0eb82a447634bf717d24fca9944d9f10e75a8bca30222b648ec87da7125339895d8c6985de0a8767b4df5a44d00de35dc9. Reading its embedded zlib streams without executing the engine independently corroborates both layouts. Decompress 65536 bytes beginning at file offsets 100241408 and 117065664. The resulting complete blocks have SHA-256 53fe6e04d34340d818d092660370e8fcf632c3122f0492710e239f25b094928f (Compatibility) and 2385136e311cd951834f7dfd218c2fca753665fd402418eb9a0b4fa5fe597a58 (RenderingDevice). The scale-invariant phase and render gates above follow from the live application path. The embedded source alone does not demonstrate a changed pixel.
