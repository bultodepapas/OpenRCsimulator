# Always-on dashboard host (TELEM-24c)

Runs the [operator dashboard](../README.md) unattended in its own unprivileged container on a Proxmox node. The page is served privately with Tailscale Serve to the owner's tailnet.

Owner-specific identities, the container ID and the live state are in the HomeLab repository (`docs/plans/2026-11-20-openrc-stats-primis.md` and the guest README).

```text
Proxmox host  openrc-stats-snapshot.timer (:05 hourly)
              pct exec <receiver CT> snapshot.py ──► /srv/openrc-stats/inbox/receiver.json (atomic)
                                                         │ bind mount, read-only
Dashboard CT  openrc-stats-build.timer (:12 hourly)     ▼ /var/lib/openrc-stats/inbox
              dashboard.py build ──► /var/lib/openrc-stats/www/{index.html,health.json} (atomic)
              openrc-stats-release-watch.timer (5 min; builds when public releases or packages change)
              openrc-stats-github.timer (6 h, public fallback), openrc-stats-backup.timer (daily)
              tailscale serve --bg --https=443 /var/lib/openrc-stats/www   (tagged node, owner-only grant)
```

## Files

| File | Where it goes |
| --- | --- |
| `host/openrc-stats-snapshot.sh` | Host `/usr/local/sbin/`, mode 0755; plus `../snapshot.py` at `/usr/local/lib/openrc-stats/snapshot.py` |
| `host/openrc-stats-snapshot.{service,timer}` | Host `/etc/systemd/system/` |
| `host/check_dashboard_health.py` | Monitoring host `/usr/local/lib/openrc-stats/` |
| `host/openrc-stats-health.{service,timer}` | Monitoring host `/etc/systemd/system/` |
| `ct/openrc-stats-{build,github,backup}.{service,timer}` | Container `/etc/systemd/system/` |
| `ct/openrc-stats-release-watch.{service,timer}` | Container `/etc/systemd/system/` |
| `ct/nftables.conf` | Container `/etc/nftables.conf` (egress limits; the tailnet policy is the boundary) |
| `ct/backup_archive.py` | Used in place from the release directory |
| `pull_github_backup.py` | Operator-owned second host with established Proxmox SSH access. Run from the checkout or place it beside the installed validator and reader bundle below. |

## Container contents

- **Packages:** Debian 13, `python3`, `python3-cryptography`, `tzdata`, `gh`, `nftables` and `tailscale` (official repository). No virtualenv is needed.
- **User:** `openrc-stats`.
- **Writable directories:** `/var/lib/openrc-stats/{www,state,github,gh,backups}`, owned by that user. `inbox` is the read-only bind mount.
- **Code:** `/opt/openrc-stats/releases/<commit>` from `git archive <pushed commit> tools/telemetry tools/analytics`, with the symlink `/opt/openrc-stats/current`.
- **`/etc/openrc-stats/env`** (0640 root:openrc-stats): `OPENRC_GA4_CREDENTIALS=/etc/openrc-stats/ga4.json` and `OPENRC_GA4_PROPERTY=<id>`. The GA4 file is 0640 root:openrc-stats.
- **`/etc/openrc-stats/github.env`** (optional): `GH_TOKEN=<fine-grained read-only token>`, limited to the OpenRC repository. Use Contents read and Administration read for protected traffic and star history. Without it, the six-hour job still refreshes public downloads and repository counters. Private traffic, referrers and star history keep their last values and show their own age.
- **Tailscale:** `tailscale up --hostname=openrc-stats --advertise-tags=tag:openrc-stats --accept-dns=false`.
  - DNS stays on the site gateway, because the firewall blocks `100.64.0.0/10`.
  - Limit HTTPS grants for the dashboard tag to the operator and the designated monitor. Check the effective policy for wider matching grants.

## Operation

```bash
systemctl start openrc-stats-build      # rebuild now (in the container)
cat /var/lib/openrc-stats/www/health.json   # status ok | degraded | stale | error
journalctl -u openrc-stats-build -n 50
```

`health.json` includes the last build time, receiver snapshot age and receiver alerts with severity and recovery details, plus timestamps and status per GitHub and GA4 source. Receiver warnings and critical alerts degrade the report, including an overdue rollup, approaching raw retention, intentional release suspension, unexpected admission or rate-limit responses, and ingestion silence after the first batch. First-batch waiting is informational. A missing, failed or stale source also degrades the report. Invalid inputs and failed renders keep the previous HTML. A failed health write rolls back the page and is also detectable by the external clock check. The build, GitHub and release-watch units share one lock across collection and publication.

