# Which C++ change can pay for itself?

> The [current projection contract](auxiliary-contract.md) checks the remaining budget, available switches and post-contact fallback. No performance implementation has cleared admission.

[Decisions](README.md) · [Roadmap](../../plans/godot-native-boundaries.md) · [Records and controls](evidence.md)

## Reconsider the first fixed-wing batch

Using the initial [pristine application with native clocks enabled](native.csv), let C be all measured kernel-to-script callback time in µs per tick. If a fraction q is addressable, p is the cost-weighted portion served and r is replacement plus dispatch overhead averaged over all ticks, estimated net saving is `0.24 × (p q C − r)` ms per simulated second at 240 Hz. This model excludes secondary effects outside the measured category. Use the actual timed fraction, since 99% of calls by count can still miss expensive ones.

At the [NK continuous threshold](../../plans/native-kernel-roadmap.md#admission-rule) the replacement must recover at least 2,500/240 µs per tick. This table assumes perfect coverage and zero replacement cost. It screens the callback category only. A hitch experiment has its own criterion.

| Case | All callbacks µs/tick | Optimistic ms/s | Minimum share to remove | Implication |
| --- | ---: | ---: | ---: | --- |
| Corsair trim | 17.673 | 4.242 | 58.9% | Price the missing trim breakdown first |
| Electric Stik trim | 17.275 | 4.146 | 60.3% | Separate projection and pack supervision |
| Avanti trim | 11.660 | 2.798 | 89.3% | Rotor momentum remains separate |
| Corsair runway | 11.477 | 2.754 | 90.8% | Less than 1.061 µs/tick remains for everything outside the net saving |
| Glow 61FX trim | 5.151 | 1.236 | 202.2% | Cannot qualify alone on this estimate |
| Stock Stik trim and runway | 0 | 0 | Undefined | Negative controls |

**Change to the plan.** The [wrapped attribution map](aux.csv) includes Corsair runway only. It cannot tell us the trim decomposition. Nor can its electric supervision time be subtracted from a different clock run. Measure the higher ceilings first and preserve the runway controls. If other retained work and the replacement consume the margin, stop the standalone port. Evaluate a combined batch only if each member has exclusive counters and the combined change is tested directly. These are screening assumptions on a noisy headless host. No performance batch is admitted.

## Count bytes as well as calls in FPV

The [new count mode](../../../research/performance/godot-native-2026-12-11/fpv.py) uses the same [482-tick trajectory](measurements.md#fpv-guard-cost). It evaluates each serialization once per side in the disposable copy, records sizes before comparing and resets the type totals after leaf controls. The pristine, old count and payload sessions produced the same flight digest. A second run reproduced the [payload record](payload.json) byte for byte.

| Leaf | Encodings | Output bytes | Largest encoding |
| --- | ---: | ---: | ---: |
| PackedFloat64Array | 42,268 | 5,391,360 | 256 |
| PackedInt64Array | 10,456 | 752,832 | 72 |
| String | 30,848 | 1,164,512 | 72 |
| bool | 10,604 | 84,832 | 8 |
| float | 20,096 | 239,352 | 12 |
| int | 23,952 | 191,616 | 8 |
| **All** | **138,224** | **7,824,504** | **256** |

Packed arrays account for 38.1% of encodings and 78.5% of output. The counts exclude container traversal, dictionary key comparison and [directly compared objects, signals and callables](../../../app/sim/simulation.gd#L1421-L1436). No encoded result was empty. These totals describe logical output, with no measurement of allocator traffic, cache misses or DRAM bandwidth.

- [Godot’s pinned serializer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/variant/variant_utility.cpp#L1056-L1074) sizes, resizes and encodes. This implies 276,448 top-level encoder calls. The [packed double encoder](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/io/marshalls.cpp#L1933-L1949) loops over elements only on the write pass. Doubling the call count cannot establish twice the traversal cost.
- [Scalar float width](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/io/marshalls.cpp#L1338-L1343) depends on exact float32 round-trip. Retain the byte oracle for scalar fallbacks. Compare type, length and each admitted packed payload byte, preserving signed zero and NaN representations. Never compare struct padding or rely on pointer identity for mutable content.
- [Packed array reference semantics](https://docs.godotengine.org/en/stable/classes/class_packedfloat64array.html) require an independent snapshot where mutation matters. The [pinned binding](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/variant/variant_call.cpp#L2895) and [Vector duplicate](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/templates/vector.h#L198-L200) lead to [shared storage and a write barrier](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/templates/cowdata.h#L513-L540). A duplicate count multiplied by payload size overestimates immediate deep copies. Separate distinct handles, shared backing, first write, detach and release in a diagnostic build.

### A second timing challenge

| Series | Median saved µs/tick | MAD | Positive pairs | Control first | Candidate first |
| --- | ---: | ---: | ---: | ---: | ---: |
| [First](fpv.json) | −48.17 | 39.07 | 2/12 | −47.89 | −58.78 |
| [Repeat](fpv-repeat.json) | −50.75 | 66.67 | 3/12 | −42.17 | −59.34 |

For pair i, subtract candidate elapsed time from control and divide by 360. Order columns are medians for even and odd pair IDs. Both sessions favor retaining the original. They use **paired means per window**, whereas [the NK reducer](../../../research/native-kernel/ledger/switch_ab.py#L149-L171) tests deltas of window medians. The second run overlapped correctness work. These component screens cannot qualify a penalty size, a win or an equivalent C++ implementation. A generic script switch also charges dispatch on fallback types.

```bash
# Use a fresh output directory after project import.
LAB=research/performance/godot-native-2026-12-11
OUT=$(mktemp -d)
export XDG_DATA_HOME="$OUT/data"
python3 -B "$LAB/fpv.py" --payload --out "$OUT/payload"
python3 -B "$LAB/fpv.py" --out "$OUT/timing"
```

## The next falsifiable experiment

[Godot extension dispatch](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/extension/gdextension.cpp#L103-L153) has generic, validated and pointer paths. [The locked C++ binding](https://github.com/godotengine/godot-cpp/blob/507ed9d840c01a3c5b2a39af8bb4000bfac30bf5/include/godot_cpp/core/method_bind.hpp#L477-L493) separates Variant and pointer calls. [OpenRC pins both components](../../../research/native-kernel/toolchain-lock.json#L4-L12). Reading the binding cannot identify the actual path of every invocation.

1. Count actual entry kind, accepted context shape, leaves, fallback causes, allocations and caller time. In a separate diagnostic build use an equivalent signature returning a constant to bound dispatch overhead. Never substitute that method into guarded live execution.
2. Price container traversal, packed comparison, scalar/string fallback and snapshot creation independently. Keep cold construction and recurring validation distinct. Reject a design that repeatedly crosses the ABI for individual leaves.
3. Subject to NK admission, shadow a single typed comparison per context, retaining owner validation. Exercise reentry, alias writes after capture, dictionary key reorder, unequal lengths, signed zero, NaN, infinities, restore and unsupported leaf types. Require agreement on every decision, including hostile negative controls. Route unsupported shapes through the existing path before mutation.
4. Repeat on the recorded race, landing and crash paths with normal observers. Publish reach and complete-workload deltas. If validation is a small fraction there, keep the existing guard and instead price plant and controller work.
