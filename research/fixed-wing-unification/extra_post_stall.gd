## FWU-35. Use the v5 pilots and installed stage on disposable Extra-family inputs.
## Arguments: installation, wing, offset in thousandths of a chord, backend, fresh directory.
extends "../flight-test/flight_test.gd"

const AD := preload("res://physics/aircraft_data.gd")
const Fit := preload("../extra-300/ex14/fit_wing_polar.gd")
const FlightLog := preload("res://sim/flight_log.gd")
const INSTALLATIONS := {
	"300s": ["gp-extra-300s-60", "ideal", "graded", 250],
	"gasser": ["big-gasser-123", "ideal", "blend", 125],
	"ep": ["extra-300-electric", "ideal", "blend", 0],
	"pack": ["extra-300-electric", "pack", "blend", 0],
	"stik": ["jensen-das-ugly-stik-60", "ideal", "stock", 0],
}
const SOURCE := "FWU-35 sensitivity only, EX-14h shape on the installed attached line"
const FIT_PATH := "res://../research/extra-300/ex14/wing_polar_fit.json"
const TESTS := ["trim_sweep", "stall_power_off", "vmax", "modes", "hands_off", "spin", "spin_inverted"]
var backend := ""
var coverage := []
var failed := false
var stock := false


func _inputs() -> Dictionary:
	var hashes := {engine = FileAccess.get_sha256(OS.get_executable_path()), solver = FlightLog._solver_identity_uncached()}
	for source in [get_script(), FlightModes, Fit, Fit.Bench,
			FIT_PATH, "res://../research/flight-test/flight_test.gd", P, Stalls]:
		var path: String = ProjectSettings.globalize_path(source.resource_path if source is Script else source).simplify_path()
		hashes[path.get_file()] = FileAccess.get_sha256(path)
		if hashes[path.get_file()].is_empty():
			failed = true
	return hashes


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 5 or not INSTALLATIONS.has(args[0]) or args[2] not in ["0", "125", "250"] \
			or args[3] not in ["native", "gdscript_reference"] or not args[4].is_absolute_path() \
			or DirAccess.dir_exists_absolute(args[4]):
		printerr("Expected installation, wing, offset (0/125/250), backend, fresh absolute output directory")
		quit(2)
		return
	var spec: Array = INSTALLATIONS[args[0]]
	var wing := args[1]
	var shift := int(args[2])
	stock = wing == spec[2] and shift == spec[3]
	if not stock and (args[0] == "stik" or wing not in ["blend", "uniform", "graded"]):
		printerr("Unknown wing or attempted change to the Stik control")
		quit(2)
		return
	aircraft_id = spec[0]
	backend = args[3]
	var inputs := _inputs()
	out_dir = args[4]
	var original := Catalog.data_for(aircraft_id, spec[1])
	var path := original
	if DirAccess.make_dir_recursive_absolute(out_dir) != OK:
		quit(2)
		return
	if not stock:
		path = out_dir.path_join("trial.json")
		if not _make_input(original, path, wing, shift):
			quit(2)
			return
	var loaded := AD.load_file(path)
	if not loaded.ok or loaded.model.id != aircraft_id:
		printerr("Trial refused: ", loaded.errors)
		quit(2)
		return
	session = FlightSession.new()
	if not session.setup_stage_backend(backend):
		quit(2)
		return
	session.setup(path, aircraft_id)
	only = PackedStringArray(TESTS)
	var status := _start_session()
	var identity: Dictionary = session.stage_backend_identity()
	var digest := FileAccess.get_sha256(path)
	if status != 0 or failed or inputs != _inputs() or order != TESTS or coverage.size() != 7 or identity.backend != backend \
			or digest != session.aircraft.get("input_identity", {}).get("sha256") \
			or var_to_bytes(model) != var_to_bytes(loaded.model):
		printerr("Incomplete flight evidence: ", order, " ", coverage.size(), " ", identity)
		session.free()
		quit(1)
		return
	var curve := Fit.Bench._curves(model)
	var summary := {installation = args[0], wing = wing, shift = shift, stock = stock,
		original_sha256 = FileAccess.get_sha256(original), aircraft_sha256 = digest,
		inputs = inputs, backend = identity,
		chord_m = model.reference.S / model.reference.b, stall_start_deg = rad_to_deg(a1),
		negative_start_deg = rad_to_deg(n1), entry_vs = vs, start_speed = v_start,
		peak_cl = curve.peak, peak_deg = curve.peak_alpha, cl25 = curve.cl[50], clp15 = curve.clp[30],
		coverage = coverage}
	var file := FileAccess.open(args[4].path_join("evidence.json"), FileAccess.WRITE)
	if file == null:
		session.free()
		quit(1)
		return
	file.store_string(JSON.stringify(summary, "\t", true, true) + "\n")
	file.close()
	session.free()
	print("FWU-35 complete ", args)
	quit(0)


