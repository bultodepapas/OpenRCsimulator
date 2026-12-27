# Club property: boundary, entrance and near farmland (SC-26)

The Club Field is now a piece of rented farmland with its own boundary, a lane from the village road and worked fields around it. This page records the audit, the references, the layout and what remains open. It covers normal play at the Club Field; [the earlier north hedge](../club-field-hedgerow/README.md) still serves recorded flights and scripted launches.

![Before and after, from the south, at the village road and straight down.](before-after.jpg)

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

A second audit of the finished property found these:

| What was wrong | What replaces it |
| --- | --- |
| The club's own ground was one lawn from hedge to hedge, 7.5 ha that no club would mow. | 2.8 ha of mown ground where models and people go, a mown path to each field gate, and hay meadow up to the boundary. The mower's edge shows from the pilot. |
| Tall grass tufts still stood on the mown ground. | None there; the short turf stays below 0.12 m. |
| Ash crowns turned bare beyond 60 m, and ash and birch stood still in the wind. | Ash keeps its full crown at 60, 100 and 160 m, and both move within the sway measured for their crowns. |
| Fences without a hedge rose out of a lawn, and gateways had no wear. | Uncut grass under those fences, bare wheel tracks through each gateway, grit and flowering grass beside the village road. |
| Power wires broke into dots, and poles were bare sticks. | Wires stay at least a pixel wide and fade instead. Poles have crossarm braces; the last one has a transformer. |
| Painted tree shadows were hard-edged discs on a stick. | A soft, uneven crown and a thin trunk. |
| Hedge pictures were stored without compression or smaller copies, so they shimmered and used memory. | Compressed, with smaller copies that keep their cover. |

A third audit, after reading how farms, survey reports and other games handle the same things, found these:

| What was wrong | What replaces it |
| --- | --- |
| Crops and tall grass stood still in any wind. | Gusts run over wheat, maize, pasture and meadow with the wind, and the grass leans in the same waves. |
| Crop rows ran straight into the hedge. | A headland: the sprayer's round 14 m inside the edge, passes that end at it, and a greener outer band. |
| Hedges were green from end to end in midsummer. | Elder blossom and dog rose, on as many lengths of hedge as the British field survey found. |
| Six bushes stood in the maize, five in the ploughed field and four in the barley. | They stand in pasture corners and beside hedges, and `place.py` refuses bushes in a crop. |
| Ash and birch crowns were nearly black on the side away from the sun, and the ash darkened with distance. | Both let sunlight through like the other broadleaf trees, and the ash keeps its colour. |
| In Forward+ and Mobile, soil, wheat and roads looked chalky unless Ground detail was Ultra. | The same colours in all three renderers. |

The mountains, sky, runway, clubhouse, pit shelters, flightline fence, paddock, lake and the distant groves seen from the pilot already worked. They stay as they were.

## Layout

![Plan from the generator, north up: fields, boundary hedges and fences, gates in red, lane, village road, groves and lake.](layout.png)

Coordinates are north and east in metres from the pilot; the runway is centred at N 15.

- **Boundary.** The north hedge moves from N 242 to N 103–108 (N 149.5 with the car circuit), then steps back around the lake to N 151. East stands at E 188–204, south at N −72 to −88, west at E −150 to −181. The stock fence stands 1.75 m inside the hedge.
- **Why no nearer.** Obstacles beside the runway stay below a slope of 1:10, half of what ICAO Annex 14 allows for its smallest runways. Boundary hedges are cut at 1.35 m, and no tree stands on the north hedge between E −112 and E 98.
- **Lane.** 735 m from the car park to the village road at N −680, with the metal gate set back 14 m so that a car and trailer can wait off the road.
- **Mown ground and meadow.** The mown ground reaches from N −58 to N 45 and from E −112 to E 112, with the car circuit and the race ground added. The meadow is drawing only: for wheels and crashes it is the same rough grass as before.
- **Outlying hedges.** 20 km around the fields that the countryside already had and along the village road, with gaps for access. They stop at 1,180 m because the ground is flat only to 1,500 m.

The layout is fictional. [`place.py`](../../../tools/scenery/property/place.py) generates it, checks its clearances and labels each size as borrowed or estimated.

## References

