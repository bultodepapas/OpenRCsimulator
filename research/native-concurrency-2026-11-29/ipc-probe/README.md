# One outstanding echo request across two Linux pipes

This independent fixture measures transport and wakeup costs on a Linux VM. It launches the same compiled binary in helper mode after fork plus exec. It never opens an application project, serializes an application object, writes a trace, loads a Godot library or starts a renderer. An executor replacement interrupted the first investigation. Only the repeat with a retained raw dataset is included here.

## Reproduce

Use Linux with /proc/self/exe, open standard descriptors 0/1/2, g++ and Python 3. Run inside this directory. A unique output name preserves the measured evidence.

```bash
g++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic ipc_probe.cpp -o /tmp/openrc-ipc-repro
/tmp/openrc-ipc-repro > reproduction.json
python3 summarize.py reproduction.json
```

Five independent helper lifetimes run sequentially. The four sizes rotate one position per lifetime. One size is sent for 25 untimed warmups followed by 200 measured exchanges. The parent varies the request counter, sends a host-endian 32-bit length and then the payload. The child checks the 64 KiB bound, receives the complete request and echoes a length plus matching bytes. Both endpoints retry interrupted and partial transfers. The parent verifies the echoed length and compares all payload bytes on every exchange. The byte comparison and request preparation sit outside the clock interval. The protocol is local to this Linux executable. Fixed endianness and a protocol version would be needed for a production format.

Fork-to-ready excludes opening the pipes and includes exec, dynamic loading, child buffer setup, first ready byte and scheduling. Stop-to-reap starts before sending a zero sentinel and ends after wait4 successfully reaps the child. Parents close unused descriptors; pipe2 uses close-on-exec. Failure and timeout unwind to kill/reap any remaining owned child. Closing a terminated parent's pipe ends lets the helper encounter EOF or EPIPE. The five normal lifetimes check for child exit code zero. A 15-second deadline interrupts stalled parent calls, recurring once per second until cleanup.

CLOCK_MONOTONIC returns elapsed time in nanoseconds. Each sample covers length and payload writes, child dispatch/echo, the return length check and full response receive. There is no pipelining or batching. The summarizer reports median, nearest-rank p95 and p99 by helper, then the min, median and max across five helpers. It also reports each size's largest individual observed sample. The five-run sample cannot establish worst-case or hard-real-time bounds. Payloads are synthetic lengths in each direction. One rare 2.384 ms 64 KiB roundtrip occurred. Nothing here measures linked simulation state or IPC between two engine processes.

The maintained raw file contains all 4,000 timed samples plus per-helper startup, shutdown, kernel-reported pipe capacity and wait4 child resource counters. Linux wait4 ru_maxrss reported 1,664 KiB for each helper. Peak accounting includes pre-exec activity, so this is not incremental engine/process memory. CPU counters are whole helper lifetime, including warmups; the observed user/system split is coarse. Physical core topology, throttling/quota and frequency were unverified. No Windows, macOS, target hardware or production compiler validation is implied.

provenance.json records the measured files' and binary's SHA-256 and the runtime/compiler/affinity. A newly reproduced distribution will differ with host load even if source and compiler match. The raw dataset's SHA-256 is `767d9fff0cc943352e9e2aec1807a7b65d621756426341a3bf44a94e4d3f5871`. See [Linux pipe semantics](https://man7.org/linux/man-pages/man7/pipe.7.html).
