# Field recording library

**129 audio files · 44 min 41 s · 52.9 MiB.** Open a recording below to hear the same file used by the simulator. The playable assets and their credits live under the Godot project. The [75-second stereo audition](../../../research/audio/AUD-17/field-audition.ogg) demonstrates a few placements. The [55-second club audition](../../../research/audio/AUD-17/club-audition.ogg) places cars, footsteps, tools and rain at the field. The [cue sheets and credits](../../../research/audio/AUD-17/README.md) identify the edits. The [integration plan](../../../docs/plans/field-ambience.md) describes selection for gameplay.

| Family | Contents |
| --- | --- |
| Birds | 46 recordings across 37 named species plus one dawn ensemble. The European skylark, meadow pipit, robin and yellowhammer each have three independent observations from different recordists. |
| Insects | 19 recordings. Field, ground and tree crickets, bush-cricket, conehead, cicada, grasshopper, bee, mosquito and fly recordings. Some contain other callers or room sound. |
| Wind | 3 stereo recordings of tall grass, canopy and storm wind in trees. |
| Fabric | 6 recordings of light clothesline movement, sustained outdoor flag foley and short nylon flaps. For an actual flag in wind and the current lighter windsock proxy see the [earlier intake](../../../research/audio/AUD-14/recordings/environment/README.md). |
| Car horns | 8 files. Short taps, a recorded double, several vehicle models, a distant single and a pass with a horn. |
| Parking and ignition | 9 files. Matched diesel start and stop, petrol departures, reversing, idling and two door takes. |
| Road and cycle traffic | 5 files. Two stereo car passes, a rural road with birds, onboard cycle texture and an outdoor bicycle bell. |
| Pit benches and equipment | 7 files. Hard cases, metal tools, buckle, hook-and-loop, zipper and equipment switch. |
| Footpaths and gates | 15 files. Gravel, grass, mud, leaves, stone and wood, plus two gate latches. Eight short edits come from one surface pack. |
| Pasture and tractors | 5 files. Cattle, sheep, herd bells and two tractor movements. |
| Rain by surface | 4 files. Two metal roofs, close rain on leaves and runoff from a gutter. |
| Freshwater shore | 2 files. Small freshwater waves at Lake Ontario and a sandy shore at Marsh Lake with faint dock hardware. |

## Credits and preparation

The links in the credit column are the source pages. Each rights link applies to its individual sound. Seven Colombian recordings carry CC BY 4.0. Retain their named credits, source and license links, and indicate edits in any redistributed mix or game. The other 122 audio files are CC0 or declared public domain by the NPS. The library preserves each complete publisher file or mirror listening copy. Eight footstep files are edits supplied in one ZIP by TinyWorlds. Their catalog entries identify the exact archive member and share the ZIP's source hash. The original recordist's species identification can describe just one of several sounds in a recording. Listen for wind, handling, nearby traffic or other species before admitting an isolated cue.

The [catalog](../../../app/assets/audio/field-recordings/catalog.json) records upstream and local SHA-256, download URL, edit, duration, channel count and rate for each item. MP3 and publisher Vorbis downloads retain their bytes. WAV and M4A downloads were converted once to full-length Ogg Vorbis at quality 6 with FFmpeg 7.1.1. The latter includes re-encoding an already lossy AAC source. Stereo and mono channel layouts are preserved through conversion. The SFX Free downloads are MP3 copies keyed to the licensed Freesound item IDs. Their underlying uploads and mirrors use different encodings. For BigSoundBank's long vegetation recordings the original stereo WAVs were used. Each BigSoundBank entry names the credited creator, including DenisChardonnet and co-recordist Axeline T. where applicable. For the club expansion we encoded the original publisher WAVs to preserve their channels. The Freesound club additions use same-ID SFX Free listening copies. Their mirror titles may differ from the original titles.

Licenses for iNaturalist were checked on each sound object within its observation. The catalog records the media ID. The contributor's supplied copyright attribution is retained for CC BY. The upstream project maps the sound license codes to CC BY 4.0 and CC0 1.0. [iNaturalist licensing help](https://help.inaturalist.org/en/support/solutions/articles/151000175695) · [License mapping](https://github.com/inaturalist/inaturalist/blob/main/app/models/shared/license_module.rb).