| Subject | What we took | Source |
| --- | --- | --- |
| Hedges | At least 1 m high and 1.5 m wide, few gaps, a tree now and then | [Hedgerow actions, GOV.UK](https://www.gov.uk/guidance/how-to-do-the-sfi-actions-for-hedgerows) · [Hedgerow creation, Wales](https://www.gov.wales/sites/default/files/publications/2023-01/small-grants-environment-hedgerow-creation-guidance.pdf) · [Derelict hedgerows, Peak District](https://www.peakdistrict.gov.uk/__data/assets/pdf_file/0014/2165/derelict-hedgerows.pdf) |
| Stock fence | Posts every 3–3.5 m, strainers with struts at ends and corners | [Specification, Ribble Valley](https://webportal.ribblevalley.gov.uk/planx_downloads/24_0898_Stock_fencing_specification_101224.pdf) |
| Field entrance | 3.6 m gate, set back 13–15 m, widened mouth | [Agricultural access, Nottinghamshire](https://www.nottinghamshire.gov.uk/media/su5mrjsr/39-agricultural-access.pdf) · [Vehicle crossing, Milton Keynes](https://www.milton-keynes.gov.uk/sites/default/files/2026-05/MKCC-1100-016%20-%20Agricultural%20Vehicle%20Crossing%20Detail.pdf) |
| Uncut grass | Verge beside a road: 1 m cut for sight lines, the rest left; about 1 m left standing along a hedge; grass strips of 3–20 m beside crops | [Grass cutting, Hampshire](https://www.hants.gov.uk/transport/highways/grasscutting) · [Verge guidance, York](https://democracy.york.gov.uk/documents/s182642/Annex%203%20-%20Guidance%20to%20farmers%20landowners%20on%20rural%20verge%20cutting.pdf) · [Grass strips, Scotland](https://www.ruralpayments.org/topics/all-schemes/agri-environment-climate-scheme/management-options-and-capital-items/grass-strips-in-arable-fields/guidance-for-grass-strips-in-arable-fields/) |
| Hedge plants | Elder in 36 % and dog rose in 29 % of 30 m lengths; elder flowers in June in flat cream heads | [Countryside Survey 2000](https://nora.nerc.ac.uk/id/eprint/4798/1/M03_hedgerows_final_report.pdf) · [Hedgerows through the seasons, CPRE](https://www.cpre.org.uk/discover/hedgerows-through-the-seasons/) |
| Crops in wind | Waves that travel with the wind, some metres long, inside larger gusts | [Mixing-layer analogy](https://link.springer.com/doi/10.1007/BF00120941) · [Canopy waves](https://arxiv.org/pdf/1601.07960) |
| Headlands | The first sprayer round follows the field edge and the passes stop at it | [Headland spreading, Teagasc](https://teagasc.ie/publications/fertiliser-application-headland-spreading-php/) |
| Club sites | A mown strip inside rented farmland, reached by a track | [BMFA handbook](https://handbook.bmfa.org/?p=3676) · [Anatomy of a flying field](https://www.modelaviation.com/article/anatomy-flying-field) |

The [photograph list](references.json) names 18 pictures of lanes, hedges, fences and paddock gates with author and licence. They informed the shapes only; none is in the game.

## How it is built

- **One record.** A normal launch adds `property = {version = 1}` to the installed Club record. Drawing, collisions, sounds and flight logs all read it, so a replay rebuilds the world it flew in. Moving a solid needs a new version once version 1 has shipped; it changed several times before its first release, so flights recorded in development builds on 2026-12-27 may replay beside moved bushes. `--property=on|off` or `OPENRC_CLUB_PROPERTY` overrides it. Pinned, trace and test launches keep the old boundary unless they ask for the new one.
- **Solids.** [`club_property.gd`](../../../app/scenery/club_property.gd) turns every hedge, bush, tree, gate, fence and pole into contacts. They are the same at every quality.
- **Budget.** Race ground, car circuit and property together use 9,078 of the companions' 10,000 solids. A test keeps at least 700 free.
- **Drawing.** [`property_view.gd`](../../../app/render/property/property_view.gd) and [`hedge_kit.gd`](../../../app/render/property/hedge_kit.gd) bake everything into cells when the field loads. No script runs per frame. New C++ would have nothing to speed up here, and it would require requalifying the native packages.
- **Hedges in three layers.** The solid body has no cut-outs, so depth and shadow passes read no texture. The ragged top and the separate leaves shrink into it with distance.
- **Gusts.** [`gusts.gdshaderinc`](../../../app/render/gusts.gdshaderinc) gives one wave pattern to every crop and grass shader. The [shader clock](../../../app/render/shader_clock.gd) adds up how far the air has travelled, so a change of wind never makes the waves jump. Waves smaller than a pixel fade out. Sizes and strength are estimates.
- **Meadow.** [`meadow.gd`](../../../app/render/property/meadow.gd) reads distances that `place.py` has baked. The middle of the meadow is solid, so the detailed turf below it is never shaded, and only the outer squares blend. That makes the meadow cheaper than the lawn it covers.

| | Low | Medium | High |
| --- | --- | --- | --- |
| Hedge bodies, trees, fences, gates, poles | all | all | all |
| Reach of the ragged hedge tops | 130 m | 260 m | 450 m |
| Reach of separate leaves and foot grass | 18 m | 48 m | 85 m |
| Leaves per 4 m of hedge, each side | 9 | 17 | 30 |
| Reach of fence posts / netting | 260 / 40 m | 400 / 80 m | 560 / 130 m |
| Leaf relief on the hedge body | no | yes | yes |
| Reach of the tall grass at the mower's edge | 130 m | 220 m | 380 m |
| Standing meadow grass: reach, plants per 4 × 4 m | none | 40 m, 26 | 70 m, 42 |

## Cost

GPU time per frame at 1920 × 1080 on an Intel UHD 630, Compatibility, 2026-12-27: old boundary → new property, with the race ground and car circuit in place and a 6 m/s wind. Repeats agreed within 1 ms.

| View | Low | Medium | High |
| --- | --- | --- | --- |
| Pilot, north | 17.3 → 18.6 ms | 49.8 → 53.3 ms | 72.0 → 78.1 ms |
| Pilot, north-west | 14.9 → 17.0 ms | 42.4 → 47.3 ms | 60.6 → 67.3 ms |
| Over the club, 70 m up | 23.6 → 25.9 ms | 69.6 → 67.2 ms | 96.0 → 96.4 ms |
| Beside the north hedge | 13.6 → 16.3 ms | 42.5 → 43.4 ms | 55.6 → 60.2 ms |
| Over the entrance | 12.1 → 16.7 ms | 39.3 → 47.1 ms | 52.5 → 63.6 ms |
| Standing in the meadow | 12.2 → 13.6 ms | 38.2 → 38.4 ms | 49.8 → 57.2 ms |

Low is set up as the game does on such a chip: Low scene detail, 75 % render scale, no MSAA, no sun shadow map, simple trees. Medium used 2× MSAA and High 4×, both beyond what this chip is offered by default; they show relative cost only. Near trees are most of what remains. Drawing the hedge bodies as solid geometry, instead of whole hedges as cut-outs, cut the added cost on High by 29–51 % depending on the view. The solid middle of the meadow turned a layer that cost about 2 ms into a saving of about 1 ms on Low and 2–5 ms on High in the views it fills.

Gusts, blossom and headlands added at most 0.6 ms on High and nothing measurable on Low. Video memory grows by 4–6 MB. On Low the field loads in 6.2 s instead of 6.4 s, because fewer old pieces are built.

## Evidence

- `test_club_property.gd` checks the solids, the runway clearance, exact replay, equal placements at every quality, ground and hedge winding, draw counts, spare solids, and that nothing tall stands where models and people go. `test_place.py` checks that the committed layout matches its generator. Both run in [`app/test.sh`](../../../app/test.sh).
- The Ugly Stik flown into hedges, bushes, a fence, a gate, a pole, trees and a bale gave byte-identical results in the Linux native kernel and the GDScript reference, in all ten scenarios.
- Captures cover the pilot's views, the lane, both gates, the village road and four heights. Forward+ and Mobile were compared with Compatibility in six views on the UHD 630 at High.

## Open

| Step | What remains |
| --- | --- |
| SC-26a | Owner flies the circuit and judges readability of the airplane against the nearer hedge and trees. |
| SC-26b | Frame time on NVIDIA and Apple hardware, and in Forward+ and Mobile. |
| SC-26c | Native contacts on Windows and macOS with the new solids. |
| SC-26d | Species with bare or autumn crowns, and hedge colours by season. |
| SC-26e | The paddock's sheep and cattle are too plain to stand near the lane; better models would let the pastures be grazed. |
