# Restoring the rendered God Test on Megatron

On 11 December 2026 the simulator flew again on Megatron's Intel UHD Graphics 630. The tests used the pinned Godot 4.8-beta2 editor, Mesa 25.0.7, OpenGL Compatibility and a borderless 1920×1080 window under Weston/Xwayland. Eight Frigate cameras shared the host. All flight phases recorded a zero FPS cap and disabled VSync. The game snapshot was based on `54cab7a4a` with the repaired God Test driver. The [measurement record](2026-12-11-evidence/megatron-recovery.json) includes the frozen inputs, report and frame-stream hashes, observed render scales and physics backends.

## Recovering startup and shutdown

- **Memory pressure at launch.** Earlier standard attempts applied private cgroup throttling at 1.5–2 GiB and a 384 MiB swap ceiling. A separate Low attempt used 2.5 GiB with the same swap ceiling. The game reread 9.33 GiB in 14.1 seconds while RSS stayed near 991 MiB. The group recorded 1,252,096 high-limit events across attempts. Historical process RSS alone reached 1,870–2,181 MiB on this GPU. Removing the extra limits from the game group while retaining host supervision let the Stik reach the bridge in 58.4 seconds. Available host memory also varied between attempts. [Earlier baseline](2026-12-10-baseline.md)
- **Stale imports.** Three imported scenery cars referenced an outdated texture UID. Reimporting those three assets in staging restored the dependency. Godot had a text-path fallback for these warnings.
- **Home prefetch at shutdown.** The first successful Home probe produced 35 engine errors after God Test signalled completion. The scene worker was still loading as the supervisor closed the engine. The driver now closes measurement first, waits for Home's worker, drains engine errors and then publishes completion. A repeat of the same probe recorded zero errors. Home also waits for two samples enclosing a draw because one callback taking 11 seconds had consumed an entire two-second dwell.
- **False bridge owner on retry.** During an Avanti launch, Linux assigned a loopback probe its own destination as the ephemeral source port before Godot was listening. The client read its own request and reported an unexpected bridge identity. The supervisor now binds an ephemeral client port first and retries on this collision. The token and process-identity checks remain in force.

## Flight observations

Each row covers one maneuver on a shared GPU. “1% low” comes from the slowest one percent of frame intervals. The engine could observe the window and viewport. At 75% bilinear scale the nominal internal 3D size was 1440×810. The built-in GPU observer marked hardware performance `not_qualified`; whole-device counters include camera work. Treat the numbers as single-run frame pacing.

| Vehicle and maneuver | Detail / scale | Sky | Wall seconds | Mean FPS | 1% low FPS | p95 frame (ms) |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| Stik, recovery after loading | Medium / 100% | Classic | 29.99 | 17.42 | 0.50 | 49.22 |
| Stik, runway circuit | Low / 75% | Classic | 67.34 | 32.78 | 18.40 | 41.62 |
| Avanti, runway circuit | Low / 75% | Classic | 156.22 | 29.38 | 17.59 | 46.34 |
| Avanti, runway circuit | Low / 75% | Clear | 156.17 | 33.40 | 18.70 | 44.17 |
| FPV drone, hover | Low / 75% | Clear | 8.03 | 39.51 | 25.47 | 33.73 |
| 5 m airship, cruise | Low / 75% | Clear | 8.44 | 28.11 | 20.85 | 43.22 |

The short Medium recovery included a 6.50-second frame interval. That hitch contributes to the 0.50 FPS tail over its five slowest frames. The Medium Stik circuit completed four quadrants in 68.15 wall seconds and advanced simulation by 67.28 seconds. The camera-service guard stopped the test during the return to Home, before the reducer could verify a complete case. At Low the Stik circuit advanced 67.25 simulated seconds in 67.34 wall seconds. The drone stayed within 1.3 mm horizontally during the hover and the airship traveled 17.02 m with at least 5.29 m ground clearance during cruise. The Stik and Avanti used native physics. The drone and airship used their reported GDScript reference backends.

During the Low Avanti circuit with Classic sky, several consecutive supervisor samples showed camera processing below 3 FPS against the usual 5 FPS. The supervisor stopped the benchmark and the remaining drone and airship manifests were run separately. Their inputs matched their respective standard cases. After camera processing recovered, Avanti completed with Clear sky and then with its original Classic manifest on the same game snapshot. All four Low standard cases completed across separate launches, each with zero engine errors and an orderly shutdown. Sky choice, scenery detail, render scale and phase all affect the workload. Comparing rows across maneuvers or profiles does not measure a software optimization.

## Reproduction

Use the host's normal admission and service monitoring. First run `startup` and a short `loading` case on the real display backend. Then reuse the verified God Test snapshot for the four-vehicle campaign. The Low run used nice level +10 and low I/O priority. Substitute the paths to the pinned engine, local snapshot receipt and a fresh output directory.

```sh
python3 tools/godtest/godtest.py graphics-standard --seed 1253 \
  --scene-detail low --graphics automatic --resolution 1920x1080 --render-scale 75 \
  --rendering-method gl_compatibility --rendering-driver opengl3 --window-mode borderless \
  --max-fps 0 --vsync-mode disabled --resources --godot "$engine" \
  --snapshot "$snapshot" --out "$output"
```

The Medium attempt used `--scene-detail medium --render-scale 100` and ordinary scheduling priority. For the independent Avanti sky control, use the same Low circuit manifest with only `sky` changed to `clear` and run `godtest.py run runway-menus --manifest "$manifest"` with the same engine, snapshot and resource monitoring.