Enable `openrc-stats-release-watch.timer` after installing its units and the matching dashboard code. Every five minutes it checks the public GitHub catalogue and package identities against the published snapshot. A new release or a package upload triggers an archive refresh and a build. Changes to download counts alone go through the regular six-hour refresh. If GitHub has only returned part of a new release, the watcher keeps the previous page and checks again at the next tick. Use `journalctl -u openrc-stats-release-watch` for check and retry results.

Set `OPENRC_STATS_HEALTH_URL` in `/etc/openrc-stats-health.env` on a host that can reach the private URL. With no tailnet DNS on that host, also set `OPENRC_STATS_HEALTH_OPTIONS="--resolve-address <dashboard-tailnet-IP>"` (requires curl and retains TLS hostname verification). Enable `openrc-stats-health.timer`. The unit fails when HTTPS is unavailable, the served build is older than two hours, a source is unhealthy, or the receiver has a warning or critical alert. Use a second physical host to detect loss of Proxmox itself and route the failed unit to the operator's monitoring channel. Install `openrc-receiver-health.{service,timer}` beside the general monitor and enable its timer on the independent host. It writes a private, timestamped incident history in `/var/lib/openrc-receiver-alerts/inbox.json`. Receiver incidents and recovery transitions are recorded while a companion source is partial. On the operator workstation install `operator/pull_receiver_alerts.sh` and `operator/deliver_receiver_alerts.py` under `~/.local/lib/openrc-stats/`, install the inbox user units and set `OPENRC_STATS_MONITOR_HOST` in `~/.config/openrc-stats/receiver-inbox.env` to the trusted monitor SSH alias. Enable `openrc-receiver-inbox.timer` with the user service manager. The pull checks freshness and updates `~/.local/share/openrc/operator-telemetry/receiver-alerts.json`. For delivery to the operator's device, set `OPENRC_STATS_ALERT_DEVICE_ID` in the same private environment file to its verified stable Tailscale node ID. Confirm the device identity through its existing trusted connection and verify that `tailscale file cp --targets` lists it. The relay requires an online, untagged peer owned by the same user. It sends a short text file with the incident and recovery guidance, records successful transfers, and retries undelivered active incidents. Desktop notifications can also run where a graphical session is available. The inbox preserves recovered events. A transfer receipt establishes delivery to the device. Confirm human acknowledgment separately.

Run the daily SQLite backup before pulling it to a second host. A missing or invalid archive fails the task and leaves existing backups in place. For example, run the pull script on the operator workstation with an existing trusted key and an operator-only destination outside the repository:

```text
python pull_github_backup.py --host root@<proxmox-host> --key <ssh-key> --destination <private-backup-dir>
```

The transfer only reads the dated GitHub archive. It checks the downloaded SQLite database before retaining it. Keep raw receiver data out of this backup.

### Private GitHub refresh from the operator workstation

If the container has no repository-scoped GitHub credential, an operator workstation can collect private traffic and star history with its existing authenticated `gh` session. Keep `sync_private_github.py` beside a copy of `tools/analytics/github_history.py` on that workstation. Install the same version of the sync script at `/usr/local/lib/openrc-stats/sync_private_github.py` in the dashboard container.

```text
python sync_private_github.py push --host root@<proxmox-host> --key <existing-ssh-key>
```

Use the established Proxmox SSH identity and verified host key. The sync sends aggregated observations and release metadata across SSH, merges them under the build lock, and starts a dashboard build. It retains the original collection times and preserves newer release and public observations.

On Linux install the two `operator/openrc-stats-private-sync` user units and set `OPENRC_STATS_SSH_HOST` and `OPENRC_STATS_SSH_KEY` for the existing trusted SSH connection in the owner-only `~/.config/openrc-stats/private-sync.env`. The timer runs after activation and every six hours. A lingering user service manager also runs between login sessions. A failed or partial collection returns a nonzero task result and retains the affected sources' last observations. Their freshness budget is twelve hours. A disabled task, an unavailable workstation or an expired GitHub login can leave the sources stale. Disable the workstation task when the container can collect the private sources directly.

### Independent archive backup

