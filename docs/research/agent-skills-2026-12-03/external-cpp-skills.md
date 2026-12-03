# External C++ skills: repository and community review

**Reviewed:** 3 December 2026. **Track:** DX-SKILL.
**Project basis:** research branch at
[fdd77c9](https://github.com/bultodepapas/OpenRCsimulator/commit/fdd77c955e6eaca89a4d30d046e740372f54ba1c),
including main
[7e83f4d](https://github.com/bultodepapas/OpenRCsimulator/commit/7e83f4d545f63861026882ebc95fd49bd50dee9d).
Both remote refs were rechecked for this review.
This extends the [skill architecture investigation](README.md).

## Recommendation

Use external skills as reviewed technical references for specific native tasks.
Among the general C++ entries inspected, **Whetstone is the closest fit to the
current aircraft kernel**: it starts at C++17 and explicitly defers to project
conventions. GodotPrompter, GDB/LLDB, HPC Toolchains, Intel's Linux profiler guidance
and Trail of Bits' fuzzing material offer more focused techniques.

That is a compatibility judgment, not a measured ranking of agent quality.
No candidate supplies OpenRC's ownership, numerical, backend-selection and
qualification contracts. Keep those decisions in
[openrc-native-cpp](../../../.agents/skills/openrc-native-cpp/SKILL.md).

The most useful next adaptation would be a **conditional native-debugging
reference**, reached through the existing native and live-debug workflows.
A new discoverable skill is not justified yet: those workflows already own the
native verification route and the live session lifecycle. Consider a separate
entry only if repeated real investigations demonstrate an unresolved routing need.

This follow-up adds research and provenance. It does not install a package, add
an active skill, execute upstream examples or change the native implementation.

## What was inspected

The reproducible source set contains **16 SKILL.md entries from 11 repositories**,
selected companion files and the license at each pinned revision: **34 files
recorded in the ledger**. Additional exploratory reads informed candidate selection;
34 is not a count of every page or file consulted.
The [machine-readable ledger](external-cpp-sources.json) records repository,
commit, path, Git blob SHA, source size, scope and recommendation. Technical
checks used official Godot, LLVM and CMake documentation. Forum reports were
treated as first-person evidence about the author's experience.

These are selected sources, not a complete census of GitHub, every companion file,
every installer or every forum. Repository reputation, stars and repeated
marketplace listings were not treated as evidence of task success.

### Entry size and intended use

Counts include frontmatter and whitespace. Characters are Unicode code points;
these are **neither model tokens nor startup-context measurements**. Conditional
references are excluded from entry size. A small entry may still load substantial
additional material.

| Inspected entry | Lines | Characters | Assessment for OpenRC |
| --- | ---: | ---: | --- |
| [Whetstone · ia-cpp-systems][whetstone_entry] | 89 | 5,623 | General review reference |
| [GodotPrompter · gdextension][godotprompter] | 231 | 11,039 | Adapt native boundary material |
| [Low-level dev · gdb][gdb] | 186 | 6,329 | Conditional debugging reference |
| [Low-level dev · lldb][lldb] | 228 | 5,703 | Conditional debugging reference |
| [HPC-Skills · hpc-toolchains][hpc] | 73 | 3,644 | Adapt failure diagnosis |
| [Intel · linux-perf][intel_perf] | 254 | 12,322 | Measurement portions only |
| [Trail of Bits · harness-writing][tob_harness] | 612 | 21,222 | When a fuzzing task exists |
| [Trail of Bits · address-sanitizer][tob_asan] | 339 | 11,543 | Correct platform advice first |
| [ECC · cpp-testing][ecc_testing] | 325 | 9,153 | Adapt test design |
| [DiamonDinoia · cpp][diamon_entry] | 141 | 8,751 | Adapt routing; correct numerics |
| [Jeffallan · cpp-pro][jeff_entry] | 120 | 4,660 | Selective reference |
| [ECC · cpp-coding-standards][ecc_standards] | 724 | 22,291 | Broad reference on demand |
| [Trail of Bits · modern-cpp][tob_modern] | 187 | 8,632 | Security review on demand |
| [Agentic Awesome Skills · cpp-pro][sick_entry] | 62 | 2,216 | Low incremental value here |
| [fetasty · godot-gdextension][bad_godot] | 291 | 9,040 | Do not adopt unchanged |
| [Low-level dev · cmake][low_cmake] | 241 | 6,732 | Correct example version first |

All inspected repositories declare MIT at the recorded revision except
**trailofbits/skills, which declares CC BY-SA 4.0**. The ledger links each exact
license file. No upstream skill text or implementation is vendored by this change.

## Strongest candidates and their limits

### Whetstone: general C++ review

The [entry][whetstone_entry] gives a C++17 baseline, conditional C++20 use, explicit
precedence to local conventions and useful ownership/copy/move review prompts.
Its [interface reference][whetstone_values] discusses borrowed lifetimes and
boundary changes; its [concurrency reference][whetstone_concurrency] highlights
named lock guards and reentrant callbacks.

Adapt its review questions, not its unconditional verification bundle. OpenRC
does not acquire CMake, GoogleTest, a new warning policy or sanitizer support by
loading this file. Inspect the actual pinned builder rather than only
CMakeLists.txt. Its statement that adding a destructor necessarily causes deep
copying is too broad: implicit moves are suppressed, but the resulting behavior
depends on the available special members. Its raw-allocation rules also need the
actual binding and ownership context.

### GodotPrompter: the engine/native boundary

The [GDExtension entry][godotprompter] covers registration, entry symbols,
platform library selection and Godot/native interoperation. Its
[native-debugging reference][godotprompter_debug] correctly treats the engine as
the process hosting the extension. This is more relevant to OpenRC than a generic
language persona.

Use it to inform an existing extension investigation. Its new-project setup,
submodule and generic build examples must not replace OpenRC's locked engine,
API, bindings or independent native owners. Attach, symbol generation and
sanitizers still need the owner's actual development route and an admitted host.

### GDB and LLDB: native failure investigation

The [GDB][gdb] and [LLDB][lldb] entries organize stacks, threads, breakpoints,
watchpoints and core-dump work around concrete debugger tasks. They are useful
models for an on-demand diagnostic reference.

Adapt commands to the real debugger, OS and process state. A blanket debug-flag
instruction does not authorize replacing production flags. Match source, loaded
library and symbols, preserve the owned session, and distinguish observation from
commands that can execute code in the target. A debugger's process recording is
also a different mechanism from OpenRC's flight-log replay.

### HPC Toolchains: identify which build stage failed

[HPC Toolchains][hpc] separates configuration, compilation, linking and runtime
loading, and points to compiler, standard-library and ABI mismatches. This
diagnostic structure is useful even outside HPC.

The transferable portion is fault isolation. Selecting a new MPI/compiler stack,
importing Spack/BLAS dependencies or replacing the current build system is outside
the ordinary OpenRC native task. Read the effective command and lock first, then
inspect only the reference relevant to the failure.

### Intel: Linux performance investigation

[Intel's linux-perf entry][intel_perf] provides techniques for CPU counters,
hotspots, contention and scaling. It also explicitly calls another skill for SIMD
optimization as soon as certain source patterns appear.

For OpenRC, reuse measurement guidance selectively. A serial floating-point
accumulator is not permission to reassociate arithmetic or add parallel sums.
Its result must remain consistent with the owning exactness contract. Counter
availability and process execution must follow host policy; Linux samples do not
qualify a Windows or macOS production path.

### Trail of Bits: fuzzing and security work

[Harness Writing][tob_harness] is useful when a native input boundary needs
malformed-input exploration, deterministic reset and reproducible crash cases.
At 612 lines it is a focused subject with a substantial activation body. Load it
for that task, not every C++ edit.

The [ASan entry][tob_asan] needs a correction before reuse: it advises skipping
Windows and macOS broadly, while [LLVM's documentation][llvm_asan] lists both
and describes platform-specific limitations. The
[modern-cpp entry][tob_modern] is a separate security/hardening reference; build
systems are explicitly outside its scope. Neither hardening nor fuzzing replaces
OpenRC numerical parity or production qualification. Preserve the distinct
CC BY-SA license if material is later reused.

## Useful ideas from broader collections

**ECC testing.** [cpp-testing][ecc_testing] has a sensible testing-specific trigger
and useful deterministic inputs, test isolation and failure-reproduction advice.
Its examples assume GoogleTest/GoogleMock, CMake/CTest and sometimes C++20; repeated
unbounded parallel builds also need replacement with the admitted resource budget.
Use the principles with the existing test owner. The separate
[coding-standards entry][ecc_standards] is 724 lines and broadly applicable to C++;
it is better treated as selected review material than mandatory background.

**DiamonDinoia.** [skill-cpp][diamon_entry] detects the target standard and routes to
topic references. This is a useful organization pattern for context economy.
Its [numerics reference][diamon_numerics] discusses independent oracles and
floating-point behavior, but overstates two rules: FMA does not always produce a
different value, and approximate comparison is not a universal replacement for
exact checks. For example, 2 × 3 + 4 is exactly 10 with or without fusion.
OpenRC's exact/bitwise oracles retain their purpose. Bundled tooling and scripts
were not executed or audited as a whole.

**Jeffallan.** [cpp-pro][jeff_entry] has clear task routing and conditional
references. Its blanket C++20/23 direction and generic build assumptions are a
weaker fit to the current aircraft kernel. More importantly, the
[memory reference][jeff_memory] contains an Arena owning a raw allocated buffer
and deleting it in its destructor without copy control. An implicit copy aliases
that buffer and can lead to double deletion. This is a source-level defect found
by inspection, not an executed failing test. Its references need review before
being used as implementation templates.

**Agentic Awesome Skills.** The [cpp-pro entry][sick_entry] is brief but mostly a
generic expert role/checklist. The [playbook][sick_playbook] adds introductory
examples, including a C++20 ranges example. Brevity alone does not give it a
distinct OpenRC decision to own. Its default CMake, test-framework and benchmark
outputs add little to the existing project workflow.

## Examples that should not be copied unchanged

The [fetasty GDExtension entry][bad_godot] asserts blanket incompatibility across
minor Godot versions, including 4.3 to 4.4. Official
[Godot documentation][godot_compatibility] instead describes older-target
extensions generally working on later minor versions, with explicit exceptions
and precision requirements. Its example also uses misspelled GDotExtension type
names. These observations apply to the pinned file; no example was compiled.

The debugger collection's [CMake entry][low_cmake] presents a preset example using
schema version 6 under a CMake 3.20+ heading. Official
[CMake documentation][cmake_presets] dates schema 6 to CMake 3.25. This does not
invalidate every debugger instruction in the repository, but illustrates why a
useful skill and an unreliable neighboring example can coexist.

These findings are reasons to review specific content. They are not claims that
all work by an author is defective or that a full repository audit was performed.

## What the forums actually establish

| Discussion | Evidence observed | Limit |
| --- | --- | --- |
| [Whetstone header-trigger report][forum_header_triggers] | The maintainer reports overlapping C/C++ header matches loading about 24 KB of skill content | Author self-report and plugin promotion; no controlled C++ quality comparison |
| [Embedded development][forum_embedded] | A mostly C++ STM32 developer describes reviewing output and adding project rules; participants also discuss custom bench tooling | Individual experiences, including disagreement about review cost |
| [200-skill collection][forum_collection] | The author explicitly distinguishes structural/example checks from proving skills help agents | Collection size and valid files do not establish efficacy |
| [Skill usefulness discussion][forum_usefulness] | Participants contrast generic personas with concrete, repeatable procedures | Mixed anecdotes rather than expert consensus or a C++ benchmark |

Exact publication dates were not independently established where search-index
dates and rendered relative timestamps differed. The ledger records the access
date. A separate Whetstone follow-up was visible in search indexing but could not
be directly verified; it is not used to support this recommendation.

In this bounded search, no independent controlled comparison was found showing
that one named general C++ skill improves OpenRC-like native work. The practical
lesson is to test both **selection** and **task results**. Forum reports give
failure cases worth including, not a universal ideal skill count.

## Fit to OpenRC's current native work

The [aircraft builder](../../../research/native-kernel/build.py) and
[toolchain lock](../../../research/native-kernel/toolchain-lock.json) pin C++17
and qualified floating-point options. The
[native workflow](../../../.agents/skills/openrc-native-cpp/SKILL.md) preserves
independent owner/ABI boundaries, reference behavior, native call coverage and
target-OS evidence. These are the constraints used in the judgments above.

There is already a concrete sanitizer constraint: the
[aircraft guide](../../../research/native-kernel/README.md) requires a compatible
ASan-built Godot for its Linux ASan mode. The pinned official editor's
RTLD_DEEPBIND path is rejected. Generic advice to add ASan flags cannot resolve
that host-engine mismatch, and the development mode is not a production
qualification receipt.

### Proposed adaptation, not implemented by this follow-up

| Need | Appropriate home | Why |
| --- | --- | --- |
| Native change, migration, parity and qualification | Existing openrc-native-cpp | Already owns the project-specific outcome |
| Native crash, hang, stack or symbol investigation | Conditional native reference, linked from the existing native verification map and live-debug map | Adds missing technique without duplicating session/build ownership |
| Ownership, move/copy, ABI and lifetime review | Short conditional C++ reference informed by Whetstone | Does not need a second general C++ skill in default discovery |
| Configure/link/loader diagnosis | Relevant owner guide or verification reference | Effective builder and lock must stay authoritative |
| Profiling interpretation | Existing measurement route with selected Linux/OS-specific references | Keeps diagnostic evidence distinct from production performance claims |
| Fuzzing a concrete parser or C ABI boundary | Task-specific reference first; a dedicated skill if the workflow recurs independently | Useful only when inputs, reset behavior and failure oracle exist |
| Language syntax, one debugger command, current tool schema or compiler pin | Existing docs/help/configuration | These do not independently justify discoverable skills |

A native-debug reference should connect symptom, owned target process, actual
backend, matching engine/library/source/symbol identities, minimal reproduction,
raw stack or diagnostic output, and cleanup. Select the debugger by the actual
target OS. After a fix, return to the owning native checks. Avoid copying the
live-session lifecycle into another place.

OpenRC's first-party validator deliberately accepts a two-field frontmatter
subset. Upstream keys such as paths, class, risk or allowed-tools are not directly
portable into that catalog. A file glob's effect also depends on the client.
Adapt metadata through the [existing maintenance workflow](../../../tools/skills/README.md);
do not assume that copying the upstream directory preserves routing behavior.

### How to evaluate a future adaptation

Use the same source revision, model, client, task inputs and resource limits for
the existing workflow and the candidate reference. Include held-out tasks and
near misses: an ownership bug, an exact-arithmetic optimization, a link/loader
failure, a native crash, a post-mortem core, an initially unexplained crash, a live
bridge-only issue and a generic C++ question. Cross-links alone do not establish
that the client will discover the right reference for a stopped or unknown target.

Judge correct routing separately from a correct fix. Record relevant loaded
content, tool/build changes, retained source/binary identities, regression results
and unjustified qualification claims. Any comparison of latency or tokens needs
actual client measurements. Do not infer it from Markdown character counts.

No such task-quality experiment was performed in this search. The proposed
evaluation is a way to decide whether a reference earns its context cost before
promoting it into a new default skill.

## Review outcome

Validation checked the source ledger's counts, pinned identities and internal
references, all 25 local links/anchors in the two affected Markdown documents
against the staged Git tree, and whitespace with git diff --check. The unchanged
catalog passed its integrity check: 10 first-party entries, exact client mirrors,
270 pinned Blender files and 210 skill links. No runtime or native tests were
needed for this research-only change; no task-quality gain is claimed.

The existing catalog remains unchanged. The research supports selective technical
reuse and a narrow native-debugging reference as a future candidate; it does not
support installing a large general C++ pack. The source ledger preserves exact
upstream identities so a later implementation can review changes, licenses and
the actual files again.

[jeff_memory]: https://github.com/Jeffallan/claude-skills/blob/111c923e6f2dd4ce293265af55662f1c36deb823/plugin/skills/cpp-pro/references/memory-performance.md
[jeff_build]: https://github.com/Jeffallan/claude-skills/blob/111c923e6f2dd4ce293265af55662f1c36deb823/plugin/skills/cpp-pro/references/build-tooling.md
[ecc_testing]: https://github.com/affaan-m/ECC/blob/4adeee6732a12d1540f49a4d50a38ce8c97f9a53/skills/cpp-testing/SKILL.md
[ecc_standards]: https://github.com/affaan-m/ECC/blob/4adeee6732a12d1540f49a4d50a38ce8c97f9a53/skills/cpp-coding-standards/SKILL.md
[diamon_entry]: https://github.com/DiamonDinoia/skill-cpp/blob/f2617fb8cf277caa86257dc41b8eff38531fc664/skills/cpp/SKILL.md
[diamon_numerics]: https://github.com/DiamonDinoia/skill-cpp/blob/f2617fb8cf277caa86257dc41b8eff38531fc664/skills/cpp/references/numerics.md
[godotprompter]: https://github.com/jame581/GodotPrompter/blob/b24a33b742887c8001e9f7e35ce7db7c3f65a957/skills/gdextension/SKILL.md
[tob_modern]: https://github.com/trailofbits/skills/blob/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/modern-cpp/skills/modern-cpp/SKILL.md
[tob_harness]: https://github.com/trailofbits/skills/blob/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/testing-handbook-skills/skills/harness-writing/SKILL.md
[tob_asan]: https://github.com/trailofbits/skills/blob/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/testing-handbook-skills/skills/address-sanitizer/SKILL.md
[intel_perf]: https://github.com/intel/intel-performance-skills/blob/e9d0b6410fb1ad7a50fb81e0868fd23ae886882c/skills/linux-perf/SKILL.md
[hpc]: https://github.com/SciMate-AI/HPC-Skills/blob/4ea8069188d931875121cdd418d7a26e60f47152/skills/hpc-toolchains/SKILL.md
[gdb]: https://github.com/mohitmishra786/low-level-dev-skills/blob/18f29518a47fda070e6ec1268cb577692fae9a10/skills/debuggers/gdb/SKILL.md
[bad_godot]: https://github.com/fetasty/godot-skills/blob/d52b934dc26f2bd81837a7187a098629e16ef96a/godot-gdextension/SKILL.md
[jeff_entry]: https://github.com/Jeffallan/claude-skills/blob/111c923e6f2dd4ce293265af55662f1c36deb823/plugin/skills/cpp-pro/SKILL.md
[jeff_license]: https://github.com/Jeffallan/claude-skills/blob/111c923e6f2dd4ce293265af55662f1c36deb823/LICENSE
[ecc_license]: https://github.com/affaan-m/ECC/blob/4adeee6732a12d1540f49a4d50a38ce8c97f9a53/LICENSE
[diamon_license]: https://github.com/DiamonDinoia/skill-cpp/blob/f2617fb8cf277caa86257dc41b8eff38531fc664/LICENSE
[godotprompter_license]: https://github.com/jame581/GodotPrompter/blob/b24a33b742887c8001e9f7e35ce7db7c3f65a957/LICENSE
[tob_license]: https://github.com/trailofbits/skills/blob/149d7b21f4067765b82e67029730b42d228ef4b4/LICENSE
[intel_license]: https://github.com/intel/intel-performance-skills/blob/e9d0b6410fb1ad7a50fb81e0868fd23ae886882c/COPYRIGHT.md
[hpc_license]: https://github.com/SciMate-AI/HPC-Skills/blob/4ea8069188d931875121cdd418d7a26e60f47152/LICENSE
[gdb_license]: https://github.com/mohitmishra786/low-level-dev-skills/blob/18f29518a47fda070e6ec1268cb577692fae9a10/LICENSE
[whetstone_entry]: https://github.com/iliaal/whetstone/blob/780c1c64aae34d7ea1c381292083b7a9438cf4a4/plugins/whetstone/skills/ia-cpp-systems/SKILL.md
[whetstone_license]: https://github.com/iliaal/whetstone/blob/780c1c64aae34d7ea1c381292083b7a9438cf4a4/LICENSE
[sick_entry]: https://github.com/sickn33/agentic-awesome-skills/blob/00a4cf931d73804619de50f776cf406a85a77844/skills/cpp-pro/SKILL.md
[sick_license]: https://github.com/sickn33/agentic-awesome-skills/blob/00a4cf931d73804619de50f776cf406a85a77844/LICENSE
[lldb]: https://github.com/mohitmishra786/low-level-dev-skills/blob/18f29518a47fda070e6ec1268cb577692fae9a10/skills/debuggers/lldb/SKILL.md
[low_cmake]: https://github.com/mohitmishra786/low-level-dev-skills/blob/18f29518a47fda070e6ec1268cb577692fae9a10/skills/build-systems/cmake/SKILL.md
[godotprompter_debug]: https://github.com/jame581/GodotPrompter/blob/b24a33b742887c8001e9f7e35ce7db7c3f65a957/skills/gdextension/references/debugging-native.md
[sick_playbook]: https://github.com/sickn33/agentic-awesome-skills/blob/00a4cf931d73804619de50f776cf406a85a77844/skills/cpp-pro/resources/implementation-playbook.md
[bad_godot_license]: https://github.com/fetasty/godot-skills/blob/d52b934dc26f2bd81837a7187a098629e16ef96a/LICENSE
[whetstone_values]: https://github.com/iliaal/whetstone/blob/780c1c64aae34d7ea1c381292083b7a9438cf4a4/plugins/whetstone/skills/ia-cpp-systems/references/value-and-interface-design.md
[whetstone_concurrency]: https://github.com/iliaal/whetstone/blob/780c1c64aae34d7ea1c381292083b7a9438cf4a4/plugins/whetstone/skills/ia-cpp-systems/references/concurrency-and-verification.md
[godot_compatibility]: https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/about_godot_cpp.html
[llvm_asan]: https://clang.llvm.org/docs/AddressSanitizer.html
[cmake_presets]: https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html
[forum_header_triggers]: https://www.reddit.com/r/ClaudeCode/comments/1vmbvvw/whetstone_432_to_441_c_and_c_skills_and_trigger/
[forum_embedded]: https://www.reddit.com/r/embedded/comments/1x61h66/embedded_dev_with_claude_code/
[forum_collection]: https://www.reddit.com/r/claudeskills/comments/1x9y5hf/i_made_200_skillmd_files_for_coding_agents/
[forum_usefulness]: https://www.reddit.com/r/ClaudeCode/comments/1uq0ja7/are_skill_files_actually_useful_for_claude_code/
