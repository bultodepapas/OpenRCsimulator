# NK-14 — exactness tax: the spike

2026-12-03. Windows 11 x86_64 (MinGW-w64 GCC 15.2.0) for the builds and parity; Linux on uranio (Ryzen 5 5500,
`g++-13` 13.3.0) for the timing. Plan: [NK-14](../../../plans/native-kernel-roadmap.md#nk-14--exactness-tax). Source
rule: [exactness rule 2](../../../../research/native-kernel/README.md#exactness-rules-keep-them-when-extending-the-port).

The figures are developer and host-agent runs, one library per row.

## Question

Every simulation operation of the kernel is one inline-assembly SSE2 instruction in left-first order, so the compiler
cannot fold, reuse or vectorize it. What does that cost in research stage time, and where does the cost sit? The plan
set the spike as a non-installable plain-`double` build with the same floating-point flags, and closes the question
with the number unless the delta alone clears
[admission rule 3](../../../plans/native-kernel-roadmap.md#admission-rule) (about 10 µs per tick).

## The diagnostic builds

None is installable, and the default build is unchanged.

- **Plain `double`** (`NK_DIAG_PLAIN_DOUBLE`, `build.py` and `build_windows.py --plain-double`, `run.py
  --plain-double`): plain C++ operators under the same locked flags. It writes separate `*_plain` outputs and a
  `build-receipt_plain.json` with `installable=false`; `--install-app` refuses it and any receipt that records the
  define.
- **Memory right operand** (`NK_RIGHT_OPERAND_MEMORY`, first opt-in, now the default; see below): the right operand's
  constraint goes from `"x"` to `"xm"`, so GCC may fold the load into the same instruction.
- **Register-only form** (`NK_RIGHT_OPERAND_REGISTER`, `--right-register`): the old constraint, built as separate
  `*_xr` libraries for comparison.

Default-build identity with the macro off (Windows, same tool root and build directory): the `nk_kernel` object
`0234bf18…` before and after the plain-double patch; the DLL `74f8a41d…` identical on the first rebuild, and identical
except three PE link-timestamp fields after a later relink (normalized `58152ab0…` both).

## Parity of plain `double`

On the 18 installer oracle gates on Windows, the plain library matches 915,859 of 916,540 comparisons; 13 gates are
fully identical, trajectory included (21,878 of 21,878). All 681 differences are a NaN's sign or payload (the oracle's
classes: 0 finite ulp, 0 signed zero, 0 class mismatch), in `stage_oracle`, `propeller`, `weather_stage`,
`prescribed_stage` and `legacy_ground`. Some come from finite inputs that overflow. GCC rewrites the scrub
`-(a - b) + 0.0` as `0.0 - (a - b)`, which keeps a NaN's sign, so the obligation that the compiler keeps the `+ 0.0`
scrubs does not hold as written for a plain-`double` build. `test_verification.py` shows the 11 pre-existing Windows
failures and none added. The per-gate split of the 681 is not recorded in the commit message.

## Where the cost is

A static census of the stage call tree (21 functions) counts 1,997 instructions by which plain `double` is shorter than
the strict form. The memory right operand removes 844 of them: 595 of the 961 fewer floating-point loads and 397 of the
456 fewer stack moves, with the same arithmetic instructions. By instruction count the cost is operand handling (no
memory operands, the left-operand tie, no vectorization), not lost reuse.

## Timing on uranio

Three alternating cycles of strict, memory right operand and plain `double` (order S X P P X S), research stage kernel
time per tick from `trajectory.gd`, median of six rounds per library, µs:

| Regime | Strict | Memory right operand | Plain `double` | Memory − strict | Plain − strict |
| --- | ---: | ---: | ---: | ---: | ---: |
| Runway | 16.56 | 15.95 | 15.40 | −0.60 | −1.16 |
| Trim | 8.05 | 7.71 | 7.44 | −0.34 | −0.61 |

The sign held in every cycle (memory minus strict, runway −0.72, −0.40, −0.49; trim −0.49, −0.16, −0.32). One library's
rounds spread 0.61–0.63 µs, so the stage figures sit at the code-placement limit
([NK-10](../NK-10/README.md#the-instruments-cost)). Component benches of the kernel, per call: the memory form is
1–3% faster and plain `double` 4–11%.

## Verdict

Plain `double`'s whole gain is about 7% of research stage time (1.16 of 16.56 µs on the runway, 0.61 of 8.05 on trim),
far below the 10 µs of admission rule 3. **NK-14 closes at its spike.** The plan's steps 2 and 3 (a plain-`double` fast
path with a strict re-evaluation, and its obligations) are not pursued.

## The memory right operand is the default

The memory form is the same instruction in the same left-first order, so every result bit is the same by the
instruction's definition, and the oracle roster confirms it: 19 gates with 0 differences in 916,540 comparisons against
the register-only form on GCC 13.3.0 (uranio) and MinGW 15.2.0 (Windows), the malformed NaN and Inf corpus included.
The mutant is refused with the strict mutant's count (28,315 of 140,771 differ on Windows, 28,305 on Linux). The
strict library's `.text` on Linux equals the retained `45ed897d5` build's. It became the default in `ea6a73c02`.

**Separation on the allocation-free tick.** When the register-only flag was made to select the old form
(`381331ef9`), the two forms were timed apart on uranio on top of the [allocation-free tick](../NK-13/README.md), three
alternating cycles, median of six runs, research stage per tick:

| Regime | Register | Memory | Memory − register |
| --- | ---: | ---: | ---: |
| Runway | 16.36 | 16.57 | +0.21 (cycles +0.63, +0.17, −0.07) |
| Trim | 7.92 | 7.85 | −0.07 (cycles +0.18, −0.03, −0.19) |

**No gain is resolved.** The 0.3–0.6 µs measured earlier was on a binary without the allocation work. The memory form
stays the default because it is bit-identical on both compilers and costs nothing.

## Not verified

- No rule 4 proof: a compile-time change has no switch on one binary.
- Per-family stage time (the rows are the research adapter's trim and runway stage) and the production session path.
- macOS: the M1 uses the non-x86-64 operator definition in `nk_math.hpp`, which none of these builds touched; it was
  not built or timed in any form.
- A plain-`double` build is a diagnostic. Its parity figures describe malformed-input NaN bits only; nothing here
  qualifies it as a backend.
