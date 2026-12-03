---
name: openrc-native-cpp
description: "Implement or review OpenRC C++/GDExtension code, migrate GDScript computations, measure native performance, or diagnose build, parity, backend-selection and qualification failures. Use for native modules and their Godot adapters."
---

# Change native OpenRC code

## Choose the owner

Read applicable `AGENTS.md` files and the
[native backend policy](../../../docs/STACK.md#native-backend-policy).

- Aircraft kernel and adapters: use the
  [native guide](../../../research/native-kernel/README.md) and
  [work plan](../../../docs/plans/native-kernel-roadmap.md).
- Ground-vehicle evaluator: use its independent
  [native guide](../../../research/rc-monster-truck/native/README.md).
- Another native component: locate its source, builder, reference and consumers
  before applying either kernel's build or qualification rules.

For an aircraft-kernel performance port, apply the existing
[admission rule](../../../docs/plans/native-kernel-roadmap.md#admission-rule).
Other native owners use their own acceptance policy; do not transplant NK thresholds.
For new native work or a correctness/maintainability change, state that purpose;
do not invent a budget-overrun prerequisite.

## Preserve the boundary

Map the reference implementation, native entry point, adapters and consumers.
Preserve float64 state, the fixed simulation clock and the owning reference
contract. `Simulation` retains accepted-state commit, publication, checkpoint and
rollback; a wider ownership change follows its existing decision and gates.

For aircraft numerical changes, follow the
[exactness rules](../../../research/native-kernel/README.md#exactness-rules-keep-them-when-extending-the-port),
including qualified arithmetic wrappers, operation order and malformed inputs.
Treat arithmetic, ABI, compiler-option or dependency changes as explicit contract
changes with the owning reference and qualification gates. Preserve refusal,
fallback, mutation, lifecycle and replay behavior unless intentionally revising
that contract and its consumers.

Keep active scene-tree operations on the main thread. Workers own detached
inputs/results; native code does not make a Godot API thread-safe. Follow the
[runtime boundaries](../../../docs/STACK.md#godot-runtime-boundaries).

## Build and establish the claim

Use the owning builder and lock on the target OS/architecture through its admitted
host route. Read only the relevant [verification route](references/verification-map.md).
Keep development builds, production installation and package qualification separate.

Run focused checks while editing. Before installation or promotion, execute the
complete applicable roster required by the current builder/installer. A negative
control must fail for its intended detected difference; timeouts, loader errors
and script errors do not establish detector sensitivity.

Confirm the actual backend and native call coverage on the exercised path.
A successful build, matching fallback or historical receipt is insufficient.
Retain source, engine, binary, toolchain, test and host identities with raw checked
results under the existing
[evidence conventions](../../../docs/DOCUMENTATION.md#evidence-and-link-checks).

Report software correctness, numerical checks, physical/pilot validation and
target-hardware performance separately. For performance changes, compare the
qualified production path under the owning measurement contract.
