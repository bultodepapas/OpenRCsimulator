# Ray-tracing engine lane (VQ-RT-E)

The official engine can trace ray queries from compute passes, which is enough for the composited aircraft shadow. Putting ray-traced visibility inside the renderer's own lighting needs a patched engine. This directory holds that lane: the pinned source, an ordered patch set and the build wrapper. The [plan](../../../docs/plans/optional-ray-tracing.md#47-engine-lane) owns scope and gates; the [baseline record](../../../docs/research/ray-tracing/VQ-RT-E1/README.md) shows what an unpatched lane build reproduces.

## Build

```sh
tools/graphics/raytracing/build_lane.sh <work-dir> [editor|template_release]
```

- The first run makes `<work-dir>/godot`, a shallow checkout of the pinned commit `cafc17a192acf67903910a68aeb3c076c0907a4b`.
- Every `patches/*.patch` is applied in name order to a clean tree before each build. With no patches the result must behave like the official engine.
- The build log is `<work-dir>/build-<target>.log`. It starts with the pin and the applied patches with their hashes.
- The script stops the build when any hardware temperature sensor reaches 80 °C.
- Debian packages needed: `build-essential scons pkg-config python3-zstandard` and the X11, Wayland, audio and udev development packages that Godot's Linux guide lists.
- AccessKit is disabled because it needs a separately downloaded SDK. It does not affect rendering.

A full editor build took 19 minutes with four jobs on a Ryzen 5 5500. Later builds reuse the objects.

## Rules

- One patch per seam, numbered, each also offered upstream where it is a general fix.
- A lane build is a different engine from the official one. Before it ships it needs its own native-kernel, replay and package checks, like the other custom-engine products under [`tools/graphics/`](../README.md).
- Run GPU checks through [`run_gpu_fixture.sh`](../../../research/performance/raytracing/README.md#guarded-runner).
