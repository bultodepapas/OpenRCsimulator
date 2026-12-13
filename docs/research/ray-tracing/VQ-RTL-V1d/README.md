# VQ-RTL-V1d · Pilot pass

[Five passes](passes.json) at 1920×1080 with 4× MSAA, 50° fixed camera
and `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Run
[capture_rt_pass.gd](../../../../app/tests/capture_rt_pass.gd) with
`--script`, the recorded arguments after the separator and a fresh
`--out=<directory>/result.json`. Set `OPENRC_RT_PASS` to the recorded
path. Full requires the research surface table. Run
[pass_compare.py](../../../../research/performance/raytracing/realism/pass_compare.py)
with the output directories in order.

The Stik crosses six metres at 30 m/s. Steps represent 30, 60 and 120 Hz
plus a three-metre jump at 10 Hz. The bank varies from −48° to +48°,
against the trees. For each rate the first pose warms up for eight draws.
Compare 48 samples including four starting poses against 25 independently
held positions. Motion is scripted. World time and propeller angle stay fixed.

The pilot crop spans (512,400) through (1408,864) exclusive. For Full,
a post-opaque compute pass queries the current TLAS generation. A 512×128
grid of vertical rays covers 12×3 m, starting 1.25 m above the pass and
ending 1.25 m below. Each word is zero for a miss or one plus the instance
ordinal. Compare the raw grid and PNG separately. The report hashes their
ordered sequences of hexadecimal SHA-256 digests.

- Uranio, noon, level and banking. All 96 pilot crops and hit grids matched
  the held poses byte for byte under Vulkan validation.
- Windows, 16:00, level. All 73 official Off crops matched patched Off.
  Combined changed the image. All 48 comparisons within each run matched,
  including all Full hit grids. Each process printed eight
  OpVectorExtractDynamic notices.

These samples bound visible residuals to the measured crop at display
precision. They do not measure pacing, HDR differences, the raw sun signal,
takeoff, camera switching, world replacement or physics replay.
