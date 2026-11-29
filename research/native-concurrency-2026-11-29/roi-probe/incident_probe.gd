## X02 screen. Four arms call _observe_now; the original and copy candidate also use public observe.
extends SceneTree

const Aircraft = preload("res://physics/aircraft_data.gd")
const Catalog = preload("res://economy/catalog.gd")
const Checkpoint = preload("res://economy/checkpoint.gd")
const Contact = preload("res://physics/aircraft_contact_contract.gd")
const Events = preload("res://sim/aircraft_contact_events.gd")
const Incident = preload("res://economy/incident.gd")

const AIRCRAFT := "f4u-corsair-250"
const AIRCRAFT_PATH := "res://data/aircraft/f4u_corsair_250.json"
const NOSE_PROBES := ["probe_spinner_tip", "probe_propeller_bottom", "probe_cowl_bottom"]
const TICKS := 48
const WARMUP := 2
const BLOCKS := 12
const ARMS := ["current", "repeat", "precomputed", "charged", "public_current", "copy_on_mutation"]
# A balanced six-arm crossover. Each six-block cycle balances position and ordered neighbors.
const ORDER_OFFSETS := [0, 1, 5, 2, 4, 3]

var loaded: Dictionary
var bindings: Dictionary
var seed_checkpoint: Dictionary
var probe_indices: Array[int] = []
var errors: Array[String] = []
var result := {}
var candidate_script := GDScript.new()


func _initialize() -> void:
	var path := ""
	var candidate_path := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			path = argument.trim_prefix("--out=")
		if argument.begins_with("--candidate="):
			candidate_path = argument.trim_prefix("--candidate=")
	result = {format = "openrc-x02-component-v1", aircraft = AIRCRAFT, engine = Engine.get_version_info().string,
		os = OS.get_name(), cpu = OS.get_processor_name(), processor_count = OS.get_processor_count(),
		display = DisplayServer.get_name(), backend = "production GDScript incident ledger; no simulation solver",
		fixture = "constructed contact tape", ticks = TICKS, warmup_blocks = WARMUP, measured_blocks = BLOCKS,
		release_period_ticks = 4, cells = {}, controls = {}, errors = errors}
	if not FileAccess.file_exists(candidate_path):
		errors.append("Generated candidate source missing")
	else:
		candidate_script.source_code = FileAccess.get_file_as_string(candidate_path)
		if candidate_script.reload() != OK:
			errors.append("Generated candidate parse failed")
		result.candidate_sha256 = FileAccess.get_sha256(candidate_path)
	if not errors.is_empty() or path.is_empty() or not _setup():
		_finish(path)
		return
	for count: int in [0, 1, 3]:
		var tape := _hull_tape(count)
		if errors.is_empty():
			_screen(count, tape)
		if not errors.is_empty():
			break
	if errors.is_empty():
		_controls()
	_finish(path)


func _setup() -> bool:
	var physical := Aircraft.load_file(AIRCRAFT_PATH)
	if not physical.get("ok", false):
		errors.append("Aircraft load: " + str(physical.get("errors")))
		return false
	bindings = Contact.describe(physical.model, true)
	var source_hash := FileAccess.get_sha256(AIRCRAFT_PATH)
	loaded = Catalog.load_for(AIRCRAFT, source_hash)
	if not bindings.get("ok", false) or not loaded.get("ok", false) or loaded.get("damage_profile", {}).is_empty():
		errors.append("Bindings/profile load: " + str([bindings.get("errors"), loaded.get("errors")]))
		return false
	for id: String in NOSE_PROBES:
		for row: Dictionary in bindings.hull_probes:
			if row.id == id:
				probe_indices.append(int(row.point_index))
	if probe_indices.size() != 3 or bindings.support_points.size() < 3:
		errors.append("Expected the three named hull probes and three support points")
		return false
	var base := Incident.new()
	base.begin_with_catalog(loaded, AIRCRAFT, source_hash)
	# begin creates a fresh wall-clock ID. Freeze that single fixture input before capture.
	base._identity.incident_id = "ci-x02-corsair"
	seed_checkpoint = base.checkpoint(0, bindings)
	if seed_checkpoint.is_empty():
		errors.append("Initial production checkpoint could not be validated")
	result.aircraft_sha256 = source_hash
	result.catalog_sha256 = base._catalog_hash
	result.damage_profile_sha256 = base._profile_hash
	result.bindings_sha256 = Checkpoint.digest(bindings)
	result.seed_checkpoint_sha256 = seed_checkpoint.get("payload_sha256", "")
	return errors.is_empty()


