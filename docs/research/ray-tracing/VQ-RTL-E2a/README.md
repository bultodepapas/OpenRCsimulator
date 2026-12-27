# VQ-RTL-E2a · Static caster decisions

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Run](../../../../research/performance/raytracing/realism/README.md#static-caster-audit) · [Windows receipt](gates.json)

The observer predicts ordered mark, coverage, coverage removal and unmark operations on a snapshot of instance and base IDs. It consults no scene objects. Only the original controller submits renderer changes. The snapshot includes the previously marked base and coverage, so the comparison checks one transition at a time. It cannot detect an error shared by both inputs or prove an independently maintained world state.

The Windows RTX 3090 ran the pinned 0019 editor with the experiments through S1, N1, M3b and E2a. Six transitions produced eleven matching operations. The two runs used the same instances. Every corresponding image matched, including a repeated entry, a missing base, an unchanged gate, a mesh replacement and a people batch with coverage. Disabling and enabling again with a deliberately corrupted prediction registered exactly one mismatch. A partial row returned the invalid result.

The test measures a static gate decision, without transfer of ownership. Dynamic proxies, world generations, transform uploads, scene retirement and CPU cost remain separate gates.

## Light slots

[Windows results](slots.json) use the same editor and device for every arm. The native observer receives eligible rows in discovery order from the existing scorer. It independently sorts them and applies role quotas, view versus near priority, previous membership and overflow retention for flashing strobes. The control owns discovery, scores, fixture IDs, the next list and every renderer call.

The seeded sweep matched 2,048 selections with 16,027 slots including ties, repeated IDs, empty input, managed lighting and capacities from 0 to 64. Four malformed batches were rejected. The 21:00 Club capture with the stock Stik matched 258 lists, 3,612 slots and 34 static actions. Both images were byte-identical. In both arms the renderer reported 13 matches for 14 listed lamps. This test checks selection only. The last-view report below identifies the source.

Both captures reported the same eight OpVectorExtractDynamic notices. The [strict F2 geometry control](../VQ-RTL-V1e/README.md#invalid-geometry) also passed all 105 checks on this editor. Windows emitted the expected negative-case errors and a loader warning. The logs did not establish Khronos validation on this host.

## Last view

[Buffer membership](buffer.json) compares selected light bases with the last positional light buffer on the Windows RTX 3090. Set `OPENRC_RT_LIGHT_REPORT=1` and repeat the stock night pose. Use distances 5 and 20 m looking north, then 5 m at azimuths 240° and 120°. Enable the slot observer for 20 m north and 120°.

At both north distances, 13 of 14 listed sources reached the buffer. The missing windsock flood sits southwest of the pilot. The 240° view included that light and omitted two runway threshold lights (16/18). At 120° the flood and two different threshold lights were absent (15/18). Membership accounted for every reported match. The first image matched the previous editor exactly. The report describes a view-dependent difference, without proving which engine culling test removed each source or whether a given pixel received light.

## Cloth transforms

[Windows results](cloth.json) use the complete open experiment through the cloth patch. The predictor reconstructs six tapered segments along the windsock centreline and eight patches from the flag grid. GDScript owns the nodes, the inflated end radii, mesh visibility and all transform assignments. Moving the parent with a frozen grid used to leave the pieces behind. Both cloth paths now include the source world transform in their change check.

The official Linux editor passed 38 module checks. The Windows lane passed 39. Two missing predictions were deliberately injected before the native sweep. All 734 native predictions matched the script transforms within Godot's approximate equality. The first rendered test counted objects before pending renderer work drained. Registering the shader clock and synchronizing before the allocation check removed that failure. The allocation assertion stayed unchanged.

The stock night control and observer produced identical PNGs. Both cloth groups and all 14 pieces matched, as did all 258 light lists and 34 static actions. This compares a frozen Club image and a separate changing cloth sequence. A native ownership transfer and world retirement remain open.

## Scene handoff and repeated rows

[Receipts](rows.json) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#world-and-material-rows)

The optional engine now invalidates the outgoing TLAS and traced answers as soon as another scenario takes over. It keeps the selected sun. Reselecting the same scenario retains its publication. The controller observer pairs each claim with the native generation at enable and checks later status reads and retirement. A restart may advance only the native counter.

The two material buffers alternate independently of TLAS capacity. Each keeps a CPU copy of its last successful payload when reuse is requested. Identical bytes skip the row write. Every publication still writes its generation trailer. An upload failure invalidates the staging copy. A change of scenario or table retirement discards both. The normal TLAS build, lit atlas and per-frame generation validation remain in place.

Uranio ran 24 asynchronous samples each with and without reuse under Vulkan synchronization validation. A new sun could not reactivate the old scene. The new scene published again without another sun submission. Both arms passed injected build and upload failures, motion, geometry retirement, empty and repopulated scenes, mode disable and reactivation. The wrong-generation mutation failed. The lit mirror passed 23 captures.

On Windows, the 1080p lake matched byte for byte. Reuse skipped 35 of 77 row uploads (807,600 logical bytes). This is a diagnostic payload count. The extra CPU copies, end-to-end cost and live transition coverage still need measurement.
