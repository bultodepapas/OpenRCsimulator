# Stock cloud tile

`cook.cpp` builds the stock seed 1253 tile used by the cloud cache. Its 2048²
texel centers span the 64-cell periodic field. R is the normalized five-octave
FBM; G is the unnormalized sum of octaves 0–2. Both are IEEE-754 binary16 in
little-endian, row-major, interleaved RG order. The hash uses unsigned 32-bit
wrap and the same constants and octave seeds as
[`cloud_field.gdshaderinc`](../../app/render/cloud_field.gdshaderinc).
Threshold, coverage, clustering and drift remain runtime operations.

From the repository root, with a C++17 GCC-compatible compiler, Python 3 and
the [pinned Godot](../../docs/TOOLS.md#developer-setup):

```sh
python3 tools/clouds/build.py             # verify; does not replace the resource
python3 -m unittest tools.clouds.test_cook
python3 tools/clouds/build.py --write     # intentionally regenerate the resource
```

Use `--cxx PATH` (or `CXX`) to select the compiler. The cook requires binary32
and round-to-nearest, and is compiled without fast math or FP contraction. It
checks the entire 16,777,216-byte raw tile against SHA-256
`93d9fa956cd6ef849e0e5c78e3d8de1a416edd31e0b158c3012b00bb4a305bac`.
The Godot packager compares 1,024 sampled points and the corners in both
channels against the independent CPU mirror, then stores a compressed `Image`
with `cloud_seed=1253` and `cloud_recipe=1`. A fixed root resource ID makes
repeated serialization with the pinned engine byte-reproducible. The check
rebuilds the complete resource and compares all bytes; it refuses stale data.
Temporary work uses the OS temporary directory; on the owner's Windows machine
set `TEMP` and `TMP` to `F:` (or the documented alternative) first. A verified
replacement is staged beside the destination only for the atomic final write.

This is an offline generator with explicit scratch inputs and outputs. The
checked runner's pool and enrolled-host focused-check routes reject those
external arguments and run on immutable snapshots, so these commands work on an
unenrolled standalone host without a configured pool; they do not bypass a
configured authority. A queue-supported generator route is still needed for
enrolled hosts. The independent C++ unit test does not launch Godot.

If the field algorithm, tile size, channels or float policy changes, update the
recipe and its runtime admission together, regenerate intentionally, and run
the shader agreement, lifecycle, visual and export checks. The CPU comparisons
do not establish GPU agreement, visible equivalence or target-device speed.
Other seeds retain their runtime path. Generated data and code are project-owned.
