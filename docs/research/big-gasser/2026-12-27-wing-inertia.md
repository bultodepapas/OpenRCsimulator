# Big Gasser 123 · Wing mass and roll response

27 December 2026 · [BG-02 and BG-09](../../plans/big-gasser.md) · Scripted simulator flights

**The Gasser now starts rolling a little sooner and carries less roll through neutral.** The mass estimate puts the carbon joiner near the centre and distributes the remaining panel mass along the taper. At full aileron the first 90° took 0.38 s instead of 0.39 s. The next second carried the airplane another 40.9° instead of 42.4°. A pilot still needs to lead the stop. The left snap lost more heading, and the steep harrier remains out of reach.

## What the physical evidence supports

The [Extreme Flight 104-inch Extra NG sheet](https://extremeflightrc.com/cdn/shop/files/DATASHEET_104_Extra_NG_3cb0eca5-c117-4b60-9b65-5979bd3358b4.pdf?v=7463632038284693398) lists a GP-123 option, 27–29 lb and a 38 × 1180 mm wing tube. The fictional Gasser weighs 28.6 lb with fuel. Its 2.6416 m span and 1.2556 m² area give an aspect ratio of 5.56 and a mass loading of 10.33 kg/m². The existing [28×10 shaft model](2026-12-16-flight-audit.md) gives about 266 N static against 127 N weight. The trials kept that power, the 30°/35°/35° stops, servo motion and the [BG-14 wing and tail laws](2026-12-25-post-stall-trial.md). Larger real-world throws need clearance and linkage evidence for this airframe.

The [Gator RC GC1008 tube and sleeve](https://www.gator-rc.com/products/gator-rc-1-5-inch-carbon-fiber-wing-tube-and-sleeve-gc1008) are listed at 394 g for 38.1 × 1220 mm. Scaling by length gives **381 g for the whole joiner assembly**. This is a proxy. Different wall thickness, sleeve coverage and reinforcement could change the mass materially. The two 1.210 kg inventory groups already include the tube and ailerons. The four aileron servos have their own stations.

For each half, distribute half the joiner uniformly from the centreline to 0.590 m. Distribute the remaining 1.019 kg in proportion to local chord from the fuselage side at 0.0986 m to the tip at 1.3208 m. Root and tip chords are 0.6217 and 0.3290 m. For exposed length L and inboard and tip chords a and b, the first two moments of distance s from the fuselage side are

- E[s] = L(a + 2b) / (3(a + b))
- E[s²] = L²(a + 3b) / (6(a + b)).

Translate both moments to the centreline and combine them by mass with the half tube. The [generator](../../../research/big-gasser/build_aircraft.py) represents each side by a uniform box with centre E[y] and width √(12 Var[y]). These are equivalent dimensions for the [inventory inertia calculation](../../../app/physics/aircraft_data.gd). They do not set the mesh, collision hull or aerodynamic span. The [independent strip sum](../../../research/big-gasser/test_build_aircraft.py) checks both moments on each side.

| Full tank | Before | After |
| --- | ---: | ---: |
| Absolute panel centre / box width, m | 0.630 / 1.240 | 0.5943 / 1.2160 |
| Roll inertia, kg·m² | 1.7684 | 1.6509 |
| Pitch inertia, kg·m² | 2.9442 | 2.9442 |
| Yaw inertia, kg·m² | 4.4177 | 4.3001 |
| Mass / CG aft of root leading edge, kg / mm | 12.973 / 160.52 | 12.973 / 160.52 |

A 6.65% decrease in roll inertia predicts about 7.1% more initial acceleration for equal roll torque with coupling neglected. Aerodynamic damping still limits steady rate. A 200 g joiner at the same total mass would give 1.728 kg·m². Weigh the tube, sleeves and bare panels separately before narrowing that uncertainty.

Two flight studies give useful checks on the radius of gyration divided by span, √(Ixx / mass) / span. [Ragheb, Dantsker and Selig, Table 1](https://m-selig.ae.illinois.edu/pubs/RaghebSelig-2013-AIAA-2013-2806-StallSpin.pdf#page=4) give 0.112 for a 17.01 kg electric Extra 260. [Leong, Table 3-1 and Appendix A](https://kuscholarworks.ku.edu/entities/publication/b0f2f081-04f2-49f7-8714-987158fcfe4f) gives 0.145 for the Yak-54 using the appendix's 26.84 lb and 1.0886 slug·ft². The Gasser moves from 0.140 to 0.135. Both estimates fall between these examples. Neither study determines the Gasser's inertia. Leong §5.3.4 also explains why a half-second pilot input cannot directly calibrate a simulated step response.

## Flight comparisons

The [v7 flight cards](../../../research/flight-test/README.md) used calm standard air and the same scripted inputs or feedback laws at 240 Hz. These commands are downstream of transmitter conditioning. Closed-loop commands can differ as the airplane responds. The roll step releases at 90° of integrated body roll. Its peak before release differs from the peak during a complete roll.

| Aircraft | Entry m/s | Full step peak °/s | Time to 63% s | Time to 90° s | Roll after release ° |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik | 15 | 122.5 | 0.125 | 0.93 | 18.4 |
| Great Planes Extra 300S .60 | 22 | 277.0 | 0.133 | 0.44 | 34.6 |
| Gasser before | 22 | 335.1 | 0.125 | 0.39 | 42.4 |
| Gasser after | 22 | 336.0 | 0.121 | 0.38 | 40.9 |
| Extra 300 EP | 14 | 547.3 | 0.129 | 0.28 | 63.5 |

Each uses its configured start speed. At 100 ms into the full step the Gasser reached 168.5°/s, up from 161.2°/s. The 63% time shift is one physics tick. The other aircraft illustrate differences in handling at their own trims.

| Test | Before | After |
| --- | --- | --- |
| Roll after release at 25% / 50% aileron | 10.3° / 18.6° | 9.9° / 17.9° |
| Complete roll peak right / left at 22 m/s | 374.0 / 377.6°/s | 374.3 / 377.7°/s |
| First right point overshoot, scripted four-point roll | 1.0° | 1.1° |
| Power-off stall / bank in first second | 12.33 m/s / −8.3° | 12.33 m/s / −8.6° |
| Maximum level speed / 10% elevator load increment | 44.55 m/s / 0.63 g | 44.55 m/s / 0.63 g |
| Hover throttle / aileron / free torque roll | 35% / 76% / −63°/s | 35% / 77% / −64°/s |
| Snap rotation right / left | 383.8° / 364.9° | 381.1° / 360.0° |
| Snap heading change right / left | 27.0° / 108.9° | 30.6° / 118.8° |
| Upright spin recovery right / left, turns | 0.26 / 0.27 | 0.26 / 0.26 |
| Inverted spin recovery right / left, turns | 0.08 / 0.09 | 0.08 / 0.09 |
| Takeoff run / touchdown sink | 14.6 m / 0.46 m/s | 14.6 m / 0.46 m/s |

Both versions sustained knife edge in both directions at full throttle and failed at half throttle. Both barely passed the 30° harrier criterion at 24.2° actual pitch and 0.99 m/s sink. The 45° command reached only 26.9° at full elevator. The left snap still lost about 86 m. A one-turn roll count alone would hide a poor exit.

### Rejected balance changes

Moving both 205 g receiver packs from −120 mm to +330 or +670 mm on the original airframe moved the CG to 174.74 or 185.48 mm. Cruise up elevator fell from 9.6% to 8.4% or 7.5%, but the left snap stopped at 103.6° or 91.9°. The shallow harrier sank at 1.50 or 1.48 m/s. Keep the original balance. To investigate the harrier, measure the flow at the tail and elevator motion under load before increasing authority.

## Reproduction and limits

The handling runs used Linux x86-64, Godot 4.8-beta2 and native stage v2. The source baselines were `6bc205ca9` for the aerobatic set and `6464deb1e` for the field and fleet sets. Their physics files and stock Gasser were identical. Original input SHA-256 starts with `d0a17a2b389d`, adopted input with `0eceef469f25`. The candidate came from the generator and matched the installed JSON byte for byte. All 12 and 8 tests produced valid measurements on each version, with 71,242 and 71,213 accepted ticks respectively, all native. A valid measurement can describe a failed manoeuvre.

To repeat against the previous file, use the following commands from the repository root with a qualified native install. The old JSON uses CRLF on disk. Use a fresh output directory each time.

```sh
out=$(mktemp -d "$PWD/tmp/gasser-XXXXXX")
git show 6bc205ca9:app/data/aircraft/big_gasser_123.json | sed 's/$/\r/' > "$out/before.json"
aero=trim_sweep,stall_power_off,vmax,modes,roll_rate,spin,spin_inverted,snap_roll,harrier,hover,inverted,pitch_feel
field=trim_sweep,stall_power_off,vmax,roll_feel,point_roll,knife_edge,takeoff,landing
for card in "$aero" "$field"
do
    run=$(mktemp -d "$out/card-XXXXXX")
    for version in before after
    do
        set -- --godot "$(app/get-godot.sh)" --aircraft big-gasser-123 --physics-backend native --jobs 1 --only "$card"
        if [ "$version" = before ]; then set -- "$@" --data "$out/before.json"; fi
        python3 research/flight-test/run.py "$@" --out "$run/$version"
    done
    python3 research/flight-test/compare.py "$run/before" "$run/after" --out "$run/results.md"
done
```

The [Gasser installation test](../../../app/tests/test_big_gasser.gd) also supplied a 360-tick airborne input tape. Replaying the baseline reference tape with the new data changed the instantaneous roll rate by at most 0.98°/s and separated positions by at most 1.2 cm. There was no change to the recorded control inputs. This short open-loop check cannot establish pilot preference.

For a pilot check select **Pause → Rates → Full**, line up at 22 m/s and try quarter, half and full aileron in both directions. Compare the lead needed to stop on a point, bank after neutral and the rudder needed to keep the nose on line. Then assess hover corrections, both snap exits and the transition into a harrier at altitude. Log the actual transmitter curves, fuel load, speed, body rates and surface angles. No physical Gasser or human pilot was tested here.
