# Landscape upgrade evidence

Status: implementation delivered through **LU-34**, checked 2026-10-21. Dated reports retain the native captures, asset provenance, software checks and exports; they do not establish physical validity or independent pilot acceptance. The nearby scenery-query target and lower-end hardware/pilot review remain open. Owner: environment integration lead. Current cross-track gates are in the [landscape guide](../../LANDSCAPE-PLAN.md#landscape-integration).

The installed target is Godot **4.7.2**, Compatibility/OpenGL. This index points to the dated records; consult those reports for each implementation snapshot and its exact limits.

| Step | Evidence |
| --- | --- |
| LU-00 | [Repository audit and research](LU-00/README.md), [resources, licenses and rejected alternatives](LU-00/resources.md) |
| LU-01/02 | [Vegetation, people, parking and complete parked fleet](LU-02/README.md) |
| LU-03 | [Lamp hardware, windows and exposure integration](LU-03/README.md) |
| LU-04/06 | [Final native screenshots, glare checks, frame measurements and regression results](LU-06/README.md) |
| LU-05 | [Swept scenery collision, responses, checkpoints and cost](LU-05/collision-report.md) |
| LU-07–10 | [Connected crowns, gravel shoulders, service details, marker optics and detector optimization](LU-07/README.md) |
| LU-10-R1 | [Empty hull-envelope query repair, oracle parity and separate session limits](LU-10-R1/README.md); full-flight cost acceptance remains open |
| LU-11–14 | [Filtered gravel, construction details, twilight palette, collision coverage, native evidence and cost](LU-11/README.md); [resources/licenses](LU-11/resources.md) |
| LU-15 | [Review of 14 native images and selection of the next upgrades](LU-15/README.md); followed by the implementation below |
| LU-16–20 | [Image-led horizon, vegetation, ground and lighting refinements](LU-16/README.md) |
| LU-16-R1 | [Closer SRTM mountain relief, fixed winding, native captures and bounded rendering cost](LU-16-R1/README.md) |
| LU-16-R3 | [Club mountain crests and surface detail, two investigation rounds and verification](LU-16-R3/README.md) |
| LU-16-R2 | [Finer crests, downloaded surface detail, rejected automatic LOD and repeated native measurements](LU-16-R2/README.md) |
| LU-21 | [Replacement cars/people, native images, performance, collisions, regression and licenses](LU-21/README.md) |
| LU-22–27 | [Downloaded vegetation, finite lake, water contacts/audio, native captures, performance and export proof](LU-22/README.md) |
| LU-22-R1 | [Textured lake bank, matched field grass, native before/after views and lake regressions](LU-22-R1/README.md) |
| LU-22-R2 | [Downloaded waterlily leaves and blossoms, emergent reeds, native views and lake regressions](LU-22-R2/README.md) |
| LU-28 | [Agricultural plain, connected roads, farms, settlement details and measured rendering cost](LU-28/README.md) |
| LU-29 | [Turbine/antenna beacons, hillside homes, regional lighting details and native cost](LU-29/README.md) |
| LU-30 | [Downloaded transmission towers, insulators, connected conductors and native measurements](LU-30/README.md) |
| LU-30-R1 | [Closer nine-tower corridor, optimized insulators and efficient nighttime markers](LU-30-R1/README.md) |
| LU-31 | [Lossless botanical placement and mesh accounting optimizations, parity and native measurements](LU-31/README.md) |
| LU-32 | [Per-frame lighting/storm caching, paired CPU cost, transition checks and native visual parity](LU-32/README.md) |
| LU-33 | [PBR building roofs, physical UV scale, damage synchronization, native before/after captures and cost](LU-33/README.md) |
| LU-34 | [Scene budget by drawn cost, per-subsystem attribution, source allowances and GPU-compressed vegetation textures](LU-34/README.md); [LU-34-R1](LU-34/README.md#revision-lu-34-r1-instanced-lod-meshes-were-undercounted) counts instanced meshes with LODs per instance |
| LU-25-R1 | [Bounded lake-validation reuse, paired CPU benchmarks and exact behavior checks](LU-25-R1/README.md) |
| LU-25-R2 | [Contact-only lake bounds rejection, repeated runway CPU benchmarks and boundary parity](LU-25-R2/README.md) |
| LU-25-R3 | [Inlined lake polygon edge distance, bytewise parity on 7,001 points and query timing](LU-25-R3/README.md) |
| LU-25-R4 | [Whole-hull lake bounds rejection, bytewise loads/terminal parity and runway session pairs](LU-25-R4/README.md) |
| LU-25-R6 | [Lake swept-query rejection before probe construction, content-equal events and timing](LU-25-R6/README.md) |
| LU-25-R7 | [Memoized lake bank bounds, interleaved-polygon parity and runway session pairs](LU-25-R7/README.md) |
| L21–24 | [Selectable Club field and Green paradise: loading, switching and resource-pack proof](L21-24/README.md) |

The source/license ledger is [UPGRADE_CREDITS](../../../app/assets/landscape/UPGRADE_CREDITS.md). LU-21 adds exact-source CC0 car and human assets; no runtime plugin was added. Existing exact-package CC0 evidence remains authoritative; current author-wide licensing is not substituted for it.
