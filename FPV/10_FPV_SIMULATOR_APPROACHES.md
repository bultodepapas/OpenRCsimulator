# FPV simulator approaches: 28 patterns and what OpenRC does

**Status:** desk research from 11 November 2026; the OpenRC lines were checked against code on 22 December 2026. No competitor was flown or benchmarked. Sources and full user reports: [12](12_SIMULATOR_EVIDENCE_LEDGER.md). Open practice ideas: [05 §8](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#practice-and-usability).

An approach is a way to serve a pilot or build a simulator, not a brand. **Seen** is what a vendor or author documents, not a measured result. **Pilots** are selected reports from 23 threads; they show possible problems, not how common they are. Where no user evidence exists, none is given.

## Practice and workflow

### SIM-01 — Race practice built around repeatability

**Seen.** VelociDrone describes time attack, personal/leaderboard ghosts and competition classes; MultiGP identifies it as its simulator. [S03](12_SIMULATOR_EVIDENCE_LEDGER.md#s03), [S25](12_SIMULATOR_EVIDENCE_LEDGER.md#s25)

**Pilots.** A flyer asks about a large leaderboard gap; respondents suggest viewing/racing ghosts and disagree about aircraft choice versus racing line. This motivates interpretable comparison, without proving actual use or an unfair leaderboard. [U13](12_SIMULATOR_EVIDENCE_LEDGER.md#u13)

**OpenRC.** **Built:** three-lap local races on known courses, with validity, lap times and saved records. Show failures beside the best lap; one good attempt can hide poor repeatability.

### SIM-02 — Real event tracks and league rehearsal

**Seen.** DRL and DCL advertise league-course practice. MultiGP's Global Qualifier publishes standardized track information. EreaDrone documents organized competition. [S09](12_SIMULATOR_EVIDENCE_LEDGER.md#s09), [S10](12_SIMULATOR_EVIDENCE_LEDGER.md#s10), [R04](12_SIMULATOR_EVIDENCE_LEDGER.md#r04), [S19](12_SIMULATOR_EVIDENCE_LEDGER.md#s19)

**Pilots.** A micro racer values national-event track availability; a separate participant values editable maps. [U06](12_SIMULATOR_EVIDENCE_LEDGER.md#u06)

**OpenRC.** Course data with gate directions, solids and start position is built. Official formats are open (DR-28). Never present the local rules as FAI or MultiGP rules.

### SIM-03 — Freestyle playground and flow

**Seen.** Uncrashed emphasizes freestyle spaces; FPV LOGIC offers freestyle-oriented environments. [S04](12_SIMULATOR_EVIDENCE_LEDGER.md#s04), [S07](12_SIMULATOR_EVIDENCE_LEDGER.md#s07)

**Pilots.** A selected discussion values flowing gaps and map variety, while also asking for stronger custom-course practice. It describes different needs rather than a universal preference for freestyle. [U05](12_SIMULATOR_EVIDENCE_LEDGER.md#u05)

**OpenRC.** Free flight on the existing fields is built and not locked behind progress. Pilots still need to confirm that routes, scale and contact points read well.

### SIM-04 — Cinematic exploration and moving-subject chase

**Seen.** TRYP describes exploration and wingsuit/motorcycle scenarios; Uncrashed describes moving-vehicle chase. [S05](12_SIMULATOR_EVIDENCE_LEDGER.md#s05), [S04](12_SIMULATOR_EVIDENCE_LEDGER.md#s04)

**Pilots.** A flyer enjoyed TRYP on a borrowed gaming laptop but said their own PC was not capable of running it; another wanted more takeoff/landing practice. This is a hardware-specific account, not a controlled benchmark on the author's PC. [U07](12_SIMULATOR_EVIDENCE_LEDGER.md#u07)

**OpenRC.** Later. Following a subject is a different task from lap racing. A target's animation must never move the drone.

### SIM-05 — Indoor micro-drone specialization

**Seen.** Liftoff: Micro Drones is a separate indoor product; Tiny Whoop GO offers micro-oriented progression and activities. [S13](12_SIMULATOR_EVIDENCE_LEDGER.md#s13), [S15](12_SIMULATOR_EVIDENCE_LEDGER.md#s15)

**Pilots.** An August 2025 Air65/track comparison praises different simulators for throttle and handling while criticizing floor contact; it predates Micro Drones' June 2026 Physics 6.0 revision. A July 2026 discussion distinguishes exciting large spaces from the scale of actual rooms, without identifying exact installed builds. Other commenters disagree. [U03](12_SIMULATOR_EVIDENCE_LEDGER.md#u03), [U04](12_SIMULATOR_EVIDENCE_LEDGER.md#u04), [R07](12_SIMULATOR_EVIDENCE_LEDGER.md#r07)

**OpenRC.** Later, as its own aircraft with its own mass, props, ducts and contact. Scaling the 5-inch quad is not a micro (EXP-09).

### SIM-06 — Explicit assistance and staged control learning

**Seen.** DCL distinguishes Arcade, GPS, Angle and Acro modes; Liftoff Micro documents an interactive tutorial. [S10](12_SIMULATOR_EVIDENCE_LEDGER.md#s10), [S14](12_SIMULATOR_EVIDENCE_LEDGER.md#s14)

**Pilots.** One beginner found the combined assisted third-person to less-assisted FPV transition confusing. A separate thread contains opposing opinions about tutorial difficulty and pacing. This motivates testing several learning paths. [U14](12_SIMULATOR_EVIDENCE_LEDGER.md#u14), [U16](12_SIMULATOR_EVIDENCE_LEDGER.md#u16)

**OpenRC.** Acro and Angle are built. Camera and assistance are separate choices. GPS or altitude hold would need sensors and their own validation.

### SIM-07 — Real-radio transfer and observable setup

**Seen.** FPV.SkyDive supplies a calibration guide; Freerider Recharged describes radio/controller use and control-mode choices. [S28](12_SIMULATOR_EVIDENCE_LEDGER.md#s28), [S12](12_SIMULATOR_EVIDENCE_LEDGER.md#s12)

**Pilots.** Reports describe missing AUX actions, half-range throttle and profile trouble after an update. They do not prove a common root cause, but show that apparently successful device connection can still leave flying unusable. [U09](12_SIMULATOR_EVIDENCE_LEDGER.md#u09), [U10](12_SIMULATOR_EVIDENCE_LEDGER.md#u10), [U11](12_SIMULATOR_EVIDENCE_LEDGER.md#u11), [U23](12_SIMULATOR_EVIDENCE_LEDGER.md#u23)

**OpenRC.** Mapping and calibration are built through controller profiles; physical radio sessions are open. Show raw input, mapped channel and effective curve separately (UX-01/02).

### SIM-08 — Short-session practice and dependable reset

**Seen.** VelociDrone documents return-to-last-setup; EreaDrone's October 2026 update adds saved freestyle spawn selection. [S03](12_SIMULATOR_EVIDENCE_LEDGER.md#s03), [S30](12_SIMULATOR_EVIDENCE_LEDGER.md#s30)

**Pilots.** A user requested a radio reset that a developer said already existed. The useful lesson is discoverability, not an assertion that the product lacked the feature. [U12](12_SIMULATOR_EVIDENCE_LEDGER.md#u12)

**OpenRC.** Reset to the pad is built and always starts disarmed. Check that people can find it, and how long recovery takes (EXP-02).

### SIM-09 — Goal-oriented lessons and skill drills

**Seen.** DRL advertises interactive lessons; Tiny Whoop GO combines flight school with progression and non-race objectives. [S09](12_SIMULATOR_EVIDENCE_LEDGER.md#s09), [S15](12_SIMULATOR_EVIDENCE_LEDGER.md#s15)

**Pilots.** Selected pilots praise ordered skill learning, while others dislike repeated explanations and interruptions during flight. [U15](12_SIMULATOR_EVIDENCE_LEDGER.md#u15), [U17](12_SIMULATOR_EVIDENCE_LEDGER.md#u17)

**OpenRC.** Open, optional (P23). Lessons should be short, repeatable and skippable, and must observe accepted events only.

### SIM-10 — Ghosts, splits and replay as coaching

**Seen.** VelociDrone documents ghosts; EreaDrone's October release describes multi-view timeline replay and export. [S03](12_SIMULATOR_EVIDENCE_LEDGER.md#s03), [S29](12_SIMULATOR_EVIDENCE_LEDGER.md#s29)

**Pilots.** Ghost discussion shows interest in understanding where time is lost, not just seeing a final number. [U13](12_SIMULATOR_EVIDENCE_LEDGER.md#u13)

**OpenRC.** The complete recorder is built. Ghosts and replay review are open (DR-27, P23). A ghost never touches the live aircraft.

### SIM-11 — Shared flying and spectator learning

**Seen.** Liftoff and Uncrashed advertise online flying; EreaDrone offers racing and spectating. [S01](12_SIMULATOR_EVIDENCE_LEDGER.md#s01), [S04](12_SIMULATOR_EVIDENCE_LEDGER.md#s04), [S19](12_SIMULATOR_EVIDENCE_LEDGER.md#s19)

**Pilots.** A historical request values being able to fly with friends and see their maneuvers. It is not a claim that current Uncrashed lacks multiplayer. [U21](12_SIMULATOR_EVIDENCE_LEDGER.md#u21)

**OpenRC.** Later. Social flight, synchronized racing and spectating have different authority and latency needs. Showing remote poses is not a race service.

### SIM-12 — Creator tools and community course content

**Seen.** Liftoff Micro documents track editing/sharing; AI Drone permits user content; Freerider includes procedural track generation. [S13](12_SIMULATOR_EVIDENCE_LEDGER.md#s13), [S08](12_SIMULATOR_EVIDENCE_LEDGER.md#s08), [S11](12_SIMULATOR_EVIDENCE_LEDGER.md#s11)

**Pilots.** Editable maps and event tracks serve different participants in the same discussion. [U06](12_SIMULATOR_EVIDENCE_LEDGER.md#u06)

**OpenRC.** Strict course files are built; an editor is not (P24). Scene nodes must never become the scoring definition.

## Simulation and control

### SIM-13 — Component-based physical builds

**Seen.** Liftoff describes battery/motor/propeller/frame/controller models and added motor-power constraints in Physics 6.0. These are developer descriptions, not a disclosed independent accuracy benchmark. [S24](12_SIMULATOR_EVIDENCE_LEDGER.md#s24), [S02](12_SIMULATOR_EVIDENCE_LEDGER.md#s02)

**OpenRC.** One sourced build is flyable, with every value labeled by origin. Keep a stable preset before offering parts; more parts do not add fidelity.

### SIM-14 — Identify a pilot's vehicle from flight data

**Seen.** AI Drone advertises Blackbox import. NeuroBEM and ETH publish separate data/modeling research. Betaflight logging configuration controls what fields and sampling are available. [S08](12_SIMULATOR_EVIDENCE_LEDGER.md#s08), [A02](12_SIMULATOR_EVIDENCE_LEDGER.md#a02), [A03](12_SIMULATOR_EVIDENCE_LEDGER.md#a03), [A04](12_SIMULATOR_EVIDENCE_LEDGER.md#a04), [A06](12_SIMULATOR_EVIDENCE_LEDGER.md#a06)

**OpenRC.** Research only (EXP-10). A log alone may not separate thrust, drag, mass and motor response. Motor output is a command, not RPM or force.

### SIM-15 — Actual firmware in the simulation loop

**Seen.** KwadSim and Betaloop use Betaflight processes; Betaflight documents SITL interfaces. INAV has its own SITL/HITL paths. SimITL/pr0p also include a separate dynamics path. [A07](12_SIMULATOR_EVIDENCE_LEDGER.md#a07), [A08](12_SIMULATOR_EVIDENCE_LEDGER.md#a08), [A09](12_SIMULATOR_EVIDENCE_LEDGER.md#a09), [A11](12_SIMULATOR_EVIDENCE_LEDGER.md#a11), [A12](12_SIMULATOR_EVIDENCE_LEDGER.md#a12), [A14](12_SIMULATOR_EVIDENCE_LEDGER.md#a14), [A15](12_SIMULATOR_EVIDENCE_LEDGER.md#a15)

**OpenRC.** Not planned for the product. A separate study is P26 in [05](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#p26-firmware-bridge). A library that returns poses is another simulator, not a controller.

### SIM-16 — A simulator-owned controller designed for the host

**Seen.** Liftoff's 2021 controller redesign explicitly targeted performance/stability and reduced dependence on high-frequency engine physics. It is historical architectural evidence, not a current performance comparison. [R02](12_SIMULATOR_EVIDENCE_LEDGER.md#r02)

**OpenRC.** **Built:** the simulator owns its controller at 240 Hz, with all state in the checkpoint. Familiar rate names do not mean Betaflight equivalence.

### SIM-17 — Selectable disturbances and degradation

**Seen.** Liftoff's 2026 release adds configurable wind limited there to single-player free flight. Its technical overview discusses signal effects; VelociDrone describes battery/damage options. [S02](12_SIMULATOR_EVIDENCE_LEDGER.md#s02), [S24](12_SIMULATOR_EVIDENCE_LEDGER.md#s24), [S03](12_SIMULATOR_EVIDENCE_LEDGER.md#s03)

**Pilots.** A historical request asks for simulated delay to resemble outdoor experience; it does not measure actual simulator or RF/video delay. [U20](12_SIMULATOR_EVIDENCE_LEDGER.md#u20)

**OpenRC.** Wind and pack sag exist in the physics. Propeller damage follows contact. RF loss and video artifacts are not built. Never hide poor pacing behind a "realistic latency" effect.

### SIM-18 — Versioned competition and comparable results

**Seen.** Liftoff separated legacy leaderboard times after Physics 6.0. EreaDrone's October notes retain V2 by default while offering V3 beta per drone. Historical FAI rules constrain the aircraft used for an event. [S02](12_SIMULATOR_EVIDENCE_LEDGER.md#s02), [S29](12_SIMULATOR_EVIDENCE_LEDGER.md#s29), [R03](12_SIMULATOR_EVIDENCE_LEDGER.md#r03)

**Pilots.** Pilots ask whether aircraft choice explains a gap to others' times. [U13](12_SIMULATOR_EVIDENCE_LEDGER.md#u13)

**OpenRC.** Results carry course, build, rates and rules identity. A policy for comparing different runs is open; see [05](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#practice-and-usability).

## Presentation and platforms

### SIM-19 — Frame pacing and scalable graphics as core design

**Seen.** FlowState's source describes low-latency/laptop goals. VelociDrone Mobile uses stylized environments as part of its performance approach. These are goals/descriptions, not our benchmarks. [A26](12_SIMULATOR_EVIDENCE_LEDGER.md#a26), [R05](12_SIMULATOR_EVIDENCE_LEDGER.md#r05)

**Pilots.** Low-end-PC reports differ by machine, while another thread links difficult flight to possible performance trouble without establishing the original cause. [U08](12_SIMULATOR_EVIDENCE_LEDGER.md#u08), [U22](12_SIMULATOR_EVIDENCE_LEDGER.md#u22)

**OpenRC.** Qualify native 1080p first (PERF-02/03). Lower visual cost without changing physics or gate geometry; look at slow frames, not only the average.

### SIM-20 — Match the FPV sensory interface

**Seen.** Freerider provides camera adjustment, EreaDrone documents lens options, and FlightGoggles treats synthetic camera rendering separately from motion. [S12](12_SIMULATOR_EVIDENCE_LEDGER.md#s12), [S29](12_SIMULATOR_EVIDENCE_LEDGER.md#s29), [A17](12_SIMULATOR_EVIDENCE_LEDGER.md#a17)

**Pilots.** One participant reports different FOV/aspect preferences across Liftoff and DRL; another later wants more visibility in Uncrashed. Their settings are individual preferences, not universal calibration values. [U18](12_SIMULATOR_EVIDENCE_LEDGER.md#u18)

**OpenRC.** One rigid onboard camera with tilt and horizontal FOV is built. Lens effects are optional extras. Head look must never steer or level the drone camera.

### SIM-21 — Lower the access barrier: free base, demo or browser

**Seen.** Orqa offers a free base with optional modules; Freerider provides a limited demo; WebFPVSimulator describes a WebAssembly firmware/plant experiment. These are different distribution approaches. [S16](12_SIMULATOR_EVIDENCE_LEDGER.md#s16), [S11](12_SIMULATOR_EVIDENCE_LEDGER.md#s11), [A28](12_SIMULATOR_EVIDENCE_LEDGER.md#a28)

**Pilots.** A prospective pilot seeks practice before buying an aircraft, while recommendations vary with indoor versus larger-drone goals. [U19](12_SIMULATOR_EVIDENCE_LEDGER.md#u19)

**OpenRC.** Keep solo practice free of online services. A browser version needs its own export, input and focus tests.

### SIM-22 — Portable mobile practice

**Seen.** VelociDrone Mobile documents Android/iOS versions, downloaded tracks and custom radio connectivity. Its iOS connection requirements are product-specific. [R05](12_SIMULATOR_EVIDENCE_LEDGER.md#r05)

**OpenRC.** Later, on real devices. Touch practice is not evidence of radio skill.

### SIM-23 — XR and hardware-ecosystem experiences

**Seen.** Liftoff XR describes a Meta Quest/VR-controller experience. DJI stopped maintaining Virtual Flight in March 2024 and documents exact device limitations. [R06](12_SIMULATOR_EVIDENCE_LEDGER.md#r06), [A32](12_SIMULATOR_EVIDENCE_LEDGER.md#a32), [A33](12_SIMULATOR_EVIDENCE_LEDGER.md#a33)

**OpenRC.** Later. A USB radio, a goggles video path and an OpenXR headset are three separate support claims.

## Openness, research and fit

### SIM-24 — Open development and modifiable simulation

**Seen.** FlowState's listing/source present an open project; KwadSim exposes code. CurryKitten's GitHub README explicitly says its simulator is not open source. A public repository is not sufficient evidence of reusable simulator code. [A25](12_SIMULATOR_EVIDENCE_LEDGER.md#a25), [A26](12_SIMULATOR_EVIDENCE_LEDGER.md#a26), [A07](12_SIMULATOR_EVIDENCE_LEDGER.md#a07), [A27](12_SIMULATOR_EVIDENCE_LEDGER.md#a27)

**OpenRC.** Publish data, sources and evidence limits. Check each dependency's code and asset license; a public repository is not a license.

### SIM-25 — Decoupled headless dynamics and rendering

**Seen.** Flightmare separates dynamics and rendering. RotorS and PX4 provide different robotics simulation/control examples; PX4 documents lockstep for supported configurations. [A16](12_SIMULATOR_EVIDENCE_LEDGER.md#a16), [A19](12_SIMULATOR_EVIDENCE_LEDGER.md#a19), [A20](12_SIMULATOR_EVIDENCE_LEDGER.md#a20)

**OpenRC.** The project already works this way: float64 vehicle models step without rendering, and Godot only presents them.

### SIM-26 — Synthetic sensors and autonomy research

**Seen.** FlightGoggles supports synthetic visual sensing, including a research vehicle-in-the-loop configuration. Original Microsoft AirSim is archived; Project AirSim has a distinct continuation/maintenance path. [A17](12_SIMULATOR_EVIDENCE_LEDGER.md#a17), [A18](12_SIMULATOR_EVIDENCE_LEDGER.md#a18), [A21](12_SIMULATOR_EVIDENCE_LEDGER.md#a21), [A22](12_SIMULATOR_EVIDENCE_LEDGER.md#a22), [A23](12_SIMULATOR_EVIDENCE_LEDGER.md#a23), [A24](12_SIMULATOR_EVIDENCE_LEDGER.md#a24)

**OpenRC.** Outside the racer's scope. A sensor stream would need time, pose, lens data and a latency policy.

### SIM-27 — FPV inside a wider RC simulator

**Seen.** neXt combines helicopters, fixed-wing and multicopters with FPV racing features. Its product page demonstrates the product category, not OpenRC's internal architecture. [R01](12_SIMULATOR_EVIDENCE_LEDGER.md#r01)

**OpenRC.** **This is OpenRC's case.** The quad runs on the shared kernel with its own laws, activity and arming rules.

### SIM-28 — Offline controller-driven AI racing

**Seen.** FPV LOGIC advertises races against AI drones. This is distinct from replaying another pilot's trajectory. [S07](12_SIMULATOR_EVIDENCE_LEDGER.md#s07)

**OpenRC.** Later, after ghosts. State whether opponents obey the same physics, collisions and rules.

## What the user evidence supports

| Theme | Pilots value | Friction or disagreement | Consequence |
| --- | --- | --- | --- |
| Control confidence | A setup like their own aircraft and radio | Opposite "floaty" verdicts with unknown settings | Diagnose by maneuver; keep a known default |
| Practice time | Easy reset, saved setup, open sandbox | Hidden bindings, broken profiles | Test the whole setup and recovery journey |
| Space | Flowing gaps, event tracks, room scale | Large maps can be wrong for indoor practice | One purposeful field; separate classes later |
| Learning | Ordered lessons, ghosts, replay | Repeated text, abrupt assistance changes, opaque fast times | Short optional drills, clear results |
| Responsiveness | Runs well on their own computer | Conflicting hardware anecdotes | Measure at 1080p; no guessed rankings |
| Community | Shared flying and editable content | Requests may predate features | Local import and replay before services |

These themes do not show how common a view is, and they do not rank products.
