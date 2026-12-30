# Fleet tables, 30 December 2026

Snapshot of the installed data at commit `d989a2a1d`, taken for the [vehicle audit](README.md). Use it to compare a new vehicle with its neighbours. Current data always wins. Which mechanism each airplane uses is in the [ledger profile](../../../research/fixed-wing-unification/fleet_profile.json).

## Airplanes

Speeds in m/s, angles in degrees, lengths in metres. Rotation radii are 2k/b, 2k/L and 2k/mean.

| Airplane | Mass kg | Span | kg/m² | Aspect ratio | Stall | Start ÷ stall | CL max | CG % MAC | Static margin % | Tail volume | Fin volume | Rotation radii x / y / z |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| a10 thunderbolt | 24.7 | 2.78 | 21.1 | 6.62 | 16.8 | 1.97 | 1.2 | 27.3 | 18.3 | 0.563 | 0.0844 | 0.258 / 0.447 / 0.495 |
| big gasser 123 | 13 | 2.64 | 10.3 | 5.56 | 12.6 | 1.75 | 1.05 | 30.1 | 19.9 | 0.666 | 0.0642 | 0.27 / 0.429 / 0.474 |
| extra 300 electric | 0.802 | 1.03 | 4.21 | 5.56 | 8.01 | 1.75 | 1.05 | 35.9 | 14.2 | 0.651 | 0.0628 | 0.273 / 0.448 / 0.492 |
| f4u corsair 250 | 21.5 | 2.78 | 14.9 | 5.36 | 14.4 | 1.6 | 1.16 | 39.7 | 12.1 | 0.462 | 0.0304 | 0.312 / 0.467 / 0.523 |
| glider trainer | 0.9 | 1.8 | 2.63 | 9.47 | 6.03 | 1.66 | 1.16 | 25 | 35.9 | 0.837 | 0.0296 | 0.299 / 0.386 / 0.467 |
| minuet e | 5.5 | 4.2 | 4.95 | 15.9 | 8 | 1.5 | 1.24 | 25 | 31.3 | 0.639 | 0.017 | 0.311 / 0.358 / 0.476 |
| gp extra 300s 60 | 3.82 | 1.63 | 7.96 | 5.51 | 11 | 2 | 1.05 | 32.2 | 16.2 | 0.502 | 0.0496 | 0.259 / 0.414 / 0.46 |
| guaro3d twin porter | 2.04 | 1.6 | 6.4 | 8.01 | 9.24 | 1.41 | 1.2 | 37.8 | 12.8 | 0.651 | 0.0411 | 0.31 / 0.51 / 0.53 |
| impulso xl | 2.08 | 1.5 | 3.06 | 3.31 | 6.67 | 1.95 | 1.1 | 32.7 | 2.53 | 0.344 | 0.0642 | 0.286 / 0.401 / 0.483 |
| jensen ugly stik 60 | 2.88 | 1.52 | 6.2 | 5 | 9.5 | 1.58 | 1.1 | 37 | 7.59 | 0.494 | 0.0514 | 0.263 / 0.539 / 0.564 |
| mega stick | 9.25 | 2.06 | 10.5 | 4.83 | 12.4 | 1.62 | 1.1 | 22 | 18.8 | 0.423 | 0.0345 | 0.24 / 0.565 / 0.589 |
| mega stick aft sweep | 9.96 | 2.07 | 11.3 | 4.85 | 12.8 | 1.56 | 1.1 | 21.3 | 18.1 | 0.375 | 0.0306 | 0.234 / 0.599 / 0.62 |
| mega stick biplane | 10.7 | 2.4 | 6.08 | 3.26 | 9.4 | 2.13 | 1.1 | 23.9 | 8.71 | 0.125 | 0.0151 | 0.283 / 0.505 / 0.512 |
| mega stick forward sweep | 9.16 | 2.07 | 10.4 | 4.85 | 12.3 | 1.63 | 1.1 | 22.7 | 18.4 | 0.43 | 0.0349 | 0.243 / 0.54 / 0.57 |
| mega stick glider | 9.95 | 3.07 | 7.6 | 7.2 | 10.5 | 1.9 | 1.1 | 22.2 | 13.2 | 0.283 | 0.0155 | 0.26 / 0.541 / 0.519 |
| mega stick low wing | 9.47 | 2.07 | 10.7 | 4.85 | 12.5 | 1.6 | 1.1 | 22.1 | 18.2 | 0.407 | 0.0331 | 0.24 / 0.567 / 0.593 |
| moonrunner x99 | 3.13 | 2.1 | 4.18 | 5.88 | 7.98 | 1.6 | 1.05 | 27.6 | 4.38 | – | 0.0151 | 0.309 / 0.453 / 0.508 |
| p51d mustang 120 | 21.5 | 2.82 | 15.7 | 5.79 | 15.7 | 1.6 | 1.02 | 37.6 | 8.32 | 0.444 | 0.0462 | 0.299 / 0.459 / 0.515 |
| sebart avanti s a200 | 11.4 | 2 | 16.3 | 5.7 | 17.5 | 1.66 | 0.85 | 34.3 | 11.2 | 0.478 | 0.0706 | 0.245 / 0.394 / 0.468 |
| stik electric 6s | 2.6 | 1.52 | 5.6 | 5 | 9.03 | 1.66 | 1.1 | 37 | 3.81 | 0.486 | 0.0506 | 0.273 / 0.396 / 0.458 |
| stik glow 55ax 2t | 2.77 | 1.52 | 5.96 | 5 | 9.31 | 2.15 | 1.1 | 37 | 11.7 | 0.502 | 0.0522 | 0.269 / 0.504 / 0.537 |
| stik glow 61fx 2t | 3.03 | 1.52 | 6.52 | 5 | 9.74 | 2.05 | 1.1 | 37 | 11 | 0.501 | 0.0521 | 0.257 / 0.53 / 0.554 |
| stik glow fs64v 4t | 2.63 | 1.52 | 5.65 | 5 | 9.07 | 2.21 | 1.1 | 37 | 9.01 | 0.497 | 0.0517 | 0.277 / 0.51 / 0.545 |
| turbo lumber evolution | 2.19 | 1.55 | 6.7 | 7.39 | 8.19 | 1.6 | 1.6 | 28.2 | 26 | 0.66 | 0.0322 | 0.267 / 0.464 / 0.475 |

