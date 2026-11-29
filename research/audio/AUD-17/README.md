# Field recording audition

[Play the 75-second stereo mix](field-audition.ogg). These are three edited listening sketches. The encounter times and camera position are fixed in this recording. The [integration plan](../../../docs/plans/field-ambience.md) describes how the simulator will make those decisions in flight.

| Time | Listen for |
| --- | --- |
| 0–24 s | A Colombian morning sketch. A copetón (rufous-collared sparrow) calls from the left, a meadowlark sings further right, and a house wren enters after a gap. The meadowlark source was recorded at Juan José Rondón Airport in Paipa. |
| 24–50 s | Wind moves into the canopy and tall grass. A soft fabric layer is followed by two short flag flaps from the right. At 44 s a fly passes left to right. |
| 50–75 s | A cricket bed, a nearer fall field cricket and a snowy tree cricket occupy different positions. At 68 s a mosquito passes right to left, then the evening settles back to crickets. |

## Club, parking and shelter

[Play the 55-second stereo club audition](club-audition.ogg). The listener stays at the field. The mix compresses the encounters and changes the weather for comparison. The [club plan](../../../docs/plans/field-ambience.md#vehicles-people-and-field-edges) specifies how often these events should be eligible during flight.

| Time | What to listen for | Source credits |
| --- | --- | --- |
| 0–12 s | A low rural background, a recorded stereo road pass, then one quiet double horn on the left at 9.5 s. | Joseph Sardin, [country town](https://bigsoundbank.com/country-town-1-s0869.html) and [car pass](https://bigsoundbank.com/car-passing-50km-h-3-s2987.html). mudflea2, [double horn](https://freesound.org/people/mudflea2/sounds/705723/). |
| 12–31 s | Footsteps approach over gravel on the right. A car door closes. At 20 s a parked car starts and leaves. Its recorded tail carries the change of distance. | Joseph Sardin, [gravel](https://bigsoundbank.com/steps-on-gravels-s0510.html), [door](https://bigsoundbank.com/car-door-4-s1526.html) and [Saxo departure](https://bigsoundbank.com/car-starting-and-departure-s0189.html). The scene pairs a Peugeot door with the Saxo as an editorial choice. |
| 31–40 s | A zipper and a short search through tools come from a pit bench to the left while the car fades out. | Joseph Sardin, [zipper](https://bigsoundbank.com/zip-7-s1862.html). DannWillis, [hand tools](https://freesound.org/people/DannWillis/sounds/761066/). |
| 38–55 s | Stereo rain on a metal roof grows, then water from a gutter on the right remains audible as the roof layer fades. | Mafon2, [metal roof](https://freesound.org/people/Mafon2/sounds/277453/). jc144940, [gutter](https://freesound.org/people/jc144940/sounds/180948/). |

All ten source clips in this mix carry [CC0](https://creativecommons.org/publicdomain/zero/1.0/). The recipe applies fades, excerpts, gains and stereo placement. The Ogg embeds attribution and source links.

## Mix credits

The following recordings were excerpted, faded, level-adjusted, placed in stereo and mixed for this audition. The Ogg also embeds credits, source pages and rights links. Full individual recordings are available in the [authoring library](../../../assets/audio/field-recordings/README.md).

| Contributor | Recordings used | Terms |
| --- | --- | --- |
| © GERMAN LEONEL SARMIENTO CRUZ | [Rufous-collared sparrow](https://www.inaturalist.org/observations/354936759) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| © ajott | [Eastern meadowlark](https://www.inaturalist.org/observations/125857788) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| © Juan Carlos Caicedo Hernández | [Southern house wren](https://www.inaturalist.org/observations/266750547) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Joseph Sardin / BigSoundBank | [Grass](https://bigsoundbank.com/wind-in-tall-grass-s0908.html), [trees](https://bigsoundbank.com/forest-wind-in-the-trees-s0904.html), [flag 2](https://bigsoundbank.com/flag-2-s1788.html), [flag 5](https://bigsoundbank.com/flag-5-s1791.html) | [CC0](https://bigsoundbank.com/licenses.html) |
| leonelmail, TRP and IanFSA, respectively | [Clothesline](https://freesound.org/people/leonelmail/sounds/330639/), [housefly](https://freesound.org/people/TRP/sounds/571077/), [mosquito](https://freesound.org/people/IanFSA/sounds/662970/) | [CC0](https://creativecommons.org/publicdomain/zero/1.0/) |
| kirill_levchenko and anna22, respectively | [Fall field cricket](https://www.inaturalist.org/observations/317174507), [snowy tree cricket](https://www.inaturalist.org/observations/243767214) | [CC0](https://creativecommons.org/publicdomain/zero/1.0/) |
| US National Park Service | [Crickets, Mojave National Preserve](https://www.nps.gov/subjects/sound/sounds-crickets.htm) | [NPS public-domain declaration](https://www.nps.gov/subjects/sound/gallery.htm) |

## Reproduction and scope

The [mix recipe](render_audition.py) records the source IDs, offsets, lengths, pans, levels and fades. It uses the existing [recording dependencies](../../../tools/audio/requirements-recordings.txt) and FFmpeg 7.1.1. Supply a fresh output file.

```sh
python research/audio/AUD-17/render_audition.py --ffmpeg /path/to/ffmpeg --out /scratch/field-audition.ogg
python research/audio/AUD-17/render_audition.py --scene club --ffmpeg /path/to/ffmpeg --out /scratch/club-audition.ogg
```

The Vorbis output decodes to 75 seconds at 48 kHz in stereo. Its decoded sample peak is −5.85 dBFS. In the finished mix, left-minus-right energy changes from +0.84 to −2.84 dB over the fly pass and from −6.34 to +1.75 dB over the mosquito pass. Windows of measurement are 44.30–44.75, 45.70–46.20, 68.20–68.70 and 69.30–69.80 seconds. This is an offline mix with independent fades and recorded wind. Measurements cover channel direction and digital headroom. In-flight audibility, comfort, repeat rate and device acceptance require the planned gameplay checks.

On 28 November 2026, the [import check](check_import.gd) passed for the initial **74/74 streams** in a clean, isolated project on Linux, using Godot 4.8-beta2 and the Dummy audio driver. The test pool request was `aud17_field_library_74_import_v2`. Each catalog path at `res://library/` loaded through ResourceLoader, with a playback length within 0.15 seconds of the decoded file. A separate full decode verified signal on every declared channel, distinct left and right signals in each wind bed, and all 74 upstream and 74 local SHA-256 values. The initial library occupied 31,259,531 bytes of audio, with 57 mono and 17 stereo files.

The expanded library passed the same Linux import check for **129/129 streams**, request `aud17_club_library_129_20261128`. The 55 additions occupy 24,246,461 bytes and total 19 min 44 s, with 31 stereo and 24 mono files. All 129 local hashes, channel counts, sample rates and decoded durations matched the catalog. Every channel contained signal. A second download verified the 48 distinct upstream hashes for this expansion, including the ZIP and its eight individual Ogg members. The club audition decoded to 55 seconds in stereo at 48 kHz with a sample peak of −4.67 dBFS. Left-minus-right energy was +1.49 dB during the double horn (9.5–10.5 s), −6.20 dB during the departure (20.5–23 s) and +3.92 dB at the bench (34.5–38 s). Both auditions reproduced byte-for-byte with the documented commands. Headphone and speaker acceptance in flight remain part of AUD-17.

## Flight integration verification

The subsequent flight integration loads the same catalog from `res://assets/audio/field-recordings/`. The Linux production-flight check in `aud17_flight_final_r2` verified the 129 streams and the parking, shelter, shoreline and environment bus connections. The corrected club pause and mixer retirement checks passed in `aud17_site_retirement_04_linux_20261128` and `aud17_wildlife_mixer_retirement_r4`. The corrected full soundscape regression passed on macOS in `aud17_soundscape_stream_types_r3`. These headless checks used the Dummy audio driver. The listening sketches above are offline examples.

## Sources for further auditions

Seven searches covered car horns, vehicle maneuvers, passing traffic, pit tools, footpaths, shelter rain and freshwater shorelines. Additional candidates worth comparing with the imported bank are listed below. The linked items in this table are listening leads outside the current library.

| Gap | Candidate and selection criterion |
| --- | --- |
| Wet grass and cart wheels | [Guy_Personface's heavy steps on wet grass](https://freesound.org/people/Guy_Personface/sounds/880335/) offer a single-surface alternative to the mixed wet-ground walk. [FartMuffin's shopping cart on gravel](https://freesound.org/people/FartMuffin/sounds/506286/) is a brief metallic texture. A recording of an actual model carrier on grass and gravel is still needed for a moving pit cart. |
| Roof construction | [archerjosiah's metal garden shed](https://freesound.org/people/archerjosiah/sounds/843483/) and [Petrosilia's plastic roof](https://freesound.org/people/Petrosilia/sounds/592993/) give contrasting materials from inside sheds. Record a short, open-sided pit shelter from the bench, pilot line and eave to match the stock field perspective. |
| After rain | [xkeril's courtyard drops](https://freesound.org/people/xkeril/sounds/628404/) and [HushAndHarmonyNow's fading rainfall](https://freesound.org/people/HushAndHarmonyNow/sounds/851881/) offer different release tails. The second contains distant thunder. [mickie_southpaw's gravel patio](https://freesound.org/people/mickie_southpaw/sounds/863746/) also contains construction and storm sounds. |
| Lake materials | Compare the imported sandy shore with [TRP's rocky bank](https://freesound.org/people/TRP/sounds/568819/) and [guyburns' pebbles in calm air](https://freesound.org/people/guyburns/sounds/464799/). [SoundsLikeYukon's floating dock](https://freesound.org/people/SoundsLikeYukon/sounds/760613/) includes moving hardware. |
