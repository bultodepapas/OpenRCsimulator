# VQ-RTL-L1 · A shadow in a reflection

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Run the fixtures](../../../../research/performance/raytracing/realism/README.md#lit-reflections-and-field-lighting)

## Uranio · RTX 3060 Ti

A blocker outside the camera mask cut the reflected red face's linear red channel from **0.15996 to 0.08547**. The white reflection stayed stable. The packed-colour control missed this shadow. Both lit runs passed 42 checks and repeated all 23 PNGs and the pre-tonemap RGB means exactly. Each reflection window covers 17×17 pixels on a 1920×1080 resolved RGBA16F image. [Measurements and build hashes](linux-reflection.json)

The direct-only contribution was 0.074490 unblocked, zero behind the blocker and halfway between them at half shadow opacity. Calibrating the polished receiver from a known emitter gave a Lambertian prediction of 0.074493. This checks the relative scale and cosine on a flat face. A converged independent scene reference remains due. Additional arms covered a masked light, clearcoat, zero sun, emission, disabled hit colour and disabled specular tracing.

The first candidate produced a SPIR-V dominance error despite plausible pixels. The final shader returns a normal or zero and finishes directional-light selection before starting the shadow query. Khronos validation with synchronization checks reported zero errors across both runs and the H1 publication, H2a geometry and N3 regression fixtures. All 13 N3 PNGs matched H2a.

The experimental pass uses one hard visibility ray, the actual light mask and opacity, the existing caster colour, ambient estimate, emission and homogeneous exponential haze. Spatial cloud transmission, height and depth fog, textured hits and metallic secondary response remain open. The extra binding payload is bounded at 16 MiB of shared edges plus 80 KiB of instance spans, in addition to H2a storage. Total peak memory and GPU time require flight measurements.

## Windows · RTX 3090

The official Vulkan editor rendered ten 1920×1080 views with 4× MSAA at exposure 0.6. With a clear sky and colour ambient, changing the lower hemisphere from haze to field changed the mirror's display RGB from (0.729, 0.831, 0.871) to (0.243, 0.333, 0.161). The downward card stayed fixed. With sky ambient the same field change reduced the card from (0.239, 0.325, 0.365) to (0.051, 0.082, 0.043). This dark underside needs pilot review and calibration before promotion. [Sky measurements and hashes](windows-sky.json)

The top 320 rows matched the displayed control sky byte for byte for each weather state, including after a paused switch to fair cumulus. The experiment omits the direct solar disc from environment lighting and blends the field into the first five degrees below the horizon. It uses mean grass reflectance and an analytic sky estimate.