| Look at | Why it is unusual |
| --- | --- |
| Mega Stick aft and forward sweep, aileron throw | Data error. See the [audit](README.md#flight-and-physics) |
| Turbo Lumber, CL max 1.6 | Weak estimate without flaps. Its stall speed is probably 10–15 % low |
| Impulso margin 2.5 % | Intended for 3D flight |
| Gliders, biplane, MoonRunner tail or fin volume | Different layout or reference area |
| Mega Stick propeller clearance of 6–14 mm | Owner's choice of propeller |

Throws and Normal rates are aileron / elevator / rudder. Helix is pb/2V at full aileron. Static thrust of the Extra 300S and the glow Stiks comes from placeholder tables, so ignore their ratio.

| Airplane | Thrust ÷ weight | Full throw | Normal ÷ full | Servo time s | Helix | Roll at Normal °/s | Tip Mach | Propeller clearance, level | Nose-over angle |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| a10 thunderbolt | 0.758 | 13.2/25.3/20.5 | 0.85/0.75/0.85 | 0.14 | 0.109 | 126 | – | – | 10.2 |
| big gasser 123 | 2.09 | 35.0/35.0/35.0 | 0.57/0.31/0.57 | 0.1 | 0.405 | 221 | 0.733 | 0.0844 | 21.2 |
| extra 300 electric | 1.68 | 30.0/35.0/35.0 | 0.21/0.28/0.42 | 0.14 | 0.347 | 112 | 0.388 | 0.0573 | 24.7 |
| f4u corsair 250 | 1.3 | 15.5/11.2/25.9 | 0.8/0.8/0.66 | 0.18 | 0.0738 | 55.9 | 0.501 | 0.149 | 11.3 |
| glider trainer | – | 16/20/28 | 0/0/0 | 0.14 | 0.0985 | 62.7 | – | – | – |
| minuet e | – | 18/17/25 | 0/0/0 | 0.19 | 0.116 | 37.9 | – | – | – |
| gp extra 300s 60 | 1.1 | 17.6/23.9/30.0 | 0.39/0.59/0.58 | 0.14 | 0.182 | 111 | 0.523 | 0.114 | 17.8 |
| guaro3d twin porter | 1.76 | 18.0/22.0/25.0 | 1.0/0.4/0.47 | 0.14 | 0.18 | 168 | 0.295 | 0.102 | 30.5 |
| impulso xl | 2.44 | 45.0/55.0/50.0 | 0.31/0.22/0.48 | 0.12 | 0.611 | 189 | 0.486 | 0.0838 | 32.1 |
| jensen ugly stik 60 | 1.46 | 20.0/20.0/25.0 | 0.56/0.5/0.67 | 0.14 | 0.129 | 80.9 | 0.523 | 0.1 | 22.6 |
| mega stick | 2.73 | 38.4/42.2/31.3 | 0.45/0.49/0.5 | 0.12 | 0.248 | 123 | 0.634 | 0.00588 | 23.2 |
| mega stick aft sweep | 2.53 | 16.9/42.2/31.3 | 0.45/0.49/0.5 | 0.12 | 0.109 | 54.1 | 0.634 | 0.0137 | 22.1 |
| mega stick biplane | 2.35 | 37.9/42.2/31.3 | 0.45/0.49/0.5 | 0.12 | 0.276 | 118 | 0.634 | 0.0135 | 18.4 |
| mega stick forward sweep | 2.75 | 58.5/42.2/31.3 | 0.45/0.49/0.5 | 0.12 | 0.377 | 187 | 0.634 | 0.0136 | 22 |
| mega stick glider | 2.53 | 38.5/42.2/31.3 | 0.45/0.49/0.5 | 0.12 | 0.15 | 50.2 | 0.634 | 0.00588 | 23.1 |
| mega stick low wing | 2.66 | 37.9/42.2/31.3 | 0.45/0.49/0.5 | 0.12 | 0.245 | 121 | 0.634 | 0.0135 | 22 |
| moonrunner x99 | 1.13 | 23.3/19.5 | 1.0/1.0/0 | 0.075 | 0.138 | 95.9 | 0.497 | – | – |
| p51d mustang 120 | 1.12 | 18.0/15.0/30.0 | 0.78/0.8/0.67 | 0.18 | 0.109 | 86.4 | 0.503 | 0.179 | 18.5 |
| sebart avanti s a200 | 0.82 | 30.0/30.0/30.0 | 0.5/0.5/0.8 | 0.11 | 0.236 | 196 | – | – | 25.5 |
| stik electric 6s | 1.44 | 20.0/20.0/25.0 | 0.56/0.5/0.67 | 0.14 | 0.129 | 80.9 | 0.501 | 0.101 | 20.1 |
| stik glow 55ax 2t | 2.07 | 20.0/20.0/25.0 | 0.56/0.5/0.67 | 0.14 | 0.129 | 108 | 0.61 | 0.0985 | 24.8 |
| stik glow 61fx 2t | 1.39 | 20.0/20.0/25.0 | 0.56/0.5/0.67 | 0.14 | 0.129 | 108 | 0.523 | 0.1 | 24.6 |
| stik glow fs64v 4t | 2.39 | 20.0/20.0/25.0 | 0.56/0.5/0.67 | 0.14 | 0.129 | 108 | 0.547 | 0.0728 | 23.3 |
| turbo lumber evolution | 1.03 | 34.5/17.9/18.4 | 0.75/0.75/0.67 | 0.14 | 0.241 | 175 | 0.404 | 0.116 | 11.6 |

## Ground vehicles

Sag, frequencies, power and speed are computed from the data.

| | MT8 | Monster Car 2 | Sendero 318 | Névé 360 |
| --- | --- | --- | --- | --- |
| Drive | electric 4WD | nitro 4.6 cm³, 8.60:1 | electric + ESC speed loop | two belts |
| Mass, sprung + 4 × corner, kg | 4.80 + .72 = 5.52 | 4.95 + 2.07 = 7.03 | 1.80 + .64 = 2.44 | 2.60 + .60 = 3.20 |
| Wheelbase × track, m | .420 × .430 | .400 × .400 | .318 × .212 | .152 × .240 |
| Tire radius, m | .100 | .087 | .058 | .0267 (roller) |
| CG height, m; track/2h | .165; 1.30 | .108; 1.86 | .083; 1.28 | .073; 1.65 |
| Spring / tire rate, N/m | 900 / 6500 | 237 + 12.1 N preload / 6000 | 465 / 3600 | 1100 / 7000 |
| Sag, body frequency, damping ratio | 13 mm, 4.1 Hz, .68 | 0 mm, 2.2 Hz, .35–.56 | 9.5 mm, 4.8 Hz, .66 | 0.5 mm, 6.1 Hz, .56–.80 |
| Bump / droop, mm | 50 / 70 | 36 / 44 | 21 / 6 | 9 / 4 |
| Peak power; W/kg | 624 W; 113 | 1944 W; 277 | 19.8 W; 8 | 20.7 W; 6.5 |
| Geared top speed, m/s | 12.0 | 42.4 | 2.5 | 3.1 |
| Grip scale, rolling | .90, .035 | .90, .035 | 1.15, .035 | 1.05, .085 |
| Stall force / weight | 3.8 | .73 | 1.33 | .86 |
| Energy | never runs out (documented) | .100 kg, 86 s at peak power | never runs out | never runs out |

## Boats

Computed on calm water at full throttle with the reference hull.

| | Sprint 460 | Manta Electric 5.0 / 3.5 Ah | Manta Nitro |
| --- | --- | --- | --- |
| Mass, kg | .70 | 1.80 / 1.67 | 1.61 dry, 1.871 full |
| Displaced at rest, L | .701 | 1.80 / 1.67 | 1.87 |
| Drive | 2500 rpm/V, 3S 1.3 Ah, 28 mm prop, 73 % duty, 16 A | 1300 rpm/V, 4S, 44 mm, 26 A | clutch 640–1050 rad/s, 300 mL |
| Speed | 6.6 m/s (steady) | 10.4 / 10.7 after 8 s, still rising slightly | 13.8 after 8 s, still rising |
| Running trim, bow up positive | −0.9° | −0.3° | −0.3° |

## Floatplane

The Heron 110 in its three installations, computed.

| | G30 | N120 | E6S |
| --- | --- | --- | --- |
| Mass, kg | 7.019 | 6.798 | 7.213 |
| CG aft of leading edge, % mean chord | 31.8 | 30.3 | 32.5 |
| Step behind CG, mm | 7.5 | 12.8 | 5.0 |
| Keel draft / deck freeboard, level, mm | 59 / 57 | 58 / 58 | 60 / 56 |
| Total float volume ÷ displaced | 3.1 | 3.2 | 3.0 |
| Propeller tip above water, mm | 112 | 139 | 99 |
| Wing loading, N/m²; stall at CL 1.4, m/s | 70; 9.0 | 68; 8.9 | 72; 9.2 |
| Static thrust ÷ weight | 1.40 | 1.36 | not computed |

## Rotors and blimp

| Quantity | X-Cell .60 | HX-700 (lab) | FPV 5" | Blimp |
| --- | ---: | ---: | ---: | ---: |
| Mass, kg | 8.2 | 5.2 | 0.545 | 3.065 displaced; +0.08 heavy by default |
| Disc loading, N/m² | 43 | 33 | 101 hover, 1,831 full | 96 side prop |
| Tip Mach | 0.38 | 0.45 | 0.18 hover, 0.75 full | – |
| Hover pitch or duty | 5.5° of 12.6° | 3.4° of 13.8° | 0.186 duty | – |
| Thrust-to-weight | 2.65 (CT cap) | 6.4 | 18.1 | 0.23 axial (6.8 N / 30 N) |
| Hover power | 1,300 W of 1,800 | 1,000 W of 3,500 | 52 W shaft, 77 W electric | – |
| Figure of merit | 0.32 | 0.23 | 0.66 | 0.60 side prop |
| Endurance | No energy model | No energy model | ~15 min hover to 80 % | ~14 min full throttle, 24.4 Wh |
| Speed | – | – | 57 m/s level (documented run) | 6–7 m/s |
| Turn rate | Yaw ≤ 86°/s | Yaw ≤ 229°/s | 670°/s | 18°/s at 4 m/s, 36°/s hover (documented run) |

- The quad's 18:1 comes from a static fit extended past its last bench row. The vendor's row gives about 15.7:1.
- Both helicopter figures of merit are low. Real ones are roughly 0.5–0.7. Do not size a battery from this hover power.
- The X-Cell cannot hold full collective: it needs about 2,160 W and the drive gives about 1,500 W.

## Models

No triangle budget covers the fleet. The glider has its own, 15,000.

| Model | Triangles | Surfaces | Materials | Textures | MB |
| --- | ---: | ---: | ---: | --- | ---: |
| A-10 (newest) | 175,198 | 70 | 9 | external paint 4096 / 2048 / 1024 | 6.8 |
| Impulso XL (newest) | 496,220 | 236 | 27 | embedded, up to 4800×1200 | 19.0 |
| Extra 300 EP | 1,189,741 | 313 | 81 | up to 4096×2048 | 47.9 |
| Big Gasser (4 GLBs) | 359,102–526,000 | 85+ | 34 | 512² max | 11.2–23.1 |
| F4U (13 GLBs) | 337,664 | 57–58 | 14–15 | 5–8 × 2048² | 19.6–27.6 |
| P-51 | 222,290 | 259 | 37 | none | 5.3 |
| Twin Porter | 147,490 | 65 | 5 | 3 × 512² | 8.9 |
| Avanti | 146,652 | 105 | 26 | 2048² | 9.9 |
| Mega Stick (6) | 80,000–100,000 | 18–23 | 4 | 1 × 2048² | 3.4–4.2 |
| Turbo Lumber | 42,519 | 49 | 10 | none | 1.3 |
| MoonRunner | 38,504 | 24 | 9 | 4 × 2048² | 11.9 |
| Glider | 14,224 | 17 | 2 | none | 0.6 |
| Heron | 2,636 | 52 | 6 | none (simple shape) | 0.2 |
| HX-700 articulated | 345,236 | 208 | 30 | up to 8192×880 | 11.0 |
| Blimp (4 GLBs) | 211,718–223,249 | 54–82 | 23–39 | ≤ 2048×1024 | 7.7–8.3 |
| Monster Car 2 | 686,544 | 441 | 43 | 3 × 4096² | 15.2 |
| Sendero 318 | 202,039 | 153 | 13 | | 6.9 |
| Névé 360 | 134,834 | 35 | 9 | | 6.1 |
| MT8 Bisonte | 92,464 | 169 | 25 | | 2.4 |
| Manta 720 / Sprint 460 | 22,914 / 7,046 | 23 / 8 | 11 / 3 | | 0.8 / 0.3 |
| ION R5 / FPV5 frame | 56,548 / 38,032 | 55 / – | 32 / – | | 2.0 / 0.8 |

## Damage and repair costs

Prices are for all the parts in the profile. Of 465 priced parts, 398 are estimates, 56 are close substitutes and 11 are exact products.

| Route | kg | Hull / gear points | Parts (qty>1) | Zones | Total | Sections | Class |
| --- | --- | --- | --- | --- | --- | --- | --- |
| jensen-das-ugly-stik-60 | 2.88 | 26 / 3 | 16 (1) | 30 | $954 | node names | wood |
| stik-glow-61fx-2t | 3.03 | 26 / 3 | 16 (1) | 30 | $954 | node names | wood |
| stik-glow-55ax-2t | 2.77 | 26 / 3 | 16 (1) | 30 | $954 | node names | wood |
| stik-glow-fs64v-4t | 2.63 | 26 / 3 | 16 (1) | 30 | $1,261 | node names | wood |
| stik-electric-6s | 2.60 | 26 / 3 | 20 (1) | 30 | $989 | node names | wood |
| gp-extra-300s-60 | 3.82 | 10 / 3 | 21 (2) | 14 | $1,098 | node names | wood |
| extra-300-electric | 0.80 | 13 / 3 | 15 (2) | 17 | $393 | glTF | wood |
| impulso-xl | 2.08 | 16 / 3 | 20 (1) | 20 | $595 | glTF + adapter | wood |
| guaro3d-twin-porter | 2.04 | 13 / 3 | 18 (3) | 17 | $452 | glTF | wood |
| big-gasser-123 | 12.97 | 15 / 3 | 29 (0) | 19 | $6,905 | glTF; no engine or canopy section | wood |
| mega-stick | 9.25 | 29 / 3 | 23 (0) | 33 | $4,718 | glTF | wood |
| mega-stick-low-wing | 9.47 | 29 / 3 | 23 (0) | 33 | $4,718 | glTF | wood |
| mega-stick-forward-sweep | 9.16 | 29 / 3 | 23 (0) | 33 | $4,718 | glTF | wood |
| mega-stick-aft-sweep | 9.96 | 29 / 3 | 23 (0) | 33 | $4,718 | glTF | wood |
| mega-stick-glider | 9.95 | 29 / 3 | 23 (0) | 33 | $4,718 | glTF | wood |
| mega-stick-biplane | 10.71 | 41 / 3 | 26 (0) | 45 | $5,488 | glTF | wood |
| p51d-mustang-120 | 21.5 | 14 / 3 | 26 (4) | 18 | $8,937 | adapter | wood |
| f4u-corsair-250 | 21.5 | 23 / 3 | 31 (4) | 27 | $12,644 | glTF | composite |
| sebart-avanti-s-a200-p100rx | 11.44 | 13 / 3 | 20 (3) | 16 | $9,625 | glTF + triangle map | composite |
| a10-thunderbolt | 24.74 | 17 / 3 | 27 (3) | 20 | $15,974 | glTF | composite |
| turbo-lumber-evolution | 2.19 | 17 / 3 | 14 (2) | 21 | $606 | glTF + triangle map | foam |
| moonrunner-x99 | 3.13 | 28 / 0 | 19 (0) | 29 | $1,735 | glTF | foam |

Cars, boats and the Heron have no prices. The quad, blimp, gliders and helicopter have a short report.

## Looks and extras

Paints counts stock finishes besides the factory one. Slots are paint / marking / smoke / authored light anchors. Zero anchors is not a gap, because night lights fit themselves to the shape.

| Vehicle | Paints | Slots | Explore pack | FPV | Player kit | Toy-parachute seat | Blades (sound) |
| --- | ---: | --- | --- | --- | --- | --- | ---: |
| Stik glow ×4 | 4 | 4/1/5/2 | no | yes | yes | yes | 2 |
| Stik electric | 4 | overlay | no | yes | yes | yes | 2 |
| Extra 300S | 1 | 4/1/4/2 | no | yes | yes | yes | 2 |
| Extra 300 EP | 1 | 4/0/4/0 | no | yes | yes | no, clearance | 2 |
| Impulso XL | 0 | 4/0/4/0 | no | yes | no | no, not measured | 2 |
| Big Gasser | 6 + 3 GLB | 0/0/5/0 | no | yes | yes | yes | 2 |
| Mega Stick ×6 | 61 | 0/0/5/0–4 | yes + engine | yes | yes | yes | 3 |
| Twin Porter | 2 | 3/0/5/0 | no | yes | yes | no, clearance | 3 |
| P-51 | 5 | 4/0/5/0 (+4 in root) | no | yes | yes | yes | 4 |
| F4U | 13 GLB liveries | 4/1/5/0 | no | yes | yes | yes | 3 |
| Avanti | 9 | 3/0/4/0 | no | yes | yes | yes | turbine |
| A-10 | 0 | 4/0/3/6 | no | yes | no | no, not measured | turbine |
| Turbo Lumber | 5 | 4/1/4/0 (+9 in root) | no | yes | yes | yes | 3 |
| MoonRunner | 2 GLB liveries | 2/0/3/1 | no | yes | yes | no, belly lander | 2 |
| Glider | 6 | 0/0/5/2 | no | not in this file | no | no | none |
| Heron ×3 | 3 | none | no | no | no | no | own |
| HX-700 | 6 | own lights | no | own camera | yes | no | 2, fixed |
| Blimp | 7 + 3 GLB | own | no | yes | no | no | own |
| FPV5 quad | 3 | none | no | yes | no | no | bank |
| Sprint / Manta E / Manta N | 2 / 3 / 0 | none | no | – | no | no | 2 / 3 / 3 |
| Névé / Sendero / MT8 / Monster | 7 / 2 / 4 / 5 | none | no | lens views | no | no | own |
