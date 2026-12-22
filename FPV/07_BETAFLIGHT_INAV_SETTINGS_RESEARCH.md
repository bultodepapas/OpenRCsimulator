# Betaflight and INAV settings — 34 evidence cards

**Status:** source research from 11 November 2026, with the OpenRC lines checked against code on 22 December 2026. Code cites these cards by `SET-xx`. Import design: [08](08_SETTINGS_SCHEMA_IMPORT_AND_TESTS.md). Source checks and the throttle probe: [09](09_SETTINGS_EVIDENCE_AND_REFERENCE_PROBE.md).

Each card holds the firmware facts at one pinned source, what **OpenRC** does today, and short **test cases** (named `SETnn-A`, `-B` and so on; most are proposals, not executed tests). Firmware defaults are not racing advice, and a matching curve is not firmware or flight equivalence.

## Source versions

| Reference | Exact source | Role |
| --- | --- | --- |
| Betaflight 2026.6.2 | [`e0b7bb01b17b21351057e9ead2d1ab39dd44fa16`](https://github.com/betaflight/betaflight/tree/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16) | Stable release on the research date; comparison only |
| INAV 9.1.0 | [`e519b69b02e27c8bdc03b4a0889f1baaae211a54`](https://github.com/iNavFlight/inav/tree/e519b69b02e27c8bdc03b4a0889f1baaae211a54) | Stable release on the research date; comparison only |
| Betaflight 4.5.2 | [`024f8e13d4e642eb6a380308685b9ea3aa3ef1a2`](https://github.com/betaflight/betaflight/tree/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2) | **OpenRC's rate-math target.** It does not cover current throttle, PID, filters or modes |

Confidence is high for the cited code paths. Build flags, target overrides and saved profiles can change effective values. "Not found" means not in the inspected pinned schema. No firmware image or hardware was run.

## Rules that follow from the evidence

1. **Version rates and throttle separately.** The Actual expression did not change; the throttle lookup did.
2. **Never copy firmware integers into SI gains.**
3. **Names lie.** Alignment differs by 10×; failsafe timers differ in unit and in the meaning of zero; capacity can be charge or energy; profile indices start at 0 or 1.
4. **A 240 Hz sample stream ends at 120 Hz.** A 250 Hz tone sampled at 240 Hz looks exactly like 10 Hz, so no later filter can remove it. RK substeps are not new samples. Report an out-of-band filter as unsupported; never clamp it silently.
5. **`diff all` is not a full snapshot,** and the last profile block is not the active one.
6. **An AUX range is a state machine,** with clamping, AND/OR and links that differ by firmware.
7. **Losing the USB device is not losing the RF link,** and a listed receiver does not prove a healthy one.
8. **A setting is active only when its model exists.** Before adding an advanced filter, qualify sensor bandwidth, anti-aliasing, noise, phase and restore; a noise-free gyro cannot do that. Every stateful setting belongs in the checkpoint and configuration identity.

## Flight-control settings: SET-01–12

## SET-01 — Rate families and independent profiles

**Firmware.** BF `rates_type` selects `BETAFLIGHT`, `RACEFLIGHT`, `KISS`, `ACTUAL`, or `QUICK`; `quickrates_rc_expo` is an additional Quick option. Reset is `ACTUAL`; a rate-profile array and explicit profile change exist. The common BF build definition gives four profiles but can be overridden by a target. INAV 9.1 instead has three control profiles containing stabilized roll/pitch shared expo, yaw expo, three rates and throttle settings; its inspected settings schema does not expose BF's `rates_type` selector. Those profiles are not interchangeable documents. [B-rate] [B-rc] [B-count] [I-profile] [I-profile-count] [I-settings-rates]

**OpenRC.** Built: ACTUAL and BETAFLIGHT, pinned to 4.5.2, in [rates.gd](../app/physics/multirotor/rates.gd). RACEFLIGHT, KISS and QUICK are refused by name. The 4.5.2 and 2026.6.2 Actual expressions are the same; that validates only the curve ([B-actual-old]; the official [calculator][BF-doc-rates] names the same five BF families). A profile switch also changes the throttle curve.

**Cases.** A: same raw numbers under two families give their own curves; an unknown family never falls back. B: a new profile stays a preview until the held reset commits it.

## SET-02 — Per-axis rate, expo and angular-rate caps

**Firmware.** BF exact rate-profile keys are `{roll,pitch,yaw}_rc_rate`, `{roll,pitch,yaw}_expo`, `{roll,pitch,yaw}_srate`, and `{roll,pitch,yaw}_rate_limit`. Reset Actual values are 7, 0, 67 and 1998 respectively on all three axes. Actual interprets center and configured endpoint in 10 deg/s increments; the separate cap is applied after the curve and spans 200–1998 deg/s. Family-specific validation differs; do not interpret `_srate` uniformly across families. INAV uses `roll_rate`, `pitch_rate`, `yaw_rate` in 10 deg/s units; reset 20 each. `rc_expo` (70) is shared roll/pitch and `rc_yaw_expo` (20) is separate, both 0–100; yaw rate range is 1–180. INAV's manual-mode controls have different `manual_*` keys and meanings. [B-keys] [B-rate] [B-rc] [B-cap] [B-limits] [I-settings-rates] [I-pid-rate]

**OpenRC.** Built for the 4.5.2 families: signed curves, separate caps, and one owner of expo. The shipped profile is `default_profile()`. An INAV map does not exist.

**Cases.** A: BF default Actual at −1, 0, +1 gives −670, 0, +670 °/s, and +0.5 gives 185 °/s. B: a 200 °/s cap clips only its axis.

## SET-03 — Throttle midpoint and expo

**Firmware.** BF current rate-profile keys `thr_mid`, `thr_expo`, `thr_hover` each have 0–100 domain and reset 50, 0, 50. Its current implementation constructs two quadratic Bézier segments around `(thr_mid, thr_hover)`, quantizes a default 12-point PWM lookup and interpolates in integer PWM space. The table length can be build-overridden; the continuous Bézier curve is a mathematical description, not exact firmware output. BF 4.5.2 instead has only `thr_mid` and `thr_expo` in the examined curve and uses a different integer cubic table. INAV keys `thr_mid`/`thr_expo` default 50/0 and range 0–100; its own integer lookup is scaled between configured idle and maximum. An INAV `thr_hover` equivalent was not found in its settings schema. [B-keys] [B-rate] [B-throttle] [B-throttle-lookup] [B-throttle-old] [I-settings-rates] [I-curve]

**OpenRC.** Not built. The quad has absolute or rate throttle with no mid/hover/expo curve. A BF or INAV throttle curve needs its own versioned law, and the 4.5.2 rates promise does not cover it.

**Cases.** A: 30/70/0 at 30% input gives 1663 PWM in the pinned lookup, not the continuous 1700 ([09](09_SETTINGS_EVIDENCE_AND_REFERENCE_PROBE.md)). B: check 0, mid, 100 and both sides of a lookup node; no double expo.

## SET-04 — RC smoothing and interpolation

**Firmware.** BF keys `rc_smoothing`, `rc_smoothing_auto_factor`, `rc_smoothing_auto_factor_throttle`, `rc_smoothing_setpoint_cutoff`, `rc_smoothing_throttle_cutoff`: upstream reset ON, 30, 30, 0, 0 respectively; zero cutoff selects automatic cutoff. The source processes setpoint, throttle and feedforward filters with PT3 stages and uses receiver-frame timing. INAV `rc_filter_auto=ON`, `rc_filter_smoothing_factor=30` (1–100), `rc_filter_lpf_hz=50` (declared range 15–250); its `rcInterpolationApply` stores new receiver frames and runs PT3 filters each loop with auto cutoff based on measured frame frequency. INAV settings text calls the filter biquad, while the cited implementation uses PT3: behavior follows the pinned implementation, and the apparent 0-disable text versus declared minimum also needs a firmware-level check before importing 0. [B-rx] [B-smooth] [I-smooth-keys] [I-smooth-code]

**OpenRC.** Analogue only: a first-order setpoint low-pass at 240 Hz (`setpoint_lpf` in the product data), with its history in the checkpoint. No receiver-frame timing or automatic cutoff. A cutoff at or above the usable band must be refused, not clamped.

**Cases.** A: a jittered tape and a restore give the same output; a failed tick uses no frame. B: solver substeps never advance filter memory.

## SET-05 — PID terms, units and controller ownership

**Firmware.** BF exposes `p_roll`, `i_roll`, `d_roll`, and corresponding `_pitch`/`_yaw`; range 0–250 in this version. Reset roll P/I/D = 45/80/30, pitch 47/84/34, yaw 45/80/0. INAV exposes `mc_p_roll`, `mc_i_roll`, `mc_d_roll` and corresponding pitch/yaw; reset roll and pitch 40/30/23, yaw 85/45/0. The firmware computes scaled P, accumulated I and filtered gyro-derived D on a normalized motor/mixer path; the actual numerical scaling and output limits are implementation-specific, and INAV further distinguishes multicopter from fixed-wing PIFF. These raw integers are not SI torque gains. [B-pid-keys] [B-pid-default] [B-pid-default-h] [B-pid-run] [I-pid-keys] [I-pid-impl]

**OpenRC.** Built with OpenRC SI gains, derivative on filtered measurement ([flight_controller.gd](../app/physics/multirotor/flight_controller.gd)). Firmware P/I/D integers must never be copied into torque gains.

**Cases.** A: P, I and D isolated on one axis. B: a setpoint step with a still gyro gives no derivative kick.

## SET-06 — Feedforward and setpoint shaping

**Firmware.** BF per-axis `f_roll`, `f_pitch`, `f_yaw` have 0–1000 range; smoothing/shape keys include `feedforward_transition`, `feedforward_averaging`, `feedforward_smooth_factor`, `feedforward_jitter_factor`, `feedforward_boost`, `feedforward_max_rate_limit`; selected resets are 0, two-point, 65, 7, 15, 90. BF feedforward multiplies a shaped setpoint delta, with distinct smoothing and maximum-rate behavior. INAV multicopter uses `mc_cd_roll`, `mc_cd_pitch`, `mc_cd_yaw` reset 60; `mc_cd_lpf_hz` defaults 30 Hz, range 0–200. It filters a rate-target delta and scales it with sample timing. `rate_accel_limit_roll_pitch` and `rate_accel_limit_yaw` constrain desired angular acceleration in deg/s² (reset 0 and 10000); they are a different mechanism from feedforward. Fixed-wing INAV `fw_ff_*` is distinct. [B-pid-keys] [B-pid-default] [B-ff] [I-pid-keys] [I-cd] [I-pid-impl] [I-i-run] [I-accel]

**OpenRC.** Analogue built: setpoint-acceleration feedforward on roll and pitch (`kff`), after the setpoint filter. No BF transition, boost, jitter or averaging, and no slew limiter. FF integers are not translated.

**Cases.** A: FF decays to zero on a steady setpoint and reverses with it. B: a 1000 °/s² limiter at 0.01 s allows 10 °/s per sample.

## SET-07 — Integral limits, relaxation and anti-windup

**Firmware.** BF `iterm_windup` reset 80 and range 20–100 sets an I limit relative to `pidsum_limit`/`pidsum_limit_yaw`; `iterm_relax` reset RP, `iterm_relax_type` SETPOINT and `iterm_relax_cutoff` 15 Hz (1–50) change accumulation for rapidly varying setpoints. INAV `iterm_windup=50` (0–90) relates to motor-mix saturation, `pid_iterm_limit_percent=33` (0–200; 0 disables this particular cap), and `mc_iterm_relax=RP`/`mc_iterm_relax_cutoff=15` Hz (1–100). INAV's multicopter source also uses a tracking correction based on limited versus unlimited PID sum, and notes that per-axis mixer-authority feedback is a TODO. Similarly named knobs therefore must not be mapped one-to-one. [B-i-keys] [B-i-init] [B-i-run] [I-i-keys] [I-relax] [I-i-run]

**OpenRC.** Built: integral limit, back-calculation from allocated minus requested torque, and no accumulation at low throttle. Setpoint relaxation is not built.

**Cases.** A: long unreachable torque, release, reverse: the integral stays bounded and recovers. B: relaxation reduces I in a fast move but still corrects a steady disturbance.

## SET-08 — Throttle PID attenuation

**Firmware.** BF `tpa_mode`, `tpa_rate`, `tpa_breakpoint` reset D, 65, 1350; `tpa_low_rate`, `tpa_low_breakpoint`, `tpa_low_always` reset 20, 1050, OFF. In the classic curve, high-throttle attenuation begins above the breakpoint; low-throttle behavior is separate and has latch/enable conditions. INAV `tpa_rate=0` (0–200), `tpa_breakpoint=1500`, `tpa_on_yaw=OFF`; for the multicopter source, P, D and control derivative are scaled on roll/pitch, and yaw only when enabled; I coefficient is not scaled on that branch. The INAV description is ambiguous about individual terms, so implementation is authoritative. Fixed-wing TPA/airspeed paths differ. INAV’s current 9.1 documentation states a 0–100 multicopter range whereas its pinned settings schema exposes 0–200; do not resolve this discrepancy by guessing. [INAV-doc-tpa] [B-tpa-keys] [B-pid-default] [B-tpa-run] [I-settings-rates] [I-tpa-run]

**OpenRC.** Not built. Keep imported values as inactive metadata. If added, name the throttle signal, affected terms and curve.

**Cases.** A: unity gain at or below the breakpoint; 40% rate at full throttle gives 0.60 on the chosen terms only. B: BF and INAV term masks are not imported as equal.

## SET-09 — Anti-gravity transient compensation

**Firmware.** BF keys `anti_gravity_gain`, `anti_gravity_cutoff_hz`, `anti_gravity_p_gain` reset 80, 5 Hz, 100; ranges 0–250, 2–50 Hz, 0–250 respectively. Its code filters throttle derivative and adjusts I acceleration and P response, with axis/setpoint conditions. INAV, when compiled with `USE_ANTIGRAVITY`, instead exposes `antigravity_gain=1` (1–20; 1 disables boost), `antigravity_accelerator=1` (1–20), `antigravity_cutoff_lpf_hz=15` (1–30 Hz); the transient is based on throttle minus filtered throttle and scales multicopter I error. Different names and laws preclude numeric translation. [B-ag-keys] [B-pid-default] [B-ag-run] [I-ag-keys] [I-ag-run]

**OpenRC.** Not built. Add only if throttle-step evidence asks for it.

**Cases.** A: boost returns to neutral; punch and chop stay bounded. B: a restore mid-transient repeats exactly.

## SET-10 — Acro, Angle, Horizon and angle limits

**Firmware.** In Acro the stick supplies a rate target; Angle closes an outer attitude loop on roll/pitch; Horizon blends angle and rate responses. BF exact keys include `angle_limit` (reset 60°, range 10–80°), `angle_p_gain`, `angle_feedforward`, `horizon_level_strength`, `horizon_limit_sticks`, `horizon_limit_degrees`, `horizon_ignore_sticks`, `horizon_delay_ms`. INAV `max_angle_inclination_rll`, `max_angle_inclination_pit` reset 450 with units 0.1°, range 100–900; `mc_p_level`, `mc_i_level`, `mc_d_level` include angle strength, filtering and horizon transition, not three interchangeable attitude PID gains. [B-level-keys] [B-pid-default] [B-level-run] [I-level-keys] [I-angle-limit] [I-level-run]

**OpenRC.** Acro and Angle are built. Angle is defined at every attitude, including inverted, by the shortest rotation; its limits are in the product data. Horizon is not built.

**Cases.** A: centered stick levels in Angle and not in Acro; yaw does not jump. B: full stick respects the tilt limit; mode switches give no kick.

## SET-11 — Airmode, mixer authority and desaturation

**Firmware.** BF has an Airmode feature/mode and `airmode_start_throttle_percent` (reset 25%, range 0–100), plus `mixer_type`; the armed threshold latches until disarm. PID/I activation and motor mixer enable checks are distinct. BF's cited legacy mixer normalizes oversized mixes and constrains collective to preserve feasible motor bounds; other `mixer_type` paths differ. INAV `airmode_type=STICK_CENTER` (alternative `THROTTLE_THRESHOLD`) and `airmode_throttle_threshold=1150` (1000–2000) define different activation/anti-windup policy; its mixer scales an oversized roll/pitch/yaw mix and shifts/clips throttle according to its own algorithm. [B-air-keys] [B-rx] [B-mix-keys] [B-air-core] [B-mix] [I-air-keys] [I-mix]

**OpenRC.** Analogue built: bounded weighted allocation that may raise collective. It is always on while armed; there is no Airmode switch or start threshold. Disarm and the crash cut always win. Not BF or INAV desaturation.

**Cases.** A: low-collective roll stays in bounds and reports the collective rise. B: an impossible roll/yaw/collective request stays deterministic and bounded.

## SET-12 — Launch control

**Firmware.** BF launch-control feature keys are `launch_control_mode` (reset PITCHONLY; modes NORMAL/PITCHONLY/FULL), `launch_trigger_allow_reset` (ON), `launch_trigger_throttle_percent` (20, range 0–90%), `launch_angle_limit` (0°, range 0–80°), `launch_control_gain` (40, range 0–200). In its armed state machine, crossing strictly above the trigger exits launch control and resets I; trigger-reset behavior depends on mode switch/disarm. Its launch controller also changes which terms/axes operate. The current BF launch guide still labels NORMAL as the default, while the 2026.6.2 pinned reset source says PITCHONLY; the source wins for that pin. [BF-doc-launch] INAV `nav_fw_launch_thr`, `nav_fw_launch_accel`, `nav_fw_launch_detect_time`, `nav_fw_launch_climb_angle` and related keys implement fixed-wing navigation autolaunch, not the same quad race-start feature. [B-launch-keys] [B-launch-lookup] [B-pid-default] [B-launch-core] [B-launch-pid] [I-launch]

**OpenRC.** Not built. The race countdown is a different thing: it inhibits drive until GO and needs low throttle there. INAV fixed-wing launch is not equivalent.

**Cases.** A: below, equal and above the trigger follow the strict transition with one I reset. B: high throttle at GO stays inhibited.

## Filter, motor and output settings: SET-13–22

## SET-13 — Gyro/PID timing and scheduling

**Firmware.** BF names `pid_process_denom`; the ordinary source reset is 1 unless the build overrides it. Its PID target interval is `denom × 1e6 / detected gyro sample rate` microseconds, and validation can adjust the denominator for the output protocol and bidirectional telemetry. Thus neither a fixed gyro rate nor an 8 kHz/8 kHz claim follows from the denominator alone. [BF PID reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L91-L105); [gyro target](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/sensors/gyro_init.c#L793-L802); [validation](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/config/config.c#L618-L640). INAV exposes `looptime`, schema reset 500 µs (= 2 kHz target PID period); its gyro task requests 250 µs but a device driver can set the actual sample interval, and PID and gyro tasks are separately scheduled. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L234-L246); [gyro init](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/sensors/gyro.c#L327-L347); [tasks](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/fc_tasks.c#L348-L356).

**OpenRC.** One fresh feedback sample per 240 Hz tick; RK stages hold the command. Import firmware timing as metadata only. Faster sampling needs P19a in [05](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#optional-packages).

**Cases.** A: 8,000 Hz gyro with denominator 2 gives 250 µs (4,000 Hz). B: a 960 Hz comparison uses fresh feedback, not repeated samples.

## SET-14 — Gyro low-pass and static notch

**Firmware.** BF exposes `gyro_lpf1_type`, `gyro_lpf1_static_hz`, `gyro_lpf2_type`, `gyro_lpf2_static_hz`, `gyro_notch1_hz`/`_cutoff` and `gyro_notch2_hz`/`_cutoff`, plus conditional `gyro_lpf1_dyn_min_hz`, `_max_hz`, `_expo`. Source reset uses PT1; static first/second values 250/500 Hz, dynamic first range 250–500 Hz, and static notch centers/cutoffs zero. When the conditional dynamic first stage is enabled it overrides static first. Firmware validation disables a notch with cutoff at or above its center. [BF reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/sensors/gyro.c#L121-L146); [constants](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/sensors/gyro.h#L40-L45); [validation](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/config/config.c#L593-L615). INAV instead exposes `gyro_anti_aliasing_lpf_hz` (reset 250 Hz) and `gyro_main_lpf_hz` (reset 60 Hz), plus `gyro_filter_mode` and separately named dynamic-LPF controls. Its source initializes the former at gyro time and the latter at PID time; 0 is bypass in this initializer. No BF-style static gyro-notch keys occur in the pinned INAV settings schema. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L238-L285); [filter initialization](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/sensors/gyro.c#L258-L287).

**OpenRC.** One first-order gyro filter below 120 Hz on an ideal gyro. No firmware stages or static notch.

**Cases.** A: a filter initialized at the current rate gives no startup impulse. B: refuse an active 250 Hz stage at 240 Hz (it aliases to 10 Hz), and a notch with cutoff ≥ center.

## SET-15 — D-term low-pass

**Firmware.** BF profile keys include `dterm_lpf1_type`, `dterm_lpf1_static_hz`, conditional `dterm_lpf1_dyn_min_hz`/`_max_hz`/`_expo`, `dterm_lpf2_type`, `dterm_lpf2_static_hz`, and `dterm_notch_hz`/`_cutoff`. The reset uses PT1, dynamic stage 1 75–150 Hz, and static stage 2 150 Hz; dynamic stage 1 overrides its static value when enabled. The BF code filters gyro for D and then differences it; its special notch initialization limits to 95% of PID Nyquist or disables under its stated conditions. [BF fields](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1198-L1212); [reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L169-L178); [constants](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.h#L69-L71); [order](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L1118-L1132) and [difference](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L1331-L1339); [notch bounds](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid_init.c#L143-L164). INAV has profile `dterm_lpf_hz` (reset 110, schema 0–500 Hz) and `dterm_lpf_type` (reset PT2); it filters the gyro delta before multiplying by inverse time and D gain. The inspected 9.1.0 schema contains no BF-named second D-term LPF. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2027-L2036); [delta order](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L774-L786).

**OpenRC.** One first-order D filter on the filtered gyro derivative.

**Cases.** A: setpoint step gives no D kick; a gyro step gives a bounded signed response. B: refuse an active 150 Hz stage at 240 Hz; compare magnitude and phase with an independent discrete reference.

## SET-16 — Dynamic gyro notch

**Firmware.** BF's conditional `dyn_notch_count`, `dyn_notch_q`, `dyn_notch_min_hz`, `dyn_notch_max_hz` reset to 3, 300, 100 Hz and 600 Hz, respectively. Count is schema-limited to 0–7; Q is divided by 100 in implementation. The SDFT peak tracker **disables dynamic notch below a 2 kHz PID update rate** and bounds its maximum to Nyquist. [BF settings](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L787-L791); [maximum](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/dyn_notch_filter.h#L27-L29); [reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/dyn_notch.c#L30-L36); [tracker](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/dyn_notch_filter.c#L156-L190). INAV instead has conditional `dynamic_gyro_notch_enabled` (reset ON), `_q` (120), `_min_hz` (50), `_mode` (2D), `_3d_q` (200); its analysis decimates by two and tracks peaks for the independent implementation. `FFT_WINDOW_SIZE` is **64** in the header; nearby comments describing 32 are stale. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L287-L319); [analysis](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/gyroanalyse.c#L65-L81); [actual window](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/gyroanalyse.h#L28-L32).

**OpenRC.** Not built, and must not be enabled at 240 Hz.

**Cases.** A: importing dynamic notch reports it as unsupported. B: at a qualified rate, track a moving tone beside a control signal, then remove it.

## SET-17 — RPM filtering, telemetry and units

**Firmware.** BF has `dshot_bidir` and `motor_poles`; its RPM filter keys are `rpm_filter_harmonics`/`weights`/`q`/`min_hz`/`fade_range_hz`/`lpf_hz`. Source resets are 3 harmonics, weights 100/100/100%, Q raw 500 (= 5), min 100 Hz, fade 50 Hz, RPM LPF 150 Hz; the filter does not initialize without bidirectional DShot telemetry or with zero harmonics. [BF RPM reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/rpm_filter.c#L30-L38); [activation and bounds](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/rpm_filter.c#L68-L104). INAV exposes different conditional keys `rpm_gyro_filter_enabled`, `rpm_gyro_harmonics`, `rpm_gyro_min_hz`, `rpm_gyro_q`, with resets OFF, 1, 100 Hz and raw Q 500; its update reads per-motor ESC telemetry, rather than BF's `dshot_bidir` key. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1688-L1718); [telemetry update](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/rpm_filter.c#L181-L200). Both source paths use pole count to convert electrical speed; BF's telemetry decoded value is in units of **100 eRPM**, not raw mechanical RPM. With physical electrical RPM `E` and `P` magnetic poles, mechanical RPM is `E/(P/2)` and mechanical rotation frequency is that divided by 60. For a physically valid even `P`, a true 14-pole/21,000 mechanical RPM motor corresponds to 147,000 electrical RPM, or decoded BF 1,470 units; base rotation is 350 Hz. INAV performs integer division in its `motorPoleCount / 2` expression, while BF divides by `2.0f`; an odd schema value can therefore produce different conversion and is rejected by the proposed physical motor manifest rather than silently normalized. [BF conversion](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/drivers/dshot.c#L183-L191) and [decoded units](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/drivers/dshot.c#L213-L220); [INAV conversion](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/sensors/esc_sensor.c#L126-L149). Both implementations bound their moving notches near `0.48 ×` their sample frequency; clamping does not recreate out-of-band vibration. [BF](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/rpm_filter.c#L84-L89); [INAV](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/rpm_filter.c#L105-L113).

**OpenRC.** Not built. Rotor speed is used by the plant, visuals and sound; it is not an ESC telemetry stream.

**Cases.** A: 14 poles at 147,000 eRPM is 21,000 RPM, 350 Hz, second harmonic 700 Hz; reject an odd pole count. B: missing or stale telemetry uses a declared fallback, never ideal RPM.

## SET-18 — Motor protocol and actuator dynamics

**Firmware.** BF `motor_pwm_protocol` includes DSHOT150/300/600; the normal DShot-capable reset selects DSHOT600 unless target/build defaults override it. INAV's schema lists DSHOT150/300/600 and resets `motor_pwm_protocol` to ONESHOT125; its schema table is authoritative here even though its description lists extra values. [BF protocol table](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L315-L320); [BF reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/motor.c#L56-L69); [INAV values](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L29-L30) and [reset](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L843-L853). BF validation imposes protocol-dependent motor update restrictions and may change its PID denominator, including extra time for telemetry. [BF validation](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/config/config.c#L621-L640) and [timing constraints](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/config/config.c#L642-L682). DShot's command encoding and endpoint mapping are defined separately from rotor dynamics. [BF endpoint code](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/drivers/dshot.c#L59-L71).

**OpenRC.** Metadata only. A protocol name sets neither physics rate nor motor time constant.

**Cases.** A: changing DSHOT300 to DSHOT600 metadata changes no physics. B: a timed protocol model must reproduce which command reaches the ESC first.

## SET-19 — Static/dynamic idle and motor stop

**Firmware.** BF master `motor_idle` is in percent × 100 of motor range; a non-brushed source reset is 550 = 5.50%, with target/protocol caveats. Profile `dyn_idle_min_rpm` resets 0 and is in units of 100 mechanical RPM; source activates its dynamic idle only with DShot telemetry. It tracks the slowest measured motor and uses stateful P/I/D terms. BF `MOTOR_STOP` is a feature; its mixer suppresses motor stop when Airmode is active and in certain other modes. [BF idle unit](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/motor.h#L80-L87); [reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/motor.c#L72-L83); [dynamic setup](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer_init.c#L344-L361); [control](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer.c#L229-L244); [motor stop](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer.c#L834-L843). INAV instead has battery-profile `throttle_idle` reset 8% and mixer-profile `motorstop_on_low` reset ON; the stopped command and armed/disarmed states follow its own mixer path. No BF-style `dyn_idle_min_rpm` appears in the pinned INAV settings schema. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1114-L1125); [motor-stop setting](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1256-L1260); [mixer](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/mixer.c#L240-L264).

**OpenRC.** Static armed idle and full disarm are built. Dynamic idle and motor-stop policies are not.

**Cases.** A: armed commands respect the floor, disarm overrides it, pad idle does not lift. B: `dyn_idle_min_rpm=35` means 3,500 RPM; without telemetry it is ineffective.

## SET-20 — Throttle SCALE/CLIP versus motor output limit

**Firmware.** BF rate profiles expose `throttle_limit_type` OFF/SCALE/CLIP and `throttle_limit_percent` 25–100, source reset OFF/100. With the limit active and RPM limiter inactive, SCALE multiplies normalized throttle by `L`, whereas CLIP takes `min(throttle,L)`. The PID-profile `motor_output_limit` separately changes ESC output endpoints before mixing and resets 100%. [BF settings and scope](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1099-L1100); [reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/controlrate_profile.c#L54-L60); [throttle law](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer.c#L508-L520); [endpoint limit](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer_init.c#L331-L339). INAV battery profile `throttle_scale` resets 1.0 with 0–1 schema, applied relative to idle before later mixer handling; it is not a BF CLIP or per-motor endpoint setting. [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1114-L1125); [mix order](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/mixer.c#L589-L603).

**OpenRC.** The controller accepts one scale-type `throttle_limit`. No CLIP mode, motor output limit or import.

**Cases.** A: L=0.70 at 0.50 and 0.90 gives SCALE 0.35/0.63, CLIP 0.50/0.70. B: a throttle clip and a motor ceiling differ under yaw demand.

## SET-21 — Motor order, mixer, prop rotation and yaw reversal

**Firmware.** BF `motor_output_reordering` is an array whose source reset is identity. Its Quad-X mixer lists rear-right, front-right, rear-left, front-left; `yaw_motors_reversed` alters yaw correction sign, with ordinary reset false unless build-overridden. [BF ordering field](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L962-L966); [identity reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/motor.c#L122-L126); [Quad-X](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer_init.c#L50-L60) and [mix rows](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer_init.c#L84-L89); [yaw sign](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer.c#L713-L718). INAV exposes mixer-profile `motor_direction_inverted` and `mmix` custom motor mixer; it sets a yaw multiplier from that profile. [INAV setting](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1229-L1238); [INAV mixer](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/mixer.c#L220-L237); [CLI](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/cli.c#L4929-L4929). These controls do not themselves prove a physical propeller's spin, handedness, wiring or force direction.

**OpenRC.** Built from product data: each motor has an ID, hub, axis, spin and prop. No firmware mapping import; a yaw flag must never change physical spin.

**Cases.** A: the four-hub wrench in PHY-01 survives a permutation with matching IDs. B: reversing all spins and the yaw law together keeps yaw correction right; one alone is refused.

## SET-22 — Voltage compensation and attainable output

**Firmware.** Conditional BF PID-profile `vbat_sag_compensation` has schema 0–150 and source reset 0. It computes an attenuation of the high motor endpoint from cell voltage and the full-to-warning voltage range; when active it reduces maximum range at high voltage and restores it as voltage declines, with documented code conditions including RPM limiter. It does not create voltage or remove bus saturation. [BF setting](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1211-L1215); [reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L190-L205); [setup](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer_init.c#L365-L375); [range law](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer.c#L253-L270). INAV instead exposes `THR_VBAT_COMP` and `thr_comp_weight` (reset 1, schema 0–2): it applies `1 + (V_full/V_sag_comp − 1) × weight` to throttle above idle, limited by its maximum, under voltage/current feature conditions. `bat_voltage_src` selects alarm/telemetry voltage and is a distinct concern, not this output-control setting. [INAV weight](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1042-L1047); [factor](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/sensors/battery.c#L501-L508); [application](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/mixer.c#L594-L603); [voltage source](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1019-L1023).

**OpenRC.** No firmware compensation law. The controller does map thrust to command with the last accepted bus voltage, and the shared bus limits what is delivered.

**Cases.** A: the INAV factor at 12.6/10.5 V and weight 1 is 1.2, so 0.50 becomes 0.60; weight 0 leaves 0.50. B: compensation never exceeds the coupled electrical model.

## Receiver, system, display and import settings: SET-23–34

## SET-23 — Receiver channel map, endpoints and deadband

**Firmware.** Both expose `map`, `rxrange`, `min_check`, `max_check`, `rx_min_usec`, `rx_max_usec`, `deadband` and `yaw_deadband`; mapping, calibrated working range, signal-validity thresholds and centered-axis deadband are different operations. BF maps a larger set of channel letters; INAV maps four primary channels and its source declares AETR as a default. BF reset initializes roll/pitch and yaw deadband to zero; INAV 9.1 YAML sets each to 2 µs. Board/target and firmware can alter assumptions. See [BF receiver mapping](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/rx/rx.c#L76), [BF deadband reset](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc_controls.c#L77-L82), [INAV receiver mapping](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/rx/rx.c#L68-L68) and [INAV deadbands](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1792-L1801).

**OpenRC.** USB axis calibration is built and stays separate from receiver PWM values. No firmware channel import. Never guess a map from a radio name.

**Cases.** A: asymmetric calibration, reversed pitch and each endpoint. B: 0 and 2 µs deadbands differ near center; no double shaping. C: duplicate or missing channels are resolved or refused.

## SET-24 — AUX mode activation

**Firmware.** Both store `aux` conditions with a permanent mode ID, AUX index and stepped range; their pinned sources use 25 µs steps and compare lower-inclusive/upper-exclusive. BF additionally clamps the input to 900…2099 before the comparison, supports per-condition AND/OR and linked modes. INAV tests the channel without that clamp and has a global `mode_range_logic_operator`. At the mode evaluator, a BF condition `[1700,2100)` is active for input 2100 after clamping; the INAV condition is not, provided that value reached the evaluator as valid receiver data. See [BF range and mode update](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc_modes.c#L80-L88), [BF linked/logic conditions](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc_modes.c#L102-L175), [INAV evaluation](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/rc_modes.c#L154-L201), and [INAV operator setting](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L3957-L3969).

**OpenRC.** OpenRC maps semantic actions. Firmware AUX ranges and logic are not imported.

**Cases.** A: `[1700,2100)` at 1699, 1700, 2099 and 2100 under each firmware's rules. B: OR differs from AND; links are preserved or reported. C: a restore at the boundary repeats the transition.

## SET-25 — Arm, prearm and interlocks

**Firmware.** Both have `small_angle` and `ARM`/`PREARM` mode conditions; BF has `prearm_allow_rearm`, while INAV has `prearm_timeout` in milliseconds and its own reset requirement. INAV's source declares a 25° `small_angle` ([setting](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1553-L1557)) and 10,000 ms prearm timeout, with zero disabling that timeout; BF's compile-time and target context should not be silently borrowed. Both have additional arming-disable reasons. See [BF arm/prearm checks](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/core.c#L315-L342) and [prearm condition](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/core.c#L389-L413); [INAV interlocks](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/fc_core.c#L209-L253), [INAV prearm](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/fc_core.c#L334-L347), and [settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1604-L1610).

**OpenRC.** Built: low throttle, ready source and a fresh OFF then ON per source generation, with the block reason shown. No prearm or tilt check.

**Cases.** A: a switch held high at start or reconnect cannot arm. B: prearm expiry or tilt blocks arming. C: a restore around expiry repeats the decision.

## SET-26 — Firmware failsafe versus host hold

**Firmware.** BF `failsafe_procedure` offers `AUTO-LAND`, `DROP`, `GPS-RESCUE`, and `failsafe_switch_mode` has `STAGE1`, `KILL`, `STAGE2`. INAV uses `LAND`, `DROP`, `RTH`, `NONE`, with additional distance/navigation logic; it adds an RX failure/recovery base period to configured delays. Critically, the BF 2026.6.2 code interprets `failsafe_landing_time` in **seconds**, with source default 60 s; INAV `failsafe_off_delay` is in deciseconds, source default 200 = 20 s, and zero means no timeout. INAV's default procedure is `LAND`; BF's is `DROP`. Do not infer this unit from similarly named fields or unversioned descriptions. See [BF stage logic and units](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/failsafe.c#L81-L89), [BF landing timer](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/failsafe.c#L240-L254), [INAV settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L865-L889) and [INAV delay/procedure code](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/failsafe.c#L150-L157).

**OpenRC.** Host pause and device loss are a non-integrating hold, not an RF failure. No RF-loss exercise exists.

**Cases.** A: a hold advances no tick, race, battery or timer. B: an injected RF loss runs its own stage timer. C: 60 s and 200 deciseconds give their own deadlines; INAV zero is not an immediate disarm.

## SET-27 — BF GPS Rescue and INAV RTH

**Firmware.** BF has `gps_rescue_min_start_dist`, `gps_rescue_alt_mode`, `gps_rescue_min_sats` and other rescue settings; source shows different rescue paths under build flags, including an autopilot rescue-plan branch and a fallback if no fix/home exists. INAV has `nav_rth_altitude` in cm, `nav_rth_alt_mode`, `nav_rth_climb_first`, `nav_rth_allow_landing` and other multirotor/fixed-wing/navigation settings. They are not one interchangeable controller. See [BF rescue configuration](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1143-L1156), [BF build-dependent rescue path](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/core.c#L1062-L1104), and [INAV RTH settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2718-L2787).

**OpenRC.** Not built and out of scope for the racer.

**Cases.** A: importing rescue or RTH activates nothing. B: a return needs a valid home and fix. C: `nav_fw_*` never touches the quad.

## SET-28 — Board/sensor alignment and calibration

**Firmware.** Both use `align_board_roll`, `align_board_pitch`, `align_board_yaw`, but BF fields are **degrees**, whereas INAV fields are **deci-degrees**. Thus raw value 90 represents 90° in BF and 9° in INAV. BF also has `acc_calibration`; INAV exposes separate `acczero_*`, `accgain_*` and `init_gyro_cal`. These are hardware/sensor calibration concepts, not visual camera tilt or airframe orientation. See [BF setting declaration](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L981-L985), [BF conversion](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/sensors/boardalignment.c#L61-L75), [INAV setting declaration](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L953-L975), and [INAV conversion](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/sensors/boardalignment.c#L56-L66).

**OpenRC.** The gyro is an ideal body-frame sample; FPV camera tilt is separate. Alignment would be metadata.

**Cases.** A: BF yaw 90 equals INAV yaw 900; INAV 90 is 9°. B: importing alignment changes neither forces nor camera. C: a modeled offset survives a restore.

## SET-29 — Battery, capacity, meter and alarms

**Firmware.** BF's `bat_capacity` is mAh and `vbat_*_cell_voltage` values are in 0.01 V, scoped to a battery profile; `battery_meter`, `current_meter`, `vbat_scale` and `ibata_scale` configure measurement. INAV likewise scopes `battery_capacity` and cell thresholds to a battery profile, but `battery_capacity_unit` can select **mAh or mWh**, and hardware `current_meter_scale`/offset semantics differ. Sources: [BF battery CLI](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L992-L1027), [BF units](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/sensors/battery.h#L49-L55), [INAV capacity unit and meter](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L981-L1018), [INAV battery profiles](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1051-L1105).

**OpenRC.** The pack model supplies voltage, current and charge to the OSD. Firmware meter and alarm settings are not imported.

**Cases.** A: capacity 1000 in mAh and mWh are different quantities. B: alarms change, terminal voltage does not. C: a build without a pack shows no invented numbers.

## SET-30 — OSD units, crosshair and artificial horizon

**Firmware.** BF `osd_units` offers `IMPERIAL`, `METRIC`, `BRITISH`; position fields include `osd_crosshairs_pos` and `osd_ah_pos`, with `osd_ah_max_pit`, `osd_ah_max_rol` and `osd_ah_invert`. INAV's `osd_units` value set includes `METRIC_MPH`, `UK`, `GA`, alongside `osd_crosshairs_style`, `osd_ahi_max_pitch`, `osd_camera_uptilt` and `osd_ahi_camera_uptilt_comp`. Semantically similar labels are not a guarantee of identical layout, glyphs or unit combinations. See [BF units](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L168-L174), [BF OSD settings](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1512-L1512), [BF element positions](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1573-L1576), [INAV OSD units](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L63-L65), and [INAV horizon/camera options](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L3503-L3554).

**OpenRC.** OSD layouts, metric/imperial units and an artificial horizon that includes camera tilt are built ([multirotor_hud.gd](../app/vehicles/multirotor/multirotor_hud.gd)). No firmware layout import.

**Cases.** A: units and horizon never change physics. B: with 30° uptilt the horizon moves as declared. C: packed positions are reported, not read as pixels.

## SET-31 — VTX band, channel, power and pit mode

**Firmware.** Both expose `vtx_band`, `vtx_channel`, `vtx_power`, `vtx_low_power_disarm`; BF additionally has `vtxtable` definitions and `vtx_pit_mode_freq`, while INAV exposes `vtx_pit_mode_chan` and frequency groups. INAV explicitly says a power index's mW depends on the VTX hardware. BF's power table and actual device likewise matter; pit settings are not synonymous. See [BF VTX settings](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1736-L1745), [BF table CLI](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/cli.c#L3443-L3448), and [INAV VTX](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L4053-L4099).

**OpenRC.** Not built. A setting must never imply RF power, a legal frequency or a command to real hardware.

**Cases.** A: the same power index with two tables stays two labels. B: BF pit frequency and INAV pit channel stay different types. C: any impairment model replays from its seed.

## SET-32 — Blackbox, debug fields and sample rate

**Firmware.** BF exposes `blackbox_sample_rate`, `blackbox_mode`, `debug_mode` and `blackbox_disable_*` flags. INAV exposes `blackbox_rate_num`, `blackbox_rate_denom`, `blackbox_arm_control`, `debug_mode`, plus `blackbox [−]FIELD` include commands; its numerator/denominator controls logged loop-iteration fraction. Neither yields a universal equivalent simulator log schedule or compatible on-disk format merely by name. Sources: [BF sample/disable fields](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L905-L940), [BF enumerated rates](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L240-L248), [INAV log settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L799-L832) and [INAV include flags](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/cli.c#L3319-L3342).

**OpenRC.** OpenRC records its own `.orfl` log. No Blackbox export or field selection.

**Cases.** A: 1/2 and 1/4 logging keep exact ticks across a restore. B: each firmware's field flags use its own parser. C: a sink failure marks the log incomplete and changes nothing else.

## SET-33 — Profiles, presets and safe `diff all` import

**Firmware.** BF CLI `profile`, `rateprofile`, `battery_profile` use zero-based indices; INAV `control_profile`, `mixer_profile`, `battery_profile` are one-based. Their `diff all` procedures iterate profile blocks and later emit commands restoring the original active selection. BF emits `defaults nosave` in the normal all-diff sequence; INAV emits `defaults noreboot`; batch and save commands can also appear. INAV's [9.1.0 official release](https://github.com/iNavFlight/inav/releases/tag/9.1.0) says a 9.0.x diff can load yet omitted GPS defaults changed: `gps_ublox_nav_hz` 10→8 Hz, Galileo and BeiDou enabled. The 9.1 pinned source confirms the [new GPS settings](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1758-L1785). BF and INAV CLI generation: [BF indices](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/cli.c#L4856-L4935), [BF all/restore](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/cli.c#L8116-L8153), [INAV indices](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/cli.c#L3749-L3828), [INAV all/restore](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/cli.c#L4593-L4614).

**OpenRC.** Built for BF 4.5.2 rate profiles only: bounded text, version header required, inert commands, explicit selection, no default filling ([08 §5](08_SETTINGS_SCHEMA_IMPORT_AND_TESTS.md#5-import-is-a-bounded-data-transaction)). No INAV import.

**Cases.** A: final restoration selectors win, with 0- and 1-based indices and no leakage. B: a 9.0 diff read under 9.1 shows changed or unresolved defaults. C: `batch`, `defaults`, `save` and hostile text never execute. **D: a bare dump with no selector is unresolved, never "last block wins".**

## SET-34 — Crash recovery, turtle and reverse drive

**Firmware.** BF `crash_recovery` is a PID recovery feature, distinct from flip-over-after-crash (`crashflip_motor_percent`, `crashflip_rate`, `crashflip_auto_rearm` and the CRASHFLIP mode). Its mixer and arm paths change direction and behavior. INAV exposes `TURTLE` and `turtle_mode_power_factor`; its source requires a multirotor and DShot for entry. Neither proves that an arbitrary simulated unidirectional propeller/ESC can produce reverse thrust or escape an obstacle. See [BF recovery/flip settings](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1050-L1054), [BF PID recovery](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L649-L680), [BF crashflip direction](https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/core.c#L608-L609), [INAV turtle entry](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/fc_core.c#L555-L562) and [INAV turtle mixer](https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/mixer.c#L294-L297).

**OpenRC.** Turtle mode is built with reverse drive and its own law; the quad must be disarmed to enter it. PID crash recovery and automatic rearm are not built. A crash cut still needs a pad reset.

**Cases.** A: a build without reverse drive refuses turtle. B: a stale switch or negative command cannot restore drive after a crash. C: reversal, contact and race validity survive a restore.

## Source index for SET-01–12

Links are commit permalinks, inspected on 11 November 2026.

[B-rate]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/controlrate_profile.c#L40-L76
[B-count]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/target/common_pre.h#L349-L351
[B-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1081-L1103
[B-rc]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc.c#L190-L265
[B-limits]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc_controls.h#L76-L84
[B-actual-old]: https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/fc/rc.c#L209-L218
[B-throttle-old]: https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/fc/rc.c#L775-L789
[B-throttle]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc.c#L829-L872
[B-throttle-lookup]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc.c#L159-L181
[B-cap]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc.c#L671-L681
[B-rx]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/pg/rx.c#L103-L112
[B-smooth]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/rc.c#L314-L425
[B-pid-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1255-L1266
[B-pid-default]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L125-L225
[B-pid-default-h]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.h#L40-L66
[B-pid-run]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L1259-L1389
[B-i-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1234-L1240
[B-i-init]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid_init.c#L410-L439
[B-i-run]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L848-L867
[B-ff]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1325-L1333
[B-tpa-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1362-L1367
[B-tpa-run]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L407-L449
[B-ag-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1216-L1219
[B-ag-run]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L465-L483
[B-level-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1274-L1284
[B-level-run]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L572-L628
[B-air-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L870-L879
[B-mix-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1048-L1053
[B-air-core]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/core.c#L842-L866
[B-mix]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/mixer.c#L655-L679
[B-launch-keys]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L1313-L1319
[B-launch-lookup]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/cli/settings.c#L452-L455
[B-launch-core]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/fc/core.c#L937-L956
[B-launch-pid]: https://github.com/betaflight/betaflight/blob/e0b7bb01b17b21351057e9ead2d1ab39dd44fa16/src/main/flight/pid.c#L1386-L1418
[I-profile-count]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L225-L231
[I-profile]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/control_profile.c#L34-L102
[I-settings-rates]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1365-L1449
[I-pid-rate]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L1244-L1261
[I-curve]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/rc_curves.c#L34-L68
[I-smooth-keys]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L733-L749
[I-smooth-code]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/rc_smoothing.c#L50-L145
[I-pid-keys]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1835-L1907
[I-pid-impl]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L584-L604
[I-cd]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2325-L2330
[I-accel]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2078-L2087
[I-i-keys]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2066-L2077
[I-relax]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2260-L2270
[I-i-run]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L897-L955
[I-tpa-run]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L498-L509
[I-ag-keys]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2299-L2319
[I-ag-run]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L536-L545
[I-level-keys]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1907-L1924
[I-angle-limit]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L2015-L2026
[I-level-run]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/pid.c#L689-L725
[I-air-keys]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L1818-L1828
[I-mix]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/flight/mixer.c#L606-L633
[I-launch]: https://github.com/iNavFlight/inav/blob/e519b69b02e27c8bdc03b4a0889f1baaae211a54/src/main/fc/settings.yaml#L3010-L3095
[BF-doc-rates]: https://betaflight.com/docs/wiki/guides/current/Rate-Calculator
[BF-doc-launch]: https://betaflight.com/docs/wiki/guides/current/Launch-Control
[INAV-doc-tpa]: https://inavflight.github.io/docs/pid-tuning/pid-attentuation-and-scaling/
