# OpenRC public multiplayer beta

> **Proposal** · [Original design and evidence](https://github.com/bultodepapas/OpenRCsimulator/blob/9e786d8030aece9ba81befcfc6fa0a092f1c258b/docs/plans/multiplayer/README.md). Use the [plan index](../README.md#proposed-features) for dependencies and scope.

**MP-PUB · Proposed design · 12 December 2026**

[Reviewed main](https://github.com/bultodepapas/OpenRCsimulator/commit/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453) · [Ownership](../../TRACKS.md) · [Roadmap](../../../ROADMAP.md)

**Goal.** Pick a familiar airplane, join the busiest compatible public field and fly a low pass with a sky full of other pilots. A newcomer can join mid-flight. Nobody has to host, give another pilot their IP address, create an account or wait for a round to end.

**Alternative to [private LAN](../multiplayer.md).** Build one small, dedicated room relay. Run a two-pilot proof and an invited eight-pilot rehearsal. Open a scheduled **16-pilot** public test once it passes. Aim for **32** in the same room, then test **48 and 64**. Stress 96 and 128 only if the previous size is convincing. Every number is a target.

**Implementation trials.** The [desktop release](../../../services/multiplayer/README.md#experimental-desktop-packages) offers **Multiplayer (Experimental)** on Home for [up to four invited Ugly Stik pilots](../../../services/multiplayer/PLAY.md). Normal startup stays offline for multiplayer. There is no public service. Developers can [fly alongside a recording](../../research/multiplayer-2026-12-27.md#fly-the-pass), run [two](../../../services/multiplayer/README.md#fly-two-local-processes) or [four](../../../services/multiplayer/README.md#fly-four-local-processes) local pilots or [open Online from Home](../../../services/multiplayer/README.md#open-online-from-home).

**Next decision · M2.** Review the [implementation status](../../research/multiplayer-2026-12-27.md#implementation-status) and [remaining checks](../../research/multiplayer-2026-12-27.md#remaining-gates) before starting Quick Fly or adding seats. The current work is [02c](#mp-pub-02--two-pilots-on-a-real-relay). It covers motion under loss, clock accuracy and testing across independent networks.

| If you own… | Start here |
| --- | --- |
| Pilot experience and room behavior | [Field, aircraft, public room rules and group flights](field.md) |
| C++ and Godot integration | [Current code paths, lifecycle and offline regressions](runtime.md) |
| Relay and client networking | [Connection, protocol, interpolation and crowd scheduling](protocol.md) |
| Operations and budget | [Free and paid hosts, Cloudflare limits and traffic costs](hosting.md) |
| Capacity decisions | [Reproducible packet and timing estimates](evidence.md) · [Qualification and rollback](qualification.md) |
| Existing multiplayer research | [November branch, reusable tests and changed assumptions](history.md) |

## Design choices

- **One busy field.** Start on Club field with the stock Ugly Stik. Add a second approved airplane and bundled paint choices before the public test. Start with one active room. Open overflow only after a combined load test and when the existing room has no seat. A short, optional field event brings everyone past the same landmark.
- **Instant local control.** The pilot's existing 240 Hz flight session owns handling, ground contact, fuel and crashes. The relay owns seats, configuration, lifecycle, event time and accepted network messages. It has no Godot scene and runs no aircraft solvers. Other pilots see interpolated visual aircraft. Passing through another airplane does no damage. The relay cannot prove that a client flew honestly, so keep scoring and shared damage out of this beta.
- **One public network path.** Test a native C++ client adapter and standalone Linux relay using the same codec over QUIC. Use a reliable stream for membership and disposable datagrams for movement. Prove packaging, trust, CPU and blocked-UDP behavior before growing the feature. The previous private-room ENet plan remains useful for fixtures. Avoid maintaining two online stacks.
- **Spend nothing by default.** Rehearse on an isolated existing host or a verified free VM. Try Oracle Always Free on Arm or x86 for the first scheduled public event if the region, eligibility and load pass. Use the relay itself for room listing. An optional Cloudflare HTTPS endpoint can distribute a short list of trusted regions later. Paid uptime requires a separate budget decision.
- **Keep offline flight independent.** An offline launch must work with DNS blocked, missing optional networking components and an unavailable relay. A single local feature switch disables Online. No new requests at startup.

## Delivery order

Each letter is a reviewable change with its own acceptance check. Owners should record results against the [qualification cards](qualification.md). Recheck the source baseline whenever changing branches. The scope is one region, one field and one flight mode until usage supports more.

### MP-PUB-00 · Establish feasibility

**Owner · multiplayer lead with SF, DT and services.** See the [local handoff and outstanding checks](../../research/multiplayer-2026-12-27.md#remaining-gates) before extending the trials.

1. **00a — trace a real launch.** On the implementation SHA, record the installed Club identity and configuration, accepted Stik poses, surface signs, actual backend, hold order, crash, refused restart and committed restart. Inventory companion behavior pins. Produce a short, redistributable local tape and a replay receipt. Stop if the sample boundary is ambiguous.
2. **00b — prove transport separately.** Build a minimal standalone echo pair with certificate validation and sample-sized datagrams. Pin the library, crypto backend, toolchain and notices. Verify the relay on the intended server architecture, including Linux Arm64 if using Ampere. Demonstrate loss without a reliable pose backlog, refusal on invalid trust, and a clean shutdown on each intended desktop. Measure the size and load cost of the optional extension. Limit this first investigation to three engineering days, then review gaps.
3. **00c — choose the test route.** Compare two independent external pilot networks with available free hosts. Record route, loss, CPU steal, uplink and actual allowance. An unreachable host fails this step. No need to delay local work.

**Milestone M0.** A documented source boundary and a viable transport build. 01a and 01b can run alongside 00b. Internet trials require 00c.

### MP-PUB-01 · See a second airplane offline

**Owner · SF/ONE, FL and rendering.**

1. **01a — capture.** Build the feature-gated fixed-wing observer and latest-value mailbox outside the solver. Prove accepted-only publication and local tape equality on the same backend.
2. **01b — render.** Feed recorded poses through a view-only instance. Verify offset, units, livery, roll, prop and control signs against the local model. Repeat on a second installation. Compare 1, 7, 15 and 31 copies before adding sockets.
3. **01c — encode.** Compare the proposed compact record with unquantized truth, exercise every rejection and time discontinuity, and validate the same fixture in both native builds. Retain a wider diagnostic representation until error gates pass.

**M1.** Replay produces a recognizable pass without changing a single accepted local row. No online code runs when disabled.

### MP-PUB-02 · Two pilots on a real relay

**Owner · network and UI. Requires M0 and M1.**

1. **02a — loopback.** Add the Linux room process, fixed manifest, full roster, per-aircraft baselines, authenticated endpoint and clock probes. Two game processes see one another. Joining clients receive the current state of an already paused airplane.
2. **02b — LAN.** Implement a transient Online launch, loading lease, explicit cancel, controller readiness, resume, reset, loss and offline continuation. Prove subscriptions, threads and seats are released through 50 cycles. Renew affected AFC qualifications in the same change as any shell hook.
3. **02c — impairment.** Run the two-hop profile with full-rate poses. Compare delayed truth and interpolation gaps, verify blocked UDP leaves offline play usable, then repeat across independent networks on the invited endpoint.

**M2.** Each pilot can take off, watch a circuit, reset and leave independently. A disconnected pilot can continue locally after the usual safety checks.

### MP-PUB-03 · Make the field worth joining

**Owner · UI, aircraft, VQ and services. Requires M2.**

1. **03a — rooms.** Add Quick Fly, room browser, seat reservations, expiry, full-room races, late join, generated call signs and a short room code. Exercise one full room plus overflow without allocating a process per join request.
2. **03b — airplane selection.** Admit a second fixed-wing installation and stock colors using the shared catalog. Prove mismatches, fallback visuals, repeated selection and offline preference isolation. Ship the smallest validated pair.
3. **03c — crowd.** Pool silhouettes and detailed models. Add declutter, hide/report, a runway start queue and the optional group pass. Test a packed camera view, including low-end rendering, while a local pilot lands.
4. **03d — invited rehearsal.** Start at four and fly with eight distinct pilots for an hour. Verify a rotating event, two resets, a late join and a relay restart. Record pilot judgments separately from bot throughput.

**M3.** Eight people can join and leave without an operator editing a roster. Review whether pilots can keep sight of their own model in traffic.

### MP-PUB-04 · Open the first public window

**Owner · operator, release, moderation and QA. Requires M3.**

1. **04a — public admission.** Close the [public-service checklist](qualification.md#public-service-checklist), including guest limits, consent and notices, moderation, spend controls and shutdown rehearsal. Start with an unlisted qualification endpoint.
2. **04b — certify 16.** Fill seats with the protocol load driver, repeat with rendered clients, then arrange a full human rehearsal. Run the qualification cards at 16 with all aircraft at 20 Hz. If only eight pass, advertise eight and record the reason.
3. **04c — publish a window.** After release approval, list a single region during two announced sessions. Keep a moderator present. Enforce one active public room until 05a certifies both concurrent rooms and moderator coverage. Show live occupancy, time to close and explicit beta limitations. Measure arrivals, successful joins, peak pilots actually flying, busy minutes and voluntary feedback.
4. **04d — decide.** Review costs and failures after each session. If few pilots overlap, synchronize the next event before increasing the cap. If seats run out, advance to 05. Keep offline startup and existing player data unchanged on rollback.

**M4.** A public field works at its proven cap, with a cost receipt, real flight evidence and a rehearsed stop procedure.

### MP-PUB-05 · Raise simultaneous aircraft count

**Owner · PT, VQ and network.**

1. **05a — find the limit.** Profile 24 and 32, then 48 and 64. For each step compare spread traffic, all aircraft in one view, simultaneous respawns and a second full room on the same machine. Attribute the first failed gate to server scheduling, link, CPU, GPU or asset residency.
2. **05b — change one constraint.** Try view pooling and batching before reducing motion fidelity. For a measured network limit compare full rate, staggered updates and the tiered experiment. Preserve a fair minimum update rate for every pilot and validate fast approaches. Repeat the previous size after each change.
3. **05c — stage a mass flight.** Use the same human gate at each promoted cap. Exercise 96 and 128 as lab loads. Admit a larger event only when the display, control, motion, moderation and cost gates all pass. A larger machine or another region needs fresh evidence.

**M5.** Publish a limit per tested release, region and quality envelope. Retain the last good cap on any failure.

### MP-PUB-06 · Let pilots build and return

**Owner · AE, AS and UI.** Prepare compatible saved builds after M3, qualify independently after M4. Start with stock components and cosmetic recipes, then reviewed physical presets. Test missing or edited revisions, permissions and persistence. Consider individual part combinations only with deterministic local reconstruction and the existing aircraft validator. New airfields, persistent identity, chat, spectator seats, contested events and shared collision physics each need a separate decision. Keep the public free-flight room together.

## First implementation handoff

Open three small changes in order of dependency. First capture the transition tape and a clean offline baseline. In parallel build the transport echo outside the game. Next show a replay-fed second Stik on Club field. Review those receipts before implementing the Quick Fly menu or paying for servers. The [existing documentation](../../README.md) remains the authority for current features.
