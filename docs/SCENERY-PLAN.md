# Club field scenery

Club field scenery is on by default. Use `--scenery=off` or `OPENRC_SCENERY=off` for an explicit comparison. **Scene detail** selects Low, balanced (Medium) or High (High/Extreme), and `--scenery_quality` overrides that choice. All tiers retain physical placements. For project priority and Gate SC, see the [roadmap](../ROADMAP.md). [Default and opt-out evidence](research/scenery-implementation/SC-02a/README.md) · [Quality controls](research/visual-quality-implementation/VQ-06b-scene-detail/README.md)

## Current implementation

| Subject | Implementation and evidence |
| --- | --- |
| Field and surroundings | Parking, pit shelters, pavilion, boundaries, hay bales, vegetation, farms, people and animals. Roads and agricultural surfaces belong to the landscape adapter. Generate placements with [place.py](../tools/scenery/place.py) and retain the [asset provenance](../assets/scenery/PROVENANCE.json). [Surrounding plain](research/landscape-upgrade/LU-28/README.md) · [Prop source survey](research/scenery-investigations/01-prop-asset-sources.md) |
| Props and batches | Ordinary props share spatial batches. Tables, benches, sign, shed, folding chairs and pit shelters have [dated build and capture records](research/scenery-implementation/). The nearest tractor uses a reduced CC0 asset above Low. Its procedural version remains available at Low or with `--farm_tractor=off`. [Tractor evidence](research/scenery-implementation/SC-13-R1/README.md) |
| Parked fleet | Thirteen decorative aircraft across five families use baked materials, ground poses, LODs and collision parts. The static fleet has no flight controllers. Lower tiers merge detailed engine materials. [Parked fleet and engine detail](research/scenery-implementation/SC-09-R1/README.md) |
| Contact and damage | The float64 collision world owns static contact. Damage removes failed lightweight props and fence pieces from both visual batches and subsequent contacts. Proxy dimensions, material response and cutoffs are estimated. [Detector and cost](research/landscape-upgrade/LU-05/collision-report.md) · [Local damage](research/crash-damage-investigations/CR-17a/README.md) |
| Birds, ambience and field palette | The Home launch profile enables the time-of-day flock. Reference captures can select birds off. SC-19a provides synthesized field ambience, and SC-23 supplies field palettes. [Birds and sky life](plans/birds-sky-life.md) · [Ambience implementation](../app/scenery/ambience.gd) |

## Field people

The field uses six CC0 character designs across 13 placements. Three members work at pit tables. At Medium detail and above the two flight-line pilots track live companion slots 0 and 1 **when admitted and present**. Each pilot watches the player's aircraft when its slot is empty, faulted or removed. Parked aircraft are static scenery. Other people react to low passes and crashes, and shirt hems respond to wind. Low leaves people static. Scripted flights keep heads at rest. [Population and poses](research/scenery-implementation/SC-HUM-06/README.md) · [Head tracking](research/scenery-implementation/SC-HUM-03/README.md) · [Companion fallback](research/scenery-implementation/SC-HUM-04/README.md) · [Crash glance](research/scenery-implementation/SC-HUM-05/README.md) · [Cloth and faces](research/scenery-implementation/SC-HUM-08/README.md)

The two pilots hold the owner's **draft** Radiolink T12D, with thumbs on the gimbals and neck straps. SC-HUM-01 remains open for the final model and confirmed redistribution terms. Record author, licence, source, dimensions, units and file hashes. Preserve the named gimbal shafts used to fit the grip, regenerate both pilots and check the existing collision envelope, triangle budget and visible hand contact. [Owner delivery and required names](../assets/source-deliveries/radiolink-t12d/README.md) · [Source manifest](../assets/scenery/population/HUMAN_SOURCES.json) · [Grip and licence audit](research/scenery-implementation/SC-HUM-07-R1/README.md)

