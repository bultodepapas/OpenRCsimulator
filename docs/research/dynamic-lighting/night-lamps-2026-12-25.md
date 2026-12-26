# Lamps at night, before Phase E

25 December 2026 · Evidence for [Phase E of the lighting plan](../../plans/dynamic-lighting.md#phase-e--night-and-lamps)

Four measurements decide the order of Phase E: when lamps come on, how bright they are drawn, which ones reach the turf on a Mac, and whether a beam would show in the air. Nothing in the game was changed.

**How.** Calculated with the game's own light ([light_by_hour.gd](../../../research/dynamic-lighting/light_by_hour.gd)) and a small script ([night_lamps.py](../../../research/dynamic-lighting/night_lamps.py)). Lens values and lamps per turf piece were read from a night flight at the Club field, started without a picture. **Not done:** no new pictures, no frame times, no pilot.

## When lamps come on

Each family asks a different question, and only one of them asks how dark it is.

| Family | On when | In a clear evening | Under Electrical Storm by day |
| --- | --- | --- | --- |
| Airplane, airship, toys | Sun below 6°, or 17:30 local time | 17,400 lx, or full sun in summer | Off |
| Helicopter | Sun from 3° down to −4°, or 17:30 | 8,500 to 95 lx | Off |
| Field, clubhouse, campfire | Sun from 3° down to −4° | 8,500 to 95 lx | Off |
| Drone race gates | Always on. They get stronger on screen as exposure rises, every frame (corrected on 26 December: the question about the sun, asked once when the course is built, only sets the first frame) | From exposure 1 to 1,000 | Weak |
| Race ground | Exposure above 2.2 | About 8,500 lx | **On and off with the sun's height:** exposure is 2.23 at 60°, 2.13 at 45°, 2.24 at 20° |
| Trucks | Until the driver switches them off | – | On |

Light on level ground, in lx, without moon:

| Sky | Sun 45° | 20° | 6° | 3° | 0° | −2° | −4° |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Classic | 118,000 | 57,600 | 17,400 | 8,520 | 2,130 | 567 | 95 |
| Overcast | 37,100 | 36,100 | 19,100 | 10,200 | 1,740 | 334 | 55 |
| Building storm | 21,600 | 20,300 | 10,700 | 5,730 | 1,030 | 189 | 31 |
| Electrical storm | 13,100 | 12,300 | 6,430 | 3,400 | 581 | 112 | 19 |

**Real switches are set far lower.** The FAA asks for airport obstruction lights to come on at 35 foot-candles (377 lx) and go off at 58 (624 lx), measured on the north sky ([AC 150/5340-30G](https://www.faa.gov/documentLibrary/media/Advisory_Circular/150_5340_30g.pdf)). So a storm of 13,000 lx never switches runway lights on by itself. A pilot who finds it gloomy does switch on the lamps of an aircraft or a clubhouse. One threshold for everything would be wrong in one of the two cases.

## How bright a lens is drawn

The intensity that each lens stands for, from its size, its brightness and the way its shader spreads it. Airplane values are those of the built-in kit; fitted bulbs can differ.

| Lamp | Drawn lens | Its real light | Limit on screen |
| --- | ---: | ---: | ---: |
| Airplane navigation | 10 cd | 60 cd | 2.5 |
| Airplane strobe | 19 cd | 60 cd | 2.5 |
| **Airplane landing light** | **10 cd** | **700 cd** | 2.5 |
| Helicopter navigation | 1.5 cd | 3 cd | 0.65 |
| **Helicopter landing light** | **1.9 cd** | **700 cd** | 0.65 |
| Outer flood | 770 cd | 6,000 cd | 4.0 |
| Inner flood | 260 cd | 2,000 cd | 4.0 |
| Runway stake | 5.2 cd | 5 cd | 1.0 |
| REIL | 50 cd | 40 cd | 2.0 |
| Rotating beacon | 18,900 cd | 15,000 cd | 2.0 |

- **The runway's own lamps agree with their light. Aircraft, helicopter and floods do not.** A landing light is drawn as a navigation lamp.
- **The hard limit hides the rest.** On the floodlit runway a navigation lamp sits on its limit up to 181 m, and an outer flood up to 1,200 m. Under a full moon both do so beyond the field. Up to that distance a lamp does not get dimmer, and its size on screen is a fixed 2 to 4 pixels. Nothing tells near from far, or 10 cd from 6,000 cd.
- A helicopter lamp is four times dimmer on screen than an airplane's, only because its author chose another limit.

### What real lamps for models give

*Added on 26 December.* uniLIGHT makes lamps for model aircraft and publishes lumens. Intensity is calculated: a head that spreads over more than 160° lies between an even half sphere (lm / 2π) and a flat emitter (lm / π).

| Lamp | Light | Beam | Intensity |
| --- | ---: | ---: | ---: |
| [4 W navigation, red](https://lindinger.at/en/RC-ELECTRONICS/SOUND-LIGHTING/LED-Lighting/LED-Lights-and-Strips-Flight/UNILIGHT-4W-MINI-FLASH-8MM-SHORT-RED/9713229) | 50 lm | >160° | 8 to 16 cd |
| [8 W navigation](https://lindinger.at/en/RC-ELECTRONICS/SOUND-LIGHTING/LED-Lighting/LED-Lights-and-Strips-Flight/UNILIGHT-10mm-Slim-Navigation-Light-4x2W-T-Fuse/9786966), red · green | 100 · 140 lm | >160° | 16 to 32 · 22 to 45 cd |
| The same head in white, and the [white flash of a double head](https://lindinger.at/en/RC-ELECTRONICS/SOUND-LIGHTING/LED-Lighting/LED-Lights-and-Strips-Flight/UNILIGHT-8W-DOUBLE-LIGHT-8MM-RED-WHITE/9713195) | 190 · 130 lm | >160° | 30 to 60 · 21 to 41 cd |
| [4 W spotlight with a lens](https://lindinger.at/en/RC-ELECTRONICS/SOUND-LIGHTING/LED-Lighting/LED-Lights-and-Strips-Flight/UNILIGHT-4W-SPOTLIGHT-WITH-LENS-600-WHITE/9708931) | 100 lm | 60° | 120 cd |

- **Navigation: 10 cd is right,** as the lens is drawn today. The 60 cd of the lamp table is not a navigation lamp.
- **Strobe: 60 cd is the top of this range,** and fits a bright flash.
- **Landing light: 700 cd needs a narrow beam.** The 60° spotlight gives 120 cd. With the same light in a 15° beam it would be about 1,900 cd, less what the lens loses.

### A halo that carries the difference

Glare in the eye and in a camera lens falls with about the third power of the angle. A halo's width therefore grows with the cube root of the light that arrives. Between 2 and 12 pixels, with a soft end:

| On the floodlit runway, 1080p | 20 m | 50 m | 100 m | 200 m | 400 m |
| --- | ---: | ---: | ---: | ---: | ---: |
| Span of the Ugly Stik, for scale | 88 px | 35 px | 18 px | 9 px | 4 px |
| Navigation, 10 cd | 6.4 | 5.0 | 4.1 | 3.5 | 3.0 |
| Strobe, 60 cd | 7.9 | 6.4 | 5.3 | 4.4 | 3.6 |
| Landing light, 700 cd | 9.7 | 8.4 | 7.3 | 6.1 | 5.1 |
| Outer flood, 6,000 cd | 10.7 | 9.8 | 9.0 | 7.9 | 6.8 |

A navigation lamp keeps today's 4 pixels at 100 m, so the aircraft stays as readable as now.

**Exposure must not drive the size directly.** Exposure rises 2,000 times between a floodlit runway and a moonless night. If the size followed it, at 100 m all halos would grow to 9 to 12 pixels, and the strongest two would differ by 0.7%. With exposure to the power 0.25 they still differ by at least 4%.

### By day

A lens spread over one pixel, against a sunlit grey card at 0.127:

| Lamp | 50 m | 100 m | 200 m |
| --- | ---: | ---: | ---: |
| Navigation | 0.10 | 0.03 | 0.01 |
| Strobe | 0.61 | 0.15 | 0.04 |
| Landing light | 7.1 | 1.8 | 0.44 |

True values give a true answer by themselves: in full sun a landing light can be seen from 200 m, and a navigation lamp cannot be seen from 50.

## Lamps that miss a slot on Mobile

Mobile (the default on a Mac) lights one mesh with eight spots and drops the weakest. The engine counts a lamp when its **box** touches the mesh's box. Many of these lamps never shine on that mesh.

| Turf piece | Spots counted | Spots that reach it |
| --- | ---: | --- |
| West threshold, 3 pieces | 8 | 5: two floods, landing light, one stake with two faces |
| East threshold, 3 pieces | 8 | 5: the same |
| Middle, beside the runway | 8 | 5: four floods, landing light |
| Middle of the runway, 3 pieces | 6 | 3 to 5 |
| Pit line, 3 pieces | 8 | 2: the shelter lamps |

The aircraft stood at the runway start with only its landing light. Its tip lights and strobe add three more, which gives [the 9 to 11 counted before](exposure-2026-12-23.md#stake-pools-that-mobile-drops). The weakest lamps, the stakes, then go dark.

At each threshold three lamps are counted for nothing: the two floods that point at the other end, and the rotating beacon, whose beam points 5° up. Without them 5 + 3 = 8, exactly the limit. **Every lamp of a normal aircraft fits, with no place to spare.** An aircraft with two landing lamps needs nine. The engine checks a lamp's layer mask before it counts the lamp (`renderer_scene_cull.cpp`), so this costs nothing to draw.

On Compatibility a mesh takes 16 spots, but one frame holds only 32 spots and 32 omnis. The Club field at night uses 24 and 21.

## A beam in the air

Light scattered toward someone who looks at a landing light's beam from the side, 5 m ahead of the lamp:

| Air | Floodlit runway | Full moon | No moon, floods off |
| --- | ---: | ---: | ---: |
| Clear (the default, 23 km) | 0.00002 | 0.001 | 0.04 |
| Haze, 10 km | 0.00005 | 0.003 | 0.09 |
| Morning mist | 0.0004 | 0.02 | 0.7 |
| *Grass around it, for comparison* | *0.06 where the floods shine* | *0.016* | *0.003* |

A true beam shows only in mist or on a moonless field without floods. On the default night flight nobody would see it. That makes it the last step of Phase E, and optional.

## Other findings

- **Real lamps on stakes, REIL, beacon and fireflies exist only in airplane flights.** [main.gd](../../../app/main.gd) installs them; helicopter, drone, airship and truck sessions build the same field without them. Green Paradise has no field lamps at all.
- **Soft edges are half done.** Exhaust and smoke already fade where they meet the ground, from Medium detail. Crash smoke and dust, flames and truck dust do not.
- **The trucks' hidden fill light** (`NightSkyFill`) was a stand-in until exposure followed the view, which it now does.
- **Truck tail pool.** [ground_lamps.gd](../../../app/vehicles/ground/ground_lamps.gd) leaves it out on Compatibility because it still counts eight lamps per mesh.
- The guide said that a dark storm by day turns no lamp on. The race ground is the exception.