For an unattended pull, install `host/openrc_stats_backup.py` in `/usr/local/lib/openrc-stats/` on both hosts. From the same revision, install `tools/telemetry/github_archive.py` under its `telemetry/` subdirectory and `tools/analytics/github_history.py` under `analytics/`. The container, host and manual pull validate the archive identity and open the closed copy with the dashboard reader before replacing a known-good copy.

Keep `PrivateTmp=yes` in the container backup and pull services. SQLite can spill the archive validation sort to disk as history grows. A read-only temporary directory causes a disk I/O error even for an intact archive.

The container backup starts at 02:40 UTC. The exporter timer stages today's validated CT 406 backup at 02:55 UTC. Create its staging directory with `install -d -m 2750 -o root -g openrc-stats-export /var/lib/openrc-stats-backup-export` so new files inherit the reader group. The exporter runs as root:root for Proxmox IPC. The separate SSH account has a locked password, no administrative groups and a root-owned authorized-keys file. Restrict its one key to the exact pull-host address with `from=…`, `restrict` and the forced command `/usr/bin/python3 /usr/local/lib/openrc-stats/openrc_stats_backup.py serve`. This command accepts no client arguments and reads only the staged archive.

Install the pull units on the second host. Set `OPENRC_STATS_BACKUP_HOST` in `/etc/openrc-stats-backup.env`. Place a newly generated private key and the source server’s verified Ed25519 host key in `/etc/openrc-stats-backup/{id_ed25519,known_hosts}` with root-only permissions. Verify the host key over an established administrative connection. The dynamic service user receives the credentials through systemd, pulls at 03:15 UTC and keeps 14 validated copies. Enable either timer only after manually exercising the export and pull, comparing the archives and restoring a disposable database.


### Receiver verification

Enable `ct/openrc-telemetry-rollup-retry.timer` with its matching service after deploying a receiver with `rollup --day yesterday --if-missing`. Retries operate inside the recoverable UTC window and skip completed days. Apply `MemorySwapMax=0` to the receiver and rollup units. Check the effective cgroup limit. The [48-hour retention rehearsal](retention-drill.md) uses its own synthetic store and receipt on the excluded volume.

## Lab client isolation

Run only on internal game clients. The receiver, dashboard and monitoring hosts must retain their service access. The installers leave the game and user consent file untouched. Keep deployment records outside Git.

- Linux guest, as root, run `sh lab-disable.sh`. It creates `/etc/openrc-telemetry.disabled` and sets the disable flag in PAM and login shell environments. On a dedicated game guest pass the exact intake DNS name as the sole argument to also resolve that name to loopback for older binaries. Verify both address families after reboot. This safeguard depends on system name resolution. Do not use it on machines that run public receiver checks.
- macOS, run `sh lab-disable.sh` in each logged-in desktop user's zsh account. It creates `~/.openrc-telemetry.disabled`, sets the flag through zsh and installs a login LaunchAgent for new GUI processes. For system-wide policy an administrator can also create `/Library/openrc-telemetry.disabled`. Check each desktop separately.
- Windows, run `lab-disable.ps1` as administrator on the lab workstation. It creates the marker under `D:\OpenRC`, records its path in the machine environment and sets the disable flag for machine and current user. Any nonempty `OPENRC_LAB_POLICY` denies production even if the path becomes unreadable. A separate marker directly under ProgramData is also recognized by the client.

An empty directory or file suffices. Restart existing game processes and refresh long-lived login and worker sessions during maintenance. Previously published binaries rely on the environment. Keep them isolated from production until verified. For retirement, remove only the dedicated markers, environment entries, login agent and tagged hosts entries installed above, then verify a new login. Retain the veto during a software rollback.

Apply [TELEM-30 A](../../../docs/plans/telemetry.md#telem-30) after provisioning, cloning and package upgrades. Keep one private record per OS, account, package digest and launch path with the UTC time, marker and inherited flag, service creation, queue count and attempted requests observed in an isolated network. An installer success alone does not qualify a date.

## Receiver continuity

Install the host snapshot wrapper and reader together. The hourly wrapper uses `--service-health` to read the receiver and purge units as the service account. Recent starts within two hours, unavailable unit state, yesterday's partial coverage and missing verified rollups trigger review. Inactive intake or failed, unknown or overdue purge (more than 15 minutes) raises a critical alert at observation time. Direct portable fetches omit the systemd probe. The independent health check still monitors stale builds.
