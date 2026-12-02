# OPEN RC SIMULATOR — 3D Environment Research

## Consolidated sources, licensing decisions, and integration guide

**Prepared for:** OPEN RC SIMULATOR  
**Research consolidated and rechecked:** 2 December 2026  
**Language:** English  
**Scope:** Three rounds of scene research, including the Chinese, Japanese, forum, government-data, and production-scene follow-ups.  
**Deliverable:** 79 catalog entries, including separately identified variants, lower-fit alternatives, restricted downloads, and unresolved leads. These are not 79 complete or integration-approved maps.

This report preserves the investigation in one place: where each candidate comes from, what is actually offered, which reuse rights were established, what remains uncertain, and how the scene could become an OpenRC flying environment. It prioritizes beautiful, detailed, already arranged worlds. High triangle counts are acceptable for the experiment; scene completeness, source access, rights, and the effort to add a credible runway are the main selection criteria.

The practical recommendation is to build a varied experimental collection around **Poly Haven landscapes, Intel Jungle Ruins, selected Chinese and Japanese scans, and a few detailed urban or artistic scenes**. Native Godot sources provide useful parallel starting points. Keep each map’s art license explicit alongside the project’s code license. A license exception can document third-party terms; it cannot grant rights that the original creator withheld.

No environment was imported into OpenRC or flight-tested for this deliverable. The project inspection was read-only. Integration sections are grounded implementation recommendations, not claims of completed compatibility or measured performance. No permissions were requested from creators and no repository files were changed.

<a id="contents"></a>

## Contents

