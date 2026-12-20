## FWU-01. Capture one native trim tape per catalog data file, then require
## complete exact replay on the recorded backend. Keep the logs for comparison.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Fleet := preload("../native-kernel/fleet.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const TICKS := 240


func _exercise(fleet: SceneTree, row: Dictionary, base: String) -> String:
	var built: Dictionary = fleet._build_fleet_session(row, NativeStage.BACKEND_NATIVE)
	if not built.ok:
		return built.reason
	var session: Node = built.session
	var logger := Log.new(session)
	var path := base + ".orfl"
	if logger.start(path) != OK:
		session.free()
		return "recording failed to start: " + logger.failure
	# Use the same production callbacks, input tape and per-tick ownership
	# checks as the native campaign. Both segments are part of the recording.
	var run: Dictionary = fleet._fleet_run_session(session, NativeStage.BACKEND_NATIVE, 1, TICKS - 1)
	var stopped := logger.stop()
	session.free()
	if not run.complete or not run.native_covered_every_tick or run.actual != NativeStage.BACKEND_NATIVE:
		return "incomplete native flight: " + str(run.error)
	if stopped != OK:
		return "recording failed to finish: " + logger.failure
	if run.aircraft_sha256 != FileAccess.get_sha256(Catalog.data_for(row.aircraft, row.battery)):
		return "aircraft input changed"
	var reader := Reader.new()
	reader.options = {log = path, csv = base + ".csv", report = base + ".json", replay = true}
	reader._run()
	var report: Dictionary = reader.report
	reader.free()
	if report.status != "ok":
		return report.error
	if report.mode != "exact" or not report.complete or report.solver_changed \
			or report.first_tick != 0 or report.final_tick != TICKS or report.rows != TICKS + 1 \
			or report.baseline_stage_backend != run.identity or report.current_stage_backend != run.identity:
		return "incomplete tape or changed replay identity"
	return ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]) \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Pass a new absolute output directory for the native recordings.")
		quit(2)
		return
	var fleet := Fleet.new()
	var passed := 0
	var total := 0
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		for battery: String in Catalog.BATTERY_MODES:
			if not Catalog.has_battery_mode(entry.id, battery):
				continue
			total += 1
			var name := "%s-%s" % [entry.id, battery]
			var row := {aircraft = entry.id, vehicle = "fixed-wing", battery = battery,
				case = "trim", weather = "calm", soft_hull = false}
			var error := _exercise(fleet, row, args[0].path_join(name))
			if error.is_empty():
				passed += 1
			else:
				printerr("FAIL ", name, ": ", error)
	fleet.free()
	print("FWU-01 native exact replay ", passed, "/", total)
	quit(0 if passed == total and total > 0 else 1)