func _ledger(candidate := false) -> RefCounted:
	var ledger: RefCounted = candidate_script.new() if candidate else Incident.new()
	ledger.begin_with_catalog(loaded, AIRCRAFT, result.aircraft_sha256)
	var prepared: Dictionary = ledger.prepare_restore(seed_checkpoint, 0, bindings)
	if prepared.get("ok", false):
		ledger.commit_restore(prepared)
	else:
		errors.append("Initial production restore failed: " + str(prepared))
	return ledger


func _hull_tape(count: int) -> Array[Dictionary]:
	var tape: Array[Dictionary] = []
	var prior := PackedStringArray()
	for tick in range(1, TICKS + 1):
		var records: Array = []
		if tick < TICKS:
			for index in count:
				records.append({index = probe_indices[index], new = tick == 1,
					depth_m = 0.006 if tick == 1 else 0.001 + 0.00002 * ((tick + index) % 7),
					normal_speed_mps = 0.02, slide_speed_mps = 0.15})
		var batch := Events.hull_events(records, bindings, prior, tick)
		if not batch.get("ok", false) or batch.events.size() != count:
			errors.append("Hull tape construction failed at tick %d: %s" % [tick, str(batch.get("errors"))])
			return tape
		prior = batch.active_ids
		tape.append({tick = tick, events = batch.events})
	return tape


## Mirrors all three operations displaced by trusted texts, in the production order.
## Only valid, in-bound fixture input may enter the precomputed arm.
func _texts(row: Dictionary) -> Dictionary:
	var bytes := JSON.stringify(row.events).to_utf8_buffer().size()
	if row.events.size() > Incident.MAX_EVENTS_PER_TICK or bytes > Incident.MAX_EVENT_BYTES \
			or not Events.validate_events(row.events, row.tick, bindings):
		return {}
	var digests := PackedStringArray()
	for event: Dictionary in row.events:
		digests.append(Incident._event_digest(event))
	return {size = bytes, digests = digests}


func _observe(ledger: RefCounted, tape: Array[Dictionary], arm: String, prepared: Array) -> Dictionary:
	var statuses: Array = []
	var start := Time.get_ticks_usec()
	for i in tape.size():
		var row: Dictionary = tape[i]
		var observation: Dictionary
		match arm:
			"precomputed": observation = ledger._observe_now(row, bindings, false, false, prepared[i])
			"charged": observation = ledger._observe_now(row, bindings, false, false, _texts(row))
			"public_current", "copy_on_mutation": observation = ledger.observe(row, bindings, false)
			_: observation = ledger._observe_now(row, bindings, false)
		statuses.append(observation)
		if int(row.tick) % 4 == 0:
			ledger.release_held_samples()
	var elapsed := Time.get_ticks_usec() - start
	var checkpoint: Dictionary = ledger.checkpoint(int(tape.back().tick), bindings)
	if checkpoint.is_empty():
		errors.append("Invalid final checkpoint in " + arm)
	return {elapsed_us = elapsed, statuses = statuses, checkpoint = checkpoint, report = ledger.report}


func _same(actual: Dictionary, expected: Dictionary) -> bool:
	return var_to_bytes(actual.statuses) == var_to_bytes(expected.statuses) \
		and var_to_bytes(actual.checkpoint) == var_to_bytes(expected.checkpoint) \
		and var_to_bytes(actual.report) == var_to_bytes(expected.report)


