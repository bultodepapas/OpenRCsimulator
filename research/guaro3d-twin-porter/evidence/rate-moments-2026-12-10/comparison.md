# Flight-test comparison

Baseline `tmp/gtp08-baseline-20261210`, candidate `tmp/gtp09-rate-candidate-20261210`; tolerance max(0.01, 0.01 × |baseline|).

Card ft-card-v5 → ft-card-v5; commit 466c8187a1 → 138a67cd3d (candidate dirty).

## Guaro3d Twin Porter RC — 19 change(s)

Aircraft data changed between the runs.

| Test | Value | Baseline | Candidate | Change |
| --- | --- | --- | --- | --- |
| dead_stick_landing | dead_stick_landing.touchdown_sink_mps | 0.52 | 0.48 | -0.04 (-7.7 %) |
| modes | modes[0.8Vmax].short_period_hz | 2.077 | 2.098 | +0.021 (+1.0 %) |
| modes | modes[0.8Vmax].spiral_time_to_double_s | 11.7 | 11.9 | +0.2 (+1.7 %) |
| modes | modes[1.3Vs].spiral_time_to_double_s | 3.9 | 4.0 | +0.1 (+2.6 %) |
| modes | modes[start].spiral_time_to_double_s | 4.5 | 4.6 | +0.1 (+2.2 %) |
| power_step | power_step.height_change_10_s_50pct_m | 4.1 | 4.0 | -0.1 (-2.4 %) |
| power_step | power_step[100pct].min_pitch_deg | -18.1 | -17.7 | +0.4 (+2.2 %) |
| power_step | power_step[25pct].min_pitch_deg | -9.8 | -9.7 | +0.1 (+1.0 %) |
| power_step | power_step[50pct].height_change_10_s_m | 4.1 | 4.0 | -0.1 (-2.4 %) |
| power_step | power_step[75pct].min_pitch_deg | -7.1 | -6.9 | +0.2 (+2.8 %) |
| power_step | power_step[idle].height_change_10_s_m | -9.5 | -9.4 | +0.1 (+1.1 %) |
| power_step | power_step[idle].height_change_5_s_m | -7.4 | -7.3 | +0.1 (+1.4 %) |
| power_step | power_step[idle].max_pitch_deg | 13.8 | 13.6 | -0.2 (-1.4 %) |
| power_step | power_step[idle].min_pitch_deg | -12.7 | -12.5 | +0.2 (+1.6 %) |
| power_step | power_step[idle].path_angle_end_deg | -2.8 | -3.0 | -0.2 (-7.1 %) |
| power_step | power_step[idle].pitch_end_deg | 3.3 | 3.2 | -0.1 (-3.0 %) |
| power_step | power_step[idle].vertical_speed_end_mps | -0.59 | -0.62 | -0.03 (-5.1 %) |
| roll_rate | roll_rate[0.8Vmax_right].height_change_m | -7.4 | -7.3 | +0.1 (+1.4 %) |
| stall_power_on | stall_power_on.altitude_lost_m | 5.2 | 5.3 | +0.1 (+1.9 %) |

**19 change(s) beyond tolerance.**