To reproduce a Vorbis listening copy, fetch the catalog's download, verify its source hash, and run the following with the original extension and a fresh output path. Keep the complete catalog with the bank when copying it.

```sh
ffmpeg -nostdin -v error -i INPUT -map 0:a:0 -map_metadata -1 -c:a libvorbis -q:a 6 -fflags +bitexact OUTPUT.ogg
```

## Birds recorded in Colombia

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Eastern Meadowlark](../../../app/assets/audio/field-recordings/birds/colombia/eastern-meadowlark-inat-497150.mp3) | 5.7 s | Stereo | [© ajott](https://www.inaturalist.org/observations/125857788) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| [Grassland Yellow-Finch](../../../app/assets/audio/field-recordings/birds/colombia/grassland-yellow-finch-inat-722717.ogg) | 5.3 s | Mono | [© Nicolás Baresch Uribe](https://www.inaturalist.org/observations/165127645) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| [Great Kiskadee](../../../app/assets/audio/field-recordings/birds/colombia/great-kiskadee-inat-1842923.ogg) | 4.5 s | Mono | [© GERMAN LEONEL SARMIENTO CRUZ](https://www.inaturalist.org/observations/347695472) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| [Great Thrush](../../../app/assets/audio/field-recordings/birds/colombia/great-thrush-inat-1211282.ogg) | 24.0 s | Mono | [jpeg_gt](https://www.inaturalist.org/observations/244030336) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Rufous-collared Sparrow](../../../app/assets/audio/field-recordings/birds/colombia/rufous-collared-sparrow-inat-1900028.ogg) | 6.8 s | Mono | [© GERMAN LEONEL SARMIENTO CRUZ](https://www.inaturalist.org/observations/354936759) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| [Southern House Wren](../../../app/assets/audio/field-recordings/birds/colombia/southern-house-wren-inat-1347175.ogg) | 4.4 s | Mono | [© Juan Carlos Caicedo Hernández](https://www.inaturalist.org/observations/266750547) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| [Southern Lapwing](../../../app/assets/audio/field-recordings/birds/colombia/southern-lapwing-inat-1638566.ogg) | 7.6 s | Mono | [© Camilo Segura](https://www.inaturalist.org/observations/314352480) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| [Tropical Kingbird](../../../app/assets/audio/field-recordings/birds/colombia/tropical-kingbird-inat-1842935.ogg) | 2.9 s | Mono | [© GERMAN LEONEL SARMIENTO CRUZ](https://www.inaturalist.org/observations/347696222) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |

## Birds recorded in Europe

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Barn Swallow](../../../app/assets/audio/field-recordings/birds/europe/barn-swallow-inat-1579949.ogg) | 16.1 s | Mono | [dixgab](https://www.inaturalist.org/observations/300630836) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Common Chaffinch](../../../app/assets/audio/field-recordings/birds/europe/common-chaffinch-inat-180591.ogg) | 13.2 s | Mono | [radoslawpuchalka](https://www.inaturalist.org/observations/72679719) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Common Chiffchaff](../../../app/assets/audio/field-recordings/birds/europe/common-chiffchaff-inat-1602157.ogg) | 16.3 s | Mono | [brampton2](https://www.inaturalist.org/observations/305812159) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Common Cuckoo](../../../app/assets/audio/field-recordings/birds/europe/common-cuckoo-inat-1092714.ogg) | 54.2 s | Mono | [plucian](https://www.inaturalist.org/observations/222592454) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Eurasian Blackbird](../../../app/assets/audio/field-recordings/birds/europe/eurasian-blackbird-inat-43059.ogg) | 8.1 s | Stereo | [kpmcfarland](https://www.inaturalist.org/observations/28407810) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Eurasian Linnet](../../../app/assets/audio/field-recordings/birds/europe/eurasian-linnet-inat-1136677.ogg) | 20.0 s | Mono | [ellyne](https://www.inaturalist.org/observations/230250078) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Eurasian Skylark](../../../app/assets/audio/field-recordings/birds/europe/eurasian-skylark-inat-1393511.ogg) | 10.2 s | Mono | [kirstyshannon](https://www.inaturalist.org/observations/272755792) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Eurasian Skylark](../../../app/assets/audio/field-recordings/birds/europe/eurasian-skylark-inat-1906657.ogg) | 7.3 s | Mono | [paulround1985](https://www.inaturalist.org/observations/355746520) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Eurasian Skylark](../../../app/assets/audio/field-recordings/birds/europe/eurasian-skylark-inat-954988.ogg) | 5.5 s | Mono | [mangoblatt](https://www.inaturalist.org/observations/205649478) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [European Goldfinch](../../../app/assets/audio/field-recordings/birds/europe/european-goldfinch-inat-355958.ogg) | 8.2 s | Mono | [llreletll](https://www.inaturalist.org/observations/106541473) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [European Robin](../../../app/assets/audio/field-recordings/birds/europe/european-robin-inat-1324448.ogg) | 3.1 s | Mono | [richardashwell](https://www.inaturalist.org/observations/264082883) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [European Robin](../../../app/assets/audio/field-recordings/birds/europe/european-robin-inat-1999370.ogg) | 7.8 s | Mono | [luckilucki](https://www.inaturalist.org/observations/368041421) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [European Robin](../../../app/assets/audio/field-recordings/birds/europe/european-robin-inat-988918.ogg) | 15.4 s | Mono | [lindanorbury](https://www.inaturalist.org/observations/210033902) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [European Starling](../../../app/assets/audio/field-recordings/birds/europe/european-starling-inat-222817.ogg) | 4.3 s | Mono | [paul_luap](https://www.inaturalist.org/observations/78972498) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Meadow Pipit](../../../app/assets/audio/field-recordings/birds/europe/meadow-pipit-inat-1316559.mp3) | 5.6 s | Stereo | [twig777](https://www.inaturalist.org/observations/263050447) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Meadow Pipit](../../../app/assets/audio/field-recordings/birds/europe/meadow-pipit-inat-1427762.ogg) | 10.6 s | Mono | [ben_deed](https://www.inaturalist.org/observations/276932603) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Meadow Pipit](../../../app/assets/audio/field-recordings/birds/europe/meadow-pipit-inat-1464235.ogg) | 9.6 s | Mono | [eth](https://www.inaturalist.org/observations/281326912) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Northern Lapwing](../../../app/assets/audio/field-recordings/birds/europe/northern-lapwing-inat-96699.ogg) | 3.9 s | Mono | [konstahapponen](https://www.inaturalist.org/observations/47404479) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Song Thrush](../../../app/assets/audio/field-recordings/birds/europe/song-thrush-inat-366274.ogg) | 40.6 s | Mono | [jeremybarker](https://www.inaturalist.org/observations/108016659) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Western Yellow Wagtail](../../../app/assets/audio/field-recordings/birds/europe/western-yellow-wagtail-inat-2090800.ogg) | 31.5 s | Mono | [concannonjm](https://www.inaturalist.org/observations/385609313) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Yellowhammer](../../../app/assets/audio/field-recordings/birds/europe/yellowhammer-inat-1095311.ogg) | 9.6 s | Mono | [sauciepepper](https://www.inaturalist.org/observations/222926022) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Yellowhammer](../../../app/assets/audio/field-recordings/birds/europe/yellowhammer-inat-2004560.ogg) | 12.7 s | Mono | [hedaja](https://www.inaturalist.org/observations/368863866) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Yellowhammer](../../../app/assets/audio/field-recordings/birds/europe/yellowhammer-inat-487793.ogg) | 2.7 s | Mono | [judybaxter](https://www.inaturalist.org/observations/124276709) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Birds recorded in North America

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Alder Flycatcher](../../../app/assets/audio/field-recordings/birds/north-america/alder-flycatcher.mp3) | 4.5 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-alder-flycatcher.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [American Robin](../../../app/assets/audio/field-recordings/birds/north-america/american-robin.mp3) | 3.5 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-american-robin.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Clark's Nutcracker](../../../app/assets/audio/field-recordings/birds/north-america/clark-s-nutcracker.mp3) | 2.9 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-clarks-nutcracker.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Common Poorwill](../../../app/assets/audio/field-recordings/birds/north-america/common-poorwill.mp3) | 6.6 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-common-poorwill.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Common Raven](../../../app/assets/audio/field-recordings/birds/north-america/common-raven.mp3) | 5.7 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-common-raven.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Dawn Chorus](../../../app/assets/audio/field-recordings/birds/north-america/dawn-chorus.mp3) | 10.1 s | Mono | [Courtesy of Bryce Canyon NP](https://www.nps.gov/subjects/sound/sounds-dawnchorus_bryce.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Hermit Thrush](../../../app/assets/audio/field-recordings/birds/north-america/hermit-thrush.mp3) | 7.1 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-hermit-thrush.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Killdeer](../../../app/assets/audio/field-recordings/birds/north-america/killdeer.mp3) | 3.5 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-killdeer.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Northern Flicker](../../../app/assets/audio/field-recordings/birds/north-america/northern-flicker.mp3) | 4.3 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-northern-flicker.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Olive-sided Flycatcher](../../../app/assets/audio/field-recordings/birds/north-america/olive-sided-flycatcher.mp3) | 10.0 s | Mono | [Bryce Canyon National Park](https://www.nps.gov/subjects/sound/sounds-olivesidedflycatcher.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Red-breasted Nuthatch](../../../app/assets/audio/field-recordings/birds/north-america/red-breasted-nuthatch.mp3) | 4.3 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-nuthatch.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Spotted Owl](../../../app/assets/audio/field-recordings/birds/north-america/spotted-owl.mp3) | 5.3 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-spotted-owl.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Steller’s jay](../../../app/assets/audio/field-recordings/birds/north-america/stellers-jay.mp3) | 4.0 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-stellers-jay.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [White-crowned Sparrow](../../../app/assets/audio/field-recordings/birds/north-america/white-crowned-sparrow.mp3) | 20.0 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-white-crowned-sparrow.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Yellow-rumped Warbler](../../../app/assets/audio/field-recordings/birds/north-america/yellow-rumped-warbler.mp3) | 1.9 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-yellow-rumped-warbler.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |

