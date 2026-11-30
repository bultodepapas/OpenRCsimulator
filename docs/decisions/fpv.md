# FPV presentation boundaries

Scope: camera ownership, native evaluation and instrument presentation for the universal FPV track. [Decision index](../DECISIONS.md) · [Implementation and qualification](../plans/universal-fpv.md)

## Universal FPV separates camera pose, vehicle telemetry and OSD style

**CAM-FPV, 2026-11-28.** Each activity owns one camera writer and supplies its drawn body pose. A separate calculation resolves the fixed mount or achieved gimbal joints. The first adapters compose the body and lens with Godot's built-in transform operators at the rendering boundary; the fixed-wing rig also exposes a scalar GDScript comparison. This keeps the first route available on the engine's supported platforms while separately packaged C++ evaluation and its performance gates remain open.

The planned C++ evaluator keeps a selectable GDScript reference and qualifies presentation loading independently of physics selection. Godot owns final projection and drawing. OSD styles consume the same detached family measurements and share alert ownership with the HUD, so changing an INAV-style or ArduPilot-style screen cannot change vehicle laws. Optional visual replay has its own identity and data. [Native and package constraints](../research/universal-fpv/2026-11-28-main.md)

Mount admission follows the actual airframe. Cabinless Stiks and the X99 use a nose view. The five cabin-equipped stock airplanes require nose, two-axis cockpit and fixed-fin views; cockpit structure and per-instance glazing are asset work. Keep these requirements distinct from a demonstrated nose route. [Mount requirements and evidence](../research/universal-fpv/2026-11-22-aircraft-camera-mounts.md)