func _make_input(source: String, path: String, wing: String, shift: int) -> bool:
	var original := FileAccess.get_file_as_string(source)
	var data: Dictionary = JSON.parse_string(original)
	var aero: Dictionary = data.aero
	if shift == 0:
		aero.surfaces.erase("wing_separated_force_offset")
	else:
		aero.surfaces.wing_separated_force_offset = {
			value = shift / 1000.0, unit = "1", kind = "estimated", source = "FWU-35 chord-offset sensitivity"}
	if wing == "blend":
		aero.erase("wing_polar")
	else:
		if not aero.has("wing_polar"):
			# Use the EX-14h knot angles, retention, drag schedule and synthetic negative
			# branch with this wing's induced map, zero-lift offset and drag endpoints.
			var base := AD.validate_and_derive(data)
			if not base.ok:
				printerr(base.errors)
				return false
			var env: Dictionary = base.model.envelope
			var fit := Fit.new()
			fit.slope = env.strip_slope * AD._row_mean(env.induced_map, env.station_ys.size())
			for cl: float in env.strip_cl0:
				fit.offset += cl / env.strip_cl0.size()
			fit.cd0 = base.model.aero.CD0
			fit.cd90 = env.CD90
			var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIT_PATH))
			var polar := fit._polar(recipe.knot_fractions_of_peak)
			fit.free()
			aero.wing_polar = {method = "tabulated-wing-v1", basis = "finite-wing-strip-reference"}
			for branch: String in ["positive", "negative"]:
				aero.wing_polar[branch] = {value = polar[branch], unit = "deg, 1, 1, 1", kind = "estimated", source = SOURCE}
		if wing == "graded":
			aero.wing_polar.spanwise_progression = {value = 1.0, unit = "1", kind = "estimated", source = SOURCE}
		else:
			aero.wing_polar.erase("spanwise_progression")
	# Re-encoding the whole document moves the EP and Gasser reference points by
	# a rounding unit. Replace only the generated, two-space-indented aero object.
	var key := original.find('\n  "aero": {')
	if key < 0:
		return false
	var begin := original.find("{", key)
	var end := original.find("\n  }", begin)
	if end < 0:
		return false
	var trial := original.left(begin) + JSON.stringify(aero, "\t", false, true) + original.substr(end + 4)
	var decoded: Dictionary = JSON.parse_string(trial)
	var baseline: Dictionary = JSON.parse_string(original)
	if wing != "blend" and baseline.aero.has("wing_polar"):
		for branch: String in ["positive", "negative"]:
			if var_to_bytes(decoded.aero.wing_polar[branch]) != var_to_bytes(baseline.aero.wing_polar[branch]):
				return false
	for record: Dictionary in [decoded, baseline]:
		record.aero.erase("wing_polar")
		record.aero.surfaces.erase("wing_separated_force_offset")
	if var_to_bytes(decoded) != var_to_bytes(baseline):
		printerr("Unrelated input changed in ", path)
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(trial)
	file.close()
	return true


## Observe the card's pre-step and post-step callbacks without changing the controls.
func _fly(name: String, start: Dictionary, seconds: float, pilot: Callable, stop := Callable()) -> Dictionary:
	var track := {test = name, ticks = 0, contexts = 0, stages = 0, entry_tick = -1, rejection = ""}
	# Record each stock upright control on its actual backend for exact replay.
	var tape := FlightLog.new(session) if stock and name == "spin" else null
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var before := func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
		if session.stage_backend_identity().backend != backend:
			failed = true
		elif backend == "native":
			ctx.stats_before = session._native_stage._native.stage_stats()
		var command: Dictionary = pilot.call(t, s, ctx)
		if tape != null and t == 0.0:
			if tape.start(out_dir.path_join("spin_" + ctx.suffix + ".orfl")) != OK:
				failed = true
		if name == "spin":
			track.entry_tick = 60
		elif name == "spin_inverted" and ctx.has("entry_t"):
			track.entry_tick = roundi(ctx.entry_t * 240.0)
		return command
	var after := func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> bool:
		# A rejected step commits no state. Preserve the accepted prefix separately
		# so the study can report a failed recovery without counting a fictitious tick.
		if not session.sim.fault_reason.is_empty():
			track.rejection = session.sim.fault_reason
			print("FWU-35 rejected ", name, " ", ctx.get("suffix", ""), " after ", track.ticks, ": ", track.rejection)
			if name != "spin_inverted" or session.sim.tick != track.ticks or session.stage_backend_identity().backend != backend:
				failed = true
			return true
		track.ticks += 1
		if session.sim.tick != track.ticks or session.stage_backend_identity().backend != backend:
			failed = true
			return true
		if backend == "native":
			var stats: Dictionary = session._native_stage._native.stage_stats()
			var contexts := int(stats.context_calls) - int(ctx.stats_before.context_calls)
			var stages := int(stats.stage_calls) - int(ctx.stats_before.stage_calls)
			if contexts < 1 or stages < 4:
				failed = true
				return true
			track.contexts += contexts
			track.stages += stages
		digest.update(s.to_byte_array())
		return stop.is_valid() and stop.call(t, s, ctx)
	var flight := super._fly(name, start, seconds, before, after)
	if tape != null and tape.stop() != OK:
		failed = true
	if not flight.ok or not flight.crashed.is_empty() or track.ticks == 0:
		failed = true
		printerr(name, " incomplete: ", flight.get("message", flight.get("crashed", "")))
	else:
		track.side = flight.ctx.get("suffix", "")
		track.floor_stop = flight.ctx.has("floor_t")
		track.state_sha256 = digest.finish().hex_encode()
		coverage.append(track)
	return flight
