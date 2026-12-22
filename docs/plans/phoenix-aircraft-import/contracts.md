# Phoenix import contracts and acceptance cases

Use this page when you build community-package import, a new decoder, source retention or their tests. The [parent plan](../phoenix-aircraft-import.md) owns status and priorities. Unless a row says "implemented", everything here is a design proposal from November 2026. Recheck current interfaces before coding.

## What the stock importer already settled

| Topic | Current source | Still open |
| --- | --- | --- |
| Encoded `.mod` | [`script_container.gd`](../../../app/workshop/creator/phoenix/script_container.gd): bounded Lua 5.0 data evaluator, no script execution | Readable text `.mod` has only the [Python profile](../../../research/aircraft-creator/phoenix/inspect_definition.py) |
| GEO | [`geo.gd`](../../../app/workshop/creator/phoenix/geo.gd), profile `openrc-phoenix-geo-observed-v1`. The layout came from the stock corpus ([format](../../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#31-geo-geometry-openrc-phoenix-geo-observed-v1)), without the Builder experiments below. | Independent proof of meaning, and files outside the profile |
| Conversion | [`converter.gd`](../../../app/workshop/creator/phoenix/converter.gd) and [`glb_writer.gd`](../../../app/workshop/creator/phoenix/glb_writer.gd) emit a GLB with an `openrc_phoenix` receipt, then pass it through `SourceImporter.inspect_bytes` | Polar hashes, unresolved-texture reports, same-name parts, zero normals |
| Provider guard | `openrc_phoenix_aeroplane` marker in [`source_installation.gd`](../../../app/workshop/creator/source_installation.gd), checked by trial, compiled publication, resolver and published trial | A rotorcraft/visual-only marker |
| Flight values | [Packages derived from the receipt](../../decisions/aircraft-import.md#phoenix-aeroplanes-fly-on-packages-derived-from-their-own-data) replace the proposed field-by-field adoption for stock aircraft | Per-field source lineage and overrides |
| PKG, ZIP dispatch, folder capture, dependency closure, source retention | None in the app | All of it |

The reuse rules stay useful: share `SourceImporter` inspection, result and diagnostic records, cancellation and hinge algebra. ClearView's parameter parser, AC3D marker guessing, raw-DEFLATE reader and provenance namespace are format-specific, so extending them needs their owner's agreement and their existing tests.

## Capture and discovery

- Copy the selected bytes once, then hash, index, decode and publish that same private copy. `clearview/archive.gd` currently indexes a duplicate but hashes the caller's buffer, so fix that before reusing it. Parsing never reopens the original path, follows an author's local path or fetches a URL.
- Folder capture needs an explicit root, no-follow opens and refusal of links and special files without blocking. Report "bytes captured during this operation". Size and timestamps cannot prove an instantaneous snapshot. Refuse with `UNSUPPORTED_CAPTURE` where the platform cannot give these guarantees.
- Order folder members by raw name bytes, so enumeration order never changes identity or ambiguity results. Keep source order inside archives, `.mod` and GEO files.
- Discover by content. A suffix is only a hint. A ZIP can hold ClearView, Phoenix, both or neither. If two readers match, ask the player. Never fall back to a less strict reader after the chosen one fails. Two small [original PKG/STL vectors](../../research/aircraft-creator/phoenix-port-reference-vectors-2026-11-18.json) show that a file can satisfy both structures.
- Keep discovery coverage separate from candidate validity: `COMPLETE_PROFILE`, `INCOMPLETE_LIMIT` or `CANCELLED`. An incomplete census cannot claim that a candidate is the only one, and is not cached as complete. A bad outer namespace blocks everything. An unsupported sibling does not block a fully checked selection.

<a id="33-initial-limits-and-what-they-measure"></a>
### Limits

The implemented stock route uses the ceilings in [`limits.gd`](../../../app/workshop/creator/limits.gd) and its readers: 8 MiB `.mod`, 32 MiB GEO and GLB, 16 MiB per image file, 16 images, 64 materials, 512 nodes, 200,000 triangles and 4,096 folder entries. Those files own the values.

Proposed ceilings for package and folder import, none of them measured performance:

| Counter | Proposal |
| --- | --- |
| Original capture per job, whole archive or sum of folder members | 64 MiB |
| Produced or copied bytes per job, across all nested layers | 256 MiB |
| One member / one inflated PKG body | 32 MiB / 128 MiB |
| Private staged disk, all jobs together | 512 MiB |
| Archive and tree entries, shared / inside one PKG | 4,096 / 2,048 |
| Container layers, counting the outer file | 4 |
| Dependency graph: nodes / edges / depth | 4,096 / 16,384 / 32 |
| Virtual path: bytes / depth | 512 / 16 |

All nested readers share one job budget. Check a limit before allocating or appending, using subtraction or division so the check cannot overflow. Track actual work, live buffers and staged disk separately. A byte limit is not a memory guarantee, so measure RSS and VRAM in exported builds. Run one import worker at a time until abandoned work is reaped.

Whole Jets.zip (141,530,350 bytes) and AllPublic.zip (1,260,906,736 bytes) exceed the capture limit and serve as refusal cases. Planes.zip (63,166,915 bytes) fits the input limit only. A smaller extracted fixture is a different input: record its parent archive, entry and hashes. Raising a limit needs measured resource and cancellation evidence.

## PKG container

This is the grammar of the [research probe](../../../research/aircraft-creator/phoenix/inspect_pkg.py), which accepted 20 of 25 package observations. It is not a universal Phoenix specification. Integers are little-endian.

```text
package:
    u8 marker == 0
    u16 header length (at most 4096), then ASCII digits "." six digits
    u16 chunk_count in 1..2048
    repeat: u32 compressed_size (1..64 MiB); u32 plain_size (1..1_024_000);
            one zlib stream using exactly compressed_size and giving exactly plain_size
    input fully consumed
body (all chunks joined):
    bytes 01 00 01 00
    children(): u16 count, then per child
        u8 kind; u16 name length; raw name (at most 4096)
        kind 1: children()              # directory, depth at most 32
        kind 0: u16 author-path length; author path; u32 size; payload; u16 0
        other: refuse
    at most 512 trailing bytes, all zero
```

- The header label can match the model revision. It does not identify a simulator or container version. A short `1.0` header is outside this profile, not proven corrupt. Update packages use marker 1 and a free-form label ([observed variant](../../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#34-variants-and-update-packages)).
- Check the full range before every read. Godot returns zero for short integer decodes and clamps slices, so a truncated final `u16` could look like a valid zero.
- Each chunk needs a verified checksum, real stream end, exact input and output counts, and no second stream. The engine helper in [`inflate.gd`](../../../app/workshop/creator/inflate.gd) refuses a declared window smaller than the output. That is a safe PNG policy but legal zlib, so PKG needs its own qualified adapter or an explicit "unsupported" result. Leave the PNG rule alone. Wrapping `clearview/deflate.gd` is not enough: the wrapper must also enforce the header window on back-references, Adler-32 and exact consumption. Preset dictionaries are unsupported.
- Keep separate locations for the PKG file, inflated body and member. A member offset cannot be added to a compressed offset. Use an explicit "phase unavailable" location instead of a made-up byte.
- For a trailer over 512 bytes report `TRAILING_DATA_LIMIT`. For a nonzero byte within the bound report `NONZERO_TRAILING_DATA`.

For ZIP, support single-disk ZIP32 with methods 0 and 8, agreeing local and central records, non-overlapping ranges and CRC checks. Refuse ZIP64, encryption, multi-disk archives and links ([APPNOTE 6.3.9](https://pkwaredownloads.blob.core.windows.net/pkware-general/Documentation/APPNOTE-6.3.9.TXT)). Mark members whose payload was not read as unchecked.

## Names, candidates and dependencies

- Build the complete tree, including empty folders and unselected entries, before choosing a candidate. The research JSON omits folder identities, so it cannot serve as that tree.
- Refuse traversal, absolute, drive and UNC paths, NUL, embedded separators, empty components, case or Unicode aliases, duplicate files and a file used as a folder. A first version may accept ASCII only.
- Member paths are data. Store outputs under generated names. Redact author-local paths in public reports.
- Classify complete aircraft, definition-only variants, schemes, previews, sounds and sites separately. A `.var` without its base, a thumbnail or a paint pack is not an aircraft.
- Resolve every mandatory reference transitively, for example definition → material → image. A missing or ambiguous mandatory item stops that stage. Two matches for an optional item are also ambiguous. A missing optional sound allows only a labelled partial preview. Never search outside the captured scope, other than the selected installation's shared textures.
- Refuse cycles. A shared leaf is not a cycle and keeps every incoming edge. Cache each finished node's maximum descendant depth, so the depth limit gives the same answer in any visiting order.
- Duplicate bytes can share storage. Aircraft, member and object identities stay separate.

Three relations need independent proof when a record is accepted or reopened. Matching hashes alone prove none of them.

1. **Container → member:** re-index the captured container and compare the decoded member.
2. **Selected files → visual:** the pinned converter reproduces the GLB for that scheme and settings.
3. **Definition → physics:** the pinned compiler reproduces the stored bytes (see [Derivation and caches](#derivation-and-caches)).

## Readable `.mod` files

Port `openrc-phoenix-mod-observed-v1` as a data grammar. Use no Lua runtime, `eval`, includes or permissive number parsing.

- One root `modelTypes.<identifier> = { … }`. Values are tables, quoted strings, fixed decimals, or the symbols `physics.airplane` and `physics.helicopter`.
- Limits: 512 KiB source, 60,000 tokens, 25,000 nodes, table depth 32, 128-byte identifiers, 4,096-byte strings, 64-byte numbers. A scalar inside a table at depth 32 is allowed. Another table there is not.
- Accept LF and CRLF, an absent final newline, trailing commas, empty tables and `--` line comments. Refuse `--[`, bare CR, escapes, exponents, `+1`, `.5`, `1.`, mixed keyed and positional tables and exact duplicate keys. Keep case-distinct keys and report them as ambiguous before mapping.
- Keep raw string bytes, number spelling, entry order and byte spans. UTF-8 with Latin-1 fallback is a display choice. `c3 a9` and `e9` can look alike and remain different names.
- An empty root parses but is not an aircraft. `nodeCount` does not prove GEO topology.
- Interpret a field by its full context, value type and established unit. `Engine` occurs as a number, string and table.

**Numbers.** Compare hinge endpoints as exact decimals first (`COINCIDENT_PIVOTS`), then as float64 (`PIVOT_PRECISION_LOSS`). Conversion must round to nearest, ties to even. `CreatorBytes.exact_float` only recovers its own writer's spelling, so it is not a substitute. Within the 64-byte grammar float64 cannot overflow, a 64-digit coefficient does not fit int64, and 512-bit integers cover every intermediate. Fixed answers: `1 + 2^-53` → 1 and `1 + 3·2^-53` → `1 + 2^-51`.

**Reports.** An 8,421-byte `.mod` made the research inspector build 2,278,748 bytes of JSON before its limit rejected it. Store bounded occurrence IDs and a shared path table, count bytes while writing, and return a small fixed `REPORT_LIMIT` failure.

**Failures.** Keep malformed, unsupported, limit, missing dependency and cancelled outcomes distinct. The current converter reports cancellation as `SOURCE_INVALID`.

## Geometry, images and motion

- **Frames.** Implemented and corpus-checked for stock files: GEO +X left, +Y up, +Z forward, and `Size / 100` metres per GEO unit ([evidence](../../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#4-corpus-results)). Do not apply that scale to every numeric field. Keep source, GLB and placement frames separate; `placement.gd` uses `p_structural = scale · rows · (p_source − datum)` in metres, axes aft/right/up.
- **Transforms.** For an affine map `B`: `p_out = B·p`, `n_out = normalize(B⁻ᵀ·n)`. First bring the source winding to counter-clockwise, then reverse it once if `det(B) < 0`. Split vertices at UV and normal seams. Recompute tangents, including `w`, after reflection, nonuniform scale or a UV change.
- **GLB output.** Stay inside `glb_preflight.gd`: rigid triangles, one self-contained buffer, embedded PNG, no skins, morphs, animation, sparse accessors, mirrored or sheared nodes, or nonempty `extensionsRequired`. Admission also refuses zero extent on any axis. The largest value of an index type is reserved, so index 255 needs 16 bits; the current Phoenix writer uses 32-bit indices.
- **Three separate checks:** a pinned [Khronos validator](https://github.com/KhronosGroup/glTF-Validator) on the exact bytes ([glTF 2.0](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html)), Creator admission of the same bytes, and equivalence with known source geometry. A valid file can hold the wrong aircraft.
- **Images.** Decide by content, not suffix. A `#` scheme file and its thumbnail have different roles. JPEG, TGA and other BMP forms need a bounded decoder. Fix UV and image orientation once. Phoenix specular and glow values are not metallic/roughness values.
- **Author OBJ route.** Accept a small documented directive set, triangles first, with complete position/UV/normal corners and MTL/images inside the captured scope. It recovers no GEO, hinge or flight data.

### Hinges

Refuse an exactly zero or non-finite hinge. Do not reject a small one with an arbitrary epsilon: an AW109 hinge is about 0.06425 units long and a Su-37 axis component is 1.000001. Endpoint order, travel sign and min/max meaning need their own evidence.

```text
P = old parent global, G = moving subtree global, h0/h1 = hinge ends
d = h1 - h0; m = max(|d.x|,|d.y|,|d.z|); refuse m == 0
a = (d/m) / length(d/m)                     # avoids under/overflow
R = proper orthonormal basis with cardinal column k = a
H = affine(R, h0); W = inverse(P)*H; L = inverse(H)*G
neutral: P*W*L == G;  motion: H * R_k(angle) * inverse(H) * G
```

Under a reflection `C`, use `R(C·a, det(C)·θ)`. A sheared or nonuniformly scaled parent needs rebasing with proof, or a static part. The binding applies `sign × role angle` with no gain, offset or mix; the wizard preview uses a fixed 25°, and flight uses simulated surface angles. Check intermediate angles as well as both ends. Two meshes moved by one elevator are not two servos, and a moving gear or nozzle mesh is not a physical capability.

## Source lineage and player edits

Creator setters keep only a coarse origin, so adopting a community value field by field needs a versioned definition change agreed with AC-CV-05 and AC-FS. Each adopted value keeps its observation, source span, original unit, conversion and later overrides. Keep the aircraft quantity `{value, unit, kind, source}` closed.

| Event | Aircraft `kind` |
| --- | --- |
| Established source value adopted | `borrowed` |
| Inferred default or uncertain conversion | `estimated` |
| Player edit, with the source kept as ancestry | `manual` |
| Independent measurement | `measured` |
| Compiler result from named inputs | `derived` |

Inventory items and vectors need evidence per component, or adoption of those fields must wait. Replacing the source clears its associations and keeps unrelated edits. Read-only reports and paint choices must not change physical bytes. The same number with a different `kind` or `source` may.

Removing or contradicting one provider marker must not lift a known restriction. A fully stripped GLB imported again is an ordinary GLB; do not claim its origin can be detected.

## Derivation and caches

`CompileBinding` v1 and `CompiledPublication.valid_pair` check structure and hashes, not that the definition produced the physics. The decisive test pairs definition A with valid physics B for the same UUID and recomputes every hash. It must fail.

Recompile with the pinned compiler, package contents, UUID, serializer and environment, bypassing caches keyed only by ID, state of charge or document revision. Compare exact bytes. If the profile or platform is not qualified, report the derivation as unavailable and keep the stored bytes. Do not add a tolerance afterwards. Historical records still meet today's safety limits, and migration creates a new revision.

Cache keys cover the exact relevant inputs: captured bytes, reader and policy for the index; `.mod` and schema for observations; ordered files, scheme and converter for the visual; the full compiler input, packages and environment for physics; plus start, backend and environment for eligibility. Cache only complete, admitted results.

## Retention, cancellation and commit

- The Store holds one source of at most 32 MiB per record, has a 4 GiB quota and is append-only. A saved draft is not a backup of the original package. AC-PX-08 needs a versioned closure manifest that says whether the whole archive or only selected members were kept. Without the original container, membership cannot be proven from member hashes.
- Coordinate that schema with AC-CV-07, AC-FS-02/10 and AC-13/18/19. Shared objects keep every logical owner. Cancelling removes only private, unaccepted files. Recheck reused object bytes when a new closure refers to them.
- Reopen the exact `{format, aircraft_uuid, revision, record_sha256}`, never "latest".
- Tie each job to its source, candidate, scheme, revision and generation. Check it before adoption, caching, trial creation and publication.
- One serialized owner performs all calls on a Store instance, which is not thread-safe. At commit, recheck cancellation, the exact pointer and index, and the expected revision or record hash; a generation counter alone is insufficient. Cancel wins before the commit decision. Afterwards report "committing", then committed, failed or uncertain. An uncertain readback requires reopening. The Store covers interrupted processes, not power loss.
- A flag cannot interrupt a blocking native call. Measure its worst case or isolate it.

## GEO experiments

None of these has been run. The stock reader did not need them. Use them where corpus evidence cannot settle meaning: winding, normals, materials, `Size`, transforms, hinge sign, Builder's own changes and unsupported files such as the Su-37 GEO.

<a id="1-what-the-additional-research-actually-supports"></a>
Known workflow evidence: a [Builder guide copy](https://www.scribd.com/document/739064752/UserGuide), an author's [2015 posts](https://www.rcuniverse.com/forum/rc-flight-simulator-software-138/11612102-phoenix-builder.html) about missing normals and a displaced rudder, an [Eagle II author's workflow](https://mail.supermotoxl.com/projects-articles/ready-to-drive-fly-models/dancing-wings-hobby-eagle-ii-phoenix-r-c-simulator.html) with Builder 1.0.p, and [Blender 3.2 OBJ notes](https://docs.blender.org/manual/en/3.2/addons/import_export/scene_obj.html) that OBJ carries no parenting. They describe workflows, not the binary layout.

**Method.** Record four states separately: authored source, Builder after import, captured export and optional simulator view. Make three baseline exports, three of the single change, and a return to the baseline. Keep names and paths fixed. Write the prediction before opening a held-out file. Require two controlled changes and a counter-change, then a second author's workflow before generalizing. Compare oriented triangle corners as a multiset, with position, UV, normal and material. An encoder round trip, matching bounds or one plausible float is not proof. Never feed malformed files to the vendor program.

| ID | Change | Question |
| --- | --- | --- |
| E00 | Repeat export and reopen | Which bytes are noise? |
| E01 | Marker vertex 6 x: 9 → 9.5, then other axes and signs | Is position a direct float32? (`00 00 10 41` → `00 00 18 41` if so) |
| E02 | Marker's second UV: (0.75, 0.25) → (0.625, 0.25) | Which corner attribute changes? |
| E03 | One supplied normal; normals omitted or written | Kept, recomputed or dropped? |
| E04 | Reverse two marker corners, same normal | Winding or normal: which decides facing? |
| E05 | Permute vertices and remap faces | Do surfaces survive a reorder? |
| E06 | Material assignment, one RGBA value, texture bytes under one name | Where does the object → material → image link live? |
| E07 | One translation, rotation, nonuniform scale or reflection | Baked, stored as a node, or lost? |
| E08 | Model `Size`; separately one physical dimension | Which values does `Size` scale? |
| E09 | One hinge endpoint; separately part or travel | Where are hinge, role and sign stored? |
| E10 | Duplicate an object, change one copy; equal names | Shared, instanced or independent? |
| E11 | Builder parent/child, move the parent | How do transforms compose? |
| E12 | One added vertex and face | How do records, counts and splits change? |
| E13 | Meshes across an index or count threshold | Does the representation change? |
| E14 | Reorder objects and materials | Is order significant? |
| E15 | Export a scheme's texture and UV data | Do UV origin and image selection agree? |

Original fixture: seven positions, five faces, bounds (0,0,0) to (9,3,5). The first four face cross products are (0,0,−6), (0,−10,0), (−15,0,0) and (15,10,6); the marker's is (0,0,2).

```obj
v 0 0 0
v 2 0 0
v 0 3 0
v 0 0 5
v 7 0 0
v 9 0 0
v 7 1 0
vt 0 0
vt 1 0
vt 0 1
vt 0.25 0.25
vt 0.75 0.25
vt 0.25 0.75
vn 0 0 -1
vn 0 -1 0
vn -1 0 0
vn 0.7894736842105263 0.5263157894736842 0.3157894736842105
vn 0 0 1
o bodyA
f 1/1/1 3/2/1 2/3/1
f 1/1/2 2/2/2 4/3/2
f 1/1/3 4/2/3 3/3/3
f 2/1/4 3/2/4 4/3/4
o markerA
f 5/4/5 6/5/5 7/6/5
```

## Numeric fixtures

Original test data, not facts about Phoenix axes. Set tolerances before the run, and do not generate expected values with the converter under test.

- **Reflection triangle (decoder only; zero z extent fails admission).** (0,0,0), (1,0,0), (0,1,0), indices [0,1,2], normal +z. Reflecting x gives (0,0,0), (−1,0,0), (0,1,0), indices [0,2,1], normal still +z.
- **Tetrahedron (full visual route).** p0 (0,0,0), p1 (2,0,0), p2 (0,1,0), p3 (0,0,3). Faces [0,2,1], [0,1,3], [0,3,2], [1,2,3], normals (0,0,−1), (0,−1,0), (−1,0,0), (3/7,6/7,2/7). Each face's corners use UVs (0,0), (1,0), (0,1). Materials M0, M1, M0, M1 with base colours (1,1,1,1) and (1,0.5,0.25,1). Reflected in x: bounds (−2,0,0) to (0,1,3), faces [0,1,2], [0,3,1], [0,2,3], [1,3,2], x normals negated, and UVs and materials stay with their source corners.
- **Nested transform.** Child point (2,0,0), rotate +90° about z, translate (0,2,0), parent translates (4,0,0): world (4,4,0). Mapping by `0.5·diag(−1,1,1)` gives (−2,2,0).
- **Reflected hinge.** Axis (0,0,0) → (1,0,0), point (0,1,0), +90° gives (0,0,1). After reflecting x, −90° about −x gives the same point.
- **Pivot wrapper.** P = T(10,0,0), G = T(12,0,0), H = T(11,0,0), axis +z: W = L = T(1,0,0). Child point (0,1,0) moves from (12,1,0) to (10,1,0) at +90°. Siblings stay still.
- **Alpha.** 2×2 RGBA8: red (255,0,0,0), green (0,255,0,128) / blue (0,0,255,255), white (255,255,255,255), UV origin upper left, linear RGB over opaque black. OPAQUE keeps all colours. MASK at 0.5 drops red to black and keeps the other three. BLEND gives black, (0,128/255,0), blue, white.

## Acceptance cases

The table gives the required outcome. Except where existing suites already cover the shared behavior, these cases are specifications, not passed tests. Put new ones in `app/tests/test_creator_phoenix_*.gd`, or extend the shared owner's suite.

### PX-H: summary obligations

| ID | Step | Required outcome |
| --- | --- | --- |
| PX-H-01 | PX-01 | Hash and parse the same bounded bytes. Refuse unsafe reads and aliases. Leave inputs unchanged. |
| PX-H-02 | PX-02/05 | Keep raw bytes, order, repeated names and empty lists. Invent no topology. |
| PX-H-03 | PX-02 | Refuse unsupported syntax, duplicate keys and limits with a location. No execution or partial result. |
| PX-H-04 | PX-03/05 | Handle zero, oblique, tiny and precision-collapsed hinges safely. |
| PX-H-05 | PX-01/06/08 | Refuse a member, report or visual from package B attached to package A, even with recomputed hashes. |
| PX-H-06 | PX-01/03/06 | Stop on missing or ambiguous mandatory files. A missing sound allows a labelled preview. |
| PX-H-07 | PX-06/08 | Keep the provider restriction when a marker is removed or conflicts. |
| PX-H-08 | PX-06/08/09 | Late work never replaces newer work. Separate cancelled, committed and uncertain. |
| PX-H-09 | PX-06/08 | A changed scheme, file, policy, converter or package under the same name invalidates caches. |
| PX-H-10 | PX-08/09 | Resolve the exact old revision within quota and after interruption. Never invent missing sources. |
| PX-H-11 | PX-06/07 | Visual and report edits keep physics bytes. Physical edits recompile and renew evidence. |
| PX-H-12 | PX-00/01/02 | Receipts identify the executed parser. Optimized Python cannot drop a check. |

<a id="3-capture-dispatch-containers-and-namespace-acceptance"></a>
### PX-C: capture, containers and names

| ID | Case | Required outcome |
| --- | --- | --- |
| PX-C01 | PKG, PKG in ZIP, folder, GLB/STL, wrong suffixes | Reader chosen by content; ambiguity reported |
| PX-C02 | Mixed ZIP, paint-only, base-less VAR, site or preview | Separate candidates; none promoted to an aircraft |
| PX-C03 | Many small files crossing the total | Refused before the over-budget write; Store unchanged |
| PX-C04 | FIFO, device, link or swapped folder on each OS | Refused without blocking |
| PX-C05 | File changes during capture | Refused, or hash and parser use exactly the captured bytes |
| PX-C06 | Report path equals or aliases an input | Refused; inputs unchanged |
| PX-C07 | ZIP disagreement, bad CRC, overlap, ZIP64, encryption | Refused at the right layer; unread members stay unchecked |
| PX-C08 | Wrong PKG marker, prefix, kind or truncation | Stable refusal; `1.0` header is "unsupported" |
| PX-C09 | Truncated, corrupt, short, long or doubled zlib stream | No partial member, in Python and in the pinned engine |
| PX-C10 | Two nested 8 MiB outputs under a 12 MiB test limit | Refused on the shared total |
| PX-C11 | Each limit −1, at and +1; long work without output | Correct boundary; cancellation still checked |
| PX-C12 | File/folder conflicts, duplicates, empty names | Refused even when unselected; one explicit record may confirm an implicit folder |
| PX-C13 | Traversal, drive/UNC, NUL, case and Unicode aliases | Refused; raw bytes kept |
| PX-C14 | Zero, nonzero and over-limit trailers | The specific result for each |
| PX-C15 | Whole Jets/AllPublic; small derived fixtures; parallel jobs | Whole files refused; lineage recorded; staging bounded |

### PX-D: definitions and dependencies

| ID | Case | Required outcome |
| --- | --- | --- |
| PX-D01 | LF/CRLF, no final newline, `--` inside strings | Same tree; spans match a hand count |
| PX-D02 | Calls, expressions, escapes, bare CR, binary | Refused at the token |
| PX-D03 | Duplicate and case-variant keys, repeated names, empty lists | Duplicates refused; variants ambiguous; occurrences distinct |
| PX-D04 | `Engine` as text, number and table; familiar labels | Context decides; no sound label becomes propulsion |
| PX-D05 | Limits, 64/65-byte numbers, collapsing pivots, float32 overflow | Typed bounded result in the right phase |
| PX-D06 | The 8,421-byte long-path `.mod` around the report limit | `REPORT_LIMIT` before the large report exists |
| PX-D07 | Geometry present only in another root; optional sound absent or doubled | Stop; labelled omission; ambiguity |
| PX-D08 | Two aircraft with identical files | Bytes may be shared; identities stay separate |
| PX-D09 | Container A with B's member, report or GLB and new hashes | Refused |
| PX-D10 | Changed unit, frame, scheme, root or policy | New fingerprint; no silent reuse |

### PX-G: geometry, appearance and motion

| ID | Case | Required outcome |
| --- | --- | --- |
| PX-G01 | Known source/export pair and a held-out workflow | Exact scope reported; unknown profiles refused |
| PX-G02 | Unknown or truncated record, bad index, cycle, non-finite value | Affected stage refused |
| PX-G03 | Reflection triangle, both source windings | Correct winding, UV and normal; unknown winding blocks the claim |
| PX-G04 | Tetrahedron through validator and admission | Exact corners; a valid but wrong mesh fails |
| PX-G05 | Nested transforms, instances, equal bytes | Correct world points, no double transform |
| PX-G06 | Missing or zero normals, reflection, normal map | Qualified result or an explicit unresolved mapping |
| PX-G07 | Seams, several materials, alpha fixture | Correct corners, colours and scheme image |
| PX-G08 | Misleading, oversized, TGA or DDS images | Bounded refusal by content |
| PX-G09 | Index 255 and 65535, one past the end | Legal index width; range errors refused |
| PX-G10 | Bad accessors, skins, animation, required extensions, zero extent | Creator subset enforced |
| PX-G11 | Zero, collapsed, 1e−250 and oblique hinges | No underflow and no arbitrary epsilon |
| PX-G12 | Hinge fixtures at neutral, middle and both ends | Exact pose and sign; siblings unchanged |
| PX-G13 | Sheared parent, overlapping or too many parts, gain or mix | Proven rebasing or a labelled static part |
| PX-G14 | OBJ with negative indices, missing MTL, concave face, escaping path | Documented subset only |
| PX-G15 | GLB B attached to source A; scheme change with warm cache | Mismatch detected |

### PX-R: integration, derivation and storage

| ID | Case | Required outcome |
| --- | --- | --- |
| PX-R01 | Caller changes its buffer during or after inspection | Owned bytes used, or the change detected |
| PX-R02 | Provider marker present, removed, conflicting or unknown | Restriction kept on every route |
| PX-R03 | Definition A with physics B and recomputed hashes | Recompile refuses; A/A and B/B pass |
| PX-R04 | Package or compiler changed behind the same ID | Cache missed or refused |
| PX-R05 | Same value from different sources; report-only edit | Provenance reaches the cache key; report edit keeps bytes |
| PX-R06 | Observe → adopt → override → save → reopen → compile | Value, unit, span and ancestry survive |
| PX-R07 | Mixed-origin inventory item and vector | Evidence per component, or refused |
| PX-R08 | Paint edit; then physical edit | First keeps physics; second invalidates qualification |
| PX-R09 | Source replaced under the same name | Old links cleared; other edits kept |
| PX-R10 | Paused job A finishes after B | A cannot adopt, cache, publish or start a trial |
| PX-R11 | Cancel or close in each phase, repeatedly | Measured latency; workers and disk stay bounded |
| PX-R12 | Pointer or index changed with equal generation; two writers | Exact checks refuse |
| PX-R13 | Cancel just before and just after commit starts | Old state kept, or the true result reported |
| PX-R14 | Fault in staging, pointer change and readback | Prior state kept, or `UNCERTAIN` and reopen |
| PX-R15 | Shared closure, archive, exact quota | Owners distinct; all retained bytes charged |
| PX-R16 | Reopen an old revision; original container missing | Exact revision, or an explicit unavailable result |
| PX-R17 | Stored object replaced with same-size bytes | Fresh check catches it |
| PX-R18 | Every save, load, publish, resolve and trial entry point | Same restriction, no bypass |
| PX-R19 | Concurrent calls and close on one Store | One serialized owner; UI not blocked |
| PX-R20 | Unknown compiler profile; tightened policy | Unavailable; history unchanged; migration is a new revision |

`test_creator_source_ref.gd` already refuses a mixed A/B record that still carries A's receipt. PX-R03 needs the stronger case with a recomputed receipt.

### PX-F: flight and exported builds

| ID | Case | Required outcome |
| --- | --- | --- |
| PX-F01 | Supported aeroplane; twin EDF, biplane, pusher, retract, flap, vectoring and helicopter cases | Only the owner-supported or explicitly labelled estimated domain flies. No default trainer. |
| PX-F02 | Wizard → `app_root` → `main`, including edited requests | Every acting route checks identity, backend, start and gates |
| PX-F03 | Saved-aircraft start | `PublishedTrial` stays unavailable until its live route is qualified |
| PX-F04 | Clean Windows, Linux and macOS exports | Measured CPU, RAM, VRAM, disk, import/cancel time and reopen |
| PX-F05 | ClearView, GLB and STL after shared changes | Behavior and physical bytes unchanged |

<a id="9-runtime-port-and-discovery-regressions"></a>
### PX-P: runtime port and discovery

| ID | Case | Required outcome |
| --- | --- | --- |
| PX-P01 | 512-byte window with 5,142 output bytes, controls, invalid headers and distances | Adapter matches the reference, or says unsupported |
| PX-P02 | Missing bytes of the final zero count; each truncation | Refused; cursor does not move |
| PX-P03 | Fields split across chunks; `.mod` error in a nested member | Correct bytes and separate locations |
| PX-P04 | `c3 a9` and `e9`, repeated names | Raw identities stay distinct |
| PX-P05 | 64/65 digits, tiny and very large values | Exact source kept; float32 refusal comes later |
| PX-P06 | Midpoints around 1, carry point 2 − 2⁻⁵³, signs, negative zero | Nearest-even bits; exact comparison first |
| PX-P07 | Buffer changed between copy, index and hash | Same private bytes throughout |
| PX-P08 | Cancel during inflate, copy, hash, comment or report | Bounded; cancelled ≠ limit ≠ invalid |
| PX-P09 | Missing leaf, shared leaf, cycle, diamond `R→X→Y` with `R→A→X` | Full closure; diamond refused at depth 2 and passed at 3 in both orders |
| PX-P10 | Same folder listed A/B and B/A | Same identity and ambiguity result |
| PX-P11 | Budget ends after one of three packages; then a complete pass | Incomplete stays incomplete; valid sibling still selectable |
| PX-P12 | 134- and 184-byte dual-format vectors | No first-match choice |
| PX-P13 | Layer limit, and table depth 32 with a scalar or table child | Separate depth policies enforced |
| PX-P14 | E00–E15 with held-out predictions | No layout claim without matching corners and materials |

The research receipts hold 19 original Python vectors and their scope in the [port audit](../../research/aircraft-creator/phoenix-port-audit-2026-11-18.md). They cover some PX-P inputs, and "accepted" there means research syntax only.

## Delivery slices for community import

| Slice | Output | Cases that must pass |
| --- | --- | --- |
| PX-I1 | Capture, dispatch, PKG tree, names | PX-C01…15; container parts of PX-P01…03, 07, 08, 10…13 |
| PX-I2 | Readable `.mod` and candidate closure | PX-D01…10; definition parts of PX-P03…06, 08, 09, 13 |
| PX-I3 | Independent GEO evidence | PX-G01…05, PX-P14 |
| PX-I4 | One visual route with images and hinges | PX-G06…15 |
| PX-I5 | Provider schema, adoption, guards | PX-R01, 02, 18; in-memory parts of PX-R06…10 |
| PX-I6 | Retention, recompile, commit | PX-R03…07 persisted; PX-R11…20 |
| PX-I7 | Exact flight candidate | PX-F01…03 and owner campaigns |
| PX-I8 | Release profile | PX-F04, PX-F05 |

Stock import has already delivered parts of PX-I4, I5 and I7 for its own profile. Follow the parent's phase order, and use these slices to check that a community route is complete. Read-only inspection can ship before the later slices.

<a id="71-commands-for-application-implementation-work"></a>
## Evidence for a campaign

Record the commit and dirty state, fixture, parser, converter and policy identities, engine, OS and architecture, exact command and result, stages not tested and resource use. For a real sample add its source, author, revision, byte size and hash, selected member and scheme, and rights basis. Report "not run" as such.

Run the current reader suite `test_creator_phoenix_readers.gd` with the [checked runner](../../tools/shared.md#one-godot-script) or the test pool. Research checks and their commands are in the [tool guide](../../../research/aircraft-creator/phoenix/README.md). The 16 bulk-ZIP scanner tests first passed with a stand-in PKG inspector. On native Windows they gave 5 passes, 2 failures, 8 errors and 1 skip because capture needs POSIX calls. Rerun them against the real inspector on a POSIX host before relying on the scanner.

Existing suites to extend: `test_creator_compile_binding.gd`, `test_creator_source_ref.gd`, `test_creator_compiler.gd`, `test_creator_source_installation.gd`, `test_creator_trial.gd`, `test_creator_import.gd`, `test_creator_selection_state.gd`, `test_creator_persistence_ui.gd`, `test_creator_store.gd` and `test_creator_published_trial.gd`.
