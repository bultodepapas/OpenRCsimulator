# NVIDIA CT and capped GOD TEST, 2 December 2026

Owner: GOD-13 / GOD-12, standalone test-host preparation and exploratory performance.
Measured source: `f41d68d51843def7c1465bb270175afea11e8a57`, the frozen
[complete Automatic correction](2026-12-02-megatron-automatic-profile-fix.md).
Later Kyoto/native changes on main are outside this record.

## Environment and acceptance boundary

An unprivileged Debian 13 CT was created on the shared Ryzen 5 5500 / RTX 3060 Ti
8 GiB host: six logical CPUs, 12 GiB RAM, 80 GiB disk, on-demand and not enrolled
in the test pool. The physical GPU remains shared with Frigate. Host driver
620.70.10 and guest graphics/NVML userspace 620.70.10-1 match; no host driver,
power, fan or clock setting was changed. The private HomeLab CT asset owns access,
provisioning, device mappings, guard bootstrap and retained paths.

Official Godot `4.8.beta2.official.cafc17a19` was verified by release checksum;
executable SHA-256 `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`. The native artifact came from [CI
46905027884](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46905027884)
/ artifact 15621606425, ZIP SHA-256
`ffad90aabf390e28e5cc167218c9af90c22f9f2a2d0a5ed78692ca88c5dfbd7e`.
The installer accepted its source-bound gate roster. On this AMD target, checked
native stage/session/replay tests passed 104/348/249 assertions respectively.
All nine measured flights confirmed the actual native backend and binary SHA-256
`22b3a2ef669866cadb773278bf2777f259f0113577dae39b44bce054807f1378`.

## Presentation and thermal failures retained

GPU enumeration and NVIDIA EGL/Weston GL worked before Godot could present.
Godot selected the RTX but its Vulkan surface query returned -13 on both X11 and
Wayland. A vkcube trace found a failed open of nvidia-modeset. Exposing that one
additional device made the same cube finish and the checked X11/Vulkan fixture
pass. No card0 or UVM access was added. This establishes a configuration-specific
dependency, not a universal Vulkan rule. The fixture's 95 assertions check scene
integration and engine diagnostics; they do not establish rendered pixel quality.

The first uncapped kiosk-shell tour triggered the independent 80 °C CPU-or-GPU
guard and only the owned CT was stopped. Its last retained sample was GPU
78.91 °C / CPU 49.625 °C; that guard revision discarded the triggering reading.
The exact value and triggering sensor are therefore unavailable. NVML reported
fan speed 0%; physical fan operation could not be checked. The uncapped workload
is not thermally qualified.

A separate capped kiosk attempt completed one valid Stik route, then Weston
crashed on client teardown. The kernel located a protection fault in
kiosk-shell.so; the other eight attempts could not open a display. This does not
establish an OpenGL driver cause. All failed attempts remain retained.

