## Observational, headless Stik approach CPU cost. Run on an idle native host.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Driver := preload("res://tests/landing_test_driver.gd")
const Field := preload("res://data/field_loader.gd")
const Exercise := "res://data/scenarios/traveling_crosswind_final_v1.json"


class TimedCard extends "res://tests/crosswind_landing_card.gd":
	var usec := PackedInt64Array()
	var started: int

	func commands(session: Node, pilot: RefCounted, clearance: float) -> Dictionary:
		var command := super.commands(session, pilot, clearance)
		started = Time.get_ticks_usec()
		return command

	func accepted_tick(_session: Node, _pilot: RefCounted) -> void:
		usec.append(Time.get_ticks_usec() - started)


func _initialize() -> void:
	_run.call_deferred()


func distribution(values: PackedFloat64Array) -> Dictionary:
	var ordered := values.duplicate()
	ordered.sort()
	return {p50 = ordered[ceili(0.50 * ordered.size()) - 1], p95 = ordered[ceili(0.95 * ordered.size()) - 1],
		p99 = ordered[ceili(0.99 * ordered.size()) - 1], worst = ordered[-1]}


func _run() -> void:
	var field: Dictionary = Field.load_from().field
	var output := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	if output.is_empty() or FileAccess.file_exists(output):
		printerr("Supply --output pointing to a new JSON file.")
		quit(2)
		return
	var report := {platform = OS.get_name(), cpu = OS.get_processor_name(), engine = Engine.get_version_info().string,
		method = "Headless microseconds from return of pilot command to accepted card callback; includes input conditioning, sim.step, session._physics_process and gear_compressions. Excludes pilot, card observers, rendering and recording.",
		trials = []}
	# Alternate order on the second pair so process warmup is visible. Repeat complete cold-start trajectories.
	for with_band: bool in [false, true, true, false]:
		var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Exercise))
		if not with_band:
			config.spatial_wind.erase("traveling_band")
			config.spatial_wind.format = "openrc-spatial-wind v1"
		var session := Flight.new()
		session.input_enabled = false
		session.crash_auto_restart = false
		var setup_start := Time.get_ticks_usec()
		if not session.setup_stage_backend("native") or not session.setup_weather(config):
			session.free()
			quit(1)
			return
		session.setup()
		root.add_child(session)
		var construction_usec := Time.get_ticks_usec() - setup_start
		var card := TimedCard.new(true)
		var landing := Driver.fly(session, field, true, 0.0, 0.0, 0.0, 14.0, 6.0, card)
		var identity := session.stage_backend_identity()
		var calls: int = int(session._native_stage.stage_stats().stage_calls) if session._native_stage != null else 0
		session.free()
		var count := card.usec.size()
		if not landing.get("completed", false) or landing.get("touchdown_time_s", -1.0) <= 0.0 or count != 3360 \
				or identity.backend != "native" or calls < count * 4:
			printerr("Cost trial lacks a complete landing or native stage coverage")
			quit(1)
			return
		var batches := PackedFloat64Array()
		for first in range(0, count, 120):
			var total := 0
			for i in range(first, first + 120):
				total += card.usec[i]
			batches.append(float(total) / 120.0)
		var trial := {band = with_band, backend = identity, accepted_ticks = count, native_calls = calls,
			touchdown_s = landing.touchdown_time_s, construction_usec = construction_usec,
			tick_usec = distribution(PackedFloat64Array(card.usec)), batch_mean_usec = distribution(batches)}
		report.trials.append(trial)
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	file.close()
	print("Measured four complete native Stik approaches")
	quit(0)
