# VQ-RTL-E1 · Club controller costs

On Uranio the [six scripted runs](controller.json) use the same 0018 Linux research binary with the secondary coat and geometry guard, synchronization validation, Forward+ Vulkan, 1920×1080 and 4× MSAA. Set `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Run the recorded arguments once each with the new caster colour code (b), the previous version (c) and the new one again (d). Keep the profiler in all runs. The controls used the file from 0d91f3139. The three PNGs for each hour are byte-identical.

| Club | Controller calls | Marking max, old → new (ms) | Pre-draw p95, old → new (ms) | Lamp selection p50, old → new (ms) |
| --- | ---: | ---: | ---: | ---: |
| Noon | 77 | 117.907 → 80.884 | 1.071 → 1.036 | 0.072 → 0.070 |
| 21:00 | 258 | 114.310 → 78.827 | 0.969 → 1.015 | 0.441 → 0.442 |

The table pairs c and d. The earlier pilot used a different executable and cold caches. Its noon image differed by one code value on five pixels. Exclude it from the same-binary comparison.

Extracting the final mip before decompressing block textures reduced the initial marking spike. Repeated marking p95 stayed at 4–5 µs. At night lamp selection accounted for most of the median controller time. Steady-state timings varied in both directions.

Use `--rt_profile=on` to add `cpu_profile` to the final RT log. The main-thread ring covers up to 512 completed pre-draw calls. It includes startup, early returns and zeroes for skipped stages. Status waits overlap their enclosing stages. The last native build counter is a single renderer sample. These scripted poses at tick zero do not qualify render-thread time, dynamic flight, GPU cost or a sustained budget.

## Native chase at noon and night

[Measurements](native-dynamic.json) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#live-cpu-profile)

Uranio ran four native Stik flights on the RTX 3060 Ti at 1920×1080, 4× MSAA, 60 fps cap, calm air and rotated balanced lighting. Each measurement covers at least 60 s after 30 s warmup. At night the sun controller suspended normally, tracing remained active and all four final lights matched. Each run ended with 166 lit instances. Controller times below are microseconds at p95 over the final 512 draws. They overlap. Frame p95 and maximum cover the measured minute.

| Flight | Pre-draw | Lights | Submission | Cloth | Frame p95 / max ms | Sim / wall |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Noon | 174 | 73 | 19 | 24 | 16.804 / 17.341 | 0.999971 |
| Night | 719 | 454 | 182 | 33 | 16.886 / 461.704 | 0.993124 |
| Night, native flag | 522 | 325 | 136 | 22 | 16.798 / 17.251 | 0.999971 |
| Night, flight cache gate | 511 | 314 | 131 | 21 | 16.793 / 17.271 | 1.000041 |

The first night run recorded 461.704 ms at tick 15,522. Frame setup reported 453.674 ms. The renderer monitors reported 0.912 ms CPU and 5.761 ms GPU, with uncertain freshness. Pipeline counters did not increase in the sample. This cannot exclude background specialization or identify the cause. Shutdown and startup are outside the measured minute. The first night process lasted 339 s.

The original standalone recorder lacks the AppRoot activity the pipeline cache gate reads. The last run provided that interface and verified deferral at both measured endpoints. It also enabled verbose exit diagnostics. The preceding native flag run had already cleared the stall on repeat with a single native batch in calm air. Different cache states and instrumentation preclude attributing a speedup to either change. Light selection dominates the night controller. These profiles do not settle the [main-thread gate](../VQ-RTL-V2/README.md#native-linux-chase).

## Dynamic vector reads

Eight Club shader specializations reported unsupported dynamic vector reads. The [compiler trial](../../../../research/performance/raytracing/realism/README.md#shader-specialization) accepts the instruction and tracks the vector and index definitions during pruning. The stock local test exited 2. The trial preserved the read only in the enabled variant and both modules passed SPIR-V validation. Omitting the index dependency in a disposable copy left an undefined ID and failed validation.

On Uranio, rebuild the Linux editor from the qualified 57 patches plus this one change. The [paired receipts](specialization.json) record both binaries. The trial passed strict F2 (105 checks, 15 expected errors matching the control). Both editors passed 42 lighting checks and produced identical bytes for 23 PNGs. At noon the combined 5 m Club Stik capture also matched exactly at 1080p 4×, with 166 lit instances and zero specialization notices on the trial. Vulkan validation reported no synchronization or API errors. Scripted tick zero used the reference backend.

Keep this patch separate from the pinned build. These checks establish output agreement for the sampled shaders. They leave first-use latency and native flight qualification open.
