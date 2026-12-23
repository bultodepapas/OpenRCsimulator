# Asset licenses and permission records

Code scope is defined in [LICENSING.md](LICENSING.md); project identity is covered in [TRADEMARKS.md](TRADEMARKS.md). Resource-specific licenses, attribution and written grants govern their covered material. This register routes readers to that evidence. It is not a complete rights audit, a grant of missing permission or a declaration that every resource is proprietary.

## Aircraft and vehicle resources

The [aircraft licensing guide](docs/AIRCRAFT-LICENSING.md#aircraft-decision-table) owns depiction decisions and the [source-delivery index](assets/source-deliveries/README.md) locates the original deliveries. Preserve original notices and generated identities. An authoring script can contain separately governed artwork; do not classify every script or output from its extension alone.

| Resource | Recorded terms and scope | Before a broader use |
| --- | --- | --- |
| Open Horizon blimp sponsor artwork | The owner confirmed permission on 2026-12-11 for the OpenAI marks and sponsor acknowledgment in this distributed skin. [Source artwork, hashes and scope](tools/skins/sources/open-horizon/README.md). OpenAI retains copyright and trademark rights. | Follow OpenAI's linked brand guidelines; review uses outside this skin's recorded permission. |
| Turbo Lumber Evolution | [Original terms](app/assets/aircraft/turbo-lumber-evolution/LICENSE.txt) and [supplemental notice](app/assets/aircraft-notices/turbo-lumber-evolution.txt) record binary/source distribution as part of `v0.1.9-beta.1`. On 2026-12-11 the owner also confirmed the rights holders' permission for the current model and adaptations in the requested new public release, initially prepared as `v0.5.1`. | Establish permission for further releases, kits, paid use and independent redistribution. The notice is not a general MIT asset grant. |
| MoonRunner X99 / Skywalker X8 | [Original terms](app/assets/aircraft/skywalker-x8/LICENSE.txt) and [supplemental notice](app/assets/aircraft-notices/moonrunner-x99.txt) record that same beta's binary/source permission and the owner's 2026-12-11 confirmation for the current model and adaptations in the requested new public release, initially prepared as `v0.5.1`. | Establish further scope; preserve the attribution and existing notices. |
| F4U Corsair | The [manifest](assets/aircraft/f4u-corsair-250/source-manifest.json) records the owner's depiction/distribution decision; the [g2.2 delivery notice](assets/source-deliveries/f4u-corsair-g2-2/f4u_corsair/g2_2/LICENSE.txt) grants no license merely by delivery. | Reconcile actual title and downstream file permissions. This register does not reverse the recorded depiction decision or assign a new asset license. |
| Vantage Jet / Avanti and HX-700 | The [guide](docs/AIRCRAFT-LICENSING.md#aircraft-decision-table) distinguishes beta-inclusion decisions from authorship and broader grants; the [HX-700 record](assets/aircraft/hx-700/source-manifest.json) retains unresolved provenance. | Establish exact owner, files, version and distribution modes. Inclusion or a technical clearance flag alone does not settle the rights. |
| Extra 300 EP | [Delivery and integration record](research/extra-300-electric/README.md). A general open license for the complete delivery has not been established by this register. | Keep component-specific terms and document authority for the model, artwork, editable kit and each intended use. |
| Guaro3d Twin Porter | The project owner confirmed permission from the rights holder on 2026-12-06 to distribute the adapted model with OpenRC Simulator v0.5.0, and confirmed on 2026-12-10 that this covers the two tracked reduced GLBs in the public repository and GitHub source archives. The [source manifest](assets/aircraft/guaro3d-twin-porter/source-manifest.json) identifies the files. On 2026-12-11 the owner confirmed that the rights holder's permission also covers the current model and adaptations in the requested new public release, initially prepared as `v0.5.1`. Model credit goes to Luis Fernando Corado Granadillo (guaro3d). | Review broader uses with the rights holder. The [author's listing](https://cults3d.com/es/modelo-3d/juegos/twin-porter-aircraft-concept-guaro3d) describes the terms of the public print model. |
| Procedural aircraft, other vehicle deliveries and their paints | Existing contributor licenses, [aircraft records](docs/AIRCRAFT-LICENSING.md), [source deliveries](assets/source-deliveries/README.md) and [paint sources](app/assets/vehicle-paints/SOURCE.txt). | Review the exact contribution and dependencies. Neither original authorship nor public source alone establishes an official-only reservation. |
| OpenRacer-derived FPV frame | [GPLv3 notice and matching-source recipe](app/assets/multirotors/openrc-fpv5/NOTICE.md). | Preserve GPL rights, notices and a compliant matching-source route. Verify preferred editable source; reproduction alone is not complete source-clearance evidence. |

The owner's 2026-12-11 confirmation covers this requested new public release. Candidates `v0.5.1` and `v0.5.2` failed checks and were not published; `v0.5.3` repairs those checks and generated metadata with the same covered models and adaptations. The confirmation does not establish permission for unrelated uses or further releases.

## Other resource families

| Resource | Authoritative notices or provenance |
| --- | --- |
| Landscape and scenery | [Landscape provenance](assets/landscape/PROVENANCE.json), [scenery provenance](assets/scenery/PROVENANCE.json), [field credits](app/assets/landscape/UPGRADE_CREDITS.md), [Kyoto City, PLATEAU, GSI and Copernicus DEM credits](app/landscapes/kyoto_pontocho/NOTICE.txt) and local resource notices. |
| Trees and vegetation | [Tree terms](app/assets/landscape/trees/LICENSE.txt), [oak terms](app/assets/landscape/vegetation/LICENSE_OAK.txt) and neighboring license files. Their CC BY-SA obligations remain; other resources include CC0 and CC BY. |
| Audio | Resource-specific notices under `app/assets/audio/`, including [field recording credits](app/assets/audio/field-recordings/CREDITS.txt), [powertrains](app/assets/audio/powertrains/LICENSE.txt) and [mechanical sources](app/assets/audio/mechanical/LICENSE.txt). |
| Toy parachutes | Original project work, made by a script with no third-party material: [generator and manifest](tools/toy_parachute/README.md). |
| Fonts, prompts and UI artwork | Notices beside the actual fonts and [input prompts](app/assets/input_prompts/LICENSE.txt), [instruments](app/assets/ui/instruments/LICENSE.txt) and [UI shaders](app/ui/shaders/LICENSE.txt). |
| Transmitter faceplates | Owner-confirmed permission for JETI, RadioMaster and RadioLink photographs used in the simulator. The [six-model source register](docs/plans/transmitter-faceplates.md#the-first-three-faces) links the originals, credits and preparation records. |
| Rendering dependencies | Notices beside the actual component, including [planar reflections](app/render/lake/vendor/smart_planar_reflector/LICENSE). |
| Screenshots, videos and website media | [Media provenance](docs/media/README.md), corresponding website records and the rights in the depicted resources. A screenshot does not independently clear its contents. |
| Project and partner identities | [Identity policy](TRADEMARKS.md), [partner records](site/BRANDS.md) and [project artwork provenance](app/assets/branding/README.md). |

## New and extended permissions

For new reserved contributions, use [the permission record](docs/ASSET-PERMISSION.md) before publication. Keep author, current economic-rights holder and depicted brand owner distinct. Record exact source, derived and embedded files, hashes, evidence, versions, term, territory and conditions. A hash establishes file identity, not title.

Record each use as **allowed, denied or unknown**, with its evidence: public source/GitHub copying, free binaries, paid binaries, conversion and editing, editable kits, skins, media, mirrors and independent forks. Unknown is neither a verified prohibition nor permission. A narrow beta decision does not become a broader grant through an inventory edit.

Existing open resources keep their exact licenses and downstream rights, including applicable attribution, change notices and source obligations. An official-only preference for a new delivery must not be appended to those licenses. Agree source-private supply and a usable public replacement before accepting material that cannot lawfully be publicly hosted. Packaging and encryption do not supply permission or guarantee secrecy.
