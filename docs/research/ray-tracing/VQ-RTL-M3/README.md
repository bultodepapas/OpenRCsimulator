# VQ-RTL-M3 · Cold lake capture

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Measurements and hashes](lake.json)

Windows, RTX 3090, official 4.8-beta2, Vulkan Forward+, 1920×1080. At 08:00 with the clock fixed at 1.5 s, the overhead lake region averaged (8, 13, 15) in display RGB8 on draws 2, 4 and 8. Draws 16, 32 and 60 agreed at (39, 52, 65). The probe reported one refresh request throughout. Removing the probe kept the region stable from the first draw. The active planar route used a 960×540 viewport with reflection mask zero and matched its own final region by draw 2.

Run [the landscape capture](../../../../app/tests/capture_landscape_upgrade.gd) with the following user arguments in separate output directories. Leave the planar environment variable unset for the probe. Add `--lake_reflection=off` for the no-probe case or set `OPENRC_LAKE_REFLECTIONS=planar` for the planar case.

```text
--width=1920 --height=1080 --lake_sequence --cases=lake_overview,lake_shore --frames=6 --time-of-day=08:00 --out=<directory>
```

Each arm recorded 13 images per view at 4× MSAA. The overview ran first, so the shore view used a warmed scene. The diagnostic shader can remove transmission, body, direct light or fog separately. A fifth trial lights the body separately from the sampled scene and changes water specular to 0.357. It darkened the overview by about 13 RGB8 levels on average. Its approximate path length and combined changes require further isolation. All six regions returned to baseline after withdrawal. Only the sequence script compiles these controls. The editor printed `OpVectorExtractDynamic is not supported yet` during the runs. No script or shader errors were reported.

## Main camera

The original two-draw capture reproduced black water from 40 m. With 16 additional draws the central region went from (12, 18, 20) to (92, 106, 119). The region matched exactly in two independent launches. Use the normal app with the following arguments.

```text
--capture --scripted --t=1.5 --time-of-day=08:00 --engine_shadows --look_alt=40 --look_az=51.45 --look_el=-13.0 --rt=off --out=<file.png>
```

The guard applies to Forward+ still captures with the lake in the camera frustum and the probe mask active. It adds no live-flight wait. This evidence covers one driver and a fixed clock. The renderer does not expose a completed cubemap generation through this script.