Switching only to Weston desktop shell passed two Vulkan and one OpenGL client
start/close checks, each with 95 assertions and zero engine errors, followed by
a valid focused application check at 1920×1080. The final tour below uses that
desktop-shell route; Wayland after the device correction was not retested.
[Weston manual](https://manpages.debian.org/trixie/weston/weston.1.en.html).

## Final workload and results

The standard V1 tour ran three repeats each of Stik, Avanti and Corsair: nine
applications, ordinary menus, airborne circuits and clean shutdown. It does not
test takeoff, landing or the proposed scenic/crash revision. Output was virtual
1920×1080 borderless, Weston 14 desktop GL/Xwayland, Forward+/Vulkan, Automatic
graphics, Medium scene detail, Native reconstruction, DRS off, VSync disabled
and an explicit **60 FPS application cap**. Actual scaling and preferences are
retained per phase in the compact record. Automatic's RTX recommendation and
the benchmark overrides are separate fields. The RTX policy recommended 2x MSAA,
Medium shadows and borderless output.

All nine final cases have valid data and complete V1 coverage. The suite admitted
all three repeat groups. Values are medians of three per-run circuit statistics;
brackets show their range. Frame percentiles were not pooled.

| Aircraft | Mean FPS | 1% low FPS | p95 / p99 ms |
| --- | ---: | ---: | ---: |
| Stik | 59.99 [59.99–59.99] | 48.96 [46.27–51.13] | 17.60 / 18.19 |
| Avanti | 59.99 [59.99–60.00] | 48.63 [48.32–52.23] | 17.66 / 18.27 |
| Corsair | 59.99 [59.98–59.99] | 49.19 [44.12–49.42] | 17.68 / 18.42 |

No measured circuit interval exceeded 50 ms. The largest circuit interval was
42.17 ms. These describe callback pacing, not isolated GPU frame duration.
All flight-boundary scale observations were 1.0. Phase simulation/wall ratios
ranged from 0.999986 to 1.000041; the lowest supported one-second ratio was
0.995294, with maximum observed lag 6.81 ms. Each circuit has a partial tail;
the retained pace receipts disclose boundary exclusions and support.

These capped results measure pacing at the selected target, not maximum FPS or
the safety of the earlier uncapped workload. They also differ from Megatron's
Compatibility/Low/75% workload; no isolated hardware speedup is claimed.
The [compact measurement record](2026-12-02-uranio-measurement.json) retains each
case's hitches, maxima, phase/local simulation pace, loaded graphics, backend,
observer coverage and whole-route watcher counts. Menu/loading incidents must
not be assigned to the airborne circuit. Loading phases lasted 3.10 to 7.57
seconds, with assigned intervals up to 723.81 ms. They remain a
responsiveness concern despite the steady flight average. Startup includes the
normal introduction, and its first collector span is a bootstrap interval rather
than an independently qualified callback measurement.

## Monitoring, closure and primary evidence

During the final tour, 918 discrete host observations
recorded CPU 42.38–55.00 °C and GPU
54.25–63.25 °C; maximum sample gap
2.01 seconds;
the separately bracketed one-second NVIDIA samples reached 63.41 °C.
Frigate remained healthy in the observed metrics;
there were 123 distinct source updates, process FPS
4.8 to 5.2,
2 nonzero skipped-rate updates (maximum
0.2 fps), and inference time
5.91 to 8.23 ms. These checks do not independently qualify recording continuity.

The external guard used a systemd watchdog and deadline, independently recorded
CT creation identity and bounded CT-only cleanup. Its service thresholds are
local conservative heuristics, not a Frigate SLA or GPU reservation. Original
controller-death, pause and deadline trials are retained. All three were repeated
successfully against the final guard/cleanup hashes after the campaign. Each
receipt confirms CT603 stopped and retains only CT603 stop commands; the other
guests were checked separately at final teardown. A missing stop
receipt is unconfirmed cleanup, not permission to launch a duplicate.

NVIDIA samples and timing are retained, but the overall GPU sampler remains
partial: visible vendor 1002 prevents a supported absence classification for AMD,
and no AMD DRM card was observed. A separate
[post-tour PCI observation](2026-12-02-uranio-pci-observation.json), on the unchanged
parent boot, identifies that function as Renoir HD audio, class 0403. Those detailed
class/device rows were not part of the original GPU samples. The classifier refuses to treat
AMDGPU monitoring as inapplicable. The original gate verdict is preserved:
**valid / complete / not_qualified**.
Case 004 also has incomplete GPU timing validation (`invalid_backend_bracket`),
despite 124 available NVIDIA samples and approximately one-second poll gaps.
Its timing verdict remains incomplete; it is a separate limit from AMD inventory.
A future classifier correction needs class-aware inventory and fail-closed checks
for unreadable or unbound GPU identities; this campaign does not change that gate.
No physical scanout, native drawable dimensions, visual quality, isolated GPU cost
or full hardware acceptance is claimed.

The CT was returned to stopped, leases closed and temporary collection mount
removed. Other guest configurations and Frigate's recorded start identity were
checked separately. Writers were stopped before final hashing. The raw archive
is 31,341,679 bytes, SHA-256 `652d5c715bc6f423ce1b2151221b487f575059acdd3ba123eae4fd069d491804`;
all 730 members, including the manifest, were verified by size
and SHA-256. Manifest SHA-256: `ad3ad2e4cb2b6bec688a924bcf7803a6ed23407a7a2572a2594d9be34ae9f289`. The workstation's
ProgramData benchmark pointer locates the private archive and retained source /
import / engine ancestors needed for revalidation. The
archive excludes source/import caches, symlinks and profile bulk; saved settings
are included. Selected original files were hash-checked against their staged
copies. This is a verified archive of the selected evidence, with the separately
retained ancestors required by the owning tool. The
[GOD TEST guide](../../../tools/godtest/PERFORMANCE_TOUR.md) owns ordinary commands
and interpretation.