func _screen(count: int, tape: Array[Dictionary]) -> void:
	var public_ledger := _ledger()
	var reference := _observe(public_ledger, tape.duplicate(true), "public_current", [])
	for status: Dictionary in reference.statuses:
		if not status.get("ok", false) or status.get("status") != ("duplicate" if count == 0 else "accepted"):
			errors.append("Unexpected public hull observation: " + str(status))
			return
	var work := {ticks = tape.size(), events = 0, new_events = 0, persistent_events = 0, ended_events = 0,
		frame_releases = 0, batch_json_utf8_bytes = 0, digest_json_utf8_bytes = 0}
	for row: Dictionary in tape:
		work.batch_json_utf8_bytes += JSON.stringify(row.events).to_utf8_buffer().size()
		if int(row.tick) % 4 == 0:
			work.frame_releases += 1
		for event: Dictionary in row.events:
			work.events += 1
			work[str(event.lifecycle) + "_events"] += 1
			work.digest_json_utf8_bytes += JSON.stringify(event, "", true, true).to_utf8_buffer().size()
	var cell := {work = work, probe_ids = NOSE_PROBES.slice(0, count), tape_sha256 = Checkpoint.digest(tape),
		statuses = reference.statuses, checkpoint_sha256 = reference.checkpoint.get("payload_sha256", ""),
		report_sha256 = Checkpoint.digest(reference.report), matched_components = {}, blocks = []}
	result.cells[str(count)] = cell
	for event: Dictionary in tape[0].events:
		var resolution: Dictionary = public_ledger._resolve_damage(event)
		if not resolution.get("matched", false) or resolution.get("components", []).is_empty():
			errors.append("Missing production damage-zone match: " + str(event.contact_id))
			return
		cell.matched_components[event.contact_id] = resolution.components
	for block in range(-WARMUP, BLOCKS):
		var prepared: Array = []
		var started := Time.get_ticks_usec()
		for row: Dictionary in tape:
			prepared.append(_texts(row))
		var preparation_us := Time.get_ticks_usec() - started
		for texts: Dictionary in prepared:
			if texts.is_empty():
				errors.append("Precomputation refused a fixture batch")
				return
		var order: Array[String] = []
		for offset: int in ORDER_OFFSETS:
			order.append(ARMS[posmod(block + offset, ARMS.size())])
		var sample := {index = block, order = order, preparation_us = preparation_us, elapsed_us = {},
			exact_status_checkpoint_report = {}}
		for arm: String in order:
			var measured := _observe(_ledger(arm == "copy_on_mutation"), tape.duplicate(true), arm, prepared)
			var same := _same(measured, reference)
			sample.elapsed_us[arm] = measured.elapsed_us
			sample.exact_status_checkpoint_report[arm] = same
			if not same:
				errors.append("Status/checkpoint/report mismatch for %d hulls, block %d, %s" % [count, block, arm])
		cell.blocks.append(sample)
		if not errors.is_empty():
			return


func _controls() -> void:
	# Exercise the real public hold/release wrapper separately. Release rewrites the
	# final snapshot's compressions, so every ledger gets an independent deep tape.
	var gear: Array[Dictionary] = []
	for tick in range(1, 14):
		var events: Array = []
		for wheel in 3:
			var compression := 0.0 if tick == 13 else 0.009 + 0.001 * ((tick + wheel) % 4)
			if tick == 1:
				compression = 0.085
			events.append(Events.support_event(wheel, compression, 0.0 if tick == 1 else 0.01, 0.1, tick, bindings))
		gear.append({tick = tick, events = events})
	var on := _ledger()
	var off := _ledger()
	off.support_templates = false
	var expected := _observe(off, gear.duplicate(true), "public_current", [])
	var actual := _observe(on, gear.duplicate(true), "public_current", [])
	var copy := _observe(_ledger(true), gear.duplicate(true), "copy_on_mutation", [])
	var held := 0
	for status: Dictionary in actual.statuses:
		if status.get("status") == "held":
			held += 1
	var released_ticks: Array[int] = []
	for entry: Dictionary in on._seen_order:
		if not released_ticks.has(int(entry.tick)):
			released_ticks.append(int(entry.tick))
	var gear_ok: bool = held == 11 and released_ticks == [1, 4, 8, 12, 13] \
		and on.support_templates and on._support_join_checked and _same(actual, expected) and _same(copy, expected)
	result.controls.gear = {ok = gear_ok, ticks = 13, events = 39, held_ticks = held, scheduled_releases = 3,
		committed_event_ticks = released_ticks, tape_sha256 = Checkpoint.digest(gear), statuses = actual.statuses,
		checkpoint_sha256 = actual.checkpoint.get("payload_sha256", "")}
	var row: Dictionary = _hull_tape(1)[0]
	var bad: Dictionary = row.duplicate(true)
	bad.events[0].event_id = "malformed"
	var invalid_status: Dictionary = _ledger().observe(bad, bindings, false)
	var invalid_ok: bool = _texts(bad).is_empty() and invalid_status.get("status") == "invalid_events"
	# An intentionally wrong digest must be observable on an exact repeat.
	var wrong := _texts(row)
	wrong.digests[0] = "0".repeat(64)
	var corrupted := _ledger()
	corrupted._observe_now(row, bindings, false, false, wrong)
	var rejected: Dictionary = corrupted.observe(row, bindings, false)
	var normal := _ledger()
	normal.observe(row, bindings, false)
	var duplicate: Dictionary = normal.observe(row, bindings, false)
	var mutation_ok: bool = rejected.get("status") == "conflicting_duplicate" and duplicate.get("status") == "duplicate"
	result.controls.invalid = {ok = invalid_ok, status = invalid_status}
	result.controls.digest_mutation = {ok = mutation_ok, corrupted_repeat = rejected, ordinary_repeat = duplicate}
	if not gear_ok or not invalid_ok or not mutation_ok:
		errors.append("A hold, refusal or digest mutation control failed")
	_scope_clear_control()


