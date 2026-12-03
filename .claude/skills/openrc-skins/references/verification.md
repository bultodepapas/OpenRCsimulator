# Shared-host skin verification

## Shared-host verification

Read [testqueue](../../../../tools/testqueue/README.md) and
[debug bridge](../../../../tools/debug/README.md) before engine work. Use admitted
sessions and their owning handles; a port alone is not ownership. When the host is
busy, leave the work queued, check its state patiently and advance generators,
provenance, visual/source review or documentation. Preserve other sessions; do not
ask the user to close them by default merely to accelerate a skin task.

Budget disk space for frozen inputs, materialized copies and imports before
launching. Reuse a complete, source-compatible import cache when appropriate.
Allow the job deadline to cover import plus the actual check. For a known job,
use infrequent status requests with only one in flight; slow status is not a reason
to submit it again. If a submission acknowledgment is lost after registration,
recover once from its durable receipt with `testctl.py resubmit <receipt>` before
creating another request. Do not confuse infrastructure failure with a failed skin
assertion. Retain logs and restore owned temporary storage changes before handoff.
