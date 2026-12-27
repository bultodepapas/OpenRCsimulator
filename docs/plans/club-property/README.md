# Club property: boundary, entrance and near farmland (SC-26)

The Club Field is now a piece of rented farmland with its own boundary, a lane from the village road and worked fields around it. This page records the audit, the references, the layout and what remains open. It covers normal play at the Club Field; [the earlier north hedge](../club-field-hedgerow/README.md) still serves recorded flights and scripted launches.

![Before and after, from the south, at the village road and from high up.](before-after.jpg)

*Compatibility renderer on Mesa llvmpipe, 1280 × 720, High. Left before, right after.*

## Audit

| What was wrong | What replaces it |
| --- | --- |
| The property had one boundary: 600 m of hedge and wire to the north that ended in open grass. | A closed boundary on all four sides, with gates where vehicles need them. |
| Up close the hedge was a flat, nearly black prism with chopped ends. From the pilot it was a thin dark line. | Hedges with an uneven outline, a ragged top, several kinds of bush, closed ends and uncut grass at the foot. |
| Fences were identical square beams without end posts, struts or gates. | Round, slightly leaning posts, strainers with struts, netting with a plain top wire, three-rail timber at the entrances. |
| The entrance had no gate, sign or verge. The track was a flat ribbon with hard edges, cut off at the road. | A set-back gate between splayed rail fences, a sign, a gravel mouth and a two-track lane with a grass crown and power poles. |
| From above, the first 450 m were featureless green. Fields farther out were isolated squares edged with painted dark strips. | Nine fields share their edges with the lane and the club. Real hedges replace the painted strips out to 1,180 m. |
| No trees stood between 60 and 250 m, and sizes varied little. Groves turned mint green from above. | 262 trees between 3 and 16 m tall in six kinds, 246 bushes, and leaf colours per species that hold from above. |

The mountains, sky, runway, clubhouse, pit shelters, flightline fence, paddock, lake and the distant groves seen from the pilot already worked. They stay as they were.

## Layout

![Plan from the generator, north up: fields, boundary hedges and fences, gates in red, lane, village road, groves and lake.](layout.png)

Coordinates are north and east in metres from the pilot; the runway is centred at N 15.

- **Boundary.** The north hedge moves from N 242 to N 103–108 (N 149.5 with the car circuit), then steps back around the lake to N 151. East stands at E 188–204, south at N −72 to −88, west at E −150 to −181. The stock fence stands 1.75 m inside the hedge.
- **Why no nearer.** Obstacles beside the runway stay below a slope of 1:10, half of what ICAO Annex 14 allows for its smallest runways. Boundary hedges are cut at 1.35 m, and no tree stands on the north hedge between E −112 and E 98.
- **Lane.** 735 m from the car park to the village road at N −680, with the metal gate set back 14 m so that a car and trailer can wait off the road.
- **Outlying hedges.** 20 km around the fields that the countryside already had and along the village road, with gaps for access. They stop at 1,180 m because the ground is flat only to 1,500 m.

The layout is fictional. [`place.py`](../../../tools/scenery/property/place.py) generates it, checks its clearances and labels each size as borrowed or estimated.

## References

