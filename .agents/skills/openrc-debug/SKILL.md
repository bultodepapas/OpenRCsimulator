---
name: openrc-debug
description: "Drive or diagnose a running OpenRC simulator through its debug bridge: UI, controls, flight state, logs, screenshots, stutters or leaks. Use for a live app session, not standalone script tests or MCP setup."
---

# Inspect one running simulator

Use the [debug bridge guide](../../../tools/debug/README.md) for commands and
the [task table](../../../tools/debug/README.md#i-want-to) for the relevant diagnostic.
Use [openrc-mcp](../openrc-mcp/SKILL.md) only when connection, discovery or transport
needs work; ordinary typed `sim_*` actions do not require loading that skill.

1. **Establish ownership and readiness.** On an enrolled host, preserve queue
   admission and the returned session handle. MCP retains its handle; pass
   `OPENRC_TESTQUEUE_HANDLE` and the owned `OPENRC_DEBUG_BRIDGE` to CLI controls.
   A managed launch can be queued without a port: observe `sim_session_status`
   until ready. Recover an uncertain launch using the guide's existing receipt;
   a new port or a second launch is not recovery.
2. **Observe before acting.** Start with `look`, then `catalog`/`state` as needed.
   Use current control refs and catalog IDs. Make the requested change, read back
   state and inspect engine logs. An acknowledged action whose follow-up snapshot
   fails may already have executed: inspect `look`/`state` before repeating it.
3. **Collect relevant evidence.** Read the [diagnostic map](references/diagnostics.md)
   only for stutters, leaks, physics, profiling or a reproducible bug. Rendered
   screenshots require a rendered session. Record actual backend, renderer and
   pixels; observations alone do not establish a cause or hardware qualification.
4. **Close the owned session.** Stop it through the same owning interface and
   inspect teardown. `sim_stop` controls the interactive session, not independent
   test batches. Preserve unresolved ownership and evidence if cleanup is uncertain.

For vehicle campaigns or saved campaign reports, use
[openrc-godtest](../openrc-godtest/SKILL.md). For a repeatable player-flow regression, reuse `debugctl.py run` and existing
scenario files, or `smoke` when its coverage fits. Keep outputs in a fresh directory
on the [configured scratch drive](../../../docs/TOOLS.md#scratch-and-caches). Flight equivalence uses the [flight-log contract](../../../docs/FLIGHT-LOGGING.md).
