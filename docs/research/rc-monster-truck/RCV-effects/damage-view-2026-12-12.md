# RCV-33 · Body damage preparation and impact cost, 12 December 2026

The car activity built a deformed copy of the intact shell during loading and immediately discarded it on reset. Both cars now start with the imported shell. When damage changes, the view copies the vertex channel before writing, rebuilds normals for deformable surfaces and reuses the original material references. A dent evaluates falloff only for regions with positive damage. The vehicle physics and the damage law retain their existing code.

## MacBook Air M1

Median CPU time in milliseconds for four observations per version, alternating in ABBA order twice within one headless Godot 4.8 beta 2 ARM64 process on Ángela. Each observation uses the same live imported model and a fresh damage view. Timing covers the synchronous method call. Array and material comparisons take place outside the timed intervals.

| Model | Operation | Original ms | Candidate ms |
| --- | --- | ---: | ---: |
| Bisonte MT8 | Prepare intact shell | 22.13 | 0.81 |
| | Front impact | 25.88 | 10.97 |
| | Left impact | 25.90 | 11.02 |
| | Damage in all five regions | 25.89 | 26.07 |
| Monster Car 2 Nitro | Prepare intact shell | 10.23 | 0.28 |
| | Front impact | 11.87 | 5.53 |
| | Left impact | 11.85 | 5.51 |
| | Damage in all five regions | 11.87 | 11.96 |

All resulting surface arrays matched byte for byte, material references and bumper transforms matched, and repair restored the original mesh. The five-region case exercises the deformation cap and costs slightly more on this M1. These times measure the damage component. Its share of sustained driving FPS was not measured.

The [existing Home drive probe](../RCV-45/angela-car-drive-2026-12-12.md#normal-home-entry) ran separately with the final view substituted into its frozen source. Both cars launched from Home in daylight with the native ground evaluator and the chase camera on Mobile Metal. Each completed 1,920 driving ticks at 240 Hz and braked. Bisonte travelled 18.99 m and finished at 0.299 m/s. Nitro travelled 9.13 m and finished at 0.287 m/s. Both probes reported focus, clean shutdown and zero engine errors. The built-in panel is 2560 × 1600. The viewport policy reported estimated 2880 × 1800 output and nominal 1920 × 1200 internal rendering.

## Reproduction

Use the pinned editor and imported car assets. The previous view comes from commit `5e7be819d`. The measured candidate file SHA-256 is `86e186f4a36ff50d18a5170f8576ada4c90d3a5f6b4f9742449e3dfacba3c0e3`. The [benchmark](../../../../research/rc-monster-truck/damage/bench_damage_view.gd) loads the production candidate and a sibling baseline script. From the repository root on a standalone Unix host with local test admission, run the following commands. For enrolled hosts use the performance lane.

```sh
trial=$(mktemp -d)
git show 5e7be819d:app/vehicles/ground/ground_damage_view.gd | sed '/^class_name /d' > "$trial/baseline.gd"
cp research/rc-monster-truck/damage/bench_damage_view.gd "$trial/"
python3 tools/godot/run_checked.py --out-dir "$trial/checks" --timeout 180 \
  --require-text DAMAGE_VIEW_PARITY_OK -- "$(app/get-godot.sh)" --headless \
  --path app --audio-driver Dummy --script "$trial/bench_damage_view.gd"
```

Ángela's checked log and per-drive reports are under `~/OpenRC-m1-work/car-damage-ab-5e7be819d/final-*`. The same geometry comparison passed on Linux x86-64. On an isolated copy of the local base revision with the final candidate, the checked runner passed the damage suite (187 checks), render audit (34), Nitro activity (99) and Nitro visual bindings. An earlier shared-checkout activity run reported missing hedge textures during concurrent scenery edits.