1. [Recommended first collection](#recommendations)
2. [Summary of the research rounds and evidence](#research-rounds)
3. [License decisions and repository use](#license-decisions)
4. [Complete linked master inventory](#master-inventory)
5. [Corrections and distinctions preserved from the investigation](#corrections)
6. [Natural landscapes, native Godot scenes, and runway additions — N01–N14](#natural-scenes)
7. [Benchmark and production environments — B01–B10](#benchmark-scenes)
8. [Scanned sites, cultural settings, and warehouses — S01–S09](#scanned-scenes)
9. [Chinese and Hong Kong environments — A01–A05](#china-hong-kong)
10. [Japanese environments and Japanese-style alternatives — A06–A14](#japan-scenes)
11. [Additional artistic and production scenes — P01–P05](#production-scenes)
12. [Open alternatives with lower visual or scene-completeness fit — L01–L08](#lower-fit)
13. [Restricted, paid, conflicting, or unavailable leads — R01–R13](#restricted-leads)
14. [Additional forum, marketplace, and heritage leads — X01–X06](#additional-leads)
15. [Integration with the existing OpenRC architecture](#integration)
16. [Provenance and integration record template](#provenance-template)
17. [Consolidated source register](#source-register)

<a id="recommendations"></a>

## 1. Recommended first collection

The following is a selection recommendation based on the published material and the previews checked during research. It is not a benchmark ranking. Each linked entry supplies the evidence, conditions, and acquisition route.

| Suggested slot | Candidate | Why it belongs in the experiment | Main remaining work |
| --- | --- | --- | --- |
| Realistic open landscape | [Namaqualand — N01](#n01) | Authored rocky desert, flowers, and vegetation; CC0 art; source arrangement already available. | Export the scene, preserve plant instances, and create a runway/contact surface. |
| Exceptional rainforest | [Jungle Ruins — B01](#b01) | Ambitious complete jungle with a verified permissive package notice. | Convert in sections, preserve instancing, rebuild materials, and create a flight clearing. |
| Tropical island | [Smuggler’s Cove — N04](#n04) | Ships, fort, vegetation, and a composed coastline with free official UE 5.5 source. | Transfer the Unreal arrangement and replace engine-specific effects. |
| Chinese hillside temple | [Jinshan Temple — A01](#a01) | A broad, recognizable scanned complex with rich rooflines and terraces. | Repair scan edges; add surrounding ground, runway, and obstacles. |
| Traditional Chinese village | [Southern Anhui canal village — A02](#a02) | A coherent settlement and canal layout that already gives the map character. | Extend the footprint and replace or overlay water as needed. |
| Japanese cultural landscape | [Shuri Castle Park — A06](#a06) | A large castle-park reconstruction rather than one isolated building. | Inspect scale, all-sided completeness, park boundary, and a launch area. |
| Forest airfield setting | [Pine Forest — N02](#n02) | Assembled forest with paths, vegetation, and an established visual direction. | Create a sufficiently broad clearing and translate wind/water. |
| Native coastal experiment | [REBOOT16 Archipelago — N06](#n06) | Existing Godot coastal scenes and detailed shoreline effects. | Qualify Forward+ compute support and adapt flight ground/lighting. |
| Urban FPV setting | [Bistro — B02](#b02) or [Hidden Alley — P01](#p01) | Dense authored architecture with permissive source rights. | Convert materials and define flight obstacles; extend for conventional runway use. |
| Volcanic or canyon setting | [Fagradalsfjall — S02](#s02) or [Desert Cliffs — S01](#s01) | Strong natural forms with a different visual identity from forests and towns. | Establish scale, perimeter, physical terrain, and a deliberate landing area. |
| Artistic seasonal alternative | [Scanlands — N09](#n09), [White Lands — N10](#n10), or [Red Autumn — N11](#n11) | Distinctive compositions, palette, and atmosphere. | Verify all-sided geometry, adapt shaders, and preserve share-alike obligations. |
| Unusual science-fiction scene | [Beeple Zero-Day — B10](#b10) | Visually different assembled environments with checked CC BY 4.0 notices. | Rebuild emissive lighting and design a suitable close-flight route. |

For the fastest **native Godot proof of the integration path**, also evaluate [Overfort — N05](#n05) and [DOGWALK — P02](#p02). The former needs a release/dependency audit and terrain-plugin migration; the latter offers a distinctive winter environment through a free source mirror, with different art and code licenses. Neither already implements OpenRC’s flight contracts.

For a larger city experiment, [Kyoto, Yokohama, and Takeshiba PLATEAU — A07–A09](#a07) offer substantial open city data. Their conversion effort is higher, and a demonstration’s enhanced render should not be mistaken for the untouched source package.

Keep [Sponza — B03](#b03), [Hong Kong — A05](#a05), [Shibuya — A14](#a14), and the permission-dependent Chinese marketplace scenes outside the cleared intake queue until their specific questions are resolved. [Moana — B07](#b07), [Emerald Square — B08](#b08), and [Sun Temple — B09](#b09) remain useful restricted experiments when the actual intended use fits their terms.

<a id="research-rounds"></a>

## 2. Summary of the research rounds and evidence

### Round 1 — Find nearly complete environments and a runway route

The initial objective was to obtain an editable 3D world, preserve most of its layout, and add or adapt a runway. The research covered authored natural scenes, forest and terrain scans, native Godot demos, and a runway/hangar addition. The useful distinction was between an assembled environment, a bounded scan, and an asset kit that still requires a world to be built around it. The detailed results are retained in [N01–N14](#natural-scenes) and the relevant [scan entries](#scanned-scenes).

### Round 2 — Broaden the visual ambition and support several maps

The second direction explicitly accepted high polygon counts and sought extraordinary alternatives. This expanded the catalog to production-quality research scenes, dense urban and architectural benchmarks, dramatic natural scans, and artistic Blender compositions. It also exposed major differences between permissive attribution assets and purpose-limited or noncommercial packages. [B01–B10](#benchmark-scenes), the scan catalog, and the artistic alternatives preserve both the strong candidates and those qualifications.

### Round 3 — Search beyond the usual English-language asset catalogs

The regional and forum search covered Chinese and Japanese model listings, Blender Artists, GitHub projects, official municipal and national datasets, BOOTH, Aigei, CGmodel, TDAL, and heritage repositories. The strongest additions included the Metazeon village/temple scans, Shuri Castle Park, and selected PLATEAU districts. Other attractive scenes were retained with explicit restrictions instead of being presented as cleared assets. See [A01–A14](#china-hong-kong), [P01–P05](#production-scenes), [L01–L08](#lower-fit), [R01–R13](#restricted-leads), and [X01–X06](#additional-leads).

The catalogs are organized by scene and decision, rather than by the order in which search results appeared. Some candidates recurred across rounds. A name is not counted twice merely because it was rediscovered; genuinely different editions and downloads are identified explicitly.

### Evidence standard and limits

- **Primary source first:** creator/publisher pages, official model metadata, official repositories, government datasets, and original license notices support the final decisions. Forums provide discovery and, where posted by the creator, first-party release context.
- **Preview evidence is scoped:** a source render, actual model preview, cinematic composition, and enriched tutorial demonstration are identified as different evidence. The report does not claim every package was opened or visually audited from every angle.
- **Downloadable is not the same as integrated:** source format, packed textures, external dependencies, and precise license versions remain intake checks where the listing did not expose them.
- **Limited archive inspection is recorded accurately:** selected benchmark ZIP directories and small notice files were read without downloading entire multi-gigabyte archives. The [benchmark notice table](#benchmark-notice-evidence) contains hashes of those notice files only.
- **Unrecovered historical details remain explicit:** for example, the earlier Fagradalsfjall family lead did not preserve an exact date-specific URL. The report supplies a verified representative and labels it accordingly.
- **No unmeasured performance promises:** polygon counts and sizes are publisher or archive observations. FPS, VRAM, flight behavior, and import fidelity were not measured.

The final compilation includes a fresh licensing and repository-architecture check. Where that check corrected an earlier optimistic description, the corrected decision below controls.

<a id="license-decisions"></a>

## 3. License decisions and repository use

This report evaluates two separate questions: whether we can obtain and adapt a scene, and whether we can redistribute its editable assets with a public project. A scene can be free to download or free to use commercially while still prohibiting redistribution of its source files.

### Decision labels

| Label | Meaning for this project |
| --- | --- |
| **OPEN** | Published terms permit modification and redistribution of the covered material. Retain the applicable notices and inspect the acquired package for separately licensed dependencies. |
| **OPEN-SA** | Open reuse with attribution and share-alike obligations for adapted artwork. Keep the art's applicable license and notices explicit. |
| **MIXED** | Multiple permissive declarations or component licenses need to be recorded accurately. This is not permission to relabel the whole download with one convenient license. |
| **CONDITIONAL** | A specific permission question, inconsistent notice, or custom-term ambiguity remains before modified raw assets can enter the public repository. |
| **RESTRICTED** | Noncommercial, research-only, or other purpose restrictions are material. Suitable uses must stay within those terms or obtain an additional grant. |
| **UNRESOLVED** | The exact free source, license, or package identity was not established sufficiently. Preserve the lead without treating it as approved. |
| **PAID** | Acquisition is not free. Payment alone does not settle source redistribution. |
| **LOWER FIT** | A visual/readiness judgment, independent of license: a small prop, simple diorama, raw survey, or composition needing substantial extension. |

These labels describe research findings, not a completed asset intake or a legal opinion about every third-party object depicted in a scene. The exact downloaded notices remain part of each integration record.

### Practical license matrix

| Published license or terms | Modify? | Redistribute editable assets? | Practical handling |
| --- | --- | --- | --- |
| **CC0** | Yes, within the dedication's scope. | Yes. | Preserve source/provenance as a project practice. CC0 does not erase separate trademark or other third-party rights. [Official CC0 deed](https://creativecommons.org/publicdomain/zero/1.0/). |
| **CC BY** | Yes. | Yes, with conditions. | Credit the creator and source, link the exact license version, retain required notices, and identify changes. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). |
| **CC BY-SA** | Yes. | Yes, with attribution and share-alike. | Distribute adapted art under the applicable same/compatible license permitted by that version. Do not mark it MIT merely because the surrounding code is MIT. [3.0](https://creativecommons.org/licenses/by-sa/3.0/) and [4.0](https://creativecommons.org/licenses/by-sa/4.0/). |
| **CC BY-NC-SA** | For uses permitted by the noncommercial condition. | Within those terms. | Retain attribution, noncommercial restrictions, and share-alike. It is not an unrestricted asset dependency for downstream users. [Official 4.0 deed](https://creativecommons.org/licenses/by-nc-sa/4.0/). |
| **MIT code** | Yes. | Yes, with the required notice. | Applies to the licensed software; independently sourced art can have different terms. [OpenRC code license](https://github.com/bultodepapas/OpenRCsimulator/blob/main/LICENSE). |
| **Custom government/open-data terms** | Depends on the actual grant. | Depends on the actual grant. | Record the exact terms and resolve any gap concerning modified-source distribution, as in the Hong Kong entry. |
| **Research/software-development-only** | Only within the permitted purpose. | Only to the extent actually granted. | Keep the restricted data out of a broadly redistributable asset collection unless an appropriate additional permission is obtained. Moana is the main example here. |
| **Free commercial use; no source redistribution** | Often yes for a finished work. | Usually no. | Use only within the stated workflow or obtain explicit permission to share editable files. An attribution file cannot override the prohibition. |

The repository's [MIT license](https://github.com/bultodepapas/OpenRCsimulator/blob/main/LICENSE) can coexist with separately licensed art. The recommended organization is to retain each asset's license next to the asset and make the scope clear in project credits. The current [export configuration](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/export_presets.cfg) already distinguishes code rights from asset and brand rights.

### What a useful rights-holder exception would need to cover

For a conditional scene, any additional grant should identify the exact model/project and explicitly cover: use in OpenRC Simulator; editing and format conversion; distributing original or modified editable geometry and textures in a public repository; distributing packaged simulator builds; downstream users' permitted reuse; commercial/noncommercial scope; required attribution; and any excluded components. Keep the grant with the source record.

No messages requesting such permission were sent during this research. A generic statement allowing screenshots or commercial renders is insufficient evidence for sharing a raw scene package.

<a id="master-inventory"></a>

## 4. Complete linked master inventory

Every entry links to its detailed evidence. “OPEN” describes the published rights for the covered material, not a completed dependency audit or game import. A visual-fit qualifier is independent of licensing. Exact versions omitted by a publisher are kept explicit.

### Natural landscapes, native Godot sources, and runway addition

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [N01 — Namaqualand](#n01) | CC0 art | OPEN | Authored desert and wildflower landscape; Blender/Unreal conversion |
| [N02 — Pine Forest / Fir and Pine Forest](#n02) | CC0 art | OPEN | Assembled forest; convert instances, wind, water and runway clearing |
| [N03 — A Verdant Trail](#n03) | CC0 art | OPEN | Detailed grassland/trail composition; verify footprint and extend |
| [N04 — The Smuggler’s Cove](#n04) | CC0 art; retain project notices | OPEN | Assembled tropical island; UE 5.5 conversion |
| [N05 — Overfort / FR3NKD Landscape Demo](#n05) | CC0 README; MIT LICENSE; dependencies | MIXED | Native Godot source; terrain/plugin migration and notice audit |
| [N06 — REBOOT16 Shoreline / Archipelago](#n06) | MIT code; CC0 art | MIXED, permissive | Native Godot coastal demos; Forward+ compute requirements |
| [N07 — Dirt Road Through Forest](#n07) | CC BY, version to record | OPEN | Small authored forest; packed Blender fallback |
| [N08 — Laslo.S Nature Landscape: 2021 and 2022](#n08) | CC BY, version to record | OPEN | Aerial scan terrain; retain separate model identities |
| [N09 — Scanlands / Scans Island](#n09) | CC BY-SA, version to record | OPEN-SA | Cinematic island; component credits and geometry audit |
| [N10 — White Lands](#n10) | CC BY-SA, version to record | OPEN-SA | Polar sea/ice composition; added landing area |
| [N11 — Red Autumn Forest](#n11) | CC BY-SA 3.0 | OPEN-SA | Seasonal forest; current Blender-version requirements |
| [N12 — Sunrise Temple Environment](#n12) | CC BY, version to record | OPEN | Substantial stylized temple/terrain; extend flight perimeter |
| [N13 — Secret Deer](#n13) | CC BY-SA, version to record | OPEN-SA; LOWER FIT | Small woodland art composition; substantial expansion for flight |
| [N14 — Runway and Hangar](#n14) | CC BY, version to record | OPEN; ADD-ON | Visual runway kit; scale and physical-ground integration required |

### Benchmark and renderer-production environments

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [B01 — Intel Jungle Ruins](#b01) | CC BY 4.0, package checked | OPEN | High-detail rainforest; preserve instancing |
| [B02 — Amazon Lumberyard Bistro](#b02) | CC BY 4.0, package checked | OPEN | Detailed urban FPV; FBX/PBR material conversion |
| [B03 — Intel Sponza + Ivy + Candles](#b03) | CC BY 4.0 text plus restrictive preamble | CONDITIONAL | Courtyard/lighting experiments after clarification |
| [B04 — San Miguel 2.0](#b04) | Reported CC BY 3.0; package notice pending | CONDITIONAL | Detailed courtyard; acquire and confirm original notice |
| [B05 — Barcelona Pavilion](#b05) | CC BY catalog; PBRT edition CC BY 2.0 | OPEN | Architectural scene or clubhouse; distribution-specific attribution |
| [B06 — PBRT Landscape](#b06) | CC BY 4.0 | OPEN | Large natural landscape; substantial PBRT conversion |
| [B07 — Disney Moana Island Scene](#b07) | Custom research/software-development grant | RESTRICTED | Research island; purpose limits and major conversion |
| [B08 — NVIDIA Emerald Square](#b08) | CC BY-NC-SA 3.0 | RESTRICTED | Noncommercial urban experiment; retain NC/SA |
| [B09 — ORCA Sun Temple](#b09) | CC BY-NC-SA 4.0 | RESTRICTED | Noncommercial temple FPV; specific ORCA export |
| [B10 — Beeple Zero-Day](#b10) | CC BY 4.0, package checked | OPEN | Science-fiction FPV; emissive-lighting reconstruction |

### Scans, cultural sites, and warehouses

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [S01 — Desert Cliffs Terrain Scan](#s01) | CC BY 4.0 | OPEN | Canyon landscape; runway patch and scan perimeter |
| [S02 — Fagradalsfjall institutional scan family](#s02) | CC BY 4.0 for verified 09.09.2021 model | OPEN | Volcanic terrain; exact date/model selection |
| [S03 — St. Modestos monastery / Meteora](#s03) | CC BY 4.0 | OPEN | Rock-top landmark; surrounding landscape required |
| [S04 — Kokura Castle](#s04) | CC BY 4.0 | OPEN | Detailed castle scan; whole park not established |
| [S05 — Traditional Chinese Siheyuan](#s05) | CC BY 4.0 plus component credits | OPEN | Courtyard compound; preserve all creators’ attribution |
| [S06 — Abandoned Warehouse — Aurélien Martel](#s06) | CC BY 4.0 | OPEN | Detailed interior; exterior not established |
| [S07 — Abandoned Warehouse — denis_cliofas](#s07) | CC BY 4.0; component audit | OPEN, intake check | Reskin and additional props; attribution chain |
| [S08 — Abandoned Warehouse — Arsen Ismailov](#s08) | CC BY 4.0 | OPEN | Exterior and interior; add surrounding flight terrain |
| [S09 — Reef and coastal road](#s09) | CC BY 4.0 | OPEN | Coastal scan; water/perimeter and new landing strip |

### Chinese, Hong Kong, and Japanese environments

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [A01 — Jinshan Temple Cishou Pagoda](#a01) | CC BY 4.0 | OPEN | Large hillside temple scan; extend ground for runway |
| [A02 — Southern Anhui canal village](#a02) | CC BY 4.0 | OPEN | Extensive village/canal; preserve arrangement |
| [A03 — Old village, rill, Chinese style village](#a03) | CC BY 4.0 | OPEN | Rural stream and settlement; terrain/water extension |
| [A04 — Residential buildings by river and bridge](#a04) | CC BY 4.0 | OPEN | Riverfront fragment; inspect bridge passage |
| [A05 — Hong Kong 3D Visualisation Map](#a05) | Custom government terms | CONDITIONAL | City data; clarify modified-source distribution |
| [A06 — Shuri Castle Park / OUR Shurijo](#a06) | CC BY, version to record | OPEN | Large castle-park reconstruction; perimeter/launch field |
| [A07 — Kyoto PLATEAU](#a07) | PLATEAU terms / covered CC BY 4.0 use | OPEN | Selective detailed districts; separate paid demo enhancements |
| [A08 — Yokohama Minato Mirai PLATEAU](#a08) | Applicable PLATEAU terms | OPEN | Modern harbor; city-data conversion |
| [A09 — Tokyo Takeshiba PLATEAU](#a09) | Applicable PLATEAU terms | OPEN | Rich city sample; crop, convert and rebase |
| [A10 — Nijō Castle Ninomaru Garden](#a10) | CC BY 4.0 | OPEN; LOWER READINESS | OBJ survey tiles; drained pond and uninspected textures |
| [A11 — Mount Azuma-Kofuji](#a11) | CC BY, version to record | OPEN; LOWER FIT | Decimated volcanic landmark; surrounding terrain needed |
| [A12 — Futatsugoya abandoned-road tunnel](#a12) | CC BY, version to record | OPEN; SITE FRAGMENT | Embed in larger forest; inspect tunnel continuity |
| [A13 — Stylized Little Japanese Town Street](#a13) | CC BY, version to record | OPEN; COMPACT | Artistic street diorama; expand to flight map |
| [A14 — Shibuya aerial reconstruction](#a14) | Advertised CC BY 4.0 plus extra restrictions | CONDITIONAL | Urban scan; resolve conflicting terms |

### Additional artistic and production scenes

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [P01 — Hidden Alley](#p01) | CC0 | OPEN | Detailed urban composition; compact FPV |
| [P02 — DOGWALK winter environment](#p02) | Art CC BY 4.0; scripts MIT; exclusions | MIXED, permissive | Native Godot/glTF; free mirror omits Blender masters |
| [P03 — PartyTug 6:00AM](#p03) | CC BY-SA 3.0 | OPEN-SA | Industrial harbor composition; unseen-side audit |
| [P04 — Charge factory splash scene](#p04) | CC BY, version to record | OPEN | Industrial FPV; splash subset, not every film set |
| [P05 — OVERGROWN splash production file](#p05) | CC BY, version to record | OPEN; LOWER READINESS | Artistic source; complete flight world unverified |

### Open alternatives with lower visual or scene-completeness fit

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [L01 — Ancient Chinese courtyard Park](#l01) | CC BY 4.0 | OPEN; LOWER FIT | Connected architecture; landscaping/material completion |
| [L02 — Astral Garden](#l02) | Assets CC BY 4.0; code MIT | MIXED, permissive; LOWER FIT | Small stylized diorama and procedural source |
| [L03 — Chinese Temple — Thomas.Osterhammel](#l03) | CC BY 4.0 | OPEN; LOWER FIT | Single temple landmark |
| [L04 — Chinese Garden — scottdeng](#l04) | CC BY 4.0 | OPEN; LOWER FIT | Simple courtyard; below high-detail brief |
| [L05 — Jiaoshan Dinghui Temple](#l05) | CC BY 4.0 | OPEN; LOWER FIT | Pagoda/entrance scan; limited wider landscape |
| [L06 — Forbidden city model — Naffis Tang](#l06) | CC BY 4.0 | OPEN; LOWER FIT | Simple architectural layout; preview not validated |
| [L07 — China Street — Pasha](#l07) | CC BY 4.0 | OPEN; LOWER FIT | Low-poly street; limited environment extent |
| [L08 — Imperial China Palace and Garden](#l08) | CC0 | OPEN; LOWER FIT | AI-assisted/generated modular pack and arranged GLB starter |

### Restricted, conflicting, paid, and unavailable sources

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [R01 — JadeRealms Creek Village V5](#r01) | JadeRealms-Commercial-1.0 | RESTRICTED raw source | Free assembled scene; permission needed for repository |
| [R02 — JadeRealms Meteor Ancient Town](#r02) | JadeRealms-Commercial-1.0 | RESTRICTED raw source | Free canal town; open components do not license whole pack |
| [R03 — TDAL Fu Chenghuang Temple](#r03) | CC BY badge versus paid terms | PAID; CONDITIONAL | High detail; resolve exact grant before acquisition |
| [R04 — Aigei ancient forest temple](#r04) | Custom CCE0; not CC0 | CONDITIONAL | Raw-source grant not established |
| [R05 — Aigei Jiangnan rainy garden](#r05) | Explicit no-source-distribution term | RESTRICTED raw source | Private/permitted finished-work use; extra grant for repo |
| [R06 — CGmodel Wuzhen aerial old town](#r06) | Commercial terms; sharing restrictions | PAID; RESTRICTED | MAX town scene; rights and conversion unresolved |
| [R07 — Mogao Caves “[CC0]” title](#r07) | API Free Standard; title mismatch | CONDITIONAL | Do not infer open rights from model title |
| [R08 — GitHub blender-heritage-scenes](#r08) | No applicable reuse license verified | UNRESOLVED | Public files; obtain author grant |
| [R09 — GitHub Yingxian Pagoda](#r09) | Complete-project license unverified | UNRESOLVED | Model/code rights separate from CC0 textures |
| [R10 — riftfoundry Chinese Temple Courtyard](#r10) | Paid; raw redistribution unverified | PAID; UNRESOLVED | Complete scene offered; not a cleared free asset |
| [R11 — Wenjin Chinese Temple and Garden Vol. 1](#r11) | Explicit no-raw-redistribution term | RESTRICTED raw source | Prop pack; permission required for repository |
| [R12 — Spaceport3D Fagradalsfjall March 21](#r12) | No downloadable source verified | UNRESOLVED | Reference listing, not an acquisition route |
| [R13 — Chinese Garden HDRI](#r13) | CC0 | OPEN; BACKGROUND ONLY | Lighting/panorama asset; not 3D terrain |

### Additional forum, marketplace, and heritage leads

| ID and candidate | License evidence | Decision | Best use / remaining work |
| --- | --- | --- | --- |
| [X01 — Graffiti Stairs: Marseille street scene](#x01) | Free commercial use; raw grant unclear | CONDITIONAL | Blender/FBX streets; permission check |
| [X02 — Alpine Mountain Lake and Fern Forest](#x02) | Finished-scene price/license unverified | UNRESOLVED | Assembled terrain; 2.5D distant backdrop |
| [X03 — BOOTH shrine item 3834207](#x03) | Free use/editing; raw grant unclear | CONDITIONAL; LOWER FIT | Single-building lead |
| [X04 — Taipei religious-building 3D catalog](#x04) | Open Government Data License 1.0, catalog | UNRESOLVED model intake | Catalog/link data; actual model packages not recovered |
| [X05 — Lukang Longshan Temple / Open Heritage 3D](#x05) | CC BY-NC-SA | RESTRICTED; RAW SURVEY | LiDAR and aerial capture; meshing required |
| [X06 — Chichén Itzá Upper Temple of the Jaguars](#x06) | Catalog CC BY; source coming soon | UNAVAILABLE | Upcoming heritage survey; future watchlist |

<a id="corrections"></a>

## 5. Corrections and distinctions preserved from the investigation

The following distinctions materially affect what can be acquired, redistributed, or integrated. Each link points to the full source-backed entry.

| Finding | Correct treatment |
| --- | --- |
| [Sponza base, Ivy, and Candles](#b03) | All three original packages contain the same restrictive preamble followed by CC BY 4.0 text. Preserve the conflict and obtain clarification before treating them as unrestricted repository assets. |
| [Jungle Ruins](#b01) | Its checked notice is clean CC BY 4.0 without the Sponza preamble. Expanded instanced triangle counts are not unique stored geometry counts. |
| [Smuggler’s Cove](#n04) | The current official page links free UE 5.5 project source. Older paid-release descriptions do not establish the present offer. A complete Blender edition was not verified. |
| [Overfort](#n05) | Source is in the release project ZIP. README CC0 and root MIT declarations must both be recorded; third-party dependency scope still needs intake review. |
| [Terrain3D in the Overfort route](#n05) | Modern Compatibility support exists; it must not be assumed for the old bundled Godot 4.3 demo. |
| [San Miguel 2.0](#b04) | CC BY 3.0 is credibly reported, but the original package notice remains to be recovered. The TU Graz image/depth dataset is not the editable scene source. |
| [Barcelona Pavilion](#b05) | The Blender catalog omits a version; the PBRT distribution specifically cites CC BY 2.0. Do not relabel everything CC BY 4.0. |
| [Moana](#b07) | Custom research/software-development restrictions apply. It is not a general CC BY-SA entertainment asset. |
| [Emerald Square](#b08) and [ORCA Sun Temple](#b09) | These specific packages are NC-SA, with different license versions. Sun Temple’s 1,641,711 figure is vertices, not triangles. |
| [Laslo.S landscape scans](#n08) | The 2021 and 2022 uploads are separate. Only the 2022 listing supplies the approximately 130,000 m² area and 259-photo count. |
| [Scanlands](#n09) | Scanlands and Scans Island are two names for the same research candidate. Keep incorporated-scan attribution. |
| [White Lands](#n10), [Secret Deer](#n13), and [Red Autumn](#n11) | Polar seascape, compact woodland artwork, and seasonally colored forest are different scene types. Red Autumn’s current file requirements differ from the artwork’s original splash-release version. |
| [Warehouse variants](#s06) | The original interior, denis_cliofas reskin, and Arsen Ismailov exterior/interior model have different UIDs and credits. |
| [Jinshan](#a01) and [Jiaoshan](#l05) | Distinct models/sites, with different scene completeness; do not merge similarly named temples. |
| [Hong Kong](#a05) | The custom terms expressly allow reproduction/distribution but leave modified-source distribution insufficiently explicit for this intake. |
| [Shibuya](#a14) | CC BY 4.0 advertising appears alongside additional use restrictions; clarification remains necessary. |
| [Kyoto PLATEAU](#a07) | The tutorial’s cinematic result adds paid assets. Its raw source geometry is evaluated separately. |
| [DOGWALK](#p02) | The free GitHub source is an unofficial licensed mirror with Godot/glTF assets, not the complete Blender production-master offering. |
| [TDAL Fu Chenghuang Temple](#r03) | A paid item shows CC BY while paid-site terms restrict source sharing and allow separately specified terms. Resolve the exact item grant; neither blanket approval nor blanket rejection is justified. |
| [Aigei CCE0](#r04) | CCE0 is a custom label, not Creative Commons CC0. The rainy-garden item’s explicit source restriction is documented separately. |
| [JadeRealms](#r01) | Free finished-work use does not permit publishing the entire source pack. Open individual components or collections do not license the restricted complete packs. |
| [Mogao title/license mismatch](#r07) | A title containing “CC0” does not override the observed Free Standard metadata. The investigation does not establish a game-rip allegation. |
| [Alpine Mountain Lake](#x02) and [Chinese Garden HDRI](#r13) | A 2.5D backdrop or panorama is not fully modeled distant scenery that can be flown around. |
| [Chichén Itzá Upper Temple](#x06) | The catalog says Upcoming/Coming Soon. A published catalog license is not proof of an available source download. |

<a id="natural-scenes"></a>

## 6. Natural landscapes, native Godot scenes, and runway additions

Reverified on **2 December 2026**. These entries consolidate the natural and game-ready candidates from the earlier research rounds. They distinguish an assembled scene from a collection of individual assets and from a small cinematic composition. Download links were checked against the publishers' pages; the large archives were not downloaded, opened in Godot, or benchmarked during this research.

**Reading the status:** “Open redistribution” means the published license permits redistribution of the licensed source assets, subject to its conditions. It does not mean that a package's complete dependency manifest has been audited. “Source-format check needed” means the listing offers a downloadable 3D model but did not expose its actual download-format menu to the research tools. An unavailable text fetch of a binary ZIP is not evidence that the download itself is broken.

<a id="n01"></a>

### N01 — Namaqualand — Poly Haven

**Recommendation:** A particularly strong realistic landscape base, with a complete authored arrangement and clean licensing for the art.

- **Author:** Poly Haven team; project account by Greg Zaal.
- **Look and completeness:** A rocky South African desert biome with wildflowers and succulents. Both an assembled Blender scene and an Unreal scene are published, in addition to the individual assets. It is a ready composition, not just a loose vegetation pack.
- **Formats and access:** Free [Blender scene ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/namaqualand.zip) and [Unreal scene ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/namaqualand_ue5.zip). The author identifies Blender 4.2 as the original scene's version. Download sizes were not independently verified.
- **License/status:** **CC0 art; open redistribution.** Poly Haven expressly permits redistribution and commercial use of its assets. Preserve any separate notices supplied for software or dependencies.
- **Godot work:** Export the arranged scene, retaining plant instances; convert procedural materials where necessary, rebuild lighting, and add terrain/runway collision. Assess the actual terrain extent before choosing a runway location. The attractive source render is a visual target, not a verified Godot import result.
- **Sources and preview:** [Official project article and gallery](https://blog.polyhaven.com/namaqualand/), [official collection/download directory](https://polyhaven.com/collections), [Poly Haven asset license](https://polyhaven.com/license).

<a id="n02"></a>

### N02 — Pine Forest / Fir and Pine Forest — Rob Tuytel and Poly Haven

**Recommendation:** One of the most useful complete forest candidates for combining a believable horizon with a clearing or airfield.

- **Author:** Rob Tuytel, using Poly Haven content and the contributors credited in its collection.
- **Look and completeness:** An assembled large forest landscape with firs, pines and animated trees. The creator describes modular paths and rivers built with curves and Geometry Nodes. Physical map dimensions were not verified.
- **Formats and access:** Free [pine_forest.zip](https://dl.polyhaven.org/file/ph-assets/Scenes/pine_forest.zip), linked as a scene file by the official collection. Blender scene; package size and exact required Blender version were not verified. The accompanying commercial course is a separate offering.
- **License/status:** **CC0 Poly Haven art; open redistribution.** Use the official scene download and retain the downloaded notices rather than substituting a marketplace course package.
- **Godot work:** Export the terrain and assembled vegetation layout, translate wind animation, and preserve repeated trees as instances. Rebuild water if the selected layout uses the river. A runway requires opening and leveling a sufficiently broad part of the terrain; the existing path is not itself an RC runway.
- **Sources and preview:** [Official collection](https://polyhaven.com/collections/pine_forest), [creator's illustrated Blender Artists post](https://blenderartists.org/t/fir-and-pine-forest/1463567), [Poly Haven confirmation that Rob's scene is downloadable](https://blog.polyhaven.com/dev-log-18/), [asset license](https://polyhaven.com/license).

<a id="n03"></a>

### N03 — A Verdant Trail — Poly Haven

**Recommendation:** A detailed grassland and rocky-trail setting, especially useful for low-altitude flying near convincing ground detail.

- **Author:** Poly Haven team; project account by Greg Zaal.
- **Look and completeness:** An assembled scene based on South African highveld grassland, with rocky outcrops, vegetation and an overgrown trail. The fieldwork included a riverbank, but the team explicitly reduced its initial river/waterfall ambitions. Do not advertise the download as a complete waterfall simulation.
- **Formats and access:** Free Blender scene [verdant_trail.zip](https://dl.polyhaven.org/file/ph-assets/Scenes/verdant_trail.zip), plus individually downloadable source assets. Package size was not verified.
- **License/status:** **CC0 art; open redistribution.**
- **Godot work:** Convert the existing composition and material setup, then add collisions and a surrounding flight boundary or landscape extension. Treat a runway as a deliberately edited clearing; the narrow scenic path is better suited to a visual feature than a takeoff strip. Inspect scene edges before treating the render as a large continuous flying area.
- **Sources and preview:** [Official project article and gallery](https://blog.polyhaven.com/verdant-trail/), [current scene-file directory](https://polyhaven.com/collections), [asset license](https://polyhaven.com/license).

<a id="n04"></a>

### N04 — The Smuggler's Cove — Poly Haven

**Recommendation:** A strong tropical coastal world, offering ships, a fort and vegetation in an assembled island setting.

- **Author:** Poly Haven team and credited contributors; Unreal release account by James Ray Cock.
- **Look and completeness:** A seventeenth-century nautical environment. The publisher documents an island demo scene with pirate ships, a modular fort, tropical plants, scanned environment pieces and props.
- **Formats and access:** The **current** official collections page links a free [UE 5.5 project ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/smugglers_cove_ue5.5.zip). Individual art assets are also available from the [collection](https://polyhaven.com/collections/smugglers_cove). A complete Blender edition was **not** verified. Size was not verified.
- **License/status:** **CC0 Poly Haven art; open redistribution of that art.** Retain any separate project-code/dependency notices. A 2022 article described the Unreal package as paid; the current official direct project link is the relevant acquisition route. Do not substitute marketplace terms for the terms accompanying the official download.
- **Godot work:** Export the assembled Unreal map or reconstruct its placement from the project, transfer materials, and replace Unreal-specific water/foliage behavior. This is more conversion work than opening a Godot project, but the layout already exists. Coastal clearings or an added small island offer plausible runway placement.
- **Sources and preview:** [Current official collections page](https://polyhaven.com/collections), [collection and scene link](https://polyhaven.com/collections/smugglers_cove), [publisher's island-demo description and historical pricing explanation](https://blog.polyhaven.com/sc_ue5/), [asset license](https://polyhaven.com/license).

<a id="n05"></a>

### N05 — Landscape Demo — FR3NKD / Overfort Games

**Recommendation:** One of the quickest routes to a native Godot landscape, subject to upgrading its bundled terrain dependency and checking the release bundle's notices.

- **Author:** FR3NKD, with fly-camera/testing help from kri_game_dev; published by Overfort Games.
- **Look and completeness:** A working Terrain3D landscape demo with water, volumetric clouds and a fly camera. It is a landscape foundation, not evidence of a fully furnished airport or dense forest.
- **Formats and access:** Native Godot source in [release 1.0.0](https://github.com/OverfortGames/LandscapeDemo/releases/tag/1.0.0): [LandscapeDemo.-.Project.zip](https://github.com/OverfortGames/LandscapeDemo/releases/download/1.0.0/LandscapeDemo.-.Project.zip), **1,191,163,394 bytes**. The smaller `Landscape.Demo.rar` is the packaged demo, not the project-source ZIP. The present default branch contains documentation rather than the full scene. The [historical project configuration](https://github.com/OverfortGames/LandscapeDemo/blob/899040da53648928cb130f6c9f94893348e6bfdd/project.godot) specifies **Godot 4.3 / Forward+**.
- **License/status:** **Mixed declarations requiring documentation:** the README says **CC0 1.0**, while the repository [LICENSE](https://github.com/OverfortGames/LandscapeDemo/blob/main/LICENSE) is **MIT**. Both permit redistribution, but preserve the MIT notice and audit the release's third-party textures, shaders and plugin before declaring the entire bundle CC0.
- **Godot work:** Open a copy with a compatible engine/plugin combination, migrate Terrain3D carefully, and integrate the simulator's camera/spawn/runway. Modern Terrain3D supports Compatibility from Terrain3D 1.0 / Godot 4.4 onward; the old demo's bundled version must not be assumed to have those capabilities.
- **Sources and preview:** [Repository/README](https://github.com/OverfortGames/LandscapeDemo), [release metadata](https://api.github.com/repos/OverfortGames/LandscapeDemo/releases), [author's demo video](https://www.youtube.com/watch?v=kt941vdFJNI), [Terrain3D supported platforms](https://terrain3d.readthedocs.io/en/1.1/docs/platforms.html), [upgrade guidance](https://terrain3d.readthedocs.io/en/1.1/docs/installation.html).

<a id="n06"></a>

### N06 — Godot Realistic Shoreline & Ocean Waves / Archipelago — REBOOT16

**Recommendation:** A ready native coastal experiment, particularly appealing when detailed surf and island flying matter.

- **Author:** REBOOT16.
- **Look and completeness:** Three ready-to-run demos, including a **2 × 2 km archipelago** with GPU-simulated shoreline waves. Bundled content includes rocks, sand/masonry materials, sky panoramas, terrain, shaders, a free camera and documentation.
- **Formats and access:** Native **Godot 4.7+** project, GDScript and GLSL. Free/name-your-price [official download page](https://reboot16.itch.io/godot-rsw); the listed file is **shorewaves.zip, 617 MB**. No stable direct binary URL was exposed.
- **License/status:** **MIT code and CC0 assets**, explicitly stated by the creator; open redistribution with MIT notices retained.
- **Godot work:** Incorporate the island scene and adapt its bathymetry/terrain for the runway. The supplied solver depends on **Forward+ compute shaders**; it is not a Compatibility-renderer drop-in. The creator reports Windows/NVIDIA testing and leaves other Forward+ platforms unverified. Treat Apple Silicon support as an integration check, not an established fact. The source also includes a simpler Gerstner ocean if a different water implementation is useful.
- **Completeness caveat:** This is a complete technical coastal scene, not a prebuilt airport. The numerical water surface does not itself provide every spray or gameplay effect.
- **Source and preview:** [Creator's full description, screenshots, requirements, license and download](https://reboot16.itch.io/godot-rsw).

<a id="n07"></a>

### N07 — [UPDATE] Dirt Road Through Forest — 99.Miles

**Recommendation:** An approachable assembled forest environment with existing roads and a useful packed Blender fallback.

- **Author:** 99.Miles.
- **Look and completeness:** The creator describes a small, game-ready environment with winding dirt roads through dense forest. The current listing reports **342.4k triangles**. This is a bounded scene, not a verified large open world.
- **Formats and access:** Free [Sketchfab model/download page](https://sketchfab.com/3d-models/update-dirt-road-through-forest-c4676cdf7715484382400ff63faffd45); the author explicitly includes **OBJ and FBX** and links a [Blender file with packed textures](https://drive.google.com/file/d/1MautWuINB8xBYg1i06BL3PhYvHj07xxf/view?usp=sharing) to address missing-material problems. The Drive file's download and contents were not separately tested. Size was not verified.
- **License/status:** Listing states **Creative Commons Attribution**. The license family is verified; its exact version was not exposed by the retrieved listing. Record the exact attached license when acquiring the package. Attribution licensing permits redistribution of the licensed source assets.
- **Godot work:** Start from the packed Blender edition if the FBX texture paths are incomplete; export a stable scene, set up foliage transparency and collisions, then test a suitable straight clearing. A winding road should not automatically become the runway.
- **Preview/source:** [Creator's interactive 3D listing](https://sketchfab.com/3d-models/update-dirt-road-through-forest-c4676cdf7715484382400ff63faffd45).

<a id="n08"></a>

### N08 — Photogrammetry / 3D Scan Nature Landscape — Laslo.S

**Recommendation:** Useful as an aerial landscape base or surrounding scenery; distinguish the two similarly named releases.

- **Author:** Laslo.S.
- **Primary candidate:** [January 2022 model](https://sketchfab.com/3d-models/photogrammetry-3d-scan-nature-landscape-7b0eee8cae194d5c9aeea8b9f962bfe3). A drone-captured forest/grassland area of approximately **130,000 m²**, using 259 photographs. Listed geometry: **1.6 million triangles**.
- **Separate earlier candidate:** [June 2021 model](https://sketchfab.com/3d-models/photogrammetry-3d-scan-nature-landscape-e0050374e75347929017942fe761670f), also a drone-scanned nature/forest landscape, with **1.3 million triangles**. Do not transfer the later model's area or photograph count to it.
- **Formats and access:** Both pages offer a free downloadable textured 3D scan. **Source-format check needed**; neither original package format nor download size was verified.
- **License/status:** Both listings state **Creative Commons Attribution**; exact version was not exposed in the retrieved metadata. Preserve author/model attribution and the acquired license.
- **Godot work:** Establish meter scale and orientation, inspect scan boundaries, and add a separate level runway mesh with dependable collision. Aerial photogrammetry often represents tree crowns as surface geometry; verify close-range views before treating the scan as a walkable forest with separate trunks. This is an acquisition/integration consideration, not a measured defect in these downloads.
- **Preview/sources:** Both linked creator pages provide interactive previews and the separate download entries.

<a id="n09"></a>

### N09 — Scanlands / Scans Island — Piotr Krynski

**Recommendation:** A visually ambitious island-and-architecture composition for experimental flights and dramatic approaches.

- **Author:** Piotr Krynski.
- **Look and completeness:** An assembled cinematic island scene built using scans. The [creator's Scans Island page](https://krynski.artstation.com/projects/DAKRZE) identifies Sketchfab source assets, including Bellver Castle. **Scanlands** is the Blender catalog name; **Scans Island** is the artist's title. Treat them as the same research candidate, not two separate environment discoveries.
- **Formats and access:** Free [native Blender scene](https://download.blender.org/demo/splash/blender-3.3-splash.blend), listed as **81 MB** in the official catalog; Blender 3.3 splash artwork.
- **License/status:** **CC BY-SA** in the [official Blender catalog](https://www.blender.org/download/demo-files/); that listing does not state the version. Retain the original scan credits and their notices when extracting assets, rather than crediting only the scene arranger.
- **Godot work:** Preserve the layout and instancing, export geometry, reproduce the sea/atmosphere and add intentional flight collision. Audit unseen surfaces and the actual island extent: a complete render composition is not automatically a finished game level from every angle.
- **Preview/sources:** [Creator gallery](https://krynski.artstation.com/projects/DAKRZE), [official catalog](https://www.blender.org/download/demo-files/), [official source-file directory](https://download.blender.org/demo/splash/).

<a id="n10"></a>

### N10 — White Lands — Oksana Dobrovolska

**Recommendation:** A distinctive polar setting, with ice formations, turquoise water and sailing vessels.

- **Author:** Oksana Dobrovolska.
- **Look and completeness:** A composed 3D polar seascape, not a temperate grassland. Its visual appeal is the contrast between pale ice and open water. The artist presents it as a composition; surrounding map extent and unseen geometry have not been audited.
- **Formats and access:** Free Blender source, listed as **64 MB**. Use the [official artwork download page](https://download.blender.org/archive/gallery/blender-splash-screens/blender-3-2/) or the [Blender demo catalog](https://www.blender.org/download/demo-files/). The archival page was not readable by the text-fetch tool; the current catalog still lists the scene. A direct binary URL was not independently resolved, so none is invented here.
- **License/status:** **CC BY-SA** in the official catalog; exact version remains to be recorded from the downloaded source's notices.
- **Godot work:** Convert the composition and rebuild water/atmosphere. Add an appropriately designed ice strip, coastal platform or separate runway island if takeoffs are required. Verify that the supplied land/ice meshes have enough usable area before choosing one as a runway surface.
- **Preview/sources:** [Artist's White Lands gallery](https://dabrosha.artstation.com/projects/bKny8d), [official preview image](https://www.blender.org/wp-content/uploads/2022/05/blender_32_splash_s.jpg), [official catalog](https://www.blender.org/download/demo-files/).

<a id="n11"></a>

### N11 — Red Autumn Forest — Robin Tran

**Recommendation:** A complete colorful landscape composition for an alternative seasonal environment.

- **Author:** Robin Tran.
- **Look and completeness:** A forest/meadow composition with animated wind, known as the Blender 2.91 splash scene. Its exact gameplay boundary and suitability from arbitrary camera positions remain untested.
- **Formats and access:** Free [current Blender source](https://download.blender.org/demo/splash/blender-2.91-splash.blend). The **current** catalog notes a June 2026 refresh requiring **Blender 5.2 LTS or newer**, with an older **EEVEE Legacy** edition also available. “Blender 2.91 splash” describes the artwork's origin, not the current file's required application version. The current server index reports **69,359,275 bytes**; do not reuse an older edition's size without identifying it.
- **License/status:** **CC BY-SA 3.0**, explicitly specified in the [official catalog](https://www.blender.org/download/demo-files/).
- **Godot work:** Export the assembled environment, translate foliage wind, and reproduce the color/lighting treatment. Retain a source copy that opens in the documented Blender version. Place the runway in a deliberately edited clearing and preserve the source scene's attribution/share-alike notices.
- **Sources/preview:** [Official catalog and version links](https://www.blender.org/download/demo-files/), [current server directory](https://download.blender.org/demo/splash/), [artist profile](https://www.artstation.com/robin_tran), [older distribution referenced by Amazon's rendering example](https://github.com/OpenJobDescription/openjd-specifications/blob/mainline/samples/v2023-09/job_templates/blender-ffmpeg.yaml).

<a id="n12"></a>

### N12 — Sunrise Temple Environment — Bl4ckGh0st

**Recommendation:** A substantial stylized architectural environment, useful for flying around temples, rocks and trees.

- **Author:** Bl4ckGh0st.
- **Look and completeness:** Full-scale temple buildings with a simple interior on rocky terrain, with trees and **4K textures**. The creator's listing reports **2.4 million triangles**. This is an assembled environment, not just a temple prop.
- **Formats and access:** Free [Sketchfab source/download page](https://sketchfab.com/3d-models/sunrise-temple-environment-aebbcf55f5e34401bba8220743596060). **Source-format check needed**; the listing did not expose its original package formats or download size.
- **License/status:** **Creative Commons Attribution** on the creator's page. Exact version was not exposed by the retrieved metadata; retain the license obtained with the download.
- **Godot work:** Import the arranged geometry, establish world scale and add suitable architectural/terrain collisions. Preserve the source's high-detail edition for visual experiments; assess simplification only after the desired scene is working. A runway would be an added clearing or adjoining plateau, not an existing promised feature.
- **Source and interactive preview:** [Sunrise Temple Environment](https://sketchfab.com/3d-models/sunrise-temple-environment-aebbcf55f5e34401bba8220743596060).

<a id="n13"></a>

### N13 — Secret Deer — Lorenzo Aiello / orencloud

**Recommendation:** An artistic lighting experiment or special scene; lower priority as a large RC flying landscape.

- **Author:** Lorenzo Aiello, known as orencloud.
- **Look and completeness:** A small cinematic woodland composition centered on a luminous deer made from branching organic forms. It is a supplied editable scene, but should not be counted as a verified expansive forest world.
- **Formats and access:** Free [Blender source ZIP](https://download.blender.org/demo/splash/blender-3.1-splash.zip), listed as **94 MB**; Blender 3.1 splash artwork.
- **License/status:** **CC BY-SA** in the [official catalog](https://www.blender.org/download/demo-files/); the catalog does not expose an exact version for this entry. Preserve the acquired package's version and credits rather than applying the license of a third-party re-render.
- **Godot work:** Export the woodland geometry and hero object, then reproduce emission, foliage and atmospheric effects in the target renderer. The result's appeal depends heavily on lighting. Expanding it for free flight or adding a runway is a creative extension, rather than a small edit to an existing airfield-sized map.
- **Sources and preview:** [Creator's original illustrated forum post](https://blenderartists.org/t/secret-deer/1299131), [official catalog](https://www.blender.org/download/demo-files/), [official source-file directory](https://download.blender.org/demo/splash/).

<a id="n14"></a>

### N14 — Runway and Hangar — Derek.Dziedzic

**Recommendation:** A practical addition to one of the landscape scenes, not a replacement for the surrounding world.

- **Author:** Derek.Dziedzic.
- **Look and completeness:** A small-aircraft runway and hangar set. The creator states that the hangar door opens. Listed geometry: **41.8k triangles**. Door operation should still be inspected in the actual download rather than assumed to arrive as a Godot animation.
- **Formats and access:** Free [Sketchfab model/download page](https://sketchfab.com/3d-models/runway-and-hangar-cf6a8925f591421a9b82c28c61ad4c47). **Source-format check needed**; the native package, animation format and file size were not verified.
- **License/status:** **Creative Commons Attribution**, as shown by the creator. Exact version was not exposed by the retrieved metadata.
- **Godot work:** Confirm scale against the simulator's RC aircraft, align the runway with a flattened ground area, create dependable runway collision, and configure the door if useful. Consider the source a building/runway visual kit; it does not establish runway dimensions, markings suitable for the simulator, terrain integration or correct aircraft physics by itself.
- **Source and interactive preview:** [Runway and Hangar](https://sketchfab.com/3d-models/runway-and-hangar-cf6a8925f591421a9b82c28c61ad4c47).

### Integration notes for natural scenes

These are implementation recommendations, not claims that the candidate archives have already been imported or tested.

1. **Retain an untouched source copy and its notices.** Record the author, source URL, acquisition date, exact license file/version and any modifications in the asset manifest. Retain attribution and share-alike terms for the relevant art instead of relabeling everything with the repository's code license.
2. **Start with the supplied scene layout.** For Blender/Unreal scenes, export the arrangement and textures before deciding which pieces to rebuild. Check procedural geometry, instance transforms, material transparency and packed-image paths. Godot's [3D import documentation](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/index.html) covers supported formats, import configuration and inherited scenes.
3. **Separate visual ground from reliable flight collision.** Use intentional collision for the runway and nearby obstacles; a visually detailed scan is not automatically a good physics surface. Check meters, orientation, spawn height and sightlines before polishing materials.
4. **Treat water, sky and wind as explicit integration work.** Blender compositing and Unreal materials are not a promise of equivalent appearance in Godot. Native Godot demos reduce conversion effort, but their renderer and plugin requirements still matter.
5. **Preserve visual ambition.** High polygon counts are acceptable for the requested experimental collection. Keep high-detail masters; profile the actual imported scene before choosing chunking, instancing, optional LODs or reduced texture variants.

### Natural-scene version and scope notes

- **Smuggler's Cove:** older marketing said the Unreal package was paid; the current official collections page supplies a direct UE5.5 ZIP. A complete Blender edition was not verified.
- **Laslo.S:** the 2021 and 2022 scans are different listings with different polygon counts; only the 2022 listing supplies the approximately 130,000 m² area.
- **Overfort:** CC0 README versus MIT LICENSE remains a real documentation discrepancy; the usable source is in the release ZIP, not the current default branch. The historical source is Godot 4.3.
- **Terrain3D:** “never works with Compatibility” is outdated. Current documented support starts with Terrain3D 1.0 and Godot 4.4; this does not retroactively update the old Overfort bundle.
- **Red Autumn Forest:** source-version requirements changed in 2026. Do not identify the current download as a Blender 2.91-compatible file merely because it was that release's splash artwork.
- **White Lands:** polar sea/ice scenery. **Secret Deer:** a small artistic woodland composition. Neither should be described as a verified broad, runway-ready grassland.
- **Unverified details remain unverified:** model download formats, archive contents, exact license versions omitted by a listing, dimensions and performance are not inferred from filenames or attractive screenshots.

<a id="benchmark-scenes"></a>

## 7. Benchmark and production environments

Research rechecked on **2 December 2026** for OPEN RC SIMULATOR. These are finished visual environments or assembled architectural scenes, rather than unassembled prop collections. None was imported into Godot during this research; the integration notes below are engineering recommendations, not completed compatibility tests.

For several downloads, the original ZIP central directory and small license/README entries were inspected through bounded HTTP Range requests. The multi-gigabyte archives were not downloaded in full. Exact byte sizes below are observed HTTP archive lengths, not unpacked sizes. The evidence appendix records the relevant internal paths and SHA-256 hashes of **notice files**, not of entire archives.

<a id="b01"></a>

### B01 — Intel Jungle Ruins

**Creator and source.** Cristiano Siqueira, with artistic support from Charlene Teets, distributed through Intel's sample library. The [official catalog and previews](https://www.intel.com/content/www/us/en/developer/topic-technology/graphics-research/samples.html) provide a complete rainforest scene in Blender and USD, with a published expanded scene complexity exceeding one trillion triangles. This should not be read as one trillion unique stored triangles. [Intel's creation article](https://community.intel.com/t5/Blogs/Tech-Innovation/Client/Unveiling-the-Enchantment-of-Jungle-Ruins/post/1664512) provides additional production context.

**Download.** [Original Jungle Ruins package](https://cdrdv2.intel.com/v1/dl/getContent/844047), observed filename `JungleRuins_1_0_1b.zip`, **4,254,165,506 bytes**. Preserve this stable Intel link rather than the temporary signed address to which it redirects.

**License.** **CC BY 4.0**, verified inside `JungleRuins/credits_license.txt`. The notice credits the creator and support artist and requests the supplied academic citation for publications. Unlike the Sponza packages below, this file contains no personal/educational-use-only or limited-commercial preamble. Raw scene assets and modified exports can be redistributed under the attribution conditions. [License text](https://creativecommons.org/licenses/by/4.0/).

**Proposed Godot integration.** Start from Blender, retain repeated vegetation as instances, and export manageable geographic sections to glTF. Rebuild renderer-specific foliage and water materials. Establish a clearing for a runway, then create simplified ground and obstacle collision. Keep high detail where the experiment benefits from it; avoid flattening every repeated plant into unique geometry during conversion. The scene is artistically assembled, but its published complexity makes direct, unexamined export a poor assumption. This is the strongest ambitious natural-environment candidate in this benchmark group.

<a id="b02"></a>

### B02 — Amazon Lumberyard Bistro

**Creator and source.** Amazon Lumberyard; [NVIDIA ORCA scene page and rendered previews](https://developer.nvidia.com/orca/amazon-lumberyard-bistro). The assembled exterior and interior are separate scenes, with an additional wine-glass interior variant. The exterior contains **2,832,120 total triangles**; the standard interior contains **1,046,609**. Source delivery uses FBX with Falcor scene descriptions and textures. This is a street-and-building environment, not merely a café prop kit.

**Download.** [Bistro original download](https://developer.nvidia.com/bistro), observed archive `Bistro_v5_2.zip`, **894,377,473 bytes**.

**License.** **CC BY 4.0**, confirmed by the official scene page and `Bistro_v5_2/LICENSE.txt` in the ZIP. `Bistro_v5_2/README.txt` provides the Amazon attribution and scene details. Raw meshes, textures, and adaptations can be distributed with the applicable attribution and change notices. The README also identifies an included HDRI Haven environment map; retain its accompanying provenance.

**Proposed Godot integration.** Use FBX directly or convert through Blender to GLB. The packaged material convention uses DDS textures, occlusion/roughness/metalness in the RGB channels of the map labeled “Specular,” and DirectX normal maps; validate channel assignments and normal-map orientation. Rebuild lighting from the supplied scene information, and generate collision selectively. This should make an attractive urban FPV map. A fixed-wing runway and convincing distant perimeter require an added terrain extension rather than assuming the street block provides an airfield.

<a id="b03"></a>

### B03 — Intel Sponza 2022, Ivy, and Emissive Candles

**Creator and source.** Commissioned by Frank Meinl and sponsored by Anton Kaplanyan, with the addon crew credited in the package. The [Intel catalog and previews](https://www.intel.com/content/www/us/en/developer/topic-technology/graphics-research/samples.html) offer the courtyard, vegetation, and candle additions in 3ds Max, USD, glTF, and FBX workflows. The ivy includes modeled leaves and vines; the candle addition provides many emissive objects and corresponding lighting examples. These are addons to the assembled Sponza courtyard, not separate outdoor landscapes.

| Package | Stable original download | Observed ZIP length | Internal notice |
|---|---|---:|---|
| Main courtyard | [Sponza base](https://cdrdv2.intel.com/v1/dl/getContent/830833) | 3,987,608,266 bytes | `main_sponza/credits_license.txt` |
| Ivy | [Ivy package](https://cdrdv2.intel.com/v1/dl/getContent/726656) | 1,383,921,436 bytes | `pkg_b_ivy/credits_license.txt` |
| Emissive Candles | [Candles package](https://cdrdv2.intel.com/v1/dl/getContent/726676) | 3,190,731,713 bytes | `pkg_d_10k_candles/credits_license.txt` |

**License correction.** All three current archives contain the **same notice bytes**. Its opening language limits use to personal/educational purposes and commercial marketing/print contexts, while the remainder supplies the full **CC BY 4.0** legal text. Those statements do not describe the same scope. Consequently, the earlier blanket characterization of this complete group as uncomplicated CC BY assets is unsafe. Record the conflict and obtain clarification before distributing it as a generally reusable public game asset. The package supplies `sponza.feedback@intel.com` for contact; no message was sent.

**Proposed Godot integration.** If the intended use is cleared, begin with glTF and preserve addon transforms relative to the base courtyard. Rework candle illumination for Godot using selected lights or baking, rather than assuming the emissive surfaces reproduce the reference render. The courtyard suits close-range FPV, visual experiments, and a hub; open flight space and a runway would be additional environment work.

<a id="b04"></a>

### B04 — San Miguel 2.0

**Creator and source.** Guillermo M. Leal Llaguno of Evolucien Visual, with the 2017 remaster by Morgan McGuire, Guedis Cardenas, Michael Mara, and Nicholas Hull. The [McGuire Computer Graphics Archive](https://casual-effects.com/g3d/data10/index.html) describes a furnished hacienda courtyard in Mexico and supplies both a cleaned detailed version and a lower-polygon version. Its remaster uses OBJ and PNG textures, with geometry and material corrections and flattened original instancing.

**Download.** [Original San Miguel ZIP](https://casual-effects.com/g3d/data10/research/model/San_Miguel/San_Miguel.zip). Requests to inspect this original package returned HTTP 406 during this verification, so a current archive byte size and internal notice hash are not asserted.

**License and evidence limit.** **CC BY 3.0 is reported consistently**, including by [TU Graz's DONeRF dataset attribution](https://repository.tugraz.at/records/jjs3x-4f133) and [Arm's SIGGRAPH 2024 content credits](https://developer.arm.com/cfs-file/__key/communityserver-blogs-components-weblogfiles/00-00-00-20-66/siggraph_5F00_mmg_5F00_2024_5F00_mobile_5F00_nss_2D00_LiamONeil_2D00_v7_2D00_speakers_5F00_notes.pdf). The original archive notice was not independently recovered in this pass. Treat redistribution as a promising attribution-licensed route with a final package-notice check outstanding. Do not use adjacent license fields in search snippets of the dynamic McGuire catalog as proof. TU Graz's `sanmiguel.zip` is an image/depth research dataset, not a verified substitute download of the editable source scene.

**Proposed Godot integration.** Import the original OBJ in Blender, repair legacy materials, preserve separate objects, then export GLB. Avoid blindly joining the entire scene: separate buildings, furniture, and vegetation make material correction, collision, and visibility management easier. The existing courtyard is a strong close-range environment, while conventional runway operations need additional surrounding land. The available lower-detail version can provide an optional comparison without compromising the high-detail experiment.

<a id="b05"></a>

### B05 — Barcelona Pavilion / Pabellón Barcelona

**Creator and source.** Hamza Cheggour, also known as eMirage. The [official Blender demo catalog](https://www.blender.org/download/demo-files/) presents this architectural visualization scene under CC-BY. A separate [PBRT distribution](https://github.com/mmp/pbrt-v4-scenes#barcelona-pavilion) includes day and night configurations and explicitly links its attribution grant to **CC BY 2.0**.

**Download and contents.** [Official Blender ZIP](https://download.blender.org/demo/test/pabellon_barcelona_v1.scene_.zip), **24,661,092 bytes**, also listed in the [official download directory](https://download.blender.org/demo/test/). Its inspected directory contains `3d/pavillon_barcelone_v1.2.blend`, a texture directory, and day/night/sunset rendered previews. It is a complete small architectural scene. [PBRT source folder](https://github.com/mmp/pbrt-v4-scenes/tree/master/barcelona-pavilion) provides an alternative renderer-specific conversion.

**License precision.** The Blender catalog says **CC-BY without specifying a version in that entry**; the ZIP contains no standalone README or license entry. The PBRT README explicitly points to [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/). Preserve the selected distribution's attribution and provenance rather than labeling every version CC BY 4.0. A current listing on a different marketplace may carry different terms and should not be substituted for the official Blender/PBRT evidence.

**Proposed Godot integration.** Open the legacy Blender scene, update or bake its older materials, and export GLB. Recreate reflective water and glazing with Godot materials and lighting. This is most useful as a polished architectural destination or clubhouse in a larger airfield environment: it does not supply a broad natural flying landscape by itself.

<a id="b06"></a>

### B06 — PBRT Landscape

**Creators and source.** Jan-Walter Schliep, Burak Kahraman, and Timm Dapper of Laubwerk. The [primary PBRT README and preview](https://github.com/mmp/pbrt-v4-scenes#landscape) describe an assembled landscape with **23,241 unique plant models**, about **24 million stored triangles**, and **3.1 billion triangles after instancing**. The rendered `view-0` appears on the third edition's book cover. [Direct scene preview](https://raw.githubusercontent.com/mmp/pbrt-v4-scenes/master/images/landscape/view-0.png).

**Download.** [Landscape source directory](https://github.com/mmp/pbrt-v4-scenes/tree/master/landscape) in the official `mmp/pbrt-v4-scenes` repository. Retrieve this scene and its referenced geometry/textures; do not confuse the entire repository's size with this scene's size. No independently verified scene-only archive size is asserted here.

**License.** **CC BY 4.0**, explicitly linked from the scene's own section of the [primary README](https://raw.githubusercontent.com/mmp/pbrt-v4-scenes/master/README.md). Raw source and converted assets can be redistributed with attribution and modification notices.

**Proposed Godot integration.** PBRT is not a native Godot scene format. Convert geometry, material assignments, and instance transforms to Blender/glTF or an equivalent intermediate representation. Preserve instancing rather than expanding billions of repeated triangles. Recreate environment lighting and foliage shading, and define a runway clearing with collision. This is visually and spatially more relevant to flight than the compact architectural benchmarks, but conversion of the assembled scene is a substantial task. High detail itself is not a reason to discard it.

<a id="b07"></a>

### B07 — Disney Moana Island Scene

**Creator, source, and completeness.** Walt Disney Animation Studios. The [official resource page and preview](https://www.disneyanimation.com/resources/moana-island-scene/) provide an assembled version of Motunui for renderer development. The [technical README](https://datasets.disneyanimation.com/moanaislandscene/island-README-v1.1.pdf) documents OBJ subdivision cages, JSON hierarchy/material information, Ptex textures, curves, ocean data, and extensive instancing. Its reported geometry includes more than 90 million unique polygon primitives, approximately 28 million instances, and over 15 billion expanded primitives. Those quantities are not interchangeable.

| Official package | Download | Published download / unpacked size |
|---|---|---|
| Base | [island-basepackage-v1.1.tgz](https://wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com/moanaislandscene/island-basepackage-v1.1.tgz) | 45 GB / 93 GB |
| Animation | [island-animation-v1.1.tgz](https://wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com/moanaislandscene/island-animation-v1.1.tgz) | 24 GB / 131 GB |
| USD | [island-usd-v2.1.tgz](https://datasets.disneyanimation.com/moanaislandscene/island-usd-v2.1.tgz) | 15 GB / 17 GB |
| PBRT | [island-pbrt-v1.1.tgz](https://wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com/moanaislandscene/island-pbrt-v1.1.tgz) | 6 GB / 41 GB |
| PBRT v4 | [island-pbrtV4-v2.0.tgz](https://datasets.disneyanimation.com/moanaislandscene/island-pbrtV4-v2.0.tgz) | 5.6 GB / 30 GB |

**License correction.** This is **not CC BY-SA and not an unrestricted game-asset license**. The [current Disney license](https://media.disneyanimation.com/uploads/production/data_set_asset/4/asset/License.txt) permits modification and redistribution only for research or software development, including benchmarks. Redistributions must preserve its copyright notice, conditions, and disclaimer. It also restricts promotional/endorsement use of Disney names and how the scene and its outputs may be named. An appropriately scoped research experiment is a plausible fit; an ordinary entertainment map distributed to players is not clearly covered. Obtain separate permission for a use outside the stated purpose. A separate asset directory does not eliminate the purpose restriction.

**Proposed Godot integration.** Start by evaluating a small USD or PBRT subset, retaining instance relationships. Establish a material conversion strategy, including baking Ptex to usable UV textures where required; handle curves, subdivision, and the ocean separately. Replace film-renderer effects and create flight collision and a runway. This offers the greatest island-scale ambition in this group, but it is a conversion project, not a practically ready Godot map.

<a id="b08"></a>

### B08 — NVIDIA Emerald Square

**Creator and source.** Nicholas Hull, NVIDIA, with modifications by Kate Anderson and the ORCA contributor credits. The [official page and previews](https://developer.nvidia.com/orca/nvidia-emerald-square) present an assembled urban square. The package includes day and dusk variants, FBX/Falcor scene data, DDS textures, HDR environments, and foliage contributed by SpeedTree. The package README reports **2,695,054 unique triangles** and **10,046,405 total triangles** per variant.

**Download.** [Emerald Square package](https://developer.nvidia.com/emerald-square), observed `EmeraldSquare_v4_1.zip`, **617,345,248 bytes**.

**License.** **CC BY-NC-SA 3.0 Unported**, verified both on the scene page and inside `EmeraldSquare_v4_1/LICENSE.txt`. It permits modification and raw-source sharing for covered noncommercial uses, with attribution and the ShareAlike terms. It is unsuitable for a blanket claim that every asset in the repository can be reused commercially. Preserve the package's foliage credits; do not assume the SpeedTree contribution has a more permissive license than the published scene grant. [License](https://creativecommons.org/licenses/by-nc-sa/3.0/).

**Proposed Godot integration.** Convert FBX to glTF if useful, reproduce packed PBR textures, and correct DirectX normals. Recreate selected analytic lights or bake lighting; the dusk version relies on emissive surfaces. Use the plaza and streets as a detailed FPV setting and extend terrain separately if fixed-wing runway operations are desired. An optional noncommercial experimental asset pack is a more accurate distribution description than unrestricted base-game content.

<a id="b09"></a>

### B09 — ORCA Unreal Engine Sun Temple

**Creator and source.** Epic Games; exported for ORCA by Kai-Hwa Yao and Nicholas Hull. The [current official source page and previews](https://developer.nvidia.com/ue4-sun-temple) describe a single detailed PBR level, delivered as FBX with Falcor scene information and textures. Its package README reports **1,641,711 vertices**; that figure must not be mislabeled as a triangle count. The model includes separate material and lightmap UV sets.

**Download.** [Sun Temple package](https://developer.nvidia.com/sun-temple), observed `SunTemple_v4.zip`, **352,668,025 bytes**. The older `/orca/epic-games-sun-temple` address appears in historical citations, but the linked current page above is the working source used here.

**License.** The **ORCA export is CC BY-NC-SA 4.0**, confirmed inside `SunTemple_v4/SunTemple/LICENSE.txt`. Use the terms of this particular download rather than applying a generic Unreal/Fab marketplace assumption. Raw-source redistribution is possible for permitted noncommercial use, with attribution and ShareAlike; commercial distribution needs another permission route. [License](https://creativecommons.org/licenses/by-nc-sa/4.0/).

**Proposed Godot integration.** Import the FBX or a Blender-produced GLB, remap DDS/PBR channels, and rebuild lighting/reflections with Godot. Reuse the supplied lightmap UVs if suitable after inspection. The existing temple and passageways provide a compact architectural FPV experiment. A larger island, valley, and runway would be newly added work; the download should not be presented as a complete surrounding landscape.

<a id="b10"></a>

### B10 — Beeple Zero-Day

**Creator and source.** Mike “Beeple” Winkelmann; ORCA conversion contributors include Kai-Hwa Yao and Kate Anderson. The [official scene page and previews](https://developer.nvidia.com/orca/beeple-zero-day) release two sets from the film, adapted from Cinema 4D/Octane for other rendering systems. The FBX/DDS package contains **Measure One: 1,372,670 triangles** and **Measure Seven: 1,294,866 triangles**, plus a colored-light variant. Both have approximately ten thousand emissive triangles. These are assembled science-fiction scenes rather than general outdoor terrain.

**Download.** [Zero-Day package](https://developer.nvidia.com/beeple), observed `ZeroDay_v1.zip`, **1,137,877,895 bytes**.

**License.** **CC BY 4.0**, confirmed on the ORCA page and in the archive-root `LICENSE.txt`. The root README supplies contributor and publication credits. Modification and raw-source redistribution are permitted with attribution and the applicable modification notices. [License](https://creativecommons.org/licenses/by/4.0/).

**Proposed Godot integration.** Convert FBX materials and packed textures, then design a lighting solution for the numerous emissive surfaces. Emissive geometry alone does not guarantee the same illumination as the reference renderer; selected dynamic lights, baking, or a suitable GI setup need evaluation. Add collision and flight starts, then use the architecture for striking close-range FPV. It is an unusual visual experiment rather than a natural runway map, but that distinction makes it useful in a varied scenario collection.

### Common benchmark conversion guidance

Godot's [official 3D import-format documentation](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html) recommends glTF 2.0 and supports FBX in current versions. Direct `.blend` importing invokes a Blender-to-glTF conversion and requires Blender to be available. OBJ is a limited interchange route for material and scene semantics; USD and PBRT require an intermediate conversion workflow.

For these candidates, keep an original source copy and an editable conversion copy separate from the Godot export. Record asset credit, exact source URL, selected package/version, license notice, and changes alongside each map. Verify scale and orientation using an aircraft-sized reference, then create the runway, starts, collision, environment lighting, and flight perimeter. Preserve repeated geometry as instances where possible; Godot's [MultiMesh guidance](https://docs.godotengine.org/en/stable/tutorials/3d/using_multi_mesh_instance.html) describes one relevant rendering mechanism. Decide visual settings after evaluating the intended high-detail experiment, rather than rejecting scenes solely on polygon counts.

The [ORCA collection overview](https://developer.nvidia.com/orca) explains its FBX and Falcor delivery model, but the individual scene's license remains decisive. A library-wide assumption would incorrectly merge the permissive Bistro/Zero-Day assets with the noncommercial Emerald Square/Sun Temple assets.

<a id="benchmark-notice-evidence"></a>

### Original package notice evidence

The following SHA-256 values identify individual notice files read from the original linked ZIP downloads on the research date. They do **not** verify every asset in the archive or constitute whole-archive checksums. The identical Sponza notice hashes establish that the observed conflict is present in the base and both selected addons.

| Package and original link | Notice path inside ZIP | Notice SHA-256 |
|---|---|---|
| [Jungle Ruins](https://cdrdv2.intel.com/v1/dl/getContent/844047) | `JungleRuins/credits_license.txt` | `97b8cf20bdcf8a103ca52f00c81e492e7876a9529af6b988a03b8cbb4d7b1e31` |
| [Sponza base](https://cdrdv2.intel.com/v1/dl/getContent/830833) | `main_sponza/credits_license.txt` | `3f981e31f8de04f3754e63d7c259a0a78f71db8f01b5155c58cac52fb79cc2b9` |
| [Sponza Ivy](https://cdrdv2.intel.com/v1/dl/getContent/726656) | `pkg_b_ivy/credits_license.txt` | `3f981e31f8de04f3754e63d7c259a0a78f71db8f01b5155c58cac52fb79cc2b9` |
| [Sponza Candles](https://cdrdv2.intel.com/v1/dl/getContent/726676) | `pkg_d_10k_candles/credits_license.txt` | `3f981e31f8de04f3754e63d7c259a0a78f71db8f01b5155c58cac52fb79cc2b9` |
| [Bistro](https://developer.nvidia.com/bistro) | `Bistro_v5_2/LICENSE.txt` | `9a9ef3c33320eebe6126b0c7dc327885806bde242283bbe6e4ae77641ad703e4` |
| [Emerald Square](https://developer.nvidia.com/emerald-square) | `EmeraldSquare_v4_1/LICENSE.txt` | `9a337ff1b59fa61e0a2c295d95d32c647de4f39d000e8f0d31702865b99bccf1` |
| [Sun Temple](https://developer.nvidia.com/sun-temple) | `SunTemple_v4/SunTemple/LICENSE.txt` | `84a29ce8d7a5613a8aae1778ba84d10094739243dd0662547d808a9ed3e0d6a8` |
| [Zero-Day](https://developer.nvidia.com/beeple) | `LICENSE.txt` | `00d831043050816b2143809f7048d5f0fddebbce9194853a872c449d1aacccf8` |

<a id="scanned-scenes"></a>

## 8. Scanned sites, cultural settings, and warehouses

**Public repository suitable** means the published asset license permits sharing the editable files and modified versions, subject to its conditions. It does not mean the scene has been imported, optimized, or flight-tested. **Conditional** means source redistribution needs clarification or separate permission. **Lower priority** usually means the scene is too small, incomplete, or visually simple for the requested complete, detailed outdoor world.

For the Sketchfab entries explicitly marked CC BY 4.0 below, both the public listing and the official model metadata were checked; the API returned a downloadable model and the license URL `creativecommons.org/licenses/by/4.0/`. The model API URL is `https://api.sketchfab.com/v3/models/` followed by the 32-character identifier in its source link. Counts below are the published mesh triangle counts, not performance measurements.

[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) permits redistribution, adaptation, and commercial use with appropriate credit, a license link, and an indication of changes. Preserve any additional component credits. A separate art-license file in the repository can record these terms; it cannot change someone else's license or create missing redistribution permission. [CC0](https://creativecommons.org/publicdomain/zero/1.0/) permits broad reuse without an attribution condition, although source records are still useful.

Sketchfab offers converted glTF downloads for downloadable models, alongside the original upload where available. A downloadable listing does not by itself identify whether that original is Blender, FBX, or OBJ. See [Sketchfab glTF](https://sketchfab.com/features/gltf) and [download API documentation](https://sketchfab.com/developers/download-api). Account sign-in may be required. No model archive was imported into Godot in this research, and no FPS, collision, material, or LOD result is claimed.

<a id="s01"></a>

### S01 — Desert Cliffs Terrain Scan — Pers Scans

- **Source and download:** [Desert Cliffs Terrain Scan](https://sketchfab.com/3d-models/desert-cliffs-terrain-scan-561a1628d0b446c7bd3424da48fe1150).
- **Rights:** CC BY 4.0; downloadable; editable files and modifications can be included with attribution.
- **Published content:** Photogrammetry of a valley near Granada, Spain; **1,999,027 triangles**. The creator supplies a de-lit albedo and 8K textures, with a 16K albedo in Additional Files.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/561a1628d0b446c7bd3424da48fe1150/thumbnails/556059956bd94e46a6dc61ac665cc2dd/0d8f44f9930547a8b48ba17bc1d68f1d.jpeg).
- **OpenRC assessment:** A strong broad-terrain candidate for canyon flying. A runway needs a level area or a deliberately added adjoining apron. Inspect the mesh perimeter and texture memory, then build simple collision surfaces and distance LODs. The scan should not be assumed to contain independently editable cliffs or a heightfield.

<a id="s02"></a>

### S02 — Fagradalsfjall eruption site — Náttúrufræðistofnun

- **Source family:** [Official Fagradalsfjall volcanic-eruption collection](https://sketchfab.com/natturufraedistofnun/collections/fagradalsfjall-volcanic-eruption-3911d686287848f9b2cb4d04d2fbba22), supported by the institution's [volcanic-activity data page](https://www.natt.is/en/resources/geospatial-data/volcanic-activity).
- **Concrete verified example:** [Fagradalsfjall volcanic eruption 09.09.2021](https://sketchfab.com/3d-models/fagradalsfjall-volcanic-eruption-09092021-1852077e82154f2b9215b5c7b647b479): **500,000 triangles**, CC BY 4.0, downloadable. Data acquisition credits Birgir Vilhelm Óskarsson; model credits Nils Gies.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/1852077e82154f2b9215b5c7b647b479/thumbnails/d52314be71e84b809c53ea0c6e90eec6/69df01cf28904f86b4c1ace1009c9d7f.jpeg).
- **Scope qualification:** The earlier discussion identified the eruption-site family without a recoverable date-specific URL. The September 9 model is an explicitly verified representative, not a claim that its precise date was previously selected. Download availability varies between dates.
- **OpenRC assessment:** Strong volcanic flight terrain. The lava is a captured static surface; animated lava, sky, perimeter terrain, and a level landing area would be separate additions.

<a id="s03"></a>

### S03 — Reconstruction of the monastery of St. Modestos — MeteoraProject

- **Source and download:** [Reconstruction of the monastery of St. Modestos](https://sketchfab.com/3d-models/reconstruction-of-the-monastery-of-st-modestos-754ce9b619d84e478cacb1cec25df28b). Background: [NTUA Meteora project](https://photogrammetry.survey.ntua.gr/project/meteora/) and [project site](http://meteora.topo.auth.gr/).
- **Rights:** CC BY 4.0; downloadable.
- **Published content:** **564,479 triangles**, 13 materials, 12 textures. This is a reconstruction of the former Byzantine monastery on Modi rock; reconstructed buildings involve interpretation from surviving evidence.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/754ce9b619d84e478cacb1cec25df28b/thumbnails/96017713caf74159ad9c5d68a6cfd086/f28a99a29c59473384652936a633d855.jpeg).
- **OpenRC assessment:** A striking rock-top landmark for close flights. Verify the included rock and ground extent before treating it as a full map. Surrounding terrain and a separate runway would be needed. Describe the architectural reconstruction accurately in credits or scenery information.

<a id="s04"></a>

### S04 — Kokura Castle — AVATTA

- **Source and download:** [Kokura Castle](https://sketchfab.com/3d-models/kokura-castle-aba23531911c45439067a6e0aaccad07).
- **Rights:** CC BY 4.0; downloadable.
- **Published content:** **1,460,392 triangles**. The creator reports drone photogrammetry from more than 1,500 photographs, processed with Agisoft PhotoScan.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/aba23531911c45439067a6e0aaccad07/thumbnails/bddd547d11f144b5a02d2f278ddb137c/babcc7e49c544f44bd9954e4b916635f.jpeg).
- **OpenRC assessment:** Useful as a highly detailed architectural destination. This research does not establish that the whole surrounding castle park is included. Inspect the scan boundary, then add terrain, vegetation, and a landing area as needed. Photogrammetric textures may look strongest from the air rather than at ground-level inspection distances.

<a id="s05"></a>

### S05 — Traditional Chinese Siheyuan Courtyard — andertan

- **Source and download:** [Traditional Chinese Siheyuan Courtyard](https://sketchfab.com/3d-models/traditional-chinese-siheyuan-courtyard-a18881525cfd4fe882e739c9c7cee752).
- **Rights:** CC BY 4.0; downloadable, with a component attribution chain that should travel with the scene.
- **Published content:** A Beijing courtyard residence, **596,699 triangles**, 27 materials, 51 textures. This is a courtyard compound, not a complete village.
- **Named incorporated assets:** [Realtime Grass](https://skfb.ly/6vtKS) by mfhscoobydoo; [Low Poly Tree Scene Free](https://skfb.ly/oGw7Y) by Nicholas-3D; [Hall of Supreme Harmony roof](https://skfb.ly/oV69n) by TRNKL. The scene description credits all three under CC BY 4.0.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/a18881525cfd4fe882e739c9c7cee752/thumbnails/d5766dc32ac6491e8458a1f0257b0ba0/7c3a37fc8af740b0a00d1a2b8ac29c05.jpeg).
- **OpenRC assessment:** An attractive base for low flights and architectural experimentation. Fixed-wing flying needs surrounding land. Preserve all credits, review material import and vegetation rendering, and build collision shapes for roofs and walls.

<a id="s06"></a>

### S06 — Aurélien Martel: Abandoned Warehouse — Interior Scene

- **Source and download:** [Original interior scene](https://sketchfab.com/3d-models/abandoned-warehouse-interior-scene-1d5285f2e0fd4211a27c8042496d5959).
- **Rights:** CC BY 4.0; downloadable.
- **Published content:** **617,814 triangles**, 35 materials, 30 textures; created in Blender. The description links [packed texture/source files on Google Drive](https://drive.google.com/folderview?id=0B_qvAgUJuug7TGlyZm5jelRnZUU&usp=sharing). That external folder's current contents and download availability were not verified.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/1d5285f2e0fd4211a27c8042496d5959/thumbnails/93f6d387d18146fe9c54ac6a6981cead/1024x576.jpeg).
- **OpenRC assessment:** A detailed indoor experimental flying space. Do not assume a complete exterior or surrounding landscape. Check ceiling clearance, window openings, collision simplification, and lighting.

<a id="s07"></a>

### S07 — denis_cliofas: Abandoned Warehouse reskin

- **Source and download:** [Abandoned Warehouse](https://sketchfab.com/3d-models/abandoned-warehouse-1e40d433ed6f48fb880a0d2172aff7ca).
- **Rights:** Listing/API CC BY 4.0; downloadable. Preserve the original scene's attribution and verify the additional prop credits before repository publication.
- **Published content:** **350,729 triangles**, 22 materials, 61 textures. Explicitly a reskin of Aurélien Martel's warehouse, with other Sketchfab models and 4K PBR retexturing in Substance Painter. The creator says it is not optimized for games.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/1e40d433ed6f48fb880a0d2172aff7ca/thumbnails/3dcccdc4a7c04402a105fa74aaede98a/2aa3faf732f645bf8723b0b3f53a7f54.jpeg).
- **OpenRC assessment:** Visually interesting for a demanding indoor test. Texture memory and the complete attribution chain need particular attention. This is not automatically a ready outdoor airfield.

<a id="s08"></a>

### S08 — Arsen Ismailov: Abandoned Warehouse with exterior and interior

- **Source and download:** [Abandoned Warehouse](https://sketchfab.com/3d-models/abandoned-warehouse-698a34300af34095ac6593f348585daa).
- **Rights:** CC BY 4.0; downloadable.
- **Published content:** **198,181 triangles**, 13 materials, 48 textures. The creator explicitly describes both exterior and interior, with Blender modeling and some Substance Designer textures.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/698a34300af34095ac6593f348585daa/thumbnails/a9e20c3e257243538238cc8db97b8f43/65e1f9cb6562400ab2399b5dd9eb43e4.jpeg).
- **OpenRC assessment:** The most explicit exterior/interior option of these three. It still needs surrounding terrain for ordinary RC airplane flights. An outdoor-to-indoor test would require careful openings, collision setup, and exposure/lighting transitions.

<a id="s09"></a>

### S09 — Reef and coastal road — Metazeon

- **Source and download:** [Reef and coastal road](https://sketchfab.com/3d-models/reef-and-coastal-road-0dfbac2009214aa7b1e52a0b7e6c0935).
- **Rights:** CC BY 4.0; downloadable.
- **Published content:** **500,066 triangles**, one material and one texture. Captured with DJI Mini 3 Pro and processed with RealityCapture.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/0dfbac2009214aa7b1e52a0b7e6c0935/thumbnails/2444be6ea46b40cd829972bf2e35022e/86b048d96f2c477fa406a7b96f77da4a.jpeg).
- **OpenRC assessment:** A useful alternative coastal flight base with a road as a visual guide. A separate ocean surface can extend the view; the scanned shoreline edge needs blending. A road visible in the scan is not evidence of safe runway geometry. Inspect slope and width, then add a landing strip deliberately. Treat the source as a scan unless the downloaded archive demonstrates modular objects.

<a id="china-hong-kong"></a>

## 9. Chinese and Hong Kong environments

The four Metazeon scenes below were checked against their original listings and actual model previews. They are textured photogrammetry meshes. Their buildings, terrain, foliage, and water should not be assumed to arrive as cleanly separated authoring objects. Sketchfab's [glTF documentation](https://sketchfab.com/features/gltf) establishes a glTF export route for downloadable models; its [Download API documentation](https://sketchfab.com/developers/download-api) describes account authentication and available formats. Archive structure, original authoring format, texture resolution, and Godot appearance remain intake checks unless expressly recorded.

<a id="a01"></a>

### A01 — Jinshan Temple Cishou Pagoda, China

- **Round:** 3. **Creator:** Metazeon. **Decision:** OPEN; high priority.
- **Source, interactive preview, and download:** [Original Sketchfab model](https://sketchfab.com/3d-models/jinshan-temple-cishou-pagoda-75e7f2aeb92a42d1a69c07e167a01ca7).
- **License:** CC BY 4.0, checked in the model's public metadata. Downloadable. Preserve author, source, license, and modification notices.
- **Published scale:** 945,644 triangles; approximately 475.5k vertices. DJI Mavic 3 / RealityCapture capture.
- **Included:** A substantial stepped hillside temple complex, with a tall pagoda, yellow buildings, tiled roofs, terraces, walls, courtyards, pavilions, and some vegetation. The actual preview is considerably broader than a single pagoda.
- **Use in OpenRC:** A scenic flying site with the temple as the main landmark. Extend the surrounding ground and place a runway on the extension; a closer flight route could follow the rooflines and terraces.
- **Integration:** glTF intake; scan-edge cleanup; scale/origin verification; new terrain perimeter; separate runway/contact surfaces; lighting and obstacle proxies.
- **Limit:** No assembled Godot flight map or existing airfield was verified. Vegetation and peripheral geometry have normal scan imperfections.
- **Actual model image:** [Metazeon preview](https://media.sketchfab.com/models/75e7f2aeb92a42d1a69c07e167a01ca7/thumbnails/1ac7a899fc6b422d9f43105f11c77d3d/d08a5d7c909140ecb8e08d6d34356ae6.jpeg).

<a id="a02"></a>

### A02 — Residential buildings, ancient villages: Southern Anhui canal village

- **Round:** 3. **Creator:** Metazeon. **Decision:** OPEN; high priority.
- **Source, interactive preview, and download:** [Original Sketchfab model](https://sketchfab.com/3d-models/residential-buildings-ancient-villages-1c1de1c803e7492babccdedc0043f58d).
- **License:** CC BY 4.0; downloadable.
- **Published scale:** 982,226 triangles; 494,669 vertices. DJI Mavic 3 / RealityCapture.
- **Included:** An extensive traditional village with tiled roofs, pale walls, courtyards, lanes, a canal, narrow bridges, gardens, and cultivated patches.
- **Use in OpenRC:** A village exploration map, with an airfield on adjoining ground and flight routes along the canal. The built layout already gives the map a strong identity.
- **Integration:** Keep the village composition; add a water surface and surrounding terrain; repair scan boundaries; provide ground/contact and obstacle representations separately.
- **Limit:** Some foliage and edge surfaces are soft. The scan is editable but is not a modular village kit.
- **Actual model image:** [Metazeon preview](https://media.sketchfab.com/models/1c1de1c803e7492babccdedc0043f58d/thumbnails/0b02cea368e040258c03bca4df30a52e/68921c08d09b48879f887fc8f2e3441a.jpeg).

<a id="a03"></a>

### A03 — Old village, rill, Chinese style village

- **Round:** 3. **Creator:** Metazeon. **Decision:** OPEN.
- **Source and download:** [Original Sketchfab model](https://sketchfab.com/3d-models/old-village-rill-chinese-style-village-413bb6c002b14eacaf919b20fd3ef2e3).
- **License:** CC BY 4.0; downloadable.
- **Published scale:** Approximately 500.1k triangles and 249.6k vertices; DJI Mini 3 Pro / RealityCapture.
- **Included:** Old tiled-roof houses, narrow streets, a country road, hillside greenery, a rocky stream channel, and small pools.
- **Use in OpenRC:** A rural site with a stream-following route. It offers more visible landscape context than the canal village.
- **Integration:** Extend suitable ground for a runway, replace or overlay scanned water, add a distant landscape, and build explicit physical surfaces and obstacles.
- **Limit:** Reconstructed vegetation looks soft; no clear runway-sized flat patch has been measured.
- **Actual model image:** [Metazeon preview](https://media.sketchfab.com/models/413bb6c002b14eacaf919b20fd3ef2e3/thumbnails/7cb0215a5ae84ca8a484bd0322c22121/blob.jpeg).

<a id="a04"></a>

### A04 — Residential buildings by the river and bridge

- **Round:** 3. **Creator:** Metazeon. **Decision:** OPEN; site fragment.
- **Source and download:** [Original Sketchfab model](https://sketchfab.com/3d-models/residential-buildings-by-the-river-and-bridge-7081097d56f04ba38f1a890a7ec5400b).
- **License:** CC BY 4.0; downloadable.
- **Published scale:** 977,117 triangles; approximately 491.5k vertices. DJI Mavic 3 / RealityScan.
- **Included:** Traditional riverside houses and shops, embankments, paths, an arched road bridge, and riverbed geometry.
- **Use in OpenRC:** A detailed riverfront focal area, particularly attractive for flying near the bridge.
- **Integration:** Add a separate water surface, extend the scan footprint, and inspect the bridge opening before designing a fly-through. Add a runway on adjoining terrain if this becomes a full map.
- **Limit:** Its footprint is narrower than the village scenes. A visually apparent opening is not evidence that the mesh and collision are complete underneath.
- **Actual model image:** [Metazeon preview](https://media.sketchfab.com/models/7081097d56f04ba38f1a890a7ec5400b/thumbnails/d97f9fedb8c34f50b544c98da73620c6/3a847f3ce5474dfb85464cb40ca6d35b.jpeg).

<a id="a05"></a>

### A05 — Hong Kong 3D Visualisation Map / Open3Dhk

- **Round:** 3. **Publisher:** Hong Kong Lands Department / CSDI Portal. **Decision:** CONDITIONAL; promising custom-license route.
- **Sources:** [Individualised-model dataset](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-individualised-models), [official metadata](https://portal.csdi.gov.hk/csdi-webpage/metadata/landsd_rcd_1671676915450_88604/html), [viewer](https://3d.map.gov.hk/), [download selector](https://3d.map.gov.hk/download-api/).
- **Included/formats:** Textured buildings, infrastructure, vegetation, waterbodies, terrain, and other objects. Individualised-model formats include MAX, FBX, and glTF. A separate [3D Tiles API](https://tools.csdi.gov.hk/csdi-webpage/apidoc/3d-visualisation-map-api) exists; it is a different delivery route.
- **License:** The applicable [CSDI terms](https://portal.csdi.gov.hk/csdi-webpage/doc/TNC) expressly permit free reproduction and distribution for commercial and noncommercial purposes, with source/IP attribution and an indemnity condition. They do not explicitly enumerate modification/adaptation. The [FAQ](https://portal.csdi.gov.hk/csdi-webpage/info/FAQ) discusses rendering the data to one's own design. Confirm distribution of modified editable source before public-repository intake.
- **Use/integration:** Select a coastal district; crop and rebase coordinates; preserve useful object separation; improve water and lighting; add an adjoining airfield and physical surfaces.
- **Preview:** [Official representative render](https://www.landsd.gov.hk/images/mapping/3d-mapping/3D_visualisation_map_image.jpg), from the [Lands Department 3D mapping page](https://www.landsd.gov.hk/en/survey-mapping/mapping/3d-mapping.html). The CSDI coverage-grid thumbnail is not a beauty render.

<a id="japan-scenes"></a>

## 10. Japanese environments and Japanese-style alternatives

<a id="a06"></a>

### A06 — Shuri Castle Park / OUR Shurijo, Okinawa

- **Round:** 3. **Creator:** OUR Shurijo: Shuri Castle Digital Reconstruction. **Decision:** OPEN; high priority.
- **Exact model:** [Shuri Castle, 24c89b357c61468ebc17c593e11c4e92](https://sketchfab.com/3d-models/shuri-castle-24c89b357c61468ebc17c593e11c4e92).
- **Project and provenance:** [OUR Shurijo](https://www.our-shurijo.org/), [creator's account of the reconstruction](https://sketchfab.com/blogs/community/our-shurijo-rebuilding-shurijo-castle-with-memories/).
- **License:** CC Attribution; downloadable. Record the exact version from the archive/license link at intake rather than silently replacing the published badge with another version.
- **Published scale:** Approximately 4.7 million triangles and 3.1 million vertices. The park reconstruction was published in December 2020.
- **Included:** A large castle-park reconstruction assembled from contributed photography. It is distinct from the separately published main hall and earlier lower-detail versions.
- **Use/integration:** Create a scenic flight site around the castle, add an outer terrain treatment and launch field, inspect all elevations and scan edges, and define obstacle/contact geometry.
- **Limit:** Exact original archive format and size were not inspected. Search results sometimes show a photograph or a different hall model; use the exact interactive model above to judge this download.

<a id="a07"></a>

### A07 — Kyoto PLATEAU: Pontochō, Gion Shinbashi, and the Kamo River

- **Round:** 3. **Publisher:** MLIT / Kyoto local-government data. **Decision:** OPEN under applicable PLATEAU terms; conversion required.
- **Datasets:** [2023 source used in the demonstration](https://www.geospatial.jp/ckan/dataset/plateau-26100-kyoto-shi-2023), [2025 edition](https://www.geospatial.jp/ckan/dataset/plateau-26100-kyoto-shi-2025).
- **Primary evidence:** [Official Blender walkthrough](https://www.mlit.go.jp/plateau/learning/tpc32-1/), [district-specific use case](https://www.mlit.go.jp/plateau/use-case/uc23-23/).
- **Included:** Detailed selected districts, including buildings, roads, urban equipment, and vegetation. The walkthrough uses Pontochō mesh 52354601, 8192-square textures, and existing fence, sign, and lantern geometry.
- **License:** The [PLATEAU site policy](https://www.mlit.go.jp/plateau/site-policy/) covers its G-spatial open datasets and expressly permits covered content to be used under CC BY 4.0. Preserve attribution, modifications, and dataset-specific notices.
- **Use/integration:** Convert a selected riverfront area through the official SDK route, rebase to a local origin, dress water/lighting, and add a launch area. Highest detail is selective, not uniform across Kyoto.
- **Preview qualification:** The tutorial's final cinematic images add paid Tokyo Back Alleys, Botaniq, and Textures.com content. Source geometry examples are [terrace/fences](https://www.mlit.go.jp/plateau/uploads/2025/03/cp032-016.png) and [signs/lanterns](https://www.mlit.go.jp/plateau/uploads/2025/03/cp032-017.png). Those images are more faithful evidence of what is included before enrichment.

<a id="a08"></a>

### A08 — Yokohama PLATEAU: Minato Mirai waterfront

- **Round:** 3. **Decision:** OPEN under applicable PLATEAU terms; city-source conversion required.
- **Sources:** [2024 dataset](https://www.geospatial.jp/ckan/dataset/plateau-14100-yokohama-shi-2024), [official Minato Mirai demonstration](https://www.mlit.go.jp/plateau/use-case/uc23-17-2/), [institutional metadata record](https://cir.nii.ac.jp/crid/1690585095053506432).
- **Included:** A modern harbor district with substantial buildings and urban infrastructure. Published metadata lists building, road, plaza, bridge, vegetation, urban-furniture, and terrain data, with detail levels varying by object and area.
- **Formats:** CityGML and 3D Tiles/MVT. The official use case demonstrates assembly in Unity.
- **License:** Applicable [PLATEAU terms](https://www.mlit.go.jp/plateau/site-policy/), including attribution and modification disclosure.
- **Use/integration:** A modern waterfront flight map. Select an interesting district, convert geometry, rebase, add coherent materials/water/lighting, and create a separate launch area.
- **Limit:** Do not interpret the highest listed LOD as uniform citywide photorealism. The [official model preview](https://www.mlit.go.jp/plateau/uploads/2023/07/uc23-17-02_3dmap_yokohama-scaled.jpg) is from an earlier demonstration rather than an inspected 2024 archive.

<a id="a09"></a>

### A09 — Tokyo PLATEAU: Takeshiba waterfront sample

- **Round:** 3. **Decision:** OPEN under applicable PLATEAU terms; substantial conversion project.
- **Sources:** [Official dataset](https://www.geospatial.jp/ckan/dataset/plateau-tokyo-takeshiba-2023), [publisher metadata mirrored in the Japanese data-catalog search](https://search.ckan.jp/datasets/www.geospatial.jp__ckan__dataset:plateau-tokyo-takeshiba-2023), [official demonstration](https://www.mlit.go.jp/plateau/use-case/uc20-028/).
- **Included:** A comprehensive sample with buildings, roads, pedestrian routes, plazas, railways, vegetation, water, terrain, bridges, tunnels, and underground structures. Selected BIM-derived building parts include interior detail.
- **Formats/size:** The reviewed metadata listed approximately 24 GB of CityGML data and 1.6 GB of 3D Tiles/MVT. These are alternative packages, not runtime memory estimates. Textures are included in the source distribution.
- **License:** Applicable [PLATEAU policy](https://www.mlit.go.jp/plateau/site-policy/); retain the archive's notices.
- **Use/integration:** Crop a compact waterfront area, convert through the SDK, rebase coordinates, select useful layers, rebuild materials/water/lighting, and define flight ground/obstacles.
- **Limit:** High semantic LOD does not guarantee cinematic surfaces or foliage. This is assembled city data, not a ready Godot level. Later metadata updates do not change the source's 2023-area designation into a new capture date.

<a id="a10"></a>

### A10 — Nijō Castle: Ninomaru Garden photogrammetry

- **Round:** 3, additional investigated lead. **Publisher:** Kyoto City. **Decision:** OPEN; lower readiness.
- **Sources:** [Official dataset](https://data.city.kyoto.lg.jp/dataset/00346/), [placement plan](https://data.city.kyoto.lg.jp/resource/?id=12147), [example geometry archive](https://data.city.kyoto.lg.jp/resource/?id=12148).
- **License:** CC BY 4.0.
- **Included/formats:** A measured garden site distributed in OBJ tiles. The listing contains 41 resources comprising the placement plan and tile archives.
- **Use/integration:** A specific historic garden setting or focal area. Assemble the tiles, inspect textures, restore water artistically, and build a larger surrounding map if required.
- **Limit:** Surveying took place with the pond drained. Vegetation quality and texture coverage inside the archives were not inspected. Do not present this as a finished lush real-time garden. The catalog's generic resource icon is not a scene preview.

<a id="a11"></a>

### A11 — Mount Azuma-Kofuji, Japan

- **Round:** 3, additional investigated lead. **Creator:** Fujihiko Matsumoto. **Decision:** OPEN; lower visual-detail priority.
- **Source:** [Original model](https://sketchfab.com/3d-models/mount-azuma-kofujijapan-59455b04c08f4e4ba7731ad09daf321a).
- **License:** CC Attribution; downloadable.
- **Published detail:** Approximately 29.1k triangles, reconstructed from 1,312 photographs; the crater is described as approximately 450 m across.
- **Use/integration:** A volcanic landmark for scenic flying. Extend the surroundings, add sky and peripheral terrain, and create a separate airstrip.
- **Limit:** This published mesh is relatively decimated. It is useful for geographic character, but it ranks below the detailed scene candidates for the current visual-quality brief.

<a id="a12"></a>

### A12 — Futatsugoya Tunnel: abandoned road, Japan

- **Round:** 3, additional investigated lead. **Creator:** Fujihiko Matsumoto. **Decision:** OPEN; site fragment.
- **Source:** [Original model](https://sketchfab.com/3d-models/futatsugoya-tunnel-abandoned-road-japan-4749ba1722774d3eb101199d51bd39b8).
- **License:** CC Attribution; downloadable.
- **Published detail:** Approximately 392.6k triangles and 331.3k vertices; photogrammetry from 1,916 images.
- **Use/integration:** An atmospheric historic road/tunnel location to embed in a larger woodland map. Inspect the interior, opening continuity, and underside before designing an FPV route; author matching obstacle proxies.
- **Limit:** A site fragment, not a complete free-flight world. Flight clearance has not been measured.

<a id="a13"></a>

### A13 — Stylized Little Japanese Town Street

- **Round:** 3, additional investigated lead. **Creator:** Michał Solarek. **Decision:** OPEN; compact artistic alternative.
- **Source:** [Original model](https://sketchfab.com/3d-models/stylized-little-japanese-town-street-200fc33b8a2b4da98e71590feeb255a8), [Sketchfab's staff-pick presentation](https://www.youtube.com/watch?v=zmY4qVyY6G4).
- **License:** CC Attribution; downloadable.
- **Published detail:** Approximately 234.7k triangles and 155.5k vertices.
- **Included:** A colorful Japanese-style street diorama with a river/bridge and shopfront setting.
- **Use/integration:** A stylized close-flight scene that could be extended into a small town map. Preserve its consistent art direction when adding surrounding terrain and props.
- **Limit:** This is a Japanese-themed scene by a Polish artist; do not describe it as Japanese-authored or as a full city. A runway needs an expanded setting.

<a id="a14"></a>

### A14 — Shibuya aerial reconstruction: 750 × 750 m

- **Round:** 3. **Rights holder/publisher:** PASCO / 3D City Experience Lab. **Decision:** CONDITIONAL; conflicting advertised and additional terms.
- **Sources:** [Download page](https://3dcel.com/opendata/), [terms](https://3dcel.com/terms/), [interactive visualization](https://3dcel.com/study/case01/visualize/).
- **Source package:** [Large ZIP](https://3dcel.com/download/study01/SizeL.zip); OBJ + MTL + JPG. The page lists 539 MB large, 42 MB medium, and 3 MB small versions.
- **Coverage:** A 750 m square from October 2014 aerial photography. The stated 7 cm figure is source ground resolution, not a verified mesh-accuracy guarantee. The web visualizer covers a larger 15.625 km² area than this download.
- **License issue:** CC BY 4.0 is advertised, while the site's terms add restrictions on certain military, political/religious, offensive, violent, and city-image uses. Do not label the package plain unrestricted CC BY. Clarify the intended public modified-source distribution before intake.
- **Integration:** Rebase the textured mesh, patch boundaries, inspect ground levels, create physical surfaces, and add a launch area. It is attractive for an urban flight experiment once terms are resolved.

<a id="production-scenes"></a>

## 11. Additional artistic and production scenes

<a id="p01"></a>

### P01 — Hidden Alley, Poly Haven

- **Round:** 3. **Creator/project:** James Ray / Poly Haven community project. **Decision:** OPEN; high priority for close flight.
- **Sources:** [Official gallery](https://blog.polyhaven.com/hidden-alley/), [creator's Blender Artists post](https://blenderartists.org/t/hidden-alley-poly-haven-community-project/1495180), [full Blender scene ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/hidden_alley.zip).
- **License:** The creator explicitly identifies the complete scene and all its assets as CC0. Editable-source redistribution is permitted under that grant.
- **Included:** A fully dressed enclosed alley, with brick buildings, fire escapes, pipes, AC units, bins, shutters, debris, and vegetation.
- **Use/integration:** A compact FPV map or detailed core for an expanded urban map. Open the Blender source, verify texture paths and instances, export the required scene, recreate lighting/materials, and add obstacle proxies.
- **Limit:** Compact environment; no conventional airplane runway fits the verified footprint without extension. Exact Godot material equivalence has not been tested.
- **Actual preview:** [Official scene render](https://blog.polyhaven.com/wp-content/uploads/2023/03/PH_HiddenAlley_001-780x439.png).

<a id="p02"></a>

### P02 — DOGWALK winter environment

- **Round:** 3. **Creator:** Blender Studio / Blender Foundation. **Decision:** OPEN; high priority for a native Godot starting point.
- **Sources:** [Official project](https://studio.blender.org/projects/dogwalk/), [official Steam description and license](https://store.steampowered.com/app/3775050), [public source mirror](https://github.com/nikitalita/DOGWALK), [supplied license](https://github.com/nikitalita/DOGWALK/blob/main/LISCENCE.md).
- **Included:** A paper-craft winter forest world with camping grounds, woodland paths, creeks, and a frozen pond. The mirror contains Godot scenes, glTF art/animations, and texture files; original Blender masters are omitted.
- **License:** Art/source bundle CC BY 4.0; scripts MIT according to the official publisher. Preserve Blender Foundation attribution. Logos, trademarks, and clearly external material are excluded from the CC grant.
- **Acquisition:** The GitHub repository is an unofficial openly licensed redistribution. The official full production bundle is a separate Blender Studio subscription offering; do not conflate it with the free mirror.
- **Integration:** Use a copy of the environment, remove unrelated game behaviors, resolve Godot-version and renderer differences, preserve its visual style, and add a field adapter, runway/contact surfaces, and flight cameras.
- **Limit:** Native Godot format lowers conversion work; it does not make the map automatically compatible with OpenRC's field and flight contracts.

<a id="p03"></a>

### P03 — PartyTug 6:00AM

- **Round:** 3. **Creator:** Ian Hubert. **Decision:** OPEN-SA; cinematic scene.
- **Sources:** [Official Blender 2.83 source archive](https://download.blender.org/archive/gallery/blender-splash-screens/blender-2-83-lts/), [license listing](https://www.blender.org/download/demo-files/), [official preview](https://www.blender.org/wp-content/uploads/2020/06/Blender-2.83-splash.jpg).
- **License/format:** CC BY-SA 3.0; editable Blender source, listed at approximately 44.3 MB.
- **Use/integration:** An industrial harbor/tug setting. Evaluate the surroundings from arbitrary flight viewpoints, convert materials and water, and consider an added landing platform or adjacent airstrip. Preserve attribution and share-alike treatment of adapted artwork.
- **Limit:** It is a cinematic composition; unseen-side completeness is unverified.

<a id="p04"></a>

### P04 — Charge factory production scene

- **Round:** 3. **Creator:** Blender Studio. **Decision:** OPEN; industrial/FPV candidate.
- **Sources:** [Official source ZIP](https://download.blender.org/demo/splash/blender-3.4-splash.zip), [license listing](https://www.blender.org/download/demo-files/), [official preview](https://www.blender.org/wp-content/uploads/2022/11/splash_34.jpg).
- **License/format:** CC BY as listed; inspect the archive for the precise version. Blender source, listed at 1.4 GB.
- **Use/integration:** A detailed factory composition with machinery and elevated structures. Convert the selected geometry/materials, recreate lighting, and build an indoor or industrial flight route.
- **Limit:** This specific splash package is not evidence that every environment from the full film is included. Conventional runway use needs substantial spatial extension.

<a id="p05"></a>

### P05 — OVERGROWN Blender 5.3 splash production file

- **Round:** 3, additional investigated lead. **Creator:** Blender Studio. **Decision:** OPEN; exploratory artistic source, lower readiness as a flight map.
- **Sources:** [Official scene study and download](https://studio.blender.org/blog/blender-5-3-splash-screen-study/), [official release page](https://www.blender.org/press/blender-5-3-release/).
- **License/format:** CC BY; editable .blend. The article reports 321.4 MB, while the gallery reports approximately 337 MB; avoid treating the unit/rounding difference as separate scenes.
- **Included:** A simplified production composition from the trailer, with painterly environment shading, stylized shadow setups, character fur, and compositing.
- **Use/integration:** Explore the artistic direction or reuse appropriate licensed scene elements. Recreate the material/look in Godot where needed.
- **Limit:** The download was not inspected to establish an extensive flyable landscape or complete 360-degree environment. Shader and compositor effects are not automatically portable.

<a id="lower-fit"></a>

## 12. Open alternatives with lower visual or scene-completeness fit

<a id="l01"></a>

### L01 — Ancient Chinese courtyard Park — noyou

- **Source and download:** [Ancient Chinese courtyard Park](https://sketchfab.com/3d-models/ancient-chinese-courtyard-park-55d8371278844dbbbe43e1f867b5fcde).
- **Rights and size:** CC BY 4.0; downloadable; **268,562 triangles**, 24 materials, 24 textures.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/55d8371278844dbbbe43e1f867b5fcde/thumbnails/7feeaae835714eeeb55fa1e26b4b9417/bcff29b08f73459c8ace727f6f12b86b.jpeg), visually inspected.
- **Observed fit:** A substantial connected architectural layout with courtyards, pavilions, walls, covered paths, and rockeries. Much of the ground is bare gray rather than a finished lush garden.
- **Decision:** A usable architectural base, not a finished high-end park. Landscaping, water, materials, surrounding terrain, and the runway would be meaningful additional work. The downgrade is about visual completion, not redistribution rights.

<a id="l02"></a>

### L02 — Astral Garden · 星环花园 — tubban1 / Motion Lab

- **Source and files:** [Official repository](https://github.com/tubban1/astral-garden-blender), including `.blend`, `.glb`, Python scene-generation source, a ZIP, and a final render.
- **Rights:** [Assets: CC BY 4.0](https://github.com/tubban1/astral-garden-blender/blob/main/LICENSE-ASSETS.txt); [code: MIT](https://github.com/tubban1/astral-garden-blender/blob/main/LICENSE-CODE.txt). Preserve both scopes when redistributing.
- **Preview:** [Official rendered PNG](https://raw.githubusercontent.com/tubban1/astral-garden-blender/main/astral-garden-final.png), visually inspected.
- **Observed fit:** A small stylized floating garden with a pink tree, decorative rings, waterfall, and lanterns. It is a compact diorama rather than a detailed outdoor world; a large object count should not be mistaken for environmental scale or visual realism.
- **Decision:** Good editable art and procedural-source reference, lower priority for this project. Native Blender effects and the rendered appearance may need rebuilding in Godot; the GLB should be assessed separately from the render.

<a id="l03"></a>

### L03 — Chinese Temple — Thomas.Osterhammel

- **Source and download:** [Chinese Temple](https://sketchfab.com/3d-models/chinese-temple-01c6a525a8144693b1eb2446f761051c).
- **Rights and size:** CC BY 4.0; downloadable; **352,006 triangles**.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/01c6a525a8144693b1eb2446f761051c/thumbnails/78931eaf707244d792fd1bbfbf71145d/dbba20f3d6254029a8710176c40ba338.jpeg), visually inspected.
- **Observed fit:** Primarily a single two-tier temple building with guardian lions, rather than a complete landscape.
- **Decision:** A useful landmark to place into another environment. Terrain, vegetation, broad scenery, and a runway remain separate work. Its open license solves reuse; it does not solve the request for an almost finished world.

<a id="l04"></a>

### L04 — Chinese Garden — scottdeng

- **Source and download:** [Chinese Garden](https://sketchfab.com/3d-models/chinese-garden-695e78a7ccc945acbda9f9f20ef7dba3).
- **Rights and size:** CC BY 4.0; downloadable; **10,726 triangles**.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/695e78a7ccc945acbda9f9f20ef7dba3/thumbnails/3f33021333d0415d88179dc7a1997ed1/16438599b3e34dff97644793526bec59.jpeg), visually inspected.
- **Observed fit:** A small, simple walled courtyard with a pond, covered walkway, buildings, and flat lawn.
- **Decision:** Technically convenient for a quick prototype but below the requested visual ambition. It would need substantial art development and surrounding terrain to become a detailed flight scene.

<a id="l05"></a>

### L05 — Jiaoshan Dinghui Temple — Metazeon

- **Source and download:** [Jiaoshan Dinghui Temple](https://sketchfab.com/3d-models/jiaoshan-dinghui-temple-76b17714145141d4823b2e63eb2a5e80).
- **Rights and size:** CC BY 4.0; downloadable; **951,840 triangles**. The creator lists DJI Mavic 3 and RealityCapture.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/76b17714145141d4823b2e63eb2a5e80/thumbnails/f6ab1f136ede4d529f168ab164b6bf59/28cbc7599d094cd79d5d8272203ae08f.jpeg), visually inspected.
- **Observed fit:** A tall pagoda, small walled entrance/courtyard area, and rough surrounding vegetation. The published title should not be read as proof of a complete broad temple landscape.
- **Decision:** A strong scanned landmark, but a weaker complete-world candidate. Terrain extension and a runway would dominate integration work more than importing the landmark itself.

<a id="l06"></a>

### L06 — Forbidden city model — Naffis Tang

- **Source and download:** [Forbidden city model — 故宫模型](https://sketchfab.com/3d-models/forbidden-city-model-5d300689fcae47ed980b38f680f59e02).
- **Rights and size:** Official API CC BY 4.0; downloadable; **167,309 triangles**.
- **Published qualification:** The creator calls it a simple model of the Forbidden City. No imported-scene or visual-quality validation was completed for this lead.
- **Decision:** Retain as an architectural layout source or lower-priority experiment, not as a verified high-end replacement for the stronger scanned sites. Preserve the creator credit and inspect texture quality, completeness, scale, and geometry before choosing it.

<a id="l07"></a>

### L07 — China Street — Pasha

- **Source and download:** [China Street](https://sketchfab.com/3d-models/china-street-d5e673e13b774deba137bd2e99af8e65).
- **Rights and size:** Official API CC BY 4.0; downloadable; **12,820 triangles**.
- **Published qualification:** The creator describes a low-poly street made with SketchUp and Photoshop textures. The listing's game-ready and texture-quality claims have not been independently tested.
- **Decision:** Retain as a compact street experiment, below the detailed whole-environment brief. Verify the visible facade treatment, back sides, scale, and available flying space before investing in an import.

<a id="l08"></a>

### L08 — Imperial China Palace and Garden — 3DAssets.dev

- **Source:** [Official pack page](https://3dassets.dev/packs/imperial-china-palace-and-garden); [direct arranged starter scene](https://cdn.3dassets.dev/assets/36222/v1/model.glb); [model manifest](https://3dassets.dev/api/v1/packs/imperial-china-palace-and-garden).
- **Rights:** Explicit CC0 1.0. The page permits modification and redistribution.
- **Published content:** **63 GLB models**, **255,434 triangles** across the pack; 6.2 MB combined individual files and a 2.7 MB arranged starter scene. Modular palace, garden, bridge, pond, and props; the provider labels all files as AI-assisted/generated using an AI tool.
- **Decision:** A concrete open-download alternative with an already arranged scene, but stylized rather than photorealistic. The preview was not visually validated in this research. Water and foliage are largely static geometry; collisions, navigation, and gameplay are left to the integrating project. Do not rank it alongside photogrammetric scenery solely on asset count.

<a id="restricted-leads"></a>

## 13. Restricted, paid, conflicting, or unavailable leads

<a id="r01"></a>

### R01 — JadeRealms Creek Village V5

- **Source:** [Official Creek Village release](https://3dmodelhub.io/kits/creek-village/).
- **Availability:** Free download without sign-in or payment; editable Blender source, GLB, and ZIP. The creator describes roughly **110 × 100 m**, animated water/waterwheel, and a short source animation.
- **Published license:** **JadeRealms-Commercial-1.0**, allowing use in finished commercial work but prohibiting redistribution/repackaging of raw or source assets. Check the package's `MODEL_LICENSE.txt` and `PROVENANCE/` for component exceptions.
- **Decision:** Visually promising for a private experiment, **not cleared for placing the whole source scene in a public repository**. A separate art-license notice cannot overcome that prohibition. Permission would need to come from the relevant rightsholder.
- **Integration limits:** The creator does not claim Godot import, collision, navigation, or FPS validation. Blender procedural materials, lighting, and animations may not survive a GLB conversion with the same appearance.

<a id="r02"></a>

### R02 — JadeRealms Meteor Ancient Town · Riverside Tea Street

- **Source:** [Official Meteor Ancient Town release](https://3dmodelhub.io/kits/meteor-ancient-town/).
- **Availability:** Free Blender/GLB download; a published **835.9 MB ZIP**, nine models and 41 scene instances. The arranged scene includes a canal, stone bridge, and tea-house street with source files and textures.
- **Published license:** **JadeRealms-Commercial-1.0**. Finished-work use is allowed; redistribution of the complete raw/source pack is restricted. Individually identified CC0 components keep their own rights, which does not turn the whole assembled pack into CC0.
- **Decision:** Conditional on explicit source-redistribution permission for public-repository use. Keep separate from the provider's explicitly open collections.
- **Integration limits:** Treat existing desktop/GLB checks as limited evidence, not Godot performance or collision certification. Water, materials, animation, LODs, and a flight landing area need review.

#### JadeRealms license sources and scope

[Official license explanation](https://3dmodelhub.io/license/) and [usage guide](https://3dmodelhub.io/guide/) distinguish the restricted default packs from specifically marked open components and collections. The guide addresses source/public-repository redistribution. The site's separate **Scenario collection with CC BY 4.0** and its identified **CC0 collections/components** require item-level assessment; rejecting Creek Village and Meteor Ancient Town does not mean every asset on the site has the same restriction. The [scene index](https://3dmodelhub.io/kits/) is a useful discovery source, not a substitute for each pack's license.

<a id="r03"></a>

### R03 — Taiwan Fu Chenghuang Temple — TDAL / Taiwan Creative Content Agency

- **Source:** [TDAL model T202111030016](https://www.tdal.tw/tw/3DModels/model/T202111030016).
- **Published offer:** **NT$3,000**; **12,733,809 faces**, 6,945,805 vertices; FBX about 343.87 MB plus JPG/PNG textures about 4,823.71 MB. The item displays a commercial-use **CC BY** badge.
- **License problem:** The badge requires clarification against the site's paid-model terms. The [license agreement](https://www.tdal.tw/tw/webcontent/license_agreement), §III.1–4, generally forbids model-file distribution, keeps restrictions after editing, and requires measures against extracting models from products. §II allows separately indicated conditions to apply. The [uploading agreement](https://tdal.tw/webcontent/Uploading_Agreement) distinguishes free Creative Commons releases from paid licensing.
- **Decision:** **Paid and unresolved for raw repository redistribution.** Do not present it as a verified free open asset or automatically dismiss a potentially controlling CC license. Ask the provider which exact grant applies to this specific paid item before purchasing for the repository.
- **Integration:** Potentially excellent architectural detail; large texture volume, conversion, collision, and surrounding flight terrain need work.

<a id="r04"></a>

### R04 — Aigei ancient forest temple — custom CCE0 label

- **Source:** [古风古寺森林场景 / model A148045503](https://www.aigei.com/item/gu_feng_gu_si_s.html), creator 湛蓝月光_2.
- **Published offer:** A Blender 4.0 scene, approximately 174 MB; the automated report lists approximately 6.83 million triangles, 6.43 million vertices, and 69 textures.
- **License problem:** The listing uses **CCE0**, not Creative Commons **CC0**. It advertises commercial use and editing, but no reliable raw-repository redistribution grant was established. Aigei's [license comparison](https://www.aigei.com/about/license) treats CCE0 and CC0 separately; [user terms](https://www.aigei.com/about/register), §4.3.3, restrict redistribution.
- **Decision:** Not cleared for public source inclusion without an explicit applicable permission or exception. Do not silently rewrite CCE0 as CC0. The separate rainy-garden listing below contains an explicit no-source-distribution statement; that text must not be incorrectly attributed to this forest-temple item.

<a id="r05"></a>

### R05 — Aigei Jiangnan rainy garden scene — explicit source restriction

- **Source:** [古风江南雨景园林场景 / model A147547833](https://www.aigei.com/item/gu_feng_jiang_n_25.html). Its full description is also visible in the [Chinese ancient-architecture category](https://www.aigei.com/3d/model/gu_jian_9/).
- **Published offer:** A Blender 4.0 project with PBR textures, covered bridge, pines, rocks, water, rain particles, fog, and a preset camera.
- **License problem:** The description allows commercial use and modification but explicitly forbids secondary resale or distribution of source files.
- **Decision:** Potentially appealing for a private render or permitted finished-product use; **unsuitable for raw public-repository inclusion without additional permission**. It also relies on Blender effects that would need rebuilding in Godot. The visually attractive render does not establish that the effect stack transfers through glTF.

<a id="r06"></a>

### R06 — CGmodel Wuzhen aerial old town

- **Source:** [古镇—乌镇鸟瞰 / model 107832](https://www.cgmodel.com/model/107832.html).
- **Published offer:** A complete old-town aerial scene in **3ds Max 2012 `.max`**, with materials. It is a commercial/exclusive listing; no free open redistribution grant was verified.
- **License problem:** The listing's rights notice restricts publishing, transmitting, copying, renting, resale, and other uses without the required written permission or agreement. The site's [model authorization agreement](https://static.cgmodel.com/ModelSample/authorization/CGmodel_Model_authorization_agreement_20231117.pdf), clause 4.1, also restricts redistribution/sharing.
- **Decision:** Useful as an example of the kind of complete town sought, but not an approved repository asset. Even if purchased, source redistribution would need a suitable separate grant. A licensed 3ds Max conversion path and material reconstruction would be additional practical requirements.

<a id="r07"></a>

### R07 — “[CC0]Mogao Caves-莫高窟” — title and actual license disagree

- **Source:** [Model by s / s10255129](https://sketchfab.com/3d-models/cc0mogao-caves-f4f3e524da5c440bb9c228de724192bc); [official model metadata](https://api.sketchfab.com/v3/models/f4f3e524da5c440bb9c228de724192bc).
- **Published content:** Downloadable; **2,247,064 triangles**. The description presents a pagoda inspired by Mogao, not a full caves landscape.
- **License problem:** Despite “CC0” in the title, the current API license is **Free Standard** (`free-st`), pointing to the [Sketchfab license agreement](https://sketchfab.com/licenses). Standard-license restrictions prevent treating raw downloadable files as openly redistributable assets.
- **Decision:** **Not cleared for the public repository.** Obtain a clear applicable CC0 grant from the rightsholder or use a consistently licensed alternative. This is a license mismatch finding, not an accusation that the upload is a game rip or infringement.
- **Preview:** [Official thumbnail](https://media.sketchfab.com/models/f4f3e524da5c440bb9c228de724192bc/thumbnails/155904cdb30f4e56b13cb603028700e9/2c86eb30116745568a8b286151d0294b.jpeg).

<a id="r08"></a>

### R08 — Chinese heritage scenes on GitHub — public source, no verified reuse grant

- **Source:** [qiyuechen0929/blender-heritage-scenes](https://github.com/qiyuechen0929/blender-heritage-scenes).
- **Published content:** Procedural scenes for Beijing's Temple of Heaven and Foshan Ancestral Temple, with Blender files, generation scripts, renders, and video.
- **License finding:** The inspected repository material did not establish an applicable license for redistribution/modification of the scene and code. A public repository and visible download links are not themselves an open reuse grant.
- **Decision:** Retain as a permission-dependent lead. Confirm the exact asset and code license with the author before adding files to OpenRCsimulator. These are stylized architectural scenes rather than validated high-end broad flight environments.

<a id="r09"></a>

### R09 — Yingxian Pagoda on GitHub — source available, license unverified

- **Source:** [huangbai-AI/yingxian-pagoda](https://github.com/huangbai-AI/yingxian-pagoda), with [releases](https://github.com/huangbai-AI/yingxian-pagoda/releases).
- **Published content:** An editable Blender pagoda model, scripts, and web viewing assets.
- **License finding:** A license for redistributing the complete model and project was not verified. Any CC0 status of incorporated Poly Haven textures does not by itself license the model's geometry or project code.
- **Decision:** Permission-dependent architectural lead. It is also a landmark rather than a full outdoor world. Obtain a clear author license, then assess structure, materials, scale, and terrain integration.

<a id="r10"></a>

### R10 — Chinese Temple Courtyard Scene — riftfoundry

- **Source:** [Official itch.io listing](https://riftfoundry.itch.io/chinese-temple-courtyard-scene).
- **Published offer:** **US$19.99**, 780 MB ZIP; approximately **598,000 triangles**, 40 GLB files including a complete courtyard scene. The creator offers Blender source on request and labels the work AI-assisted.
- **License finding:** No open raw-source redistribution grant was established from the listing. A paid download and editable source availability would not by themselves grant repository distribution rights.
- **Decision:** A relevant paid permission-dependent alternative, not a free cleared candidate. Verify redistribution rights before purchase for this purpose. Godot material appearance, layout, collisions, and surrounding flying space remain untested.

<a id="r11"></a>

### R11 — Chinese Temple and Garden Vol. 1 — Wenjin Studio

- **Source:** [Fab listing](https://www.fab.com/listings/ed0652a1-a633-497f-8d3a-ed1ea9b62abb).
- **Published offer:** 22 temple/garden props with three LODs each, PBR materials, GLB and FBX; the listing identifies AI-generated content.
- **License problem:** Its description explicitly permits commercial use and modification while prohibiting redistribution of raw files.
- **Decision:** Exclude from the open asset repository unless the creator grants suitable additional rights. It is also a dressing kit, not the complete outdoor environment requested.

<a id="r12"></a>

### R12 — Fagradalsfjall Volcano Photogrammetry March 21 — Spaceport3D

- **Source:** [Separate Spaceport3D model](https://sketchfab.com/3d-models/fagradalsfjall-volcano-photogrammetry-march-21-a64cc6fc4e7c44dcaaa0af94f3758963).
- **Availability finding:** The inspected listing was not downloadable and no applicable Creative Commons reuse grant was established. The creator describes using JourneyIceland drone footage with permission.
- **Decision:** A visual reference, not an obtainable open-source asset. Keep it distinct from Náttúrufræðistofnun's downloadable dated scans above. Permission to create the displayed model is not evidence that viewers may redistribute it.

<a id="r13"></a>

### R13 — Chinese Garden HDRI — BlendCab / Poly Haven

- **Source:** [BlendCab Chinese Garden](https://blendcab.com/library/a/polyhaven-chinese-garden), credited to Andreas Mischok / Poly Haven.
- **Rights and files:** CC0; EXR and HDR downloads up to 18K.
- **Decision:** Useful as lighting or a distant background, but it is a panoramic image, not editable three-dimensional terrain or architecture. It cannot supply parallax, collision, or a place to add a physical runway. Do not count it as a finished 3D garden environment.



### Scan and source-selection notes

These are engineering assessments, not claims that the sources ship ready Godot flight levels:

1. **Keep native source and runtime files separate.** Preserve the original archive, its license, source URL, creator identity, and component credits. Export a working GLB/glTF version and record modifications. A source manifest should distinguish a creator-authored scene from a reskin or assembled third-party kit.
2. **Choose the runway location before polishing.** A photogrammetric road or empty courtyard may be sloped, too narrow, or visually flat but geometrically uneven. Measure scale and slope, add a deliberate runway mesh with a smooth collision surface, and blend the surrounding terrain.
3. **Extend finite scans deliberately.** Most scans have a visible perimeter. Add lower-detail surrounding terrain or water, then choose horizons, fog, and flight bounds appropriate to the intended camera and altitude. A close landmark scan is not automatically a large traversable landscape.
4. **Treat high polygon count and runtime cost separately.** High detail is acceptable for experimentation, but texture volume, object count, material count, transparency, and collision complexity can dominate. First obtain a visually correct import, then profile representative flights and simplify the expensive parts.
5. **Do not assume baked scan imagery relights cleanly.** Geometry is editable, but photographed shadows, water, vegetation, and surface color may be fused into textures or a single mesh. Authored Blender effects may require replacement shaders and particles in Godot.
6. **Do not confuse licensing categories.** Free download, commercial use, royalty-free use, public GitHub hosting, and permission to alter an asset are separate from permission to redistribute the editable asset. Separate repository art licensing can preserve CC BY terms; it cannot override a no-source-distribution clause.

No verified game-rip listing is included here. The Mogao entry is documented because its exact current source and license mismatch were verified; the evidence does not establish that it is ripped from a game. No broad claim that Chinese asset communities permit or prohibit redistribution is made: the decision is per model and applicable license.

<a id="additional-leads"></a>

## 14. Additional forum, marketplace, and heritage leads

<a id="x01"></a>

### X01 — Graffiti Stairs: Marseille Style Street Scene

- **Round:** 3. **Decision:** CONDITIONAL; permission needed for raw-source redistribution.
- **Primary source:** [Creator's Blender Artists post](https://blenderartists.org/t/free-graffiti-stairs-marseille-style-street-scene-blender-fbx/1655163).
- **Included:** The creator describes a walkaround street setting with six buildings, stairs, a kiosk, and 63 graffiti pieces; Blender and baked FBX editions with 2K/4K textures are offered.
- **License finding:** Free personal/commercial use and a request not to resell the scene do not clearly establish a grant to republish the editable package in our repository. CC0 source textures alone do not settle the assembled scene's rights.
- **Integration if clarified:** Export the complete street, check external textures and graffiti rights within the grant, build physical surfaces/obstacles, and extend for flight.

<a id="x02"></a>

### X02 — Alpine Mountain Lake and Fern Forest

- **Round:** 3. **Decision:** UNRESOLVED for free acquisition and raw redistribution.
- **Primary source:** [Fab listing](https://www.fab.com/listings/f2b10eb5-b46c-4a17-a384-86368ab8157a?lang=en).
- **Included:** The listing describes an assembled 12 km terrain, forest, lake, a 112-model library, and a packed Blender scene.
- **License finding:** CC0 is stated for reused source elements/materials. A free price and an open license for the finished scene were not verified.
- **Visual qualification:** The distant mountain backdrop is described as AI-generated 2.5D imagery. It should not be represented as fully modeled distant mountains suitable for flight around all sides.
- **Integration if acquired:** Inspect source rights, distinguish 3D terrain from background cards, convert materials, and define the usable flight area.

<a id="x03"></a>

### X03 — BOOTH free shrine lead

- **Round:** 3. **Decision:** CONDITIONAL; lower fit.
- **Source:** [BOOTH item 3834207](https://booth.pm/ja/items/3834207).
- **Finding:** The examined listing permits free use, modification, and commercial use, but did not clearly resolve raw-source redistribution. It is a shrine/building lead rather than the requested nearly complete world.
- **Disposition:** Retain for a future permission check or a focused landmark need. It does not displace the stronger complete-site recommendations.

<a id="x04"></a>

### X04 — Taipei religious-building 3D model catalog

- **Round:** 3, additional government-data lead. **Publisher:** Taipei City Department of Civil Affairs. **Decision:** UNRESOLVED for model intake.
- **Source:** [Taipei religious-building 3D model catalog](https://data.gov.tw/dataset/121136).
- **Published offer:** A free catalog describing 3D documentation of religious buildings, with a CSV resource and fields including administrative district, name, building subdivision, and link.
- **License:** The catalog identifies Taiwan’s Open Government Data License, version 1.0. That verified catalog declaration does not by itself establish the contents, formats, dependencies, or separate notices of every linked model download.
- **Disposition/integration:** Preserve as an official discovery source. Recover and inspect an actual downloadable temple package before ranking it as a complete open scene; then establish scale, textures, terrain extent, and a runway route. No model archive from this catalog was inspected for this report.

<a id="x05"></a>

### X05 — Lukang Longshan Temple, Taiwan — Open Heritage 3D

- **Round:** 3, additional heritage-data lead. **Creator:** CyArk and credited project partners. **Decision:** RESTRICTED; lower readiness as a game environment.
- **Sources:** [Official dataset](https://www.openheritage3d.org/project.php?id=tnav-3t41), [persistent DOI](https://doi.org/10.26301/tnav-3t41).
- **Published data:** 14.73 GB of terrestrial LiDAR and 5.78 GB of aerial photogrammetry. The published dataset offers download links through its request workflow. These are survey-source sizes, not a verified ready-to-import textured mesh package.
- **License:** CC BY-NC-SA as linked by the dataset. Preserve the exact version and notices when acquiring the files; noncommercial and share-alike conditions are material.
- **Integration:** Reconstruct or obtain an appropriate mesh, register/texture it, assess completeness, and prepare terrain and flight contact. This is an interesting detailed heritage source, but substantially more work than importing an arranged Blender or glTF world. No download request was submitted.

<a id="x06"></a>

### X06 — Upper Temple of the Jaguars, Chichén Itzá — Open Heritage 3D

- **Round:** 3, additional heritage-data lead, rechecked during consolidation. **Decision:** UNAVAILABLE for present intake; future watchlist.
- **Sources:** [Official dataset catalog](https://www.openheritage3d.org/project.php?id=D61304), [persistent DOI](https://doi.org/10.34946/D61304).
- **Current finding:** The catalog identifies terrestrial/mobile LiDAR and short-range scanning, but marks the project **Upcoming** and spatial data **Coming Soon**. No available package size or download is established.
- **License:** The catalog displays CC BY. The actual released files, exact applicable version, and notices still need confirmation when data becomes available.
- **Disposition/integration:** Retain as a high-interest cultural source rather than a usable download. Future work would include source intake, mesh/material preparation, scene extent, and flight-ground adaptation. No automated monitoring or notification was created.

<a id="integration"></a>

## 15. Integration with the existing OpenRC architecture

This section is an implementation plan grounded in read-only inspection of the current repository. No scene was added, no application code was changed, and no new map was rendered or flight-tested as part of this deliverable.

### Verified project baseline

The reviewed [project configuration](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/project.godot) identifies Godot **4.8** and a fixed **240 Hz** simulation. It retains Compatibility as a development/legacy baseline while exported builds can select other renderer paths. Therefore, a native demo's engine version or renderer must be assessed explicitly when adapting it.

The project already has a landscape architecture. The [landscape guide](https://github.com/bultodepapas/OpenRCsimulator/blob/main/docs/LANDSCAPES.md) describes bundled adapters backed by validated `openrc-field v1` data. New scenes should enter through that structure.

| Existing project file | Role in a new environment |
| --- | --- |
| [app/landscapes/catalog.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/catalog.gd) | Registers bundled adapters; routes scene construction and collision-world requests. |
| [app/landscapes/green_paradise/landscape.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/green_paradise/landscape.gd) | Minimal adapter example, including scene-local lighting metadata. |
| [app/landscapes/club_field/landscape.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/club_field/landscape.gd) | More complete example, including staged construction and obstacle setup. |
| [app/landscapes/green_paradise/field.json](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/green_paradise/field.json) | A valid field-definition example, including quantities and a logical runway. |
| [app/data/field_loader.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/data/field_loader.gd) | Validates and normalizes the supported field schema. |
| [app/render/frames.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/render/frames.gd) | Authoritative conversion between NED simulation coordinates and Godot render coordinates. |
| [app/scenery/collision_setup.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/scenery/collision_setup.gd) | Builds the prepared flight-obstacle inventory from admitted scenery definitions. |
| [app/physics/ground_terrain.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/physics/ground_terrain.gd) | Supplies ground height/slope behavior to the flight-contact system. |
| [app/export_presets.cfg](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/export_presets.cfg) | Controls packaging of field JSON, source notices, and other non-resource files. |

### Recommended per-map layout

The following is a proposed extension of the existing structure, not an already implemented map package or a new runtime schema.

| Proposed path | Contents |
| --- | --- |
| `app/landscapes/<scene_id>/landscape.gd` | Adapter for the new scene. |
| `app/landscapes/<scene_id>/field.json` | Validated field definition with a unique ID. |
| `app/landscapes/<scene_id>/assets/` | Imported meshes, textures, source notices, and provenance. |
| `app/landscapes/<scene_id>/scene.tscn` | Optional wrapper holding imported scene instances and local adjustments. |
| `app/landscapes/<scene_id>/assets/SOURCE.json` | Proposed research/intake sidecar; not a field-loader input. |
| `app/landscapes/<scene_id>/assets/LICENSES.md` | Exact asset/dependency license scope and attribution. |
| `app/landscapes/<scene_id>/README.md` | Import recipe, coordinate convention, supported renderer, runway placement, and known limitations. |

Large untouched authoring packages may be kept in an accompanying asset-source release or suitable large-file storage, while the repository records reproducible provenance and includes the required runtime files. [Git LFS](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-git-large-file-storage) stores large objects through repository pointers and has plan-dependent limits; choose the delivery mechanism for the actual package sizes. A source download link alone is not a reproducible runtime package.

### Pipeline overview

```mermaid
flowchart TD
    A["Licensed source scene"] --> B["Working scene and import recipe"]
    B --> C["Visual meshes and materials"]
    B --> D["Runway, terrain and obstacle definitions"]
    C --> E["OpenRC landscape adapter"]
    D --> E
    E --> F["Catalog, Home and flight verification"]
```

### Step 1 — Acquire and record the exact source

Choose a particular edition or model ID. Save the original project/archive and its supplied notices. Record author, publisher page, source filename, acquisition date, exact license version, dependencies, and a checksum once bytes have actually been downloaded. Keep downloaded source separate from converted output so later edits are traceable.

For Sketchfab, retain the stable model page and UID, not an expiring signed download URL. Its [download documentation](https://sketchfab.com/developers/download-api/downloading-models) explains authentication and temporary archive links. Do not assume that a listing's original format is FBX or OBJ unless its download menu or archive confirms it.

The first intake pass should determine what is genuinely included: full scene versus individual props; linked versus packed textures; external node groups/plugins; foliage instances; procedural geometry; water; lights; and credits for reused scans. This is particularly relevant to composed scenes built from multiple artists' assets.

### Step 2 — Inspect the existing world before changing it

Open the original authoring scene in a compatible application version. Review it from the ground pilot position, a high orbit, both runway approaches, and a close moving camera. The goal is to find missing backfaces, camera-only geometry, billboard backgrounds, untextured undersides, and cut scan boundaries before designing a flight route.

Choose the playable footprint and preserve the distinctive composition. High triangle counts are acceptable for this experiment. Keep the detailed source as the visual reference; do not make broad simplification the first task.

### Step 3 — Establish scale, orientation, and a local origin

Use metres consistently and verify scale with a credible known dimension. A scan's geographic coordinates or a cinematic scene's camera setup are not sufficient scale evidence by themselves.

Godot's [export conventions](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/model_export_considerations.html) use a Y-up render frame. OpenRC's [Frames utility](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/render/frames.gd) maps `(north, east, down)` to `(east, -down, -north)`. Use that conversion when creating field locations and obstacle positions; avoid independent sign conventions in each map.

For PLATEAU and Hong Kong data, retain the source reference system and origin offset in provenance, then place the local flying area near the render origin. [Godot's large-world documentation](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html) explains why floating-point precision decreases with distance. Geographic accuracy can be preserved in metadata without forcing large absolute survey coordinates into every runtime vertex.

### Step 4 — Convert the supplied scene through the appropriate route

| Source type | Recommended route | Work that remains after conversion |
| --- | --- | --- |
| **Blender scene** | Open the documented source version; resolve dependencies; export glTF/GLB or keep a controlled .blend import workflow. | Translate procedural materials, geometry-node results/instances, wind, water, and lighting as necessary. |
| **Sketchfab scan** | Acquire its glTF export or verified original; inspect the textured mesh in Blender/Godot. | Correct scale/origin, repair boundaries, replace water where useful, and author physical ground/obstacles. |
| **Native Godot project** | Open a copy in a compatible engine/plugin configuration; extract the environment and its dependencies. | Remove unrelated game behavior and adapt to OpenRC's builder, field data, renderer, and lighting contracts. |
| **Unreal project** | Use the source project to retain its object arrangement and export reusable geometry/material textures. | Replace engine-specific landscape, foliage, water, Blueprint, and shader behavior. |
| **CityGML / PLATEAU** | Use the [official PLATEAU SDK workflow](https://www.mlit.go.jp/plateau/learning/tpc17-1/) to select areas and export FBX/OBJ/glTF. | Rebase, inspect object grouping and textures, improve the local scene, and build flight surfaces. |
| **PBRT / renderer research scene** | Prefer an available authoring edition; otherwise build a documented converter for geometry, transforms, instances, and textures. | Map renderer-specific materials/lights and verify the converted scene against source previews. |
| **USD scene** | Use a compatible DCC/conversion route and preserve hierarchy/instances where possible. | Convert material networks and large procedural/instanced structures explicitly. |
| **MAX source** | Prefer a publisher-provided FBX/glTF alternative when available. | Do not assume a native Godot importer for .max or that conversion preserves every procedural dependency. |

Godot recommends glTF 2.0 and supports both `.gltf` and `.glb`; its `.blend` import invokes Blender to perform an export. OBJ is more limited than a scene format. These are documented capabilities, not proof that every candidate's shaders will survive conversion. [Godot available formats](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html).

Keep material adjustments in an import-safe wrapper or extracted resources. Avoid manually editing generated import caches. [Advanced Import Settings](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/advanced_import_settings.html) provides per-object choices and material/mesh inspection.

### Step 5 — Add the runway as both visible geometry and physical ground

This is the central adaptation for the requested experiment.

1. Select a location with adequate modeled space and useful pilot sightlines. Extending terrain beside a temple or village may preserve the original scene better than cutting through its main architecture.
2. Grade or patch the ground around the intended runway. A decal or thin plane changes appearance but does not remove raised scan geometry underneath.
3. Create the runway mesh, shoulders, and surrounding transition. Reuse a suitable licensed runway/hangar visual asset if it fits the scene and scale.
4. Express the supported runway and ground regions in validated field data. Keep dimensions and provenance explicit.
5. Align the visible surface with the height/contact representation used by the aircraft. Check both runway ends, edges, wheel placement, and spawn orientation.
6. Add obstacle representations for structures that the aircraft can encounter. Bridge and tunnel openings require matching geometry; an enclosing box would destroy the intended passage.
7. Qualify supported aircraft starts and approaches. Do not advertise a runway start just because a runway mesh is visible.

The current [field loader](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/data/field_loader.gd) validates a bounded schema, including axis-aligned surface rectangles expressed through north/east centres and dimensions. It is not a general mesh-ground or arbitrary polygon/runway-heading schema. For the first adaptation, orient the whole selected scene to the supported field convention where practical. Curved, sloped, elevated, or arbitrarily oriented physical runways require a deliberate extension of the relevant contract.

The reviewed [ground terrain implementation](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/physics/ground_terrain.gd) supplies analytic microrelief and lake-related ground behavior. It does not automatically sample any newly imported landscape mesh. A mountainous scan therefore needs a matching admitted terrain/contact representation before it can be treated as physically complete. An initial experiment can restrict its qualified landing area to a properly represented runway, but must not silently claim that all visible terrain has correct contact behavior.

Godot can generate static concave collision shapes for visual scene geometry, as described in its [collision guide](https://docs.godotengine.org/en/stable/tutorials/physics/collision_shapes_3d.html). Those engine colliders do not replace OpenRC's separately prepared flight-obstacle inventory. The [Club adapter](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/club_field/landscape.gd) and [collision setup](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/scenery/collision_setup.gd) show the existing integration point.

### Step 6 — Add the landscape adapter and registry entry

Create a unique snake_case landscape ID and the associated `landscape.gd`/`field.json`. Use the existing adapter examples to implement scene construction and `collision_world`. Register the adapter in `ADAPTERS` in [catalog.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/catalog.gd). The current catalog also supports staged construction for expensive scenes.

Use a scene-local root so unloading a flight also releases that environment. Keep required object names stable. Follow the current lighting metadata pattern: registered `ShaderMaterial` instances and a detached lighting snapshot. Imported standard materials may need a separate adaptation strategy; adding them to an array intended for shader materials is not sufficient. A visible water mesh also does not automatically establish the matching physical lake context. [Adapter guidance](https://github.com/bultodepapas/OpenRCsimulator/blob/main/docs/LANDSCAPES.md), [minimal implementation](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/green_paradise/landscape.gd).

Do not load the original demo's player controller, global settings, autoloads, or cameras over OpenRC's own flight flow. Native project reuse should retain the environment while adapting the project-specific behavior.

### Step 7 — Rebuild the intended visual treatment

The source preview is the artistic reference. Match its useful lighting direction, time of day, material character, atmosphere, and scale cues in the target renderer. Blender compositing, Unreal effects, and baked scan illumination can require different treatment in Godot.

Particular checks for this collection:

- **Photogrammetry:** inspect shadows already baked into color textures; avoid an implausible second lighting direction. Improve weak foliage or water locally when it materially helps the view.
- **Forests:** preserve plant variation and existing placement. Translate wind and transparency carefully before changing the density.
- **Coasts and islands:** inspect the shoreline seam, water height, underwater terrain, and the transition to distant ocean.
- **Painterly scenes:** keep a coherent material and color style across imported and newly added elements.
- **Cities:** check roof and wall texture density, bridge geometry, object grouping, and ground coverage from the flight camera.
- **Cinematic sets:** inspect the full intended flight volume, including areas that were outside the source camera.

Renderer-specific effects should be an explicit property of an experimental map. For example, Godot's [decal documentation](https://docs.godotengine.org/en/stable/tutorials/3d/using_decals.html) states that decals require Forward+ or Mobile. A baked material or mesh-based marking is an alternative for a Compatibility presentation. The shoreline solver's separate Forward+ compute requirement is documented in its own scene entry.

### Step 8 — Keep the high-detail experiment practical

The user's priority is visual quality, and heavy geometry is acceptable. First establish a faithful, working scene. Then measure the actual import and runtime behavior if a problem appears.

Useful measurements include import duration, texture residency, load time, draw calls, CPU/GPU frame time, flight-physics timing, and scene unload behavior. Triangle count alone does not determine the cost of a forest with transparency, shadows, and many materials.

When needed, preserve the master and create optional derivatives: spatial chunks, repeated-object instancing, material consolidation, texture variants, or LODs. [Godot's MultiMesh guidance](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) explains the tradeoff between batching many instances and visibility of the whole group; spatial grouping is useful for large repeated populations.

Optional performance variants should remain traceable to the same source and license. They are a later engineering decision, not an admission requirement that would exclude an otherwise exceptional scene from this research collection.

### Step 9 — Validate the actual player route and package

For an implemented map, the acceptance evidence should cover:

| Area | What to check |
| --- | --- |
| **Asset intake** | Textures resolve; scale/orientation are correct; required dependencies and license notices are included. |
| **Home and selection** | The selected map is shown in Home and is the map loaded into the subsequent flight; selection persists correctly. |
| **Flight starts** | Supported airborne, runway, hand-launch, or rotorcraft starts place the aircraft correctly for that map. |
| **Physical behavior** | Runway wheel contact, ground height, edge transitions, bridge/tunnel openings, and visible obstacle hits agree with the intended geometry. |
| **Lifecycle** | Restart, return to Home, map switching, cancellation, and unload do not retain stale scene objects or collision state. |
| **Visual review** | Ground-pilot view, approaches, high orbit, and close moving views reveal no major holes or camera-only artifacts in the qualified area. |
| **Packaging** | The exported build contains field definitions, assets, notices, and required native/plugin dependencies; it works without the developer's source folders. |

Use the repository's [documented landscape qualification route](https://github.com/bultodepapas/OpenRCsimulator/blob/main/docs/LANDSCAPES.md), including the existing landscape, field-integration, world-flow, start, and packed-field checks appropriate to the change. Recheck the guide when implementation starts; this report does not claim those checks have run for any new candidate.

<a id="provenance-template"></a>

## 16. Provenance and integration record template

The following JSON is a proposed human/tooling sidecar for an asset intake. It is not an implemented OpenRC runtime schema. `null` values deliberately indicate work not yet performed.

```json
{
  "record_type": "openrc-environment-research-intake",
  "scene_id": "jinshan_temple",
  "title": "Jinshan Temple Cishou Pagoda",
  "creator": "Metazeon",
  "source_url": "https://sketchfab.com/3d-models/jinshan-temple-cishou-pagoda-75e7f2aeb92a42d1a69c07e167a01ca7",
  "source_model_id": "75e7f2aeb92a42d1a69c07e167a01ca7",
  "license": "CC-BY-4.0",
  "license_url": "https://creativecommons.org/licenses/by/4.0/",
  "reviewed_on": "2026-12-02",
  "archive_filename": null,
  "archive_sha256": null,
  "acquired_on": null,
  "source_format": null,
  "runtime_format": null,
  "unit_scale_to_metres": null,
  "source_coordinate_reference_system": null,
  "local_origin": null,
  "modifications": [],
  "dependencies": [],
  "verification": {
    "listing_and_license_metadata_checked": true,
    "actual_model_preview_checked": true,
    "full_archive_inspected": false,
    "imported_in_openrc": false,
    "flight_contact_verified": false,
    "packaged_build_verified": false
  }
}
```

A completed attribution entry should identify the asset title, creator, source page, exact license link, retained notices, and actual modifications. For example, after those modifications have really been made: *Jinshan Temple Cishou Pagoda by Metazeon, used under CC BY 4.0; converted for OpenRC Simulator, with scan-edge repairs and added surrounding terrain/runway.* Do not claim an editing step in the notice before it happens.

Keep separate records for third-party source assets reused inside a composite scene. Preserve a copy or hash of the actual permission/notice when a package has conflicting terms. This is especially important for the Sponza variants and custom-license leads.

<a id="source-register"></a>

## 17. Consolidated source register

This register consolidates **246 unique linked URLs** used in the report. It includes source/model pages, official downloads, licenses, project code, documentation, and preview images. These are not 246 different scene packages. Downloads and observed sizes refer to the named editions; mutable pages and links can change after the research date.

The per-entry discussion is authoritative about what each source establishes and what was not verified. A link to a preview is not a source-asset license. A linked archive is not a claim that the entire archive was downloaded.

### 3d.map.gov.hk

- [download selector](https://3d.map.gov.hk/download-api/)
- [viewer](https://3d.map.gov.hk/)

### 3dassets.dev

- [model manifest](https://3dassets.dev/api/v1/packs/imperial-china-palace-and-garden)
- [Official pack page](https://3dassets.dev/packs/imperial-china-palace-and-garden)

### 3dcel.com

- [Download page](https://3dcel.com/opendata/)
- [interactive visualization](https://3dcel.com/study/case01/visualize/)
- [Large ZIP](https://3dcel.com/download/study01/SizeL.zip)
- [terms](https://3dcel.com/terms/)

### 3dmodelhub.io

- [Official Creek Village release](https://3dmodelhub.io/kits/creek-village/)
- [Official license explanation](https://3dmodelhub.io/license/)
- [Official Meteor Ancient Town release](https://3dmodelhub.io/kits/meteor-ancient-town/)
- [scene index](https://3dmodelhub.io/kits/)
- [usage guide](https://3dmodelhub.io/guide/)

### api.github.com

- [release metadata](https://api.github.com/repos/OverfortGames/LandscapeDemo/releases)

### api.sketchfab.com

- [official model metadata](https://api.sketchfab.com/v3/models/f4f3e524da5c440bb9c228de724192bc)

### blendcab.com

- [BlendCab Chinese Garden](https://blendcab.com/library/a/polyhaven-chinese-garden)

### blenderartists.org

- [Creator's Blender Artists post](https://blenderartists.org/t/free-graffiti-stairs-marseille-style-street-scene-blender-fbx/1655163)
- [creator's Blender Artists post](https://blenderartists.org/t/hidden-alley-poly-haven-community-project/1495180)
- [creator's illustrated Blender Artists post](https://blenderartists.org/t/fir-and-pine-forest/1463567)
- [Creator's original illustrated forum post](https://blenderartists.org/t/secret-deer/1299131)

### blog.polyhaven.com

- [Official gallery](https://blog.polyhaven.com/hidden-alley/)
- [Official project article and gallery](https://blog.polyhaven.com/namaqualand/)
- [Official project article and gallery](https://blog.polyhaven.com/verdant-trail/)
- [Official scene render](https://blog.polyhaven.com/wp-content/uploads/2023/03/PH_HiddenAlley_001-780x439.png)
- [Poly Haven confirmation that Rob's scene is downloadable](https://blog.polyhaven.com/dev-log-18/)
- [publisher's island-demo description and historical pricing explanation](https://blog.polyhaven.com/sc_ue5/)

### booth.pm

- [BOOTH item 3834207](https://booth.pm/ja/items/3834207)

### casual-effects.com

- [McGuire Computer Graphics Archive](https://casual-effects.com/g3d/data10/index.html)
- [Original San Miguel ZIP](https://casual-effects.com/g3d/data10/research/model/San_Miguel/San_Miguel.zip)

### cdn.3dassets.dev

- [direct arranged starter scene](https://cdn.3dassets.dev/assets/36222/v1/model.glb)

### cdrdv2.intel.com

- [Candles package](https://cdrdv2.intel.com/v1/dl/getContent/726676)
- [Ivy package](https://cdrdv2.intel.com/v1/dl/getContent/726656)
- [Original Jungle Ruins package](https://cdrdv2.intel.com/v1/dl/getContent/844047)
- [Sponza base](https://cdrdv2.intel.com/v1/dl/getContent/830833)

### cir.nii.ac.jp

- [institutional metadata record](https://cir.nii.ac.jp/crid/1690585095053506432)

### community.intel.com

- [Intel's creation article](https://community.intel.com/t5/Blogs/Tech-Innovation/Client/Unveiling-the-Enchantment-of-Jungle-Ruins/post/1664512)

### creativecommons.org

- [3.0](https://creativecommons.org/licenses/by-sa/3.0/)
- [4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/)
- [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [License](https://creativecommons.org/licenses/by-nc-sa/3.0/)
- [Official 4.0 deed](https://creativecommons.org/licenses/by-nc-sa/4.0/)
- [Official CC0 deed](https://creativecommons.org/publicdomain/zero/1.0/)

### dabrosha.artstation.com

- [Artist's White Lands gallery](https://dabrosha.artstation.com/projects/bKny8d)

### data.city.kyoto.lg.jp

- [example geometry archive](https://data.city.kyoto.lg.jp/resource/?id=12148)
- [Official dataset](https://data.city.kyoto.lg.jp/dataset/00346/)
- [placement plan](https://data.city.kyoto.lg.jp/resource/?id=12147)

### data.gov.hk

- [Individualised-model dataset](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-individualised-models)

### data.gov.tw

- [Taipei religious-building 3D model catalog](https://data.gov.tw/dataset/121136)

### datasets.disneyanimation.com

- [island-pbrtV4-v2.0.tgz](https://datasets.disneyanimation.com/moanaislandscene/island-pbrtV4-v2.0.tgz)
- [island-usd-v2.1.tgz](https://datasets.disneyanimation.com/moanaislandscene/island-usd-v2.1.tgz)
- [technical README](https://datasets.disneyanimation.com/moanaislandscene/island-README-v1.1.pdf)

### developer.arm.com

- [Arm's SIGGRAPH 2024 content credits](https://developer.arm.com/cfs-file/__key/communityserver-blogs-components-weblogfiles/00-00-00-20-66/siggraph_5F00_mmg_5F00_2024_5F00_mobile_5F00_nss_2D00_LiamONeil_2D00_v7_2D00_speakers_5F00_notes.pdf)

### developer.nvidia.com

- [Bistro original download](https://developer.nvidia.com/bistro)
- [current official source page and previews](https://developer.nvidia.com/ue4-sun-temple)
- [Emerald Square package](https://developer.nvidia.com/emerald-square)
- [NVIDIA ORCA scene page and rendered previews](https://developer.nvidia.com/orca/amazon-lumberyard-bistro)
- [official page and previews](https://developer.nvidia.com/orca/nvidia-emerald-square)
- [official scene page and previews](https://developer.nvidia.com/orca/beeple-zero-day)
- [ORCA collection overview](https://developer.nvidia.com/orca)
- [Sun Temple package](https://developer.nvidia.com/sun-temple)
- [Zero-Day package](https://developer.nvidia.com/beeple)

### dl.polyhaven.org

- [Blender scene ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/namaqualand.zip)
- [full Blender scene ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/hidden_alley.zip)
- [pine_forest.zip](https://dl.polyhaven.org/file/ph-assets/Scenes/pine_forest.zip)
- [UE 5.5 project ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/smugglers_cove_ue5.5.zip)
- [Unreal scene ZIP](https://dl.polyhaven.org/file/ph-assets/Scenes/namaqualand_ue5.zip)
- [verdant_trail.zip](https://dl.polyhaven.org/file/ph-assets/Scenes/verdant_trail.zip)

### docs.github.com

- [Git LFS](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-git-large-file-storage)

### docs.godotengine.org

- [3D import documentation](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/index.html)
- [Advanced Import Settings](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/advanced_import_settings.html)
- [collision guide](https://docs.godotengine.org/en/stable/tutorials/physics/collision_shapes_3d.html)
- [decal documentation](https://docs.godotengine.org/en/stable/tutorials/3d/using_decals.html)
- [export conventions](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/model_export_considerations.html)
- [Godot's large-world documentation](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html)
- [Godot's MultiMesh guidance](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html)
- [MultiMesh guidance](https://docs.godotengine.org/en/stable/tutorials/3d/using_multi_mesh_instance.html)
- [official 3D import-format documentation](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html)

### doi.org

- [persistent DOI](https://doi.org/10.26301/tnav-3t41)
- [persistent DOI](https://doi.org/10.34946/D61304)

### download.blender.org

- [Blender source ZIP](https://download.blender.org/demo/splash/blender-3.1-splash.zip)
- [current Blender source](https://download.blender.org/demo/splash/blender-2.91-splash.blend)
- [native Blender scene](https://download.blender.org/demo/splash/blender-3.3-splash.blend)
- [official artwork download page](https://download.blender.org/archive/gallery/blender-splash-screens/blender-3-2/)
- [Official Blender 2.83 source archive](https://download.blender.org/archive/gallery/blender-splash-screens/blender-2-83-lts/)
- [Official Blender ZIP](https://download.blender.org/demo/test/pabellon_barcelona_v1.scene_.zip)
- [official download directory](https://download.blender.org/demo/test/)
- [Official source ZIP](https://download.blender.org/demo/splash/blender-3.4-splash.zip)
- [official source-file directory](https://download.blender.org/demo/splash/)

### drive.google.com

- [Blender file with packed textures](https://drive.google.com/file/d/1MautWuINB8xBYg1i06BL3PhYvHj07xxf/view?usp=sharing)
- [packed texture/source files on Google Drive](https://drive.google.com/folderview?id=0B_qvAgUJuug7TGlyZm5jelRnZUU&usp=sharing)

### github.com

- [app/data/field_loader.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/data/field_loader.gd)
- [app/landscapes/catalog.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/catalog.gd)
- [app/landscapes/club_field/landscape.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/club_field/landscape.gd)
- [app/landscapes/green_paradise/field.json](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/green_paradise/field.json)
- [app/landscapes/green_paradise/landscape.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/landscapes/green_paradise/landscape.gd)
- [app/physics/ground_terrain.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/physics/ground_terrain.gd)
- [app/render/frames.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/render/frames.gd)
- [app/scenery/collision_setup.gd](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/scenery/collision_setup.gd)
- [Assets: CC BY 4.0](https://github.com/tubban1/astral-garden-blender/blob/main/LICENSE-ASSETS.txt)
- [code: MIT](https://github.com/tubban1/astral-garden-blender/blob/main/LICENSE-CODE.txt)
- [export configuration](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/export_presets.cfg)
- [historical project configuration](https://github.com/OverfortGames/LandscapeDemo/blob/899040da53648928cb130f6c9f94893348e6bfdd/project.godot)
- [huangbai-AI/yingxian-pagoda](https://github.com/huangbai-AI/yingxian-pagoda)
- [landscape guide](https://github.com/bultodepapas/OpenRCsimulator/blob/main/docs/LANDSCAPES.md)
- [Landscape source directory](https://github.com/mmp/pbrt-v4-scenes/tree/master/landscape)
- [LandscapeDemo.-.Project.zip](https://github.com/OverfortGames/LandscapeDemo/releases/download/1.0.0/LandscapeDemo.-.Project.zip)
- [LICENSE](https://github.com/OverfortGames/LandscapeDemo/blob/main/LICENSE)
- [Official repository](https://github.com/tubban1/astral-garden-blender)
- [older distribution referenced by Amazon's rendering example](https://github.com/OpenJobDescription/openjd-specifications/blob/mainline/samples/v2023-09/job_templates/blender-ffmpeg.yaml)
- [OpenRC code license](https://github.com/bultodepapas/OpenRCsimulator/blob/main/LICENSE)
- [PBRT distribution](https://github.com/mmp/pbrt-v4-scenes#barcelona-pavilion)
- [PBRT source folder](https://github.com/mmp/pbrt-v4-scenes/tree/master/barcelona-pavilion)
- [primary PBRT README and preview](https://github.com/mmp/pbrt-v4-scenes#landscape)
- [project configuration](https://github.com/bultodepapas/OpenRCsimulator/blob/main/app/project.godot)
- [public source mirror](https://github.com/nikitalita/DOGWALK)
- [qiyuechen0929/blender-heritage-scenes](https://github.com/qiyuechen0929/blender-heritage-scenes)
- [release 1.0.0](https://github.com/OverfortGames/LandscapeDemo/releases/tag/1.0.0)
- [releases](https://github.com/huangbai-AI/yingxian-pagoda/releases)
- [Repository/README](https://github.com/OverfortGames/LandscapeDemo)
- [supplied license](https://github.com/nikitalita/DOGWALK/blob/main/LISCENCE.md)

### krynski.artstation.com

- [creator's Scans Island page](https://krynski.artstation.com/projects/DAKRZE)

### media.disneyanimation.com

- [current Disney license](https://media.disneyanimation.com/uploads/production/data_set_asset/4/asset/License.txt)

### media.sketchfab.com

- [Metazeon preview](https://media.sketchfab.com/models/1c1de1c803e7492babccdedc0043f58d/thumbnails/0b02cea368e040258c03bca4df30a52e/68921c08d09b48879f887fc8f2e3441a.jpeg)
- [Metazeon preview](https://media.sketchfab.com/models/413bb6c002b14eacaf919b20fd3ef2e3/thumbnails/7cb0215a5ae84ca8a484bd0322c22121/blob.jpeg)
- [Metazeon preview](https://media.sketchfab.com/models/7081097d56f04ba38f1a890a7ec5400b/thumbnails/d97f9fedb8c34f50b544c98da73620c6/3a847f3ce5474dfb85464cb40ca6d35b.jpeg)
- [Metazeon preview](https://media.sketchfab.com/models/75e7f2aeb92a42d1a69c07e167a01ca7/thumbnails/1ac7a899fc6b422d9f43105f11c77d3d/d08a5d7c909140ecb8e08d6d34356ae6.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/01c6a525a8144693b1eb2446f761051c/thumbnails/78931eaf707244d792fd1bbfbf71145d/dbba20f3d6254029a8710176c40ba338.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/0dfbac2009214aa7b1e52a0b7e6c0935/thumbnails/2444be6ea46b40cd829972bf2e35022e/86b048d96f2c477fa406a7b96f77da4a.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/1852077e82154f2b9215b5c7b647b479/thumbnails/d52314be71e84b809c53ea0c6e90eec6/69df01cf28904f86b4c1ace1009c9d7f.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/1d5285f2e0fd4211a27c8042496d5959/thumbnails/93f6d387d18146fe9c54ac6a6981cead/1024x576.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/1e40d433ed6f48fb880a0d2172aff7ca/thumbnails/3dcccdc4a7c04402a105fa74aaede98a/2aa3faf732f645bf8723b0b3f53a7f54.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/55d8371278844dbbbe43e1f867b5fcde/thumbnails/7feeaae835714eeeb55fa1e26b4b9417/bcff29b08f73459c8ace727f6f12b86b.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/561a1628d0b446c7bd3424da48fe1150/thumbnails/556059956bd94e46a6dc61ac665cc2dd/0d8f44f9930547a8b48ba17bc1d68f1d.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/695e78a7ccc945acbda9f9f20ef7dba3/thumbnails/3f33021333d0415d88179dc7a1997ed1/16438599b3e34dff97644793526bec59.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/698a34300af34095ac6593f348585daa/thumbnails/a9e20c3e257243538238cc8db97b8f43/65e1f9cb6562400ab2399b5dd9eb43e4.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/754ce9b619d84e478cacb1cec25df28b/thumbnails/96017713caf74159ad9c5d68a6cfd086/f28a99a29c59473384652936a633d855.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/76b17714145141d4823b2e63eb2a5e80/thumbnails/f6ab1f136ede4d529f168ab164b6bf59/28cbc7599d094cd79d5d8272203ae08f.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/a18881525cfd4fe882e739c9c7cee752/thumbnails/d5766dc32ac6491e8458a1f0257b0ba0/7c3a37fc8af740b0a00d1a2b8ac29c05.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/aba23531911c45439067a6e0aaccad07/thumbnails/bddd547d11f144b5a02d2f278ddb137c/babcc7e49c544f44bd9954e4b916635f.jpeg)
- [Official thumbnail](https://media.sketchfab.com/models/f4f3e524da5c440bb9c228de724192bc/thumbnails/155904cdb30f4e56b13cb603028700e9/2c86eb30116745568a8b286151d0294b.jpeg)

### meteora.topo.auth.gr

- [project site](http://meteora.topo.auth.gr/)

### photogrammetry.survey.ntua.gr

- [NTUA Meteora project](https://photogrammetry.survey.ntua.gr/project/meteora/)

### polyhaven.com

- [collection](https://polyhaven.com/collections/smugglers_cove)
- [Official collection](https://polyhaven.com/collections/pine_forest)
- [official collection/download directory](https://polyhaven.com/collections)
- [Poly Haven asset license](https://polyhaven.com/license)

### portal.csdi.gov.hk

- [CSDI terms](https://portal.csdi.gov.hk/csdi-webpage/doc/TNC)
- [FAQ](https://portal.csdi.gov.hk/csdi-webpage/info/FAQ)
- [official metadata](https://portal.csdi.gov.hk/csdi-webpage/metadata/landsd_rcd_1671676915450_88604/html)

### raw.githubusercontent.com

- [Direct scene preview](https://raw.githubusercontent.com/mmp/pbrt-v4-scenes/master/images/landscape/view-0.png)
- [Official rendered PNG](https://raw.githubusercontent.com/tubban1/astral-garden-blender/main/astral-garden-final.png)
- [primary README](https://raw.githubusercontent.com/mmp/pbrt-v4-scenes/master/README.md)

### reboot16.itch.io

- [official download page](https://reboot16.itch.io/godot-rsw)

### repository.tugraz.at

- [TU Graz's DONeRF dataset attribution](https://repository.tugraz.at/records/jjs3x-4f133)

### riftfoundry.itch.io

- [Official itch.io listing](https://riftfoundry.itch.io/chinese-temple-courtyard-scene)

### search.ckan.jp

- [publisher metadata mirrored in the Japanese data-catalog search](https://search.ckan.jp/datasets/www.geospatial.jp__ckan__dataset:plateau-tokyo-takeshiba-2023)

### sketchfab.com

- [Abandoned Warehouse](https://sketchfab.com/3d-models/abandoned-warehouse-1e40d433ed6f48fb880a0d2172aff7ca)
- [Abandoned Warehouse](https://sketchfab.com/3d-models/abandoned-warehouse-698a34300af34095ac6593f348585daa)
- [Ancient Chinese courtyard Park](https://sketchfab.com/3d-models/ancient-chinese-courtyard-park-55d8371278844dbbbe43e1f867b5fcde)
- [China Street](https://sketchfab.com/3d-models/china-street-d5e673e13b774deba137bd2e99af8e65)
- [Chinese Garden](https://sketchfab.com/3d-models/chinese-garden-695e78a7ccc945acbda9f9f20ef7dba3)
- [Chinese Temple](https://sketchfab.com/3d-models/chinese-temple-01c6a525a8144693b1eb2446f761051c)
- [creator's account of the reconstruction](https://sketchfab.com/blogs/community/our-shurijo-rebuilding-shurijo-castle-with-memories/)
- [Desert Cliffs Terrain Scan](https://sketchfab.com/3d-models/desert-cliffs-terrain-scan-561a1628d0b446c7bd3424da48fe1150)
- [download API documentation](https://sketchfab.com/developers/download-api)
- [download documentation](https://sketchfab.com/developers/download-api/downloading-models)
- [Fagradalsfjall volcanic eruption 09.09.2021](https://sketchfab.com/3d-models/fagradalsfjall-volcanic-eruption-09092021-1852077e82154f2b9215b5c7b647b479)
- [Forbidden city model — 故宫模型](https://sketchfab.com/3d-models/forbidden-city-model-5d300689fcae47ed980b38f680f59e02)
- [January 2022 model](https://sketchfab.com/3d-models/photogrammetry-3d-scan-nature-landscape-7b0eee8cae194d5c9aeea8b9f962bfe3)
- [Jiaoshan Dinghui Temple](https://sketchfab.com/3d-models/jiaoshan-dinghui-temple-76b17714145141d4823b2e63eb2a5e80)
- [June 2021 model](https://sketchfab.com/3d-models/photogrammetry-3d-scan-nature-landscape-e0050374e75347929017942fe761670f)
- [Kokura Castle](https://sketchfab.com/3d-models/kokura-castle-aba23531911c45439067a6e0aaccad07)
- [Model by s / s10255129](https://sketchfab.com/3d-models/cc0mogao-caves-f4f3e524da5c440bb9c228de724192bc)
- [Official Fagradalsfjall volcanic-eruption collection](https://sketchfab.com/natturufraedistofnun/collections/fagradalsfjall-volcanic-eruption-3911d686287848f9b2cb4d04d2fbba22)
- [Original interior scene](https://sketchfab.com/3d-models/abandoned-warehouse-interior-scene-1d5285f2e0fd4211a27c8042496d5959)
- [Original model](https://sketchfab.com/3d-models/futatsugoya-tunnel-abandoned-road-japan-4749ba1722774d3eb101199d51bd39b8)
- [Original model](https://sketchfab.com/3d-models/mount-azuma-kofujijapan-59455b04c08f4e4ba7731ad09daf321a)
- [Original model](https://sketchfab.com/3d-models/stylized-little-japanese-town-street-200fc33b8a2b4da98e71590feeb255a8)
- [Original Sketchfab model](https://sketchfab.com/3d-models/jinshan-temple-cishou-pagoda-75e7f2aeb92a42d1a69c07e167a01ca7)
- [Original Sketchfab model](https://sketchfab.com/3d-models/old-village-rill-chinese-style-village-413bb6c002b14eacaf919b20fd3ef2e3)
- [Original Sketchfab model](https://sketchfab.com/3d-models/residential-buildings-ancient-villages-1c1de1c803e7492babccdedc0043f58d)
- [Original Sketchfab model](https://sketchfab.com/3d-models/residential-buildings-by-the-river-and-bridge-7081097d56f04ba38f1a890a7ec5400b)
- [Reconstruction of the monastery of St. Modestos](https://sketchfab.com/3d-models/reconstruction-of-the-monastery-of-st-modestos-754ce9b619d84e478cacb1cec25df28b)
- [Reef and coastal road](https://sketchfab.com/3d-models/reef-and-coastal-road-0dfbac2009214aa7b1e52a0b7e6c0935)
- [Separate Spaceport3D model](https://sketchfab.com/3d-models/fagradalsfjall-volcano-photogrammetry-march-21-a64cc6fc4e7c44dcaaa0af94f3758963)
- [Shuri Castle, 24c89b357c61468ebc17c593e11c4e92](https://sketchfab.com/3d-models/shuri-castle-24c89b357c61468ebc17c593e11c4e92)
- [Sketchfab glTF](https://sketchfab.com/features/gltf)
- [Sketchfab license agreement](https://sketchfab.com/licenses)
- [Sketchfab model/download page](https://sketchfab.com/3d-models/runway-and-hangar-cf6a8925f591421a9b82c28c61ad4c47)
- [Sketchfab model/download page](https://sketchfab.com/3d-models/update-dirt-road-through-forest-c4676cdf7715484382400ff63faffd45)
- [Sketchfab source/download page](https://sketchfab.com/3d-models/sunrise-temple-environment-aebbcf55f5e34401bba8220743596060)
- [Traditional Chinese Siheyuan Courtyard](https://sketchfab.com/3d-models/traditional-chinese-siheyuan-courtyard-a18881525cfd4fe882e739c9c7cee752)

### skfb.ly

- [Hall of Supreme Harmony roof](https://skfb.ly/oV69n)
- [Low Poly Tree Scene Free](https://skfb.ly/oGw7Y)
- [Realtime Grass](https://skfb.ly/6vtKS)

### static.cgmodel.com

- [model authorization agreement](https://static.cgmodel.com/ModelSample/authorization/CGmodel_Model_authorization_agreement_20231117.pdf)

### store.steampowered.com

- [official Steam description and license](https://store.steampowered.com/app/3775050)

### studio.blender.org

- [Official project](https://studio.blender.org/projects/dogwalk/)
- [Official scene study and download](https://studio.blender.org/blog/blender-5-3-splash-screen-study/)

### tdal.tw

- [uploading agreement](https://tdal.tw/webcontent/Uploading_Agreement)

### terrain3d.readthedocs.io

- [Terrain3D supported platforms](https://terrain3d.readthedocs.io/en/1.1/docs/platforms.html)
- [upgrade guidance](https://terrain3d.readthedocs.io/en/1.1/docs/installation.html)

### tools.csdi.gov.hk

- [3D Tiles API](https://tools.csdi.gov.hk/csdi-webpage/apidoc/3d-visualisation-map-api)

### wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com

- [island-animation-v1.1.tgz](https://wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com/moanaislandscene/island-animation-v1.1.tgz)
- [island-basepackage-v1.1.tgz](https://wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com/moanaislandscene/island-basepackage-v1.1.tgz)
- [island-pbrt-v1.1.tgz](https://wdas-datasets-disneyanimation-com.s3-us-west-2.amazonaws.com/moanaislandscene/island-pbrt-v1.1.tgz)

### www.aigei.com

- [Chinese ancient-architecture category](https://www.aigei.com/3d/model/gu_jian_9/)
- [license comparison](https://www.aigei.com/about/license)
- [user terms](https://www.aigei.com/about/register)
- [古风古寺森林场景 / model A148045503](https://www.aigei.com/item/gu_feng_gu_si_s.html)
- [古风江南雨景园林场景 / model A147547833](https://www.aigei.com/item/gu_feng_jiang_n_25.html)

### www.artstation.com

- [artist profile](https://www.artstation.com/robin_tran)

### www.blender.org

- [official Blender catalog](https://www.blender.org/download/demo-files/)
- [official preview](https://www.blender.org/wp-content/uploads/2020/06/Blender-2.83-splash.jpg)
- [official preview](https://www.blender.org/wp-content/uploads/2022/11/splash_34.jpg)
- [official preview image](https://www.blender.org/wp-content/uploads/2022/05/blender_32_splash_s.jpg)
- [official release page](https://www.blender.org/press/blender-5-3-release/)

### www.cgmodel.com

- [古镇—乌镇鸟瞰 / model 107832](https://www.cgmodel.com/model/107832.html)

### www.disneyanimation.com

- [official resource page and preview](https://www.disneyanimation.com/resources/moana-island-scene/)

### www.fab.com

- [Fab listing](https://www.fab.com/listings/ed0652a1-a633-497f-8d3a-ed1ea9b62abb)
- [Fab listing](https://www.fab.com/listings/f2b10eb5-b46c-4a17-a384-86368ab8157a?lang=en)

### www.geospatial.jp

- [2023 source used in the demonstration](https://www.geospatial.jp/ckan/dataset/plateau-26100-kyoto-shi-2023)
- [2024 dataset](https://www.geospatial.jp/ckan/dataset/plateau-14100-yokohama-shi-2024)
- [2025 edition](https://www.geospatial.jp/ckan/dataset/plateau-26100-kyoto-shi-2025)
- [Official dataset](https://www.geospatial.jp/ckan/dataset/plateau-tokyo-takeshiba-2023)

### www.intel.com

- [official catalog and previews](https://www.intel.com/content/www/us/en/developer/topic-technology/graphics-research/samples.html)

### www.landsd.gov.hk

- [Lands Department 3D mapping page](https://www.landsd.gov.hk/en/survey-mapping/mapping/3d-mapping.html)
- [Official representative render](https://www.landsd.gov.hk/images/mapping/3d-mapping/3D_visualisation_map_image.jpg)

### www.mlit.go.jp

- [district-specific use case](https://www.mlit.go.jp/plateau/use-case/uc23-23/)
- [Official Blender walkthrough](https://www.mlit.go.jp/plateau/learning/tpc32-1/)
- [official demonstration](https://www.mlit.go.jp/plateau/use-case/uc20-028/)
- [official Minato Mirai demonstration](https://www.mlit.go.jp/plateau/use-case/uc23-17-2/)
- [official model preview](https://www.mlit.go.jp/plateau/uploads/2023/07/uc23-17-02_3dmap_yokohama-scaled.jpg)
- [official PLATEAU SDK workflow](https://www.mlit.go.jp/plateau/learning/tpc17-1/)
- [PLATEAU site policy](https://www.mlit.go.jp/plateau/site-policy/)
- [signs/lanterns](https://www.mlit.go.jp/plateau/uploads/2025/03/cp032-017.png)
- [terrace/fences](https://www.mlit.go.jp/plateau/uploads/2025/03/cp032-016.png)

### www.natt.is

- [volcanic-activity data page](https://www.natt.is/en/resources/geospatial-data/volcanic-activity)

### www.openheritage3d.org

- [Official dataset](https://www.openheritage3d.org/project.php?id=tnav-3t41)
- [Official dataset catalog](https://www.openheritage3d.org/project.php?id=D61304)

### www.our-shurijo.org

- [OUR Shurijo](https://www.our-shurijo.org/)

### www.tdal.tw

- [license agreement](https://www.tdal.tw/tw/webcontent/license_agreement)
- [TDAL model T202111030016](https://www.tdal.tw/tw/3DModels/model/T202111030016)

### www.youtube.com

- [author's demo video](https://www.youtube.com/watch?v=kt941vdFJNI)
- [Sketchfab's staff-pick presentation](https://www.youtube.com/watch?v=zmY4qVyY6G4)

---

**End of consolidated report.** Source research and licensing checks are dated above. Scene acquisition, full dependency intake, import, and flight validation remain the next implementation stage.
