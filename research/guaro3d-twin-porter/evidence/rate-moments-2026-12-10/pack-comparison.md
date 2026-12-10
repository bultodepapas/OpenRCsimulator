# Flight-test comparison

Baseline `/home/bulto/OpenRCsimulator/tmp/gtp09-frozen-pack-baseline-20261210`, candidate `/home/bulto/OpenRCsimulator/tmp/gtp09-frozen-pack-candidate-20261210`; tolerance max(0.01, 0.01 × |baseline|).

Card ft-card-v5 → ft-card-v5; commit 466c8187a1 → 466c8187a1.

## Guaro3d Twin Porter RC — 13 change(s)

Aircraft data changed between the runs.

| Test | Value | Baseline | Candidate | Change |
| --- | --- | --- | --- | --- |
| power_step | power_step[100pct].max_pitch_deg | 75.2 | 74.4 | -0.8 (-1.1 %) |
| power_step | power_step[100pct].min_pitch_deg | -19.0 | -18.5 | +0.5 (+2.6 %) |
| power_step | power_step[25pct].max_alpha_deg | 9.2 | 9.3 | +0.1 (+1.1 %) |
| power_step | power_step[25pct].min_pitch_deg | -8.0 | -7.8 | +0.2 (+2.5 %) |
| power_step | power_step[50pct].min_pitch_deg | 1.7 | 1.8 | +0.1 (+5.9 %) |
| power_step | power_step[75pct].min_pitch_deg | -9.6 | -9.3 | +0.3 (+3.1 %) |
| power_step | power_step[idle].height_change_10_s_m | -9.5 | -9.4 | +0.1 (+1.1 %) |
| power_step | power_step[idle].height_change_5_s_m | -7.4 | -7.3 | +0.1 (+1.4 %) |
| power_step | power_step[idle].max_pitch_deg | 13.8 | 13.6 | -0.2 (-1.4 %) |
| power_step | power_step[idle].min_pitch_deg | -12.7 | -12.5 | +0.2 (+1.6 %) |
| power_step | power_step[idle].path_angle_end_deg | -2.8 | -3.0 | -0.2 (-7.1 %) |
| power_step | power_step[idle].pitch_end_deg | 3.3 | 3.2 | -0.1 (-3.0 %) |
| power_step | power_step[idle].vertical_speed_end_mps | -0.59 | -0.62 | -0.03 (-5.1 %) |

**13 change(s) beyond tolerance.**
