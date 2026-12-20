# Product telemetry boundaries

Scope: consequential choices and trade-offs for product telemetry boundaries. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Transparent telemetry as a separate product data boundary

**TELEM-00/01, 2026-11-18; proposed implementation, offline contracts only.**
Use a small Godot adapter around existing measurements, with affirmative first-run enablement, a persistent off choice and transparent startup/settings status. A recommended enabled choice is not permission to send before acceptance. Keep product telemetry separate from local flight history, raw developer traces and the independent update checker.

**TELEM-02/03, 2026-12-20.** Remember which [notice](../plans/telemetry/consent.md) the player answered to avoid repeated prompts. Keep Enable in memory for the promised launch duration. A saved grant could otherwise resume collection after a failed revocation.

Receive closed minimized batches at a project-controlled service; send disclosure-filtered engineering summaries to GitHub through a trusted server/workflow identity. Direct client-to-GitHub writes expose credentials or player account identity. Broad analytics SDK defaults add unnecessary identity/enrichment and off-state behavior; optional crash diagnostics require separate scope and consent.

Use memory-only queues, temporary session tokens and receipt-based expiry. Describe raw data as potentially identifiable and public counts as observations, not unique players or guaranteed anonymity. The daily-to-weekly aggregation contract deliberately trades low-volume coverage for short identifier retention and conservative disclosure control.

The [adaptive follow-up](../research/telemetry/TELEM-00-R1/README.md) retains the direct receiver and chooses ordinary logged, globally unique raw/dedup tables as the small-pilot candidate. Generic relay acknowledgments, time-partitioned keys and backup retention do not automatically satisfy atomic receipt or physical-copy expiry. Do not activate the raw store until its all-copy lifetime is feasible and qualified; ordinary SQL deletion is insufficient evidence.

Freeze a reviewed publication title and body and preserve an unknown remote-write outcome. A changed public disclosure needs a fresh inventory-bound review that also binds the expected bot; known duplicate/edited/missing artifacts stop for explicit reconciliation, including altered same-key artifacts alongside an exact original. Repository aliases, actual visibility, durable inventory reservations and stale-ledger recovery are production responsibilities. The [offline protocol](../plans/telemetry/publication-protocol.md) prepares these boundaries without claiming a ready publisher or formal anonymity.

[Architecture and alternatives](../plans/telemetry/architecture.md), [data contract](../plans/telemetry/data-contract.md), [original 38-source-question review](../research/telemetry/TELEM-00/README.md). Revisit the adapter/backend choice only when a qualified existing SDK can satisfy the exact consent, identity, logging, retention and performance contracts with less maintained code. Hosting, notice, hardware and publication gates remain open.

**TELEM-02…11 implementation, 2026-11-18.** The pilot receiver uses Starlette/uvicorn with SQLite instead of FastAPI/PostgreSQL: one never-backed-up raw file with secure delete and WAL truncation makes the 48-hour lifetime a property the operator can check, which a PostgreSQL WAL/replica/backup chain does not; PostgreSQL returns if one node cannot carry the admitted volume. Telemetry controls sit on Settings → Interface beside update checks rather than a seventh Settings tab, which would have narrowed the tab row at 1080p. All nine languages carry translations, but only English and Spanish notices are reviewed; the others keep telemetry off until a reviewed notice is added. A release offers telemetry only when its exact clean tag export packs an operator endpoint, name and contact from repository variables; no code change is needed to activate or to stop offering it in later builds. [Implementation verification](../research/telemetry/TELEM-02/README.md).

**TELEM-16/17 disclosure at report time, 2026-11-19 (owner decision).** The whole-table daily rule published nothing at pilot volume (one small GPU family suppressed every day). The rollup now also keeps unsuppressed, ID-free daily cells for fixed dimensions in the operator's aggregate database (180 days), and the weekly insights report applies the 20 session-day floor per cell, folding small cells (and, when needed, the smallest shown cell) into one combined row so no table leaves a withheld remainder. Insights are operator-only: nested dimensions shared between tables can still be differenced and a weekly session-day floor can be filled by one very active player; the v2 report keeps the conservative daily rule as the public form, never published for the same week as insights. Accepted cost: small cells exist in operator storage for 180 days. Release allowlists accept series prefixes (`v0.3.*`) so a new tag cannot be dropped because nobody added it. Revisit if anything beyond the operations repository consumes insights. [Receiver README](../../services/telemetry/README.md#weekly-insights-telem-1617).

**TELEM-21 hosting, 2026-11-19 (owner decision).** Host the unchanged receiver on the owner's always-on Proxmox node in an unprivileged container, published with Tailscale Funnel: no cost, no rewrite, full control of logs and copies, and the raw volume excluded from backups by the hypervisor. Rejected: Fly.io (small monthly cost), Cloudflare Workers + D1 (rewrite; D1 keeps 7-day Time Travel copies), Google Cloud e2-micro (US-only, IPv4 charge), Oracle Always Free (idle reclamation), Supabase (rewrite, pausing). Accepted costs: residential availability, and a public node that must not reach the owner's other systems, so Funnel opens only after an isolated node identity. The URL is baked into releases; the node and tailnet names are permanent. Revisit if the node cannot stay available or isolated. [Audit and comparison](../research/telemetry/TELEM-AUDIT-2026-11-19/README.md).

**TELEM-04/10 release review, 2026-11-18.** Daily GPU rows keep the summed frame-interval histogram (report v2) so the weekly report can show slow-frame shares within the same 20-session cells; mean FPS alone is capped by VSync and hides stutter. The whole-table suppression floor is unchanged: at low adoption reports will usually be suppressed, and relaxing it is a disclosure decision for the operator. Sessions the game itself restarts with a renderer argument (the RendererGuard Compatibility fallback, a graphics-mode change) stay on the interactive route, otherwise the configurations whose renderer failed would never be measured. A build configured for telemetry fails its export when the endpoint or tag could not actually offer it, instead of shipping silently off.

## Telemetry schema v2 reports the physics backend

**Owner, 2026-11-20 (legacy modes audit).** `activity_summary` gains `physics_backend`, an enum of the native-fallback
kind (native, reference_selected, reference_domain, reference_stale, reference_missing, not_applicable, unknown), so a
silent fallback to the slower GDScript physics is visible in the field. It is a new data category, so it ships as
schema 2 with notice 2026-11-20: the disclosure names it in English and the eight translations, and every saved
enabled grant from the 2026-11-18 notice is asked again (declined choices stay declined). The refusal text is never
sent. The receiver accepts v1 under the old notice and v2 under the new one, never a mixed pair, and reports the
field only as the operator `usage_backend` table. Deploy the receiver before tagging a release with the v2 client;
`check-release --client-schema` exercises the tagged catalogue. [Data contract](../plans/telemetry/data-contract.md),
[legacy modes audit](../research/legacy-modes-audit-2026-11-20/README.md).


**TELEM-12/22, 2026-12-12.** The desktop client requires a fresh affirmative grant for each process. A saved refusal suppresses future prompts. On an unwritable profile, a failed revocation can leave a readable old grant. A restart cannot distinguish it from a current choice. Revisit persistent grants when a supported mechanism can prove revocation across restarts under this failure. [Consent behavior](../plans/telemetry/consent.md#settings--interface)

**TELEM-23, 2026-12-12.** Freeze a closed week and its intake coverage before reviewing the exact publication digest. A private creation requires the reviewed repository node, visibility and actor identity. A lost response preserves the unresolved ledger entry for reconciliation. [Publication protocol](../plans/telemetry/publication-protocol.md)
