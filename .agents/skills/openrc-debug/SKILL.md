---
name: openrc-debug
description: Drive the OpenRC debug bridge for live UI, input, screenshots, profiling or interactive bug reproduction.
---

# Drive the running app

Check [host limits and turns](../../../docs/tools/test-hosts.md#parallel-work-and-turns) before launching.
Managed debug sessions are [exclusive](../../../tools/testqueue/README.md#jobs-and-session-ownership), even headless. If `sim_launch` returns `ready: false`, follow `sim_session_status` until ready. Leave other agents' sessions alone.
Use the returned `OPENRC_TESTQUEUE_HANDLE` for every CLI control; MCP retains its own.

For a standalone Bash session, start at the repository root. Set `D="python3 tools/debug/debugctl.py"` and run `$D launch --headless` for logic checks or `$D launch` for pictures. Use the printed `OPENRC_DEBUG_BRIDGE` prefix on **every** subsequent command, including `$D stop`. The last launch may belong to another agent.

| Goal | Start here |
| --- | --- |
| Live app | `$D look` for controls, `$D catalog` before `setup` or `fly`, `$D state` and `$D logs --summary` for diagnosis |
| MCP | [Typed controls](../../../tools/debug/README.md#agents-and-mcp-pt1h-r11) return a snapshot or acknowledgement. Check state after a partial result. |
| Reproduction | `$D run repro.txt --fail-on-error` or [smoke and soak tests](../../../tools/debug/README.md#hunting-stutter-leaks-and-bugs-pt1h-r8) |
| Hitches or leaks | `$D frames`, [session watch](../../../tools/debug/README.md#automatic-session-watch-pt1h-r15-s2), `$D objects baseline=true` then `$D objects diff=true` |
| Physics or GPU | [Watchpoints, rewind, profiling and captures](../../../tools/debug/README.md#i-want-to). Missing or stale GPU timings cannot qualify performance. Use [flight logs](../../../docs/FLIGHT-LOGGING.md) for exact replay. |

Collect evidence, stop only your own session and confirm cleanup.
