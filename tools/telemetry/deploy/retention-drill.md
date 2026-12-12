# Guest retention rehearsal

The receiver has a 48-hour raw-data limit. Install and enable the independent `ct/openrc-telemetry-purge.{service,timer}` on the receiver guest. It runs `purge --scheduled` every five minutes with a six-minute lead and retries busy checkpoints, including when intake is stopped. This rehearsal runs two isolated instances of the installed receiver in succession on a synthetic database on the guest's raw volume. The first validates and stores a synthetic example through the receiver's storage API. A timer restarts the receiver in its normal early purge window with a SQLite reader holding the original snapshot. The check observes the busy checkpoint, compares the original and current database views, releases the reader and waits for the live receiver to retry. It verifies both tables, a truncated WAL, and the disappearance of both synthetic marker strings from the database, WAL and SHM. A final observation at or after 48 hours verifies continued absence.

## Install and arm

On the guest, check that `/var/lib/openrc-telemetry/raw` is the dedicated mount and guest time is synchronized. Confirm on the hypervisor that this mount is excluded from backups, storage snapshots and replication snapshots throughout the run. The rehearsal creates no backups and only reads its own private directory. Filesystem extents, swap and copies outside these files require separate infrastructure evidence.

From the directory containing this runbook and the deployed receiver checkout, install the script and template units as root. Use a new run name for each rehearsal.

```sh
mountpoint -q /var/lib/openrc-telemetry/raw
install -d -m 0755 /usr/local/lib/openrc-telemetry
install -m 0644 retention_drill.py /usr/local/lib/openrc-telemetry/
install -m 0644 ct/openrc-telemetry-retention-drill@.{service,timer} /etc/systemd/system/
install -d -o telemetry -g telemetry -m 0700 /var/lib/openrc-telemetry/raw/retention-drills
systemctl daemon-reload
run=field-20261212
runuser -u telemetry -- env PYTHONPATH=/opt/openrc-telemetry/current/services/telemetry \
  /opt/openrc-telemetry/current/venv/bin/python -B \
  /usr/local/lib/openrc-telemetry/retention_drill.py arm "$run"
systemctl enable --now "openrc-telemetry-retention-drill@$run.timer"
systemctl start "openrc-telemetry-retention-drill@$run.service"
```

The timer runs once per minute. The first invocation must leave `state.json` at `waiting` with a receipt timestamp. A missed window, interrupted probe or inability to observe the retry fails the run. Restarting the timer after a reboot resumes from durable state. Subscribe the guest's unit-failure monitor to the instance. Keep the deployed receiver version and purge interval stable throughout the rehearsal. The probe uses the installed receiver's default purge interval, 300 seconds.

## Read the outcome

```sh
base=/var/lib/openrc-telemetry/raw/retention-drills
cat "$base/$run/receipt.json"
systemctl disable --now "openrc-telemetry-retention-drill@$run.timer"
```

Read the final receipt before disabling the timer. It contains a fixed outcome, check category and UTC Unix timestamps. A pass requires `erased_at < received_at + 172800 <= checked_at`. The script removes the synthetic stores after writing the receipt and leaves an empty advisory lock. A failed run needs a fresh directory and a fresh observation window. A local accelerated test exercises the receiver restart and real SQLite retry with a backdated synthetic row. Only a completed guest receipt with actual elapsed wall time qualifies this guest gate.
