# A public flying field people will actually fill

[Delivery plan](README.md) · [Flight integration](runtime.md) · [Protocol](protocol.md)

The reference experience is an RC fly-in. The [Flite Fest community flight](https://www.guinnessworldrecords.com/world-records/most-rc-model-aircraft-airborne-simultaneously) put 179 models in the air together. Borrow the shared countdown and the pleasure of spotting a familiar aircraft in the crowd. That real event supplies no evidence for a server limit.

## First minute

1. **Home → Online beta.** Keep the last compatible airplane visible. Show the field, region, measured round trip, human pilots flying, reserved seats and event countdown. Explain pass-through aircraft, public visibility, operator data handling and the absence of voice and free text. Offer **Quick Fly**, **Rooms** and **Back**. Localize through the existing UI system. No account wizard.
2. **Pick your airplane.** Pick a bundled model and paint. The preview shows exactly what others receive. If the selected local build is incompatible, offer its eligible stock base as an explicit one-flight choice. Leave the original save and preferences alone.
3. **Join a field.** Show, for example, “Club 01 · 11 flying · 2 preparing · 3 seats open”. Paused and held seats appear separately when present. A short code finds a friend's field in the same region. It never bypasses a full room, a ban or a version check.
4. **Start flying.** Default to a qualified air start for immediate entry. Offer the regular runway start and show wait position before commitment. Release local controls only through the existing arming and focus rules. A small message offers the next group pass. Dismiss it once to suppress event prompts for that session.
5. **Pause or leave.** Keep the local pause, controller, recording and unsaved-work flows. Show room status, hide one pilot, hide all traffic, report a pilot, resume, rejoin or end flight as appropriate. Exiting one airplane leaves the room running.

Test the complete flow with a radio, keyboard and gamepad. Back cancels only the active operation and restores focus. Never open a blocking prompt over a live landing. Offer the full roster from Pause. Keep critical aircraft, battery and controller warnings above online UI.

## Fill existing rooms first

The server runs a bounded pool of rooms. Start with one listed room and at most one overflow if aggregate host capacity has passed. Public rooms are operator-created automatically. Room captions, pilot names and event text come from bundled strings. Players can bring friends without typing an address.

- Filter for the same protocol, signed content manifest, field, operating window, open seats and moderation policy. Prefer a compatible explicit room code. Otherwise choose the busiest suitable field in a region below the trial p95 RTT target of 100 ms, breaking ties by lower RTT and stable ID. If no region meets the target, show the delay and let the player decide. Do not split a small community by skill or airplane.
- Only the relay commits a seat. Count loading, ready, flying, paused and reconnect grace against capacity. Use one serialized compare-and-reserve operation, one active reservation per guest session and idempotent retries. A simultaneous last-seat race has exactly one winner. For Quick Fly, refresh once on a full reply and offer overflow. A code join stays on that field. If all rooms are full, offer a manual retry with a cooldown.
- A seat expires after 90 seconds of loading with liveness required. Allow one bounded extension to 150 seconds when the client reports a later loading stage. An inactive paused pilot gets a warning before release at three minutes. Release on cancel or voluntary departure. Keep a lost pilot's seat for 15 seconds after timeout, then expire it. A reconnect always gets a new network identity and baseline.
- Close an empty overflow after 60 seconds. If a second room has only a few pilots, invite them to switch at their next landing. Never move a live aircraft. During an outage show the next scheduled window, retry and offline controls. In an empty field offer **Fly while others join**. No synthetic pilots in public counts.
- The server displays active human sessions as “flying” while in active flight mode, including taxi. Count **airborne** separately only when a validated observation supports it. Report missing coverage. A pose alone cannot establish a clean takeoff or landing.

## Use the field OpenRC already has

Pin [Club](../../../app/landscapes/club_field/landscape.gd) (`club_field`) and [its surface data](../../../app/data/fields/default.json) (`default`). The runway measures 100 m east–west by 12 m at this revision. Lock the optional RC track off, use the same calm weather and fixed daylight selection, normal speed, reviewed fuel/battery starts, no random failures, no AI companions and no shared scenery damage. Keep local scenery contact. Clouds, birds and incidental motion may differ between pilots. Do not infer a shared wind field or world clock from a copied seed.

**Avoid a pile of airplanes at the same spawn.** The existing [runway threshold](../../../app/physics/ground_start.gd) is a single calculated pose. Use a short first-in, first-out *visibility* slot at launch. Each pilot may wait under an optional local hold or choose **Start now** at any time. The queue limits presentation only. Never block local flight until a slot is free or let a queue wait consume the pause timeout without a warning. Grant the next slot when the previous plane moves away or after 10 seconds. Offer a qualified air start on a long wait. A stalled pilot keeps control locally. On early start, dim overlapping replicas until separation and release the slot. Fade obstructing remote aircraft around the shared threshold. A slot can never arm, move, reset or unpause the local airplane. Preserve the standard start transaction.

Air starts can also coincide. Stagger ready prompts by two seconds, suppress exact visual overlap with the local model and restore the replica as separation grows. No invented positional offsets. [FlightSession.external_spawn_airborne](../../../app/sim/flight_session.gd) requires an externally driven session before tree entry. Do not use it to teleport a normal player. Multiple real start pads would need new validated start candidates, contact checks and replay coverage.

## Aircraft people can recognize and customize

| Stage | Admission | Proof needed |
| --- | --- | --- |
| 01–02 | Default `jensen-das-ugly-stik-60` with a shipped paint | Datum, scale, heading, prop animation and four controls match local display. |
| 03–04 | Try `extra-300-electric` as the second model, then `stik-electric-6s`. Keep [catalog](../../../app/app_state/aircraft_catalog.gd) experimental notices. | Check differing propulsion and paint, takeoff eligibility, model offset, size and fallback on each build. Admit models individually. |
| 05 | Test `f4u-corsair-250` and the Vantage Jet (`sebart-avanti-s-a200-p100rx`). | Require gear and flap presentation or clearly limit the visual contract, and test faster crossings. Reject incompatible capabilities before launch. |
| 06a | Select a saved [Workshop](../../AIRCRAFT-WORKSHOP.md) build with an approved stock base and compatible appearance. | Compile locally. Project only reviewed paint-region IDs and a bounded palette onto the stock airframe. Show any omitted edits before confirmation. Never transmit a user path, name, skin file or draft. |
| 06b | Assemble a preset from a small list of compatible stock components. | Begin with one tested combination per base. A manifest binds preset ID to part IDs, installation, scale, mass/CG, solver data and visual bindings. Reconstruct and validate locally. Reject stale hashes, out-of-envelope combinations and unavailable parts. No free-form network parameters. |

For 06, choose a saved revision, make an immutable snapshot, preview what others see, then validate the configuration before requesting a seat. A local edit or delete after selection must not change the frozen flight. Change builds by ending the current flight through the recorder guard and rejoining. A versioned manifest change triggers compatibility checks on all clients. Close the stage only after a saved-build round trip and an unmodified offline reload.

## Make the crowd fun

**First event · All together.** Every five minutes the relay announces a voluntary pass 30 seconds in advance. A small arrow points along the runway. Pilots approach from the west, fly over the center on the countdown, and fan out over the field. Join late, ignore it, land or fly the other way. The only synchronized data are an event ID, direction, start time and duration. Hide the cue after the pass. No autopilot, score, forced camera or mandatory route. A late event packet cannot replay a previous countdown.

Use a one-minute observer card for the next playtest. Can a pilot spot their own airplane in a group of identical models, find a friend, follow the pass and land after two other pilots reset? Try these variations once the base pass works.

| Variation | What changes | Keep it if… |
| --- | --- | --- |
| Color waves | Three opt-in color groups cross five seconds apart. Use shapes as well as colors. | Pilots report that they can follow another airplane without a wall of labels. |
| Follow the leader | Volunteers pin one consenting pilot with a subtle tail marker for a single circuit. End immediately if the leader leaves. | A pilot can join halfway through and follow without voice or steering assistance. |
| Last light | A separate, announced future session uses one reviewed dusk preset and inexpensive position lights. | Render tests retain the player's silhouette and satisfy the same performance gates. |

**Readability comes first.** Keep normal pilots unlabeled, allow up to four pinned or nearby labels with screen-space collision checks, suppress overlays on the player's outline and smoothly fade overlapping remote bodies. Keep friends easy to find using a shape and short call sign. Offer an immediate local traffic-hide action without affecting another player. Start with no remote audio, smoke, dynamic lights or shadows. Later test at most two quiet nearby engine voices with local engine priority, a cooldown and independent volume. Judge the camera, magnifier and FPV views separately.
