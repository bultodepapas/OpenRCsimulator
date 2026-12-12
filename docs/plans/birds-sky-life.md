# Birds over the Club field

Five species fly authored circuits over the Club field. Light and cloud cover change which flocks the pilot sees. Their positions are independent of the wind and lift acting on the aircraft. Scenery owns **SC-BIRD**. The roadmap owns Gate SC. [Track registry](../TRACKS.md) · [Roadmap gates](../../ROADMAP.md#execution-order-and-release-gates)

## Current implementation

| Flock at full strength | What the pilot sees | Basis for the motion |
| --- | --- | --- |
| 9 griffon vultures and 6 white storks | Two flocks circle and glide together in daylight. Overcast thins the soaring birds. | Griffon tracks gave a median turn radius of 22 m over 578 turns. The stork study reported 20.3 m and 0.92 m/s climb over 24,495 circling events. |
| 2 red kites | Forked tails twist as the kites circle and quarter the east paddock. | The track audit found roughly 11 m radius and 6.4 m/s circling speed across 2,169 circles. |
| 10 barn swallows | Low, tight turns over mown grass west of the flight line. | Measured coursing averaged 0.43 m above ground with a 5.1 m turn radius. |
| 12 common swifts | An evening group circles above the club, then climbs away. | Tracked swifts averaged 9.7 m/s. The director distinguishes morning from evening at the same solar elevation. |

Each physical quantity in the species file has a value, unit, kind and source. Stork and swallow wingbeat rates are measured. Vulture, kite and swift rates in this file come from a formula. Prefer measured gaits where available, especially for corvids, pigeons and gulls, whose wingbeat rates the formula overpredicts. The validator checks quantities, shapes, ranges, shader limits and closed tracks. Invalid data suppresses the bird layer. [Species and flocks](../../app/data/scenery/birds/birds.json) · [Measurements, proxies and gaps](../research/scenery-investigations/SC-BIRD-00/README.md#4--numbers-per-species) · [Validator](../../app/scenery/birds/bird_data.gd)

**Settings → Graphics → Birds** changes density live. Keep saves the choice. Normal follows the scenery tier (Low 50%, balanced 75%, High 100%), Few halves that density, Many uses full density, and Off sends every bird away. Sun elevation, morning or afternoon and rendered cloud cover still determine which flocks fly. Arrivals and departures take 40–150 seconds of simulation time. A sun jump over 2° or a transition that would exceed the primitive limit applies immediately. A stationary clock settles changes after 0.25 seconds of real time. The scenery build includes birds by default. The launch option `--scenery_birds=off` after `--`, or `OPENRC_SCENERY_BIRDS=off`, skips building the layer. [Density decision](../decisions/presentation.md#scene-detail-and-birds) · [Director](../../app/scenery/birds/bird_director.gd) · [Runtime](../../app/scenery/birds/birds_runtime.gd) · [Scenery switches](../../app/scenery/scenery.gd) · [Reference captures](../../app/capture.sh)

The tracks join arcs and straights tangentially. Evaluating the circuit at a given time reproduces the position directly. Circuit periods divide the 1,024-second shader clock and wingbeats use multiples of 1/1,024 Hz so motion repeats across the wrap. Each group shares one mesh topology with species-specific silhouettes and rig weights. The shader animates bank, hand lag, upstroke fold, soaring tips and tail twist at true scale. The two MultiMeshes draw 35 triangles per soaring bird or 21 per small bird and cast no shadows. The renderer uses half-float-exact instance values for Compatibility and submits only birds out or in transit through `visible_instance_count`. [Tracks](../../app/scenery/birds/bird_tracks.gd) · [Planforms](../../app/scenery/birds/bird_planform.gd) · [Shader](../../app/scenery/birds/sky_birds.gdshader) · [Scene builder](../../app/scenery/birds.gd)

## Readability and evidence

At 1080p and 50° vertical field of view, a 2.6 m vulture 300 m away spans about 10 pixels face-on. A 1.6 m model at 225 m spans about 8. Narrowing to the 6° auto-zoom limit magnifies both about 8.9 times. Silhouette, gait and clearance from the pilot’s sightline therefore matter. Placement tests sample pilot clearance, soaring and swift flight-box clearance, and the swallows’ runway and hedge clearance. Angular separation from a moving aircraft remains the SC-BIRD-09 test. [Placement checks](../../app/tests/test_birds.gd) · [Camera projection](../../app/render/pilot_camera.gd) · [Camera limits](../../app/spec.gd)

On October 24, the Compatibility capture found birds within 1.9–4.9 pixels of the CPU prediction in 14 noon and evening views at 1920×1080. Images repeated byte for byte on that Linux llvmpipe setup. The sampled activity and transition grid reached 805 primitives. The earlier three-species slice had a colour upload defect corrected in the later capture. [SC-BIRD-01…05](../research/scenery-implementation/SC-BIRD-01-05/README.md) · [SC-BIRD-08 capture and correction](../research/scenery-implementation/SC-BIRD-08/README.md)

The per-view allowance is 1,000 primitives and two draws. Oversized custom flocks keep the birds that appear at the lowest density across both groups. In the November RTX 3090 comparison, the reported 4K GPU p50 with Birds Off was within run-to-run noise. Freshness of the viewport timing samples was unverified. The scenery tools give the capture, bench and `attribute_views.gd` commands and the historical LU-34 budget identity. [Allowances](../../tools/scenery/scene_budget.json) · [4K comparison](../research/visual-quality-implementation/VQ-07/knob-costs-2026-11-18/README.md) · [Scenery tools](../../tools/scenery/README.md)

## Work and acceptance

Next, fly the Gate SC owner review and settle the choices below. Test the SC-BIRD-09 sightline and projected-size changes before the proposed murmuration or reactive and ground flocks.

| Step | Remaining work and proof |
| --- | --- |
| SC-BIRD-00 | The prefix is registered. The audit identifies 298 reference files, their licences and hashes. Asset adoption still needs the D10–D12 decisions below. [Source audit and acquisition records](../research/scenery-investigations/SC-BIRD-00/README.md) · [Manifest](../research/scenery-investigations/SC-BIRD-00/sources.json) |
| SC-BIRD-01 / SC-BIRD-06 | For a dusk starling murmuration, test vertex sampling of the proposed RGBA16F flock bake on the target renderers. The proposed offline flock uses seven nearest neighbours. Retain a hashed loop, verify its seam at the clock wrap and capture the dive into the roost. F1 is the texture-free procedural fallback. The current policy targets Forward+ and Mobile for new work and permits a reduced, correct Compatibility path. It supersedes the original Web-export gate. [Renderer policy](../decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer) |
| SC-BIRD-02 / SC-BIRD-03 / SC-BIRD-04 | Add habitat and calendar fields with validation. The validator checks mass and gait ranges independently. Tobalske’s observed upper mass limit for flap-bounding (about 300 g) is a proposed cross-check. Compare silhouettes with the CC0 PhyloPic planforms and attributed CC BY raptor plate. Capture hovering, bounding and speed-linked wingbeats. [Biology and alternatives](../research/scenery-investigations/06-birds-sky-life-survey.md) |
| SC-BIRD-05 / SC-BIRD-08 | Extend the director with calendar windows, landscape habitat tags and local rain/storm observations. Mean-wind kettle drift, stork leader/follower motion, wind-dependent kestrel hover, herons and gulls remain proposals. Check new tracks against species measurements and terrain, trees and runway clearances on the selected field. |
| SC-BIRD-07 / SC-BIRD-09 | Capture noon and sunset contrast, aerial perspective, ground bounce and backlit feathers. On a recorded approach with auto-zoom, check the pilot-to-model exclusion cone (3° proposed) and the proposed pixel tiers (speck below 4 px, silhouette at 4–40 px, near above 40 px). Only the silhouette tier exists today. Check subpixel sparkle and sun crossings in motion. |
| SC-BIRD-10 / SC-BIRD-11 | AUD owns auditions, attribution and moving calls at visible birds’ positions. Regional field ambience already plays independently. For near birds, compare reweighting a licensed mesh to the shader rig with baked vertex animation. Check up to eight near instances, silhouette and actual draw cost at close range. [Field ambience](field-ambience.md) |
| SC-BIRD-12 / SC-BIRD-16 | With owner approval, trial up to 48 seeded, tick-stepped presentation agents for aircraft startle, rare mobbing or a raptor pass. Keep reactions clear of final approach. Record event markers with the flight-log owner and repeat the same tape on the same build. For ground birds, capture a taxi-induced flush from grass or roofs and later resettling. |
| SC-BIRD-13 / SC-BIRD-14 | M5 already has spatial thermal cells. To use birds as lift markers, agree on a read-only observation with M5 and show the kettle follows the active cell. Optional bird strike is parked with CR/physics pending D4 and a session/contact contract. [Wind and thermal field](../WIND-ATMOSPHERE-REFERENCE.md#balanced-kinematic-thermals) |
| SC-BIRD-15 | Fly Gate 2 maneuvers with default scenery. The owner judges aircraft readability and records frame p95, draws and memory on the intended machine. Use 1080p first on standard displays and native pixels on Apple Silicon Retina. Price additions through LU-34. The earlier expanded-flock estimate of about 10,700 primitives and eight draws exceeds the current allocation. [Scenery gate](../SCENERY-PLAN.md#remaining-work) · [Display targets](../../AGENTS.md#display-resolution-priorities) |

## Owner decisions

D2 is implemented. The remaining entries are proposals or acquisition decisions.

| ID | Choice and status |
| --- | --- |
| D1 | Confirm the proposed Iberian/Mediterranean set. Data files would let other landscapes select regional species. |
| D2 | The independent live Birds setting defaults to Normal. Keep it adjustable even as other scene detail changes. |
| D3 | Decide whether birds should react visually to an aircraft flying nearby. |
| D4 | Decide separately whether a strike may affect the session. The proposed hazard requires explicit opt-in. |
| D5 | Decide on a near tier using models reweighted to the shader rig. The source audit identified CC0 raven and pigeon candidates. |
| D6 | Confirm the proposed October–March dusk murmuration and separate cinematic override. |
| D7 | Decide whether soaring birds should mark actual lift from the spatial wind field. |
| D8 | Confirm ground flocks that flush on taxi and resettle. |
| D9 | Decide whether the field calendar should govern migrants and seasonal flocks. |
| D10 | Hold the Quaternius eagle and bat pending resolution of the CC0 page claim versus QAL terms. |
| D11 | The CC BY Sketchfab stork, gull, vulture and OSU kestrel/hawk candidates still need owner retrieval and licence review. |
| D12 | For selected Freesound clips, obtain lossless originals, verify redistribution and attribution, and audition for speech, traffic and aircraft. Use synthesis for gaps such as a clean wing clap. [Audio audit and preview status](../research/scenery-investigations/SC-BIRD-00/README.md#3--sounds-92-files-152-mb) |
