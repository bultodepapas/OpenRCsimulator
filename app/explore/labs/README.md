# Exploration labs

Interactive, educational modules that an `openrc-exploration v1` pack opts into through `labs`
([explorer_screen.gd](../explorer_screen.gd) header documents the hook). A lab builds its own controls in the
panel section it receives and its 3D effects under its stage node, and animates from the explorer's integer
240 Hz `tick` only (no frame time, no shader `TIME`). Labs are presentation: they read pack data and measured
mechanisms and must label anything not measured as illustrative.

| Lab | Pack | What it teaches |
| --- | --- | --- |
| [engine_lab.gd](engine_lab.gd) (+ `_model`, `_effects`, `_diagram`) | GP123 + WJ-71 | Two-stroke cycle with measured ports, CDI ignition, combustion, exhaust and scavenging flow, the diaphragm carburettor's circuits; [record](../../../docs/research/exploration/engine-lab.md) |