| Remaining decision or step | Acceptance |
| --- | --- |
| SC-HUM-00/02/09 · Owner review | Finish the reference photo board for silhouette overlays. At Medium or above, use the [display targets](../AGENTS.md#display-resolution-priorities), including the Apple Silicon Retina exception, and judge pilot posture, gaze, clothing and wind amplitude. Remeasure draws/primitives by tier and frame p95 in paired runs on the owner's machine. The dated camera census and outfit/atlas results cover their recorded builds. [Census and budget](research/scenery-implementation/SC-HUM-00/README.md) · [Atlas and draw counts](research/scenery-implementation/SC-HUM-02/README.md) |
| D3 · Retain the draw budget | People must pay for added High/Extreme draws through mesh merging or obtain an explicit owner exception. Remeasure the pilot-view budget before adding work. |
| D4/5 · Preserve the accepted interaction | Keep the player-gaze fallback and Mode 2 thumbs grip. The final T12D asset and redistribution rights remain SC-HUM-01 work. |
| D6/7 · Gate additional animation | Transmitter-stick animation needs SC-HUM-09 approval of Layer B. Crash reactions remain head-only until SC-HUM-09; body reactions are conditional, not an existing commitment. |
| D8…D10 | Owner describes the local field's clothing and climate. D9 remains open: the narrow proposal is to allow attributed CC-BY men's shorts and baseball caps. The survey and outfit evidence do not record approval; do not broaden the clothing source policy until that decision is recorded. Credited CMU clips remain a separate decision. A third pilot requires the collision and companion changes below. Existing outfits use verified CC0 sources. [Asset survey and licence restrictions](research/scenery-investigations/07-field-people-survey.md) · [Outfit evidence](research/scenery-implementation/SC-HUM-07/README.md) |
| SC-HUM-10…12 · Conditional animation | After the review, compare actual licensed clips and retargeting (10), test one OpenVAT pits clip for Compatibility rendering, seams, memory and pause/wrap (11), then evaluate a manually stepped skeleton/mixer prototype for 1, 8 and 20 actors, including a paused transition (12). Heavier animation needs an independent advanced setting off by default. |
| SC-HUM-13 · Conditional placements | A third pilot, spotter, kneeling person or altered collision envelope requires the scenery, collision and companion owners. Regenerate placements, record the new collision/flight-log identity and check the companion admission matrix. Use the [population validation procedure](../tools/scenery/population/README.md#validation). |

## Remaining work

| ID | Next action and required evidence |
| --- | --- |
| Gate SC | Fly the Gate 2 maneuvers with default scenery. The owner judges aircraft readability and records frame p95, draw count and memory on the intended machine. The 800 ms cold-build target remains open. The automated scenery timing check covers warm builds. [View harness](research/scenery-implementation/SC-03/README.md) · [Runway scenario](research/scenery-implementation/SC-25/README.md) |
| SC-18 | Extend shared wind motion to the wind pump, shelter canopy and grazing heads. Rotors and the club flag already use simulation time and wind. |
| SC-19b / AUD-17 | Recorded ambience is integrated with scenery anchors, local cue wind and rain/shore observations. The [field-audio task](plans/field-ambience.md) owns the exact runtime scope and open habitat, action-synchronization, package, cost and listening gates; implied activity does not animate scenery actors. |
| SC-21 | Complete the [field people review](#field-people) before committing to body animation. Generalize the crash flag into a shared field event if a second consumer needs it. |
| SC-22 | Five postcard compositions exist. Home presentation is UI-06 work. |
| SC-BAL · Proposed | [Ambient balloon](plans/ambient-balloon.md) covers a wind-driven Club pass. Keep it opt-in pending the aircraft readability, route and device checks. |
| SC-JET · Proposed | [Distant airliner](plans/ambient-airliner.md) adds occasional high-altitude passes and intermittent condensation trails to the Club prototype plan. Gate on visibility, occlusion and cost. |
| SC-23 | Landscape owns any ground tint accompanying the implemented field palettes. |
