# VQ-RTL-S4 · Directional shafts

Keep the ordinary fog. The extra volume reduced local aircraft contrast while the shadow signal remained small. There was no demonstrated shadow range fault to justify tracing a second volume.

[Windows measurements](windows.json) · [Capture](../../../../app/tests/capture_rt_shafts.gd)

Use official 4.8-beta2 on High Vulkan Forward+ at 1920×1080. Run the script with `-- --out=<fresh directory>/shafts.json`. The Stik faces the camera against a clear sky with the sun at 12°. A shadow-only slat interrupts light in front of the dark backdrop. Sky injection and temporal reuse are off. Compare the control, volume with slat, volume without slat and restored control at each distance. All three restored PNGs matched exactly on the RTX 3090. A separate sunset check confirmed withdrawal. The developer switch is `OPENRC_RT_SHAFTS=on` with engine shadows.

| Distance | Aircraft contrast, control → volume | Mask pixels | Maximum slat difference |
| --- | ---: | ---: | ---: |
| 20 m | 0.569 → 0.559 | 168 | 7 |
| 50 m | 0.640 → 0.610 | 20 | 5 |
| 100 m | 0.394 → 0.367 | 2 | 3 |

Exploratory display-space measurements use Rec.709 weights on 8-bit codes. Inside [860,960) × [510,570), keep control pixels below 170 and divide their mean by the sky mean at the same columns over rows [480,500). Contrast is one minus that ratio. The 100 m sample is too small to judge visibility. The last column compares the two volume frames over the entire image. This measures the stock shadow-map alternative independently of the custom lane.
