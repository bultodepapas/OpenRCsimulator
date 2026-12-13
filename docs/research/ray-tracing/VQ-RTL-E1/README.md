# VQ-RTL-E1 · Club controller costs

On Uranio the [six scripted runs](controller.json) use the same 0018 Linux research binary with the secondary coat and geometry guard, synchronization validation, Forward+ Vulkan, 1920×1080 and 4× MSAA. Set `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Run the recorded arguments once each with the new caster colour code (b), the previous version (c) and the new one again (d). Keep the profiler in all runs. The controls used the file from 0d91f3139. The three PNGs for each hour are byte-identical.

| Club | Controller calls | Marking max, old → new (ms) | Pre-draw p95, old → new (ms) | Lamp selection p50, old → new (ms) |
| --- | ---: | ---: | ---: | ---: |
| Noon | 77 | 117.907 → 80.884 | 1.071 → 1.036 | 0.072 → 0.070 |
| 21:00 | 258 | 114.310 → 78.827 | 0.969 → 1.015 | 0.441 → 0.442 |

The table pairs c and d. The earlier pilot used a different executable and cold caches. Its noon image differed by one code value on five pixels. Exclude it from the same-binary comparison.

Extracting the final mip before decompressing block textures reduced the initial marking spike. Repeated marking p95 stayed at 4–5 µs. At night lamp selection accounted for most of the median controller time. Steady-state timings varied in both directions.

Use `--rt_profile=on` to add `cpu_profile` to the final RT log. The main-thread ring covers up to 512 completed pre-draw calls. It includes startup, early returns and zeroes for skipped stages. Status waits overlap their enclosing stages. The last native build counter is a single renderer sample. These scripted poses at tick zero do not qualify render-thread time, dynamic flight, GPU cost or a sustained budget.