func _scope_clear_control() -> void:
	var id := "sebart-avanti-s-a200-p100rx"
	var path := "res://data/aircraft/sebart_avanti_s_a200.json"
	var physical := Aircraft.load_file(path)
	var profile := Catalog.load_for(id, FileAccess.get_sha256(path))
	if not physical.get("ok", false) or not profile.get("ok", false):
		errors.append("Avanti scope-clear stock fixture unavailable")
		return
	var mapping := Contact.describe(physical.model, true)
	var index := -1
	for point: Dictionary in mapping.hull_probes:
		if point.id == "probe_belly_station_plus_six":
			index = int(point.point_index)
	var batch := Events.hull_events([{index = index, new = true, depth_m = 0.006, normal_speed_mps = 3.0}],
		mapping, PackedStringArray(), 1)
	if not mapping.get("ok", false) or not batch.get("ok", false) or batch.events.size() != 1:
		errors.append("Avanti scope-clear event was refused")
		return
	var outputs: Array = []
	var proof := {ok = true}
	for candidate: bool in [false, true]:
		var ledger: RefCounted = candidate_script.new() if candidate else Incident.new()
		ledger.begin_with_catalog(profile, id, FileAccess.get_sha256(path))
		ledger._identity.incident_id = "ci-x02-avanti"
		var resolved: Dictionary = ledger._resolve_damage(batch.events[0])
		var before := {}
		for part: String in resolved.get("actions", {}):
			before[part] = resolved.actions[part].recommendation
		var expected_before := {airframe_fuselage = "repair", engine_main = "clear", turbine_accessories = "clear"}
		var fresh: bool = not ledger._assessment.components.has("engine_main") and not ledger._assessment.components.has("turbine_accessories")
		var status: Dictionary = ledger.observe({tick = 1, events = batch.events.duplicate(true)}, mapping, false)
		var checkpoint: Dictionary = ledger.checkpoint(1, mapping)
		var outcomes: Dictionary = ledger.report.get("game_assessment", {}).get("current_outcomes", {})
		var after := {}
		for part: String in expected_before:
			after[part] = outcomes.get(part, {}).get("action")
		var expected_after := {airframe_fuselage = "repair", engine_main = "scope_clear", turbine_accessories = "scope_clear"}
		proof.ok = proof.ok and fresh and before == expected_before and after == expected_after \
			and not checkpoint.is_empty() and status.get("status") == "accepted"
		outputs.append(var_to_bytes([status, checkpoint, ledger.report]))
		proof.before = before
		proof.after = after
		proof.profile_sha256 = ledger._profile_hash
		proof.checkpoint_sha256 = checkpoint.get("payload_sha256", "")
	proof.ok = proof.ok and outputs[0] == outputs[1]
	result.controls.scope_clear = proof
	if not proof.ok:
		errors.append("Both real Avanti scope-clear witnesses and the repair must survive exactly")


func _finish(path: String) -> void:
	if path.is_empty():
		errors.append("Missing --out path")
	else:
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			errors.append("Cannot create raw report")
		else:
			output.store_string(JSON.stringify(result, "\t", true, true) + "\n")
			output.close()
	if errors.is_empty():
		print("X02 component screen completed with exact controls")
	else:
		printerr("X02 component screen failed: ", errors)
	quit(0 if errors.is_empty() else 1)
