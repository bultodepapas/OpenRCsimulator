# Linux SSH connection

The Windows development account has an `openrc-linux` SSH alias for the existing
`vscode-megatron` Linux route. Connection settings and credentials stay in the
account's `.ssh` directory, outside Git. The original VS Code alias is preserved.

This route identifies the development VM, not the physical node or its GPU
benchmark container. Before GPU performance work, read the operator's private
HomeLab asset/runbook for the intended benchmark guest and verify its parent,
guest ID, GPU access and current admission. An offline development VM does not
establish that the separate GPU benchmark guest is unavailable. Keep host access
details in that private record; the [tour guide](../../tools/godtest/PERFORMANCE_TOUR.md)
owns the measurement procedure.

```powershell
ssh -G openrc-linux
ssh -T openrc-linux 'id -un; hostname; uname -sm; python3 --version'
ssh openrc-linux
```

The alias reuses the existing identity and dedicated known-host entry. It requires
the pinned host key, disables agent forwarding and automatic host-key updates, and
uses batch authentication with a 15-second connection timeout. Keep host-key
verification enabled; do not rotate/copy keys or accept a changed fingerprint to
work around a connection failure. See the [OpenSSH configuration contract](https://man.openbsd.org/ssh_config).

On another client, provision its own authorized identity and verified host key;
this account's alias is not repository-wide SSH configuration. Preserve the remote
`~/OpenRCsimulator` checkout, VS Code workspace and frozen research campaigns.
Confirm current paths and free space after connecting before preparing a new job.

## Readiness and orchestration

SSH configuration is separate from host availability and worker qualification.
Use the local Tailscale client's status for the configured peer and a bounded SSH
connection check. Do not scan the network or substitute another machine silently.
An offline peer needs to be brought online, or the operator must supply its new
route and identity.

The local connection check receipt is
`C:\ProgramData\OpenRC\testqueue\connections\linux-ssh.json` by default (under
`OPENRC_TESTQUEUE_ROOT` when set). It records a connection check at `checked_at`;
the shell commands above do not automatically refresh it. It is not coordinator
enrollment or evidence of a qualified adapter. It contains no private key or password.
Recheck connectivity before relying on an old receipt.

Persistent Linux worker transport, process containment, isolated imports and host
resource budgets remain gated by [TQ-02](../plans/agent-test-orchestrator.md).
Do not dispatch simulator jobs merely because SSH succeeds. The
[test-queue operating guide](../../tools/testqueue/README.md) owns job admission.

## PowerShell remote scripts

Nested `ssh` / `bash -c` / `pct exec ... bash -c` quoting can change the command
boundaries on the Windows native-command path. During a benchmark preparation,
commands intended for the guest instead continued in the parent shell. CRLF
script transport also left a carriage return in a remote command argument.
For a multiline script, send reviewed UTF-8 bytes with LF endings and execute
that script in one declared shell. For example, from PowerShell:

```powershell
$taskScript = @'
set -eu
hostname
uname -sm
# For a container, invoke its shell explicitly and verify identity inside it:
# pct exec <verified-CTID> -- bash -s <<'GUEST'
# set -eu
# hostname
# pwd
# GUEST
'@
$taskPayload = [Convert]::ToBase64String(
    [Text.Encoding]::UTF8.GetBytes($taskScript.Replace("`r", '')))
ssh -T 'your-configured-target' "echo $taskPayload | base64 -d | bash"
```

Uncomment and complete the guest block when using a container; check its
`hostname`, working directory and mounted filesystem before a launch or write.
Encoding preserves the script across argument parsing; it does not protect
secrets or make retrieved commands trustworthy. Keep identity verification and
the host's admission rules in force. The [observed campaign](../research/god-test/2026-12-02-megatron-tour.md#preparation-and-artifact-pitfalls)
records the failure and retains the launch/observation scripts outside Git.
