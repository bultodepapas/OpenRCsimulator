# Runtime preparation and lifecycle

Scope: consequential choices and trade-offs for runtime preparation and lifecycle. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Accepted transition identity owns companion restart

**AFC-01-R2 / AFC-03-R2 (2026-11-09).** Session publishes operational kind/generation
receipts without changing physical checkpoint schemas. Only the latest accepted
start may rebuild a roster; restore and pending configuration cannot authorize
resume. The paired Main facade refuses an active fleet before player-only restore;
an accepted direct Session/debug restore retires it before clocks can diverge.
Logical removal is synchronous, with disposal deferred when an agent callback is
active. [Contract and evidence](../research/ai-companions/AFC-03-R2/README.md).

## Native controls own interaction; styling follows a shared shell

**UI-21/22.** Keep native focus/input and named session pause holds while laying out the shell from a bounded 1080p reference with compact reflow and localization. Theme and finite motion stay beneath controls, with reduced-motion support and explicit preference rollback. Successive color/glass experiments are consolidated in the current visual system instead of remaining competing directives. [Shell contract](../MENU-PLAN.md), [color and surfaces](../plans/menu-redesign.md#color-and-surfaces).

## Preserve exact weather values across settings saves

**UI-21/22 / v0.2.2.** Use a bounded, validated binary weather witness when the pinned engine's numeric text cannot preserve the canonical float64 values. Keep legacy schemas for weather that survives text exactly. Schema 7 requires the witness and protects damaged files; its calm text fallback lets older builds read other preferences without overwriting the file. This preserves physical inputs instead of quantizing them to a serializer fixed point. Reconsider the extra representation after an engine upgrade qualifies exact numeric round trips. [Persistence contract](../TOOLS.md#preference-file-recovery), [regression checks](../../app/tests/test_ui_atmosphere.gd).

## Keep Home predictions private

**UI-05 / UI-39.** Give the selected model first access to the loader. While opening Home, use the scenery build and up to 2.5 seconds of optional work under the loading screen. Only measured procedural appearances can occupy vacant slots in the three-model cache. Keep them detached until selected. In the menu, follow the roster direction or focused control for two entries. When browsing settles, continue through the catalog and stock paints, including while ordinary Home dialogs are open. Prefer vehicle scenes over distant maps. Load one scene at a time and allow parallel reads of independent maps with room for demand. Retain paid inputs across navigation without delivering old callbacks. Shrink on pressure and stop on suspension. [Menu measurements](../research/menu-investigations/2026-12-13-home-wide-m1/README.md) Validate every foreground build normally. Only real selection advances paint history. Keep flight's assets independent and discard optional references on launch. [Plan](../plans/instant-home-vehicle-switching.md) · [M1 evidence](../research/menu-investigations/2026-12-13-home-stream-m1/README.md)

**UI-05 / UI-39 stock paint.** A compatible stock finish may reuse the displayed, validated root. Prepare all overrides and detail changes privately, confirm caster membership and light ownership, then publish the new paint and transfer the cache key together. Rebuild on any mismatch. This avoids rebuilding geometry and keeps one cache slot per displayed root. Revisit the boundary if a new finish can change pose, attachments or material ownership. [M1 comparison](../research/menu-investigations/2026-12-13-home-parked-m1/README.md)

**UI-05 / UI-39 parked shadows.** On an asynchronous [Home](../../app/ui/home_scene.gd) miss, keep the existing mask frame, full triangle count and articulated parts. [Reuse immutable imported buffers](../../app/ui/home_preview_geometry.gd) only when every surface casts and the measured frame already encloses the static instance. This trades more draws on a mask refresh for fewer GPU readbacks and temporary buffers during selection. Keep the original collector for custom skins, unsupported meshes and large hierarchies. The [M1 comparison](../research/menu-investigations/2026-12-13-home-flow-m1/README.md) covers the cost and visual bounds.

## Prepare selected work privately and drain cancellation

**UI-05-R3 / UI-34c / DT-11a.** Bounded selected scene and numeric preparation may run after Home's first draw and stable intent; Fly can adopt matching work. Keep outputs private until validation, live-tree construction on main, and cancellation under an owner that drains outstanding jobs. This replaces stale no-prefetch wording without authorizing unbounded speculative work. The dedicated resource-load workaround came from a Godot 4.7.2 fixture, not a demonstrated universal engine defect. [Current preparation policy](../plans/home-to-flight-loading.md#selected-preparation-while-home-is-visible), [loader evidence](../research/menu-investigations/UI-34c-R5/README.md).

## Loading bars count completed stages; motion only shows activity

**UI-28-R5 (2026-11-12).** The startup intro and the flight loading surface share one bar. Its fill is the position of the current top-level stage in the known stage order. Sub-stages (field and scenery chunks) only advance it within that stage, and it never moves back. A sweep and a pulsing head show that work continues, including during a long threaded load. No percentage, time estimate or minimum display time: the [loading transaction](../plans/home-to-flight-loading.md#intended-experience-and-transaction) ties progress to completed work. The first Home is built in the flight's staged world builder under the intro, so the intro keeps drawing. UI-28-R5b builds Home the same way under a non-cancellable "Preparing home…" surface. The surface is opaque after an activity ends. After a landscape change it is see-through, so the previous view stays visible and dimmed, and requests made meanwhile wait for the build. The surface shows the stable stage with the sub-stage beneath it. Headless routes stay synchronous. Rejected: time-driven fills, which move without work and stall when work does; building the new landscape behind a live menu, which would race aircraft, lighting and Fly changes against the replacement world. [Evidence](../research/menu-investigations/UI-28-R5/README.md), [bar](../../app/ui/loading_bar.gd).

## One vehicle runtime with family adapters

**ONE; 2026-12-04, decided by the lead under the owner's delegation.** The simulation kernel is already single, but each vehicle family carries its own session, activity, recorder and native bridge, and the December 4 review counted 72 scripts naming vehicles. The [reproducible inventory](../research/one-engine-2026-12-11.md#reproduce-the-baseline) defines the later scan and distinguishes literals from behavior. The project adopts one runtime around the kernel: one session shell, activity shell, recorder, input gate and native bridge for every family, with a small versioned family adapter and data capabilities for the differences. The kernel, float64, the 240 Hz clock, the atomic tick and each family's laws do not change. [Plan and steps](../plans/one-engine.md).

The choices fixed with it: families adopt in the order helicopter, airship, multirotor, ground; one vehicle contract with a shared envelope and family sections, keeping `openrc-aircraft v2` as the fixed-wing section; a family joins the shared runtime only by passing one conformance suite; one native library, with unsupported families reported honestly as reference; adoption switches are deleted with the body they replace; airframe step families cover data, assets and validation only.

**ONE-4 / ONE-7c · 12 December 2026.** Migrate the truck session shell and the native ground library in separate changes. Ground already installs its model into the shared kernel and selects its evaluator through VehicleDynamics. Keeping that binding during the lifecycle change makes a rollback or recording regression distinguishable from a library or ABI failure. Require both installed backend routes for shell adoption and a clean package for the artifact cutover. Revisit this ordering if the existing binding cannot survive a session transition. [Ground session](../../app/sim/ground_vehicle/session.gd) · [Native cutover](../plans/one-engine-propulsion.md#native-cutover)

Alternatives rejected: the external consolidation audit's plan ([pull request 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27)), which keeps the five runtimes and extracts only where a duplicated decision is proven, because it does not stop features from being built per family; a rewrite on a new engine or a universal vehicle base class, because it risks the qualified kernel and replay; and fitting the helicopter into the fixed-wing schema, because the families differ in their quantities. The audit's inventory, protected contracts and three code extractions are adopted.
