# VQ-RTL-S2 · Short ground contacts

[Uranio runs](uranio.json) · [Instructions](../../../../research/performance/raytracing/realism/README.md#ground-contacts)

The pinned contact effect on the Linux 0018 research lane also darkened distant trees. The new switch keeps the minimum with the existing visibility only on the ground mark receiver. A 1 m sunward segment must project to more than 66 pixels along its major axis before the shortest 63-tap effect contributes. The term fades in over the next 30 pixels. A separate screen-border fade excludes the outer 66 pixels.

| Club view at −14° | Changed with stock contacts | Changed with ground contacts | Top 380 rows, stock → ground |
| --- | ---: | ---: | ---: |
| 09:00 north | 26,973 | 2,890 | 21,722 → 0 |
| 17:00 north | 39,390 | 4,723 | 32,386 → 0 |
| 09:00 azimuth 33° | 34,543 | 6,371 | 23,766 → 0 |

Count pixels with any RGB difference over one code from Off. The two north morning Off PNGs across binaries matched exactly. Five pixels changed by more than one code on the repeated ground trial, maximum 14. All 12 captures used the RTX 3060 Ti, 1920×1080, 4× MSAA and Khronos synchronization validation. No validation failures.

The ground mask includes consolidated field surfaces. The screen term can also pick up a nearby fence and cannot classify missing grass casters. The patch restricts composition, leaving full-screen compute cost intact. Keep the setting experimental until camera motion, fringe contrast and timing pass.
