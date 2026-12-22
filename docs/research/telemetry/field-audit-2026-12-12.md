# Production telemetry field audit, 12 December 2026

**Result.** Collection worked across releases, but the installed receiver rejected valid data from two stock aircraft in v0.5.0 and v0.5.3. The closed weeks could not support decisions about aircraft tuning, graphics defaults or release ranking. The repairs were deployed the same day. The [telemetry plan](../../plans/telemetry.md) owns the work that is still open.

Scope: opt-in desktop client, public intake, both Proxmox guests, rollups, private dashboard, companion sources, monitoring and backups. Source baseline `24cc386e93aab479af224c764e1e31dc17936f93`. Times are UTC. Private snapshots, addresses, tokens and raw bodies stay outside Git.

## Intake

The 30-date snapshot ended 2026-12-12 03:06:25. The first accepted batch was on 21 November, the last on 11 December at 18:26:53.

| ISO week | Snapshot dates | Accepted batches | Duplicates | Dates with accepted traffic |
| --- | --- | ---: | ---: | ---: |
| W46 | Nov 13–15 | 0 | 0 | 0 |
| W47 | Nov 16–22 | 368 | 5 | 2 |
| W48 | Nov 23–29 | 410 | 1 | 4 |
| W49 | Nov 30–Dec 6 | 400 | 0 | 7 |
| W50 | Dec 7–12, last date partial | 322 | 2 | 4 |
| **Total** | **30 dates** | **1,500** | **8** | **17** |

- The busiest date was 22 November, with 278 accepted batches. The counters held zero rejections, rate limits or storage failures.
- Counters are buffered until flush and clients can drop events before sending, so no end-to-end success rate exists. A batch, a start event or a rotating token does not count a player.
- All 21 receipt dates from 21 November to 11 December had complete rollup markers, four of them with no accepted batch.
- Neither conservative daily report family yielded a publishable table. Private configuration summaries cleared the floor of 20 in some closed weeks, usually by combining small categories and losing hardware detail. Suppressed error rows do not mean zero errors.

## Hosts and companion sources, before repair

Each guest had one vCPU. Values are 30-minute Proxmox averages through 12 December 03:00, so they hide short spikes.

| Guest | CPU mean / p95 / peak, % | Memory mean / peak / assigned, MiB | Root disk used / capacity, MiB |
| --- | --- | --- | --- |
| Receiver (1,059 of 1,440 samples) | 0.121 / 0.163 / 1.524 | 61.4 / 84.9 / 384 | 1,003 / 3,952 |
| Dashboard (1,028 of 1,440 samples) | 0.101 / 0.260 / 0.709 | 41.2 / 53.6 / 256 | 967 / 3,952 |

This load gives no reason to add capacity. The oldest raw row was 45.25 h old, the WAL was empty and the raw mount had `backup=0`. Swap use was 17.4 MiB on the receiver and 5.2 MiB on the dashboard; its contents were not inspected.

| Source | Finding |
| --- | --- |
| Monitor | The dashboard was degraded and the monitor unit had no `OnFailure` target. Delivery to a person was unproven. |
| GitHub | Public counters were fresh. Views, clones, stars and referrals were about 12.5 days old. |
| GA4 | Connected, with seven event dimensions unregistered (six report groups affected), `purchase` as the only key event and two-month retention. |
| Backup | The GitHub archive reached the second host with a matching SHA-256 (`8e0fd04a472e…`, 1,654,784 bytes) and a passing SQLite quick check. |

## Defects found

1. **Release preflight passed incompatible clients.** The installed schema (`7ceba13799b8`) refused `extra-300-electric` and `guaro3d-twin-porter`, which the v0.5.0 and v0.5.3 clients send. It accepted the control `f4u-corsair-250`. Tagged v0.5.3 used `0bdbfc59b052`. A refusal returns 422 and the client drops the whole batch. The evidence cannot show whether anyone flew those aircraft or how much data was lost.
2. **Installed code lagged source.** The receiver `audit-5a0e1a2cc1fe` and dashboard `platform-lines-370629f93b66` predated the integral-number, durable-claim and receiver-warning repairs from November.
3. **The dashboard hid a valid lower bound.** The Players headline read only the OS table, although other tables had cleared the floor. Adding categories together would have repeated the earlier overlap error.
4. **Counts could carry the wrong context.** AppRoot read the flight input registry during ground driving, and error counters could inherit another batch's context.
5. **A failed revocation could survive a restart** as an old grant.
6. **Publication could overtake a late rollup.** A rollup admitted just before day start +47 h could commit after the publisher treated the week as closed. No incident was observed.

