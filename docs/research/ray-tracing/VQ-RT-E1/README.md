# VQ-RT-E1: engine lane baseline — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [Lane tooling](../../../../tools/graphics/raytracing/README.md)

**Result:** a from-source build of the pinned engine with no patches behaves like the official binary on the test host. This is the control every lane patch is compared against.

| Identity | Value |
| --- | --- |
| Source | `godotengine/godot` at `cafc17a192acf67903910a68aeb3c076c0907a4b`, shallow checkout, clean tree |
| Build | Debian 13, GCC 14.2, SCons 4.8.1, `platform=linuxbsd target=editor accesskit=no`, four jobs, 18 min 59 s |
| Binary | `godot.linuxbsd.editor.x86_64`, version string `4.8.beta.custom_build.cafc17a19`, 149 MB |
| Host | Linux test container, Ryzen 5 5500, NVIDIA GeForce RTX 3060 Ti, driver 620.70.10 |

| Check | Official binary | Lane build |
| --- | --- | --- |
| [F2 known-answer fixture](../VQ-RT-F2/README.md) | 90 passed, 0 failed | 90 passed, 0 failed |
| Game capture, Club field, Ugly Stik at 0.8 m, close-up view, Forward+ at 1920×1080 with native shadows | SHA-256 `7f0cec87…b8dc7154` | SHA-256 `7f0cec87…b8dc7154`, identical |

## Limits

- One capture and one fixture, on one host. No test suite, replay or native-kernel check was run on the lane build.
- AccessKit is disabled in the lane build and enabled in the official one.
- No export template was built.
