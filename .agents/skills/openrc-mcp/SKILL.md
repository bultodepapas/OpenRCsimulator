---
name: openrc-mcp
description: "Connect, discover or troubleshoot OpenRC MCP servers, missing tools, transport failures or registration changes. Use for MCP integration work; ordinary simulator interactions and test runs use their own workflows."
---

# Connect and diagnose OpenRC MCP

## Establish the actual interface

Inspect the client's effective registration and available tools. [`.mcp.json`](../../../.mcp.json) declares `openrc-sim` and `blender`; its presence does not prove either loaded in the current client. Use the [simulator MCP guide](../../../tools/debug/README.md#agents-and-mcp-pt1h-r11) for registration, working-directory requirements and discovery. Reconnect after a server update when the client needs it; preserve the identity of existing work.

Read the relevant live input schema before calling a tool. If discovery disagrees with the checkout, compare registration, server path and revision with [`mcp_server.py`](../../../tools/debug/mcp_server.py). Keep protocol output on stdout and diagnostics separate. Treat missing tools as an integration problem, not permission to invent names or change client access controls.

## Route the work

- Use [openrc-debug](../openrc-debug/SKILL.md) for an owned simulator session and [openrc-remote-tests](../openrc-remote-tests/SKILL.md) for checked batches. A batch does not require `sim_launch`.
- Use [openrc-blender](../openrc-blender/SKILL.md) only for Blender work. Its bridge and tool names differ from the simulator's.

## Recover without duplicating actions

Distinguish a JSON-RPC wire ID, a durable test `request_id` and an interactive session handle. After a lost reply, inspect the original work. An action acknowledgement followed by a failed snapshot requires `sim_look` or `sim_state`, not another mutation. A queued launch retains ownership; inspect `sim_session_status` before control.

Follow the [transport and recovery contract](../../../tools/testqueue/README.md#mcp-checked-batches): request cancellation notifications do not cancel accepted work. `sim_stop` controls the owned interactive session in its normal ordered lane; it does not cancel test batches. A bridge port alone is not ownership.

For server changes, use the relevant [offline protocol fixtures](../../../tools/debug/README.md#verification). Report observed discovery/transport results separately from simulator or fleet execution.