## Insects

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Allard's Ground Cricket](../../../app/assets/audio/field-recordings/insects/allard-s-ground-cricket-inat-1156062.mp3) | 16.5 s | Mono | [kirill_levchenko](https://www.inaturalist.org/observations/234519653) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Bee](../../../app/assets/audio/field-recordings/insects/bee.mp3) | 2.8 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-bee.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Random Sounds Samples (cricket ambience)](../../../app/assets/audio/field-recordings/insects/cricket-chorus.ogg) | 12.3 s | Stereo | [Augmentality (Brandon Morris)](https://opengameart.org/content/random-sounds-samples) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Crickets](../../../app/assets/audio/field-recordings/insects/crickets.mp3) | 29.2 s | Stereo | [NPS](https://www.nps.gov/subjects/sound/sounds-crickets.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [Fall Field Cricket](../../../app/assets/audio/field-recordings/insects/fall-field-cricket-inat-1650956.ogg) | 9.7 s | Mono | [kirill_levchenko](https://www.inaturalist.org/observations/317174507) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Field cricket](../../../app/assets/audio/field-recordings/insects/field-cricket-bsb-1020.ogg) | 36.8 s | Mono | [Joseph Sardin](https://bigsoundbank.com/field-cricket-s1020.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Fly buzzing OWI.wav](../../../app/assets/audio/field-recordings/insects/fly-blind-fs-656042.mp3) | 10.8 s | Mono | [nayahnaidoo](https://freesound.org/people/nayahnaidoo/sounds/656042/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Fly.wav](../../../app/assets/audio/field-recordings/insects/fly-room-fs-395593.mp3) | 28.8 s | Stereo | [BeeProductive](https://freesound.org/people/BeeProductive/sounds/395593/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Grasshopper](../../../app/assets/audio/field-recordings/insects/grasshopper.mp3) | 2.9 s | Mono | [NPS](https://www.nps.gov/subjects/sound/sounds-grasshopper.htm) | [Public domain](https://www.nps.gov/subjects/sound/gallery.htm) |
| [180724 House fly, close buzzing event.flac](../../../app/assets/audio/field-recordings/insects/housefly-fs-571077.mp3) | 11.5 s | Stereo | [TRP](https://freesound.org/people/TRP/sounds/571077/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Mosquito 1 Edit.wav](../../../app/assets/audio/field-recordings/insects/mosquito-fs-662970.mp3) | 14.9 s | Mono | [IanFSA](https://freesound.org/people/IanFSA/sounds/662970/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [230827 Mosquito, buzzing around bathroom, flitered, EM272s para, Toronto](../../../app/assets/audio/field-recordings/insects/mosquito-parabolic-fs-717891.mp3) | 86.9 s | Stereo | [TRP](https://freesound.org/people/TRP/sounds/717891/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Narrow-winged Tree Cricket](../../../app/assets/audio/field-recordings/insects/narrow-winged-tree-cricket-inat-273583.ogg) | 16.7 s | Stereo | [kenkneidel](https://www.inaturalist.org/observations/86776341) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Northern Dog-day Cicada](../../../app/assets/audio/field-recordings/insects/northern-dog-day-cicada-inat-23810.ogg) | 27.5 s | Stereo | [zoology123](https://www.inaturalist.org/observations/14017127) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Roesel's Bush-cricket](../../../app/assets/audio/field-recordings/insects/roesel-s-bush-cricket-inat-474332.ogg) | 30.7 s | Mono | [elodie8162](https://www.inaturalist.org/observations/122138467) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Snowy Tree Cricket](../../../app/assets/audio/field-recordings/insects/snowy-tree-cricket-inat-1210136.ogg) | 7.1 s | Mono | [anna22](https://www.inaturalist.org/observations/243767214) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Spring Field Cricket](../../../app/assets/audio/field-recordings/insects/spring-field-cricket-inat-972242.ogg) | 17.6 s | Mono | [joshuagsmith](https://www.inaturalist.org/observations/207880063) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Sword-bearing Conehead](../../../app/assets/audio/field-recordings/insects/sword-bearing-conehead-inat-25344.mp3) | 9.9 s | Mono | [taitsougstad](https://www.inaturalist.org/observations/15900536) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Solitary Bees or Flies](../../../app/assets/audio/field-recordings/insects/wingbuzz-bsb-0101.ogg) | 6.0 s | Mono | [Joseph Sardin](https://bigsoundbank.com/solitary-bees-or-flies-s0101.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Wind

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Wind in the Trees](../../../app/assets/audio/field-recordings/wind/canopy-wind-bsb-0904.ogg) | 218.4 s | Stereo | [Joseph Sardin](https://bigsoundbank.com/forest-wind-in-the-trees-s0904.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Strong wind and trees#1](../../../app/assets/audio/field-recordings/wind/storm-canopy-bsb-1450.ogg) | 118.1 s | Stereo | [Joseph Sardin](https://bigsoundbank.com/strong-wind-and-trees-1-s1450.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Wind in Tall Grass](../../../app/assets/audio/field-recordings/wind/tall-grass-wind-bsb-0908.ogg) | 85.1 s | Stereo | [Joseph Sardin](https://bigsoundbank.com/wind-in-tall-grass-s0908.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Fabric

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Flag in the wind#1](../../../app/assets/audio/field-recordings/fabric/cloth-outdoors-1-bsb-1632.ogg) | 123.5 s | Mono | [Joseph Sardin](https://bigsoundbank.com/flag-in-the-wind-1-s1632.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Flag in the Wind#2](../../../app/assets/audio/field-recordings/fabric/cloth-outdoors-2-bsb-1633.ogg) | 63.4 s | Mono | [Joseph Sardin](https://bigsoundbank.com/flag-in-the-wind-2-s1633.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Flag#2](../../../app/assets/audio/field-recordings/fabric/nylon-flag-2-bsb-1788.ogg) | 0.8 s | Stereo | [Joseph Sardin](https://bigsoundbank.com/flag-2-s1788.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Flag#5](../../../app/assets/audio/field-recordings/fabric/nylon-flag-5-bsb-1791.ogg) | 1.4 s | Stereo | [Joseph Sardin](https://bigsoundbank.com/flag-5-s1791.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Flag#7](../../../app/assets/audio/field-recordings/fabric/nylon-flag-7-bsb-1793.ogg) | 2.0 s | Stereo | [Joseph Sardin](https://bigsoundbank.com/flag-7-s1793.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Cloth Flapping On A Clothesline Gently](../../../app/assets/audio/field-recordings/fabric/soft-cloth-fs-330639.mp3) | 33.9 s | Stereo | [leonelmail](https://freesound.org/people/leonelmail/sounds/330639/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Car horns

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Car honking at 90 km/h #2](../../../app/assets/audio/field-recordings/horns/car-honking-at-90-km-h-2-bsb-3437.ogg) | 11.2 s | Stereo | [Joseph SARDIN & Axeline T.](https://bigsoundbank.com/car-honking-at-90-km-h-2-s3437.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Distant Car Horn](../../../app/assets/audio/field-recordings/horns/distant-car-horn-fs-553150.mp3) | 4.4 s | Stereo | [Brett+Butter](https://freesound.org/people/Brett%2BButter/sounds/553150/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Recent car horn #1](../../../app/assets/audio/field-recordings/horns/recent-car-horn-1-bsb-0257.ogg) | 0.5 s | Stereo | [DenisChardonnet](https://bigsoundbank.com/recent-car-horn-1-s0257.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car horn #4](../../../app/assets/audio/field-recordings/horns/car-horn-4-bsb-0260.ogg) | 0.5 s | Stereo | [DenisChardonnet](https://bigsoundbank.com/car-horn-4-s0260.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Recent car horn #5](../../../app/assets/audio/field-recordings/horns/recent-car-horn-5-bsb-0850.ogg) | 7.2 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/recent-car-horn-5-s0850.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Recent car horn #6](../../../app/assets/audio/field-recordings/horns/recent-car-horn-6-bsb-0968.ogg) | 12.3 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/recent-car-horn-6-s0968.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Recent Car Horn #7](../../../app/assets/audio/field-recordings/horns/recent-car-horn-7-bsb-0969.ogg) | 5.8 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/recent-car-horn-7-s0969.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Double Car Horn](../../../app/assets/audio/field-recordings/horns/double-car-horn-fs-705723.mp3) | 1.3 s | Stereo | [mudflea2](https://freesound.org/people/mudflea2/sounds/705723/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Parking and ignition

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Car (Arrival, Stop, Departure)](../../../app/assets/audio/field-recordings/parking/car-arrival-stop-departure-bsb-0187.ogg) | 41.1 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/car-arrival-stop-departure-s0187.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car (reverse and stop)](../../../app/assets/audio/field-recordings/parking/car-reverse-and-stop-bsb-0188.ogg) | 22.4 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/car-reverse-and-stop--s0188.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car, Starting and Departure](../../../app/assets/audio/field-recordings/parking/car-starting-and-departure-bsb-0189.ogg) | 24.4 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/car-starting-and-departure-s0189.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [AC Cobra Engine](../../../app/assets/audio/field-recordings/parking/ac-cobra-engine-bsb-0534.ogg) | 25.4 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/ac-cobra-engine-s0534.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car in reverse #1](../../../app/assets/audio/field-recordings/parking/car-in-reverse-1-bsb-0847.ogg) | 15.1 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/car-in-reverse-1-s0847.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car door #3](../../../app/assets/audio/field-recordings/parking/car-door-3-bsb-1524.ogg) | 2.9 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/car-door-3-s1524.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car Door #4](../../../app/assets/audio/field-recordings/parking/car-door-4-bsb-1526.ogg) | 3.8 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/car-door-4-s1526.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Diesel Car Engine Shutoff](../../../app/assets/audio/field-recordings/parking/diesel-car-engine-shutoff-fs-401557.mp3) | 2.0 s | Stereo | [GiocoSound](https://freesound.org/people/GiocoSound/sounds/401557/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Diesel Car Engine Ignition](../../../app/assets/audio/field-recordings/parking/diesel-car-engine-ignition-fs-401558.mp3) | 2.5 s | Stereo | [GiocoSound](https://freesound.org/people/GiocoSound/sounds/401558/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Road and cycle traffic

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Car passing 50km/h #3](../../../app/assets/audio/field-recordings/road/car-passing-50km-h-3-bsb-2987.ogg) | 16.4 s | Stereo | [Joseph SARDIN](https://bigsoundbank.com/car-passing-50km-h-3-s2987.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Car Passing 50km/h #12](../../../app/assets/audio/field-recordings/road/car-passing-50km-h-12-bsb-2996.ogg) | 15.3 s | Stereo | [Joseph SARDIN](https://bigsoundbank.com/car-passing-50km-h-12-s2996.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Bell Bike #5](../../../app/assets/audio/field-recordings/road/bell-bike-5-bsb-1102.ogg) | 3.5 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/bell-bike-5-s1102.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Bike on Path (MTB)](../../../app/assets/audio/field-recordings/road/bike-on-path-mtb-bsb-1283.ogg) | 31.4 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/bike-on-path-mtb-s1283.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Country town #1](../../../app/assets/audio/field-recordings/road/country-town-1-bsb-0869.ogg) | 144.2 s | Stereo | [Joseph SARDIN](https://bigsoundbank.com/country-town-1-s0869.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Pit benches and equipment

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Velcro tape](../../../app/assets/audio/field-recordings/pits/velcro-tape-bsb-0629.ogg) | 18.9 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/velcro-tape-s0629.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Plastic suitcase](../../../app/assets/audio/field-recordings/pits/plastic-suitcase-bsb-0801.ogg) | 33.1 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/plastic-suitcase-s0801.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Zip #7](../../../app/assets/audio/field-recordings/pits/zip-7-bsb-1862.ogg) | 2.1 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/zip-7-s1862.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Microphone, switch #1](../../../app/assets/audio/field-recordings/pits/microphone-switch-1-bsb-2026.ogg) | 0.6 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/microphone-switch-1-s2026.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Metal Belt Buckle Jingle](../../../app/assets/audio/field-recordings/pits/metal-belt-buckle-jingle-fs-331719.mp3) | 0.8 s | Stereo | [IndigoRay](https://freesound.org/people/IndigoRay/sounds/331719/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Metal Toolbox Handling](../../../app/assets/audio/field-recordings/pits/metal-toolbox-handling-fs-432429.mp3) | 37.4 s | Stereo | [WilliamJMeyer](https://freesound.org/people/WilliamJMeyer/sounds/432429/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Rummaging Through Rusty Tools](../../../app/assets/audio/field-recordings/pits/rummaging-through-rusty-tools-fs-761066.mp3) | 5.5 s | Stereo | [DannWillis](https://freesound.org/people/DannWillis/sounds/761066/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Footpaths and gates

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Outdoor Gate Latch Opening](../../../app/assets/audio/field-recordings/footpaths/outdoor-gate-latch-opening-fs-126041.mp3) | 1.6 s | Stereo | [mhtaylor67](https://freesound.org/people/mhtaylor67/sounds/126041/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Ranch Gate Metal Latch](../../../app/assets/audio/field-recordings/footpaths/ranch-gate-metal-latch-fs-710870.mp3) | 9.7 s | Stereo | [NapierFreesound](https://freesound.org/people/NapierFreesound/sounds/710870/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Steps in the short grass](../../../app/assets/audio/field-recordings/footpaths/steps-in-the-short-grass-bsb-0854.ogg) | 30.1 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/steps-in-the-short-grass-s0854.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Steps in the Grass, Slow](../../../app/assets/audio/field-recordings/footpaths/steps-in-the-grass-slow-bsb-1253.ogg) | 23.4 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/steps-in-the-grass-slow-s1253.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Footsteps on gravels #1](../../../app/assets/audio/field-recordings/footpaths/steps-on-gravels-bsb-0510.ogg) | 10.0 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/steps-on-gravels-s0510.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Footsteps on Gravels #4](../../../app/assets/audio/field-recordings/footpaths/footsteps-on-gravels-4-bsb-3216.ogg) | 23.6 s | Stereo | [Joseph SARDIN & Axeline T.](https://bigsoundbank.com/footsteps-on-gravels-4-s3216.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Gravel footstep (gravel)](../../../app/assets/audio/field-recordings/footpaths/oga-step-gravel.ogg) | 0.7 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Leaves footstep (leaves01)](../../../app/assets/audio/field-recordings/footpaths/oga-step-leaves01.ogg) | 0.4 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Leaves footstep (leaves02)](../../../app/assets/audio/field-recordings/footpaths/oga-step-leaves02.ogg) | 0.5 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Mud footstep (mud02)](../../../app/assets/audio/field-recordings/footpaths/oga-step-mud02.ogg) | 0.3 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Stone footstep (stone01)](../../../app/assets/audio/field-recordings/footpaths/oga-step-stone01.ogg) | 0.3 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Muddy Puddle Squelch Steps](../../../app/assets/audio/field-recordings/footpaths/muddy-puddle-squelch-steps-fs-376809.mp3) | 46.1 s | Stereo | [Alex_hears_things](https://freesound.org/people/Alex_hears_things/sounds/376809/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Wood footstep (wood01)](../../../app/assets/audio/field-recordings/footpaths/oga-step-wood01.ogg) | 0.2 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Wood footstep (wood02)](../../../app/assets/audio/field-recordings/footpaths/oga-step-wood02.ogg) | 0.2 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Wood footstep (wood03)](../../../app/assets/audio/field-recordings/footpaths/oga-step-wood03.ogg) | 0.3 s | Stereo | [TinyWorlds (edits of pdsounds.org recordings)](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Pasture and tractors

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Cow Moos #1](../../../app/assets/audio/field-recordings/pasture/cow-moos-bsb-0546.ogg) | 14.3 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/cow-moos-s0546.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Sheep #1](../../../app/assets/audio/field-recordings/pasture/sheep-1-bsb-2343.ogg) | 0.8 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/sheep-1-s2343.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Flock of Sheep and Cows](../../../app/assets/audio/field-recordings/pasture/flock-sheep-and-cows-bsb-3220.ogg) | 120.5 s | Stereo | [Joseph SARDIN & Axeline T.](https://bigsoundbank.com/flock-sheep-and-cows-s3220.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Tractor #1](../../../app/assets/audio/field-recordings/pasture/tractor-1-bsb-0132.ogg) | 75.6 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/tractor-1-s0132.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Small Tractor](../../../app/assets/audio/field-recordings/pasture/small-tractor-bsb-0499.ogg) | 22.2 s | Mono | [Joseph SARDIN](https://bigsoundbank.com/small-tractor-s0499.html) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Rain by surface

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Rain Popping on Leaves](../../../app/assets/audio/field-recordings/shelter/rain-popping-on-leaves-fs-577303.mp3) | 52.9 s | Stereo | [TRP](https://freesound.org/people/TRP/sounds/577303/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Rain Water Gutter Drops](../../../app/assets/audio/field-recordings/shelter/rain-water-gutter-drops-fs-180948.mp3) | 33.2 s | Stereo | [jc144940](https://freesound.org/people/jc144940/sounds/180948/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Rain on Metal Roof](../../../app/assets/audio/field-recordings/shelter/rain-on-metal-roof-fs-277453.mp3) | 78.9 s | Stereo | [Mafon2](https://freesound.org/people/Mafon2/sounds/277453/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Gentle Metal Roof Rain](../../../app/assets/audio/field-recordings/shelter/gentle-metal-roof-rain-fs-509113.mp3) | 10.4 s | Mono | [wlabarron](https://freesound.org/people/wlabarron/sounds/509113/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Freshwater shore

| Local audio | Length | Channels | Credit | Rights |
| --- | ---: | --- | --- | --- |
| [Gentle Lake Waves Lapping](../../../app/assets/audio/field-recordings/shore/gentle-lake-waves-lapping-fs-573191.mp3) | 94.4 s | Stereo | [TRP](https://freesound.org/people/TRP/sounds/573191/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [McClintock Bay Shore Water](../../../app/assets/audio/field-recordings/shore/mcclintock-bay-shore-water-fs-758708.mp3) | 41.5 s | Stereo | [SoundsLikeYukon](https://freesound.org/people/SoundsLikeYukon/sounds/758708/) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
