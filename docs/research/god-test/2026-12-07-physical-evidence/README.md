# Physical-course verification receipts

The [execution record](../2026-12-07-physical-courses.md) explains the code,
observations, source scope and reproduction procedure.

| File | Meaning |
|---|---|
| [verification.json](verification.json) | Pinned engine, final source hashes, 291 passing Python tests, focused Godot checks and explicit limits. |
| [sessions.json](sessions.json) | All 20 requested physical experiments: 14 accepted results, six retained failures, raw-stream hashes, per-case inputs and independent summaries. Includes the fast-circuit failure before its controller correction. |
| [python-tests.log](python-tests.log) | Complete portable suite output. Expected fault-injection messages in fixtures are distinct from the final suite verdict. |
| `checked/*.json` and `checked/*.log` | Checked engine reports and matching logs for session attempts, controller guard checks, runtime admission and actual drone activity lifecycle. Failed diagnostic cases remain nonzero and are not counted as passes. |

Checked reports preserve their original capture paths and timestamps as observed
metadata. The copied log bytes match the SHA-256 in each report. Raw 240 Hz
streams are represented by hashes, byte counts and independent summaries here;
regenerate them with the committed session harnesses and exact requests in the
execution record. They are not silently substituted with synthetic fixtures.

Original engine logs retain their exact whitespace, including a few trailing
spaces in runway status messages. Source/document whitespace checks exclude
these unmodified `.log` evidence files so their recorded hashes remain valid.

The car baseline matrix and focused final-approach rerun have different pilot
source hashes. The drone session observer precedes a later plane-only initial
state addition. `verification.json` and `sessions.json` explicitly retain those
differences. No full AppRoot/Home, rendered, native, physical-device or real-world
validation claim follows from these headless software receipts.