| Subject | What we took | Source |
| --- | --- | --- |
| Hedges | At least 1 m high and 1.5 m wide, few gaps, a tree now and then | [Hedgerow actions, GOV.UK](https://www.gov.uk/guidance/how-to-do-the-sfi-actions-for-hedgerows) · [Hedgerow creation, Wales](https://www.gov.wales/sites/default/files/publications/2023-01/small-grants-environment-hedgerow-creation-guidance.pdf) · [Derelict hedgerows, Peak District](https://www.peakdistrict.gov.uk/__data/assets/pdf_file/0014/2165/derelict-hedgerows.pdf) |
| Stock fence | Posts every 3–3.5 m, strainers with struts at ends and corners | [Specification, Ribble Valley](https://webportal.ribblevalley.gov.uk/planx_downloads/24_0898_Stock_fencing_specification_101224.pdf) |
| Field entrance | 3.6 m gate, set back 13–15 m, widened mouth | [Agricultural access, Nottinghamshire](https://www.nottinghamshire.gov.uk/media/su5mrjsr/39-agricultural-access.pdf) · [Vehicle crossing, Milton Keynes](https://www.milton-keynes.gov.uk/sites/default/files/2026-05/MKCC-1100-016%20-%20Agricultural%20Vehicle%20Crossing%20Detail.pdf) |
| Club sites | A mown strip inside rented farmland, reached by a track | [BMFA handbook](https://handbook.bmfa.org/?p=3676) · [Anatomy of a flying field](https://www.modelaviation.com/article/anatomy-flying-field) |

The [photograph list](references.json) names 18 pictures of lanes, hedges, fences and paddock gates with author and licence. They informed the shapes only; none is in the game.

## How it is built

- **One record.** A normal launch adds `property = {version = 1}` to the installed Club record. Drawing, collisions, sounds and flight logs all read it, so a replay rebuilds the world it flew in. Moving a solid needs a new version. `--property=on|off` or `OPENRC_CLUB_PROPERTY` overrides it. Pinned, trace and test launches keep the old boundary unless they ask for the new one.
- **Solids.** [`club_property.gd`](../../../app/scenery/club_property.gd) turns every hedge, bush, tree, gate, fence and pole into contacts. They are the same at every quality.
- **Budget.** Race ground, car circuit and property together use 9,078 of the companions' 10,000 solids. A test keeps at least 700 free.
- **Drawing.** [`property_view.gd`](../../../app/render/property/property_view.gd) and [`hedge_kit.gd`](../../../app/render/property/hedge_kit.gd) bake everything into cells when the field loads. No script runs per frame. New C++ would have nothing to speed up here, and it would require requalifying the native packages.
- **Hedges in three layers.** The solid body has no cut-outs, so depth and shadow passes read no texture. The ragged top and the separate leaves shrink into it with distance.

| | Low | Medium | High |
| --- | --- | --- | --- |
| Hedge bodies, trees, fences, gates, poles | all | all | all |
| Reach of the ragged hedge tops | 130 m | 260 m | 450 m |
| Reach of separate leaves and foot grass | 18 m | 48 m | 85 m |
| Leaves per 4 m of hedge, each side | 9 | 17 | 30 |
| Reach of fence posts / netting | 260 / 40 m | 400 / 80 m | 560 / 130 m |
| Leaf relief on the hedge body | no | yes | yes |

## Cost

GPU time per frame at 1920 × 1080 on an Intel UHD 630, Compatibility, 2026-12-27. Each value is the mean of two runs; repeats agreed within 1 ms. The old boundary and the new property were timed in the same session with the race ground and car circuit in place.

| View | Low | Medium | High |
| --- | --- | --- | --- |
| Pilot, north | 20.2 → 22.2 ms | 63.2 → 69.2 ms | 73.4 → 80.3 ms |
| Pilot, north-west | 17.5 → 19.5 ms | 53.7 → 60.7 ms | 61.8 → 70.3 ms |
| Over the club, 70 m up | 25.0 → 28.3 ms | 78.7 → 84.3 ms | 96.5 → 104.6 ms |
| Beside the north hedge | 15.2 → 19.3 ms | 48.1 → 56.1 ms | 56.3 → 65.6 ms |
| Over the entrance | 12.6 → 18.3 ms | 44.4 → 57.4 ms | 53.3 → 69.4 ms |

Low is set up as the game does on such a chip: 75 % render scale, no MSAA, no sun shadow map, simple trees. Medium used 2× MSAA and High 4×, both beyond what this chip is offered by default; they show relative cost only. Near trees are most of what remains. Drawing the hedge bodies as solid geometry, instead of whole hedges as cut-outs, cut the added cost on High by 29–51 % depending on the view.

Video memory grows by about 15 MB. The field loads 0.2–0.6 s faster, because fewer old pieces are built.

## Evidence

- `test_club_property.gd` checks the solids, the runway clearance, exact replay, equal placements at every quality, ground and hedge winding, draw counts and spare solids. `test_place.py` checks that the committed layout matches its generator. Both run in [`app/test.sh`](../../../app/test.sh).
- The Ugly Stik flown into hedges, bushes, a fence, a gate, a pole, trees and a bale gave byte-identical results in the Linux native kernel and the GDScript reference, in all ten scenarios.
- Captures cover the pilot's views, the lane, both gates, the village road and four heights.

## Open

| Step | What remains |
| --- | --- |
| SC-26a | Owner flies the circuit and judges readability of the airplane against the nearer hedge and trees. |
| SC-26b | Frame time on NVIDIA and Apple hardware, and the look in Forward+ and Mobile. |
| SC-26c | Native contacts on Windows and macOS with the new solids. |
| SC-26d | Species with bare or autumn crowns, and hedge colours by season. |
