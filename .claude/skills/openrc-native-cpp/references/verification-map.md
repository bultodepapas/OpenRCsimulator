# Select native verification

Read only the rows needed for the change and intended claim. Commands, current
pins and required rosters stay in their owning guides and builders.

| Need | Authoritative route |
| --- | --- |
| Aircraft Linux build, oracle and deliberate mutation | [Build, verify, negative control](../../../../research/native-kernel/README.md#build-verify-negative-control); [builder](../../../../research/native-kernel/build.py), [runner](../../../../research/native-kernel/run.py) |
| Aircraft installation and installed-library checks | [Verification and local installation](../../../../research/native-kernel/README.md#verification-and-local-installation); use the current builder's complete applicable roster |
| Aircraft Windows | [Windows build](../../../../research/native-kernel/README.md#windows-build-nk-4); [Windows builder](../../../../research/native-kernel/build_windows.py) |
| Aircraft macOS ARM64 | [Mac source and package routes](../../../../research/native-kernel/README.md#experimental-macos-arm64); [Mac builder](../../../../research/native-kernel/build_macos.py), including its toolchain/engine selections and verification roster |
| Aircraft Linux/Windows production compile/link flags and receipts | [Production build contract](../../../../research/native-kernel/README.md#build-verify-negative-control) and [toolchain lock](../../../../research/native-kernel/toolchain-lock.json); use recorded effective flags, including the owning inlining pin, and requalify after lock changes. Do not apply GCC settings to other owners/platforms |
| Development diagnostics or diagnostic compilation database | [C++ development tools](../../../../research/native-kernel/README.md#c-development-tools-nk-3); [development wrapper](../../../../research/native-kernel/devtools.py). Its results do not qualify installation or production performance |
| Ground-vehicle native code | Its own [build](../../../../research/rc-monster-truck/native/README.md#pinned-build-tools), [parity](../../../../research/rc-monster-truck/native/README.md#parity-scope) and [installation](../../../../research/rc-monster-truck/native/README.md#installing-and-exporting) contracts; do not substitute the aircraft ABI, compiler or receipts |
| Law, integration, events, execution order or concurrency | [Numerical change checks](../../../../docs/tools/physics.md#numerical-change-checks) plus the affected native/reference and session checks |
| Backend selection, checkpoint and replay | [Actual backend selection](../../../../research/native-kernel/README.md#normal-flight-backend-selection) and [flight-log contracts](../../../../docs/FLIGHT-LOGGING.md) |
| Aircraft method timing or ledger instrumentation | [Native timing ledger](../../../../research/native-kernel/ledger/README.md) and [method-stats regression](../../../../app/tests/test_native_method_stats.gd); verify actual native call coverage and fingerprint/overhead checks. Disposable instrumented copies do not qualify production |
| Aircraft-kernel performance claim | [NK performance admission](../../../../docs/plans/native-kernel-roadmap.md#admission-rule), [same-binary switch A/B harness](../../../../research/native-kernel/ledger/README.md#admission-rule-4-switch-ab-harness) and [production tour](../../../../tools/godtest/PERFORMANCE_TOUR.md); timings across separate binaries do not establish rule 4, and live target-host confirmation remains distinct |
| Ground-vehicle performance claim | The [ground-vehicle plan](../../../../docs/plans/rc-monster-truck.md) and its native guide; keep its target workload and acceptance criteria distinct from aircraft NK thresholds |
| Remote execution or package delivery | [Shared-host admission](../../../../tools/testqueue/README.md) and the selected platform's native packaging section; source-editor evidence does not qualify an export |

Engine ABI precision must match the selected build. Float64 simulation storage
alone does not select a different engine build or binding ABI. Read the owning
lock and generated build configuration rather than inferring them from a C++ type.

Preserve failed attempts and inspect checked diagnostics, actual native execution,
source identities and required coverage before assigning a verdict. A receipt
records identity; establish execution and acceptance with the owning checks.