v4.0.2 predates the [return to v0.5.0 numbering](../../releases/v0.5.0.md), so order release history by publication date.

<a id="implementation-and-deployment-receipt-12-december-2026"></a>

## Deployment receipt, 12 December 2026

The receiver was switched to `telem-797b306c89817594` and the dashboard to `telem-6d2fe17556df9d92`. Each name derives from a SHA-256 manifest of the staged files.

| Area | Observed result |
| --- | --- |
| Release compatibility | The candidate accepted 1,280 catalogue cases across 15 retained tagged clients and three schema revisions. The public compatibility response matched v0.5.0 and v0.5.3 and refused an unapproved tag. A restart rehearsal with the previous receiver and a restored aggregate database took 1.77 s including SSH. |
| Companion sources | Two timer runs (03:58 and 04:11) imported the available private GitHub window. All six GitHub health indicators were fresh. |
| Alerts | A simulated overdue rollup reached the operator's private inbox with six hours of recovery time left while GA4 was partial; forwarding it to email was manual. A genuine raw-age warning reached the owner's Windows workstation through Taildrop. |
| Rollup cost | On 278 synthetic batches of 16 events, over three runs, peak RSS was 34,996 KiB (35,572 before) and median runtime 4.013 s (3.904 s before). This shows a small memory saving and no speedup. |
| Expiry and restore | An independent five-minute purge timer was installed and swap was set to zero for the services. The second host restored its archive and rebuilt the dashboard with synthetic receiver input in 0.78 s including SSH. A timed 48 h rehearsal started at 04:06:01, with its earliest final observation at **14 December 04:06:01**. |
| Consent | A Linux test made the old grant file and its directory unwritable. Revocation stopped sending. A new process asked again and sent nothing during 200 s of observer time. |
| Packages | The three v0.5.3 ZIPs (Windows, Linux, macOS) matched the manifest and held the expected tag, clean commit and telemetry settings. The [Linux package](TELEM-AUDIT-2026-12-12/linux-v0.5.3-consent.json) made no destination-bearing IP calls over three Home intervals of at least 65 s: unanswered prompt, declined, and restarted after declining. It used software rendering. |
| Reporting | Frozen week reads fence late rollups, and the publisher checks repository and actor identity. The readiness tool checked W49 for v0.5.0 and v0.5.3; neither had seven verified intake dates. |
| Privacy search | 1,102 receiver and 14,157 proxy journal records since 12 November held no batch, session or event fields, logged forwarding or user-agent values, or intake POST lines. The raw mount had no LVM snapshots. This covers the inspected host and paths only. |

Hosted checks passed for the [receiver and dashboard rollout](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48930311329) and the [operator delivery update](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48931076929).

## Repeat the reading

- **Intake:** use the receiver snapshot and the private `health.json`. Sum `ingest[].counts` by UTC receipt date and count the forwarding flag separately. Group `coverage` by table and status, and read weekly tables at floor 20 with `week_closed`. [Snapshot reader](../../../tools/telemetry/snapshot.py) · [Dashboard](../../../tools/telemetry/README.md)
- **Installed identity:** compare installed module SHA-256 values with Git blobs after converting CRLF to LF.
- **Compatibility:** take the [canonical schema 2 example](../../../research/telemetry/examples/batch.json), change only the first event's vehicle ID, and run the tagged and installed validators in memory. Nothing is submitted or stored.
- **Host load:** read each guest's `status/current` and `rrddata` with `timeframe=month`, `cf=AVERAGE`. Drop missing values per metric and use the nearest-rank p95.
