## FWU-20/21 research oracle: native electric joint stage against the GDScript reference for electric specimens that
## carry propulsion.propeller.normal_force, pfactor_moment and a segmented (legacy) slipstream. The specimens are
## written from stock electric files (unchanged otherwise) into a scratch directory beside --output and loaded through
## AircraftData.load_file like any aircraft. It prepares the stage with ElectricAdapter/prepare_stage directly. It is in
## the build.py install roster: native admission of these terms rests on it (the FWU-20/21 interim refusal is gone).
## Usage: godot --headless --path app --script <abs>/electric_propeller_terms_oracle.gd -- --extension=<descriptor>
##        --output=<new json> [--seed=20261027] [--states=200] [--ticks=64]
extends "electric_stage_oracle.gd"

const SPECIMEN_FORMAT := "openrc-fwu20-electric-propeller-specimen v1"
const TRACTOR_EXTRA := "res://data/aircraft/extra_300_electric.json"
const TRACTOR_EXTRA_PACK := "res://data/aircraft/battery/extra_300_electric_pack.json"
const TRACTOR_STIK := "res://data/aircraft/stik_electric_6s.json"
const PUSHER := "res://data/aircraft/moonrunner_x99.json"
const WAKE_DONOR := "res://data/aircraft/gp_extra_300s_60.json"
const TABLE_DONOR := "res://data/aircraft/f4u_corsair_250.json"
const TERMS := ["normal_force", "pfactor_moment", "slipstream"]
const GRID_SPEEDS := [0.0, 5.0, 15.0, 30.0]
const GRID_ALPHA_DEG := [-10.0, 0.0, 10.0, 20.0, 30.0]
const GRID_BETA_DEG := [-20.0, 0.0, 20.0]
const GRID_RATES := [[0.0, 0.0, 0.0], [0.6, 1.2, -0.9]]
## [RPM fraction of max_rpm, engine running, throttle]
const GRID_POWER := [[0.0, false, 0.0], [0.35, true, 0.4], [1.0, true, 1.0]]
const GRID_SERVOS := [[0.0, 0.0, 0.0], [-0.5, 0.4, 0.6]]

## specimen id -> {battery mode -> absolute file path}; control id for the term-activity check.
var _specimens := {}
var _controls := {}


func _source_hashes() -> Dictionary:
	var out: Dictionary = super._source_hashes()
	for path: String in [TRACTOR_STIK, WAKE_DONOR, TABLE_DONOR, "res://physics/aircraft_data.gd",
			"res://tests/test_electric_propeller_laws.gd"]:
		out[path] = FileAccess.get_sha256(path)
	return out


func _checks() -> void:
	_report.format = "openrc-nk3-electric-propeller-terms-oracle v1"
	var ticks: int = int(_options.get("ticks", "64"))
	if _states < 1 or ticks < 1:
		_failures.append("states and ticks must be positive")
		return
	_report.electric_stage = {cases = [], trajectories = [], events = [], event_not_applicable = []}
	_report.fwu20 = {specimens = {}, grid = [], activity = []}
	if not _write_specimens():
		return
	var scenarios: Array[Dictionary] = []
	for label: String in ["calm", "gusty", "turbulent", "hot-high", "spatial-gusty-v1"]:
		var config: Dictionary = ElectricWeather.preset(label)
		if label == "gusty": config.gust_delay_s = 0.0
		if label == "spatial-gusty-v1": config.spatial_wind.gusts.events[0].start_s = 0.0
		scenarios.append({id = label, config = config})
	for id: String in _specimens:
		for battery: String in _specimens[id]:
			_check_grid(id, battery)
			for scenario: Dictionary in scenarios:
				_check_electric_stage(id, battery, scenario, _states)
			if _controls.has(id):
				_check_electric_trajectory(id, battery, scenarios[2], ticks)
				_check_electric_event(id, battery, "rotor-stop-restart", maxi(ticks, 8))
				if battery == "pack":
					_check_electric_event(id, battery, "battery-exhaustion", maxi(ticks, 8))
					_check_electric_event(id, battery, "esc-soft-cut", maxi(ticks, 8))
	for id: String in _controls:
		_check_activity(id, _controls[id])


func _quantity(value: Variant, unit: String, source: String) -> Dictionary:
	return {value = value, unit = unit, kind = "estimated", source = "FWU-20/21 native parity specimen: " + source}


func _raw(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## The test_electric_propeller_laws.gd wake: two stabiliser halves and a fin 1 m behind the hub, no sidewash.
func _stik_wake(model: Dictionary) -> Dictionary:
	var cg: PackedFloat64Array = model.cg_le
	var offset: PackedFloat64Array = model.propulsion.offset
	var hub := [cg[0] + offset[0], cg[1] + offset[1], cg[2] + offset[2]]
	var root := [hub[0] + 1.0, hub[1], hub[2]]
	var pieces := []
	for side: Array in [[0.0, 1.0, 0.0], [0.0, -1.0, 0.0]]:
		pieces.append({surface = "horizontal", area = _quantity(0.04, "m2", "stabiliser half"),
			root = _quantity(root, "m", "1 m behind the hub"), span_dir = _quantity(side, "1", "stabiliser"),
			span = _quantity(0.3, "m", "stabiliser half"), chords = _quantity([0.15, 0.12], "m", "stabiliser")})
	pieces.append({surface = "vertical", area = _quantity(0.035, "m2", "fin"), root = _quantity(root, "m", "fin root"),
		span_dir = _quantity([0.0, 0.0, 1.0], "1", "fin"), span = _quantity(0.25, "m", "fin"),
		chords = _quantity([0.18, 0.1], "m", "fin")})
	return {hub = _quantity(hub, "m", "disc centre"), wash_factor = _quantity([0.8, 1.8], "1", "Selig as the P-51"),
		swirl_factor = _quantity(0.6, "1", "as the P-51"), vertical_drift = _quantity(0.6, "1", "estimate"), pieces = pieces}


## The GP Extra 300S 60 glow wake (fins, stabiliser halves, Ribner sidewash) moved to the electric disc and scaled by
## the wing-span ratio about the hub (lengths × s, areas × s²).
func _extra_wake(model: Dictionary, scale: float) -> Dictionary:
	var donor: Dictionary = _raw(WAKE_DONOR).propulsion.propeller.slipstream.duplicate(true)
	# The donor's FWU-23 wing stations are its own wing's (2026-12-17); the tail wake is moved here, the wing is not.
	donor.erase("wing_stations")
	var cg: PackedFloat64Array = model.cg_le
	var offset: PackedFloat64Array = model.propulsion.offset
	var hub := [cg[0] + offset[0], cg[1] + offset[1], cg[2] + offset[2]]
	var donor_hub: Array = donor.hub.value
	var pieces := []
	for piece: Dictionary in donor.pieces:
		var root: Array = piece.root.value
		var moved := []
		for k in 3: moved.append(hub[k] + scale * (float(root[k]) - float(donor_hub[k])))
		var chords := []
		for c: Variant in piece.chords.value: chords.append(scale * float(c))
		pieces.append({surface = piece.surface, area = _quantity(scale * scale * float(piece.area.value), "m2", "scaled donor"),
			root = _quantity(moved, "m", "scaled donor"), span_dir = _quantity(piece.span_dir.value, "1", "donor"),
			span = _quantity(scale * float(piece.span.value), "m", "scaled donor"), chords = _quantity(chords, "m", "scaled donor")})
	donor.hub = _quantity(hub, "m", "electric disc centre")
	donor.pieces = pieces
	return donor


func _write_specimen(directory: String, name: String, raw: Dictionary) -> String:
	var path := directory.path_join(name + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_failures.append("cannot write specimen " + path)
		return ""
	file.store_string(JSON.stringify(raw, "\t", false, true))
	file.close()
	var loaded: Dictionary = AircraftData.load_file(path)
	if not loaded.get("ok", false):
		_failures.append("specimen %s refused: %s" % [name, str(loaded.get("errors"))])
		return ""
	var prop: Dictionary = loaded.model.propulsion
	var present := []
	for key: String in TERMS:
		if prop.has(key): present.append(key)
	_report.fwu20.specimens[name] = {path = path, sha256 = FileAccess.get_sha256(path), terms = present,
		axis = _hex(prop.axis), sidewash = prop.get("slipstream", {}).has("propeller_sidewash"),
		hover = prop.has("hover_h_force"), wing = prop.get("slipstream", {}).has("wing_stations")}
	return path


func _write_specimens() -> bool:
	var directory := _output.get_base_dir().path_join(_output.get_file().get_basename() + "-specimens")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_failures.append("cannot create specimen directory " + directory)
		return false
	var tables: Dictionary = _raw(TABLE_DONOR).propulsion.propeller
	var scale: float = float(_raw(TRACTOR_EXTRA).reference.wing_span.value) / float(_raw(WAKE_DONOR).reference.wing_span.value)
	_report.fwu20.extra_wake_scale = scale
	var extra_model: Dictionary = AircraftData.load_file(TRACTOR_EXTRA).get("model", {})
	var stik_model: Dictionary = AircraftData.load_file(TRACTOR_STIK).get("model", {})
	if extra_model.is_empty() or stik_model.is_empty() or tables.is_empty():
		_failures.append("specimen sources failed to load")
		return false
	var angles := _quantity([0.5, 2.0], "deg", "GP Extra 300S 60 down/right thrust")
	# Extra 300 EP tractor: tilted axis, all three terms, sidewash; ideal and finite pack; its stock control (since
	# FWU-34 an adopter with its own terms and swirl-0.6 wake).
	for battery: String in ["ideal", "pack"]:
		var raw := _raw(TRACTOR_EXTRA if battery == "ideal" else TRACTOR_EXTRA_PACK)
		raw.propulsion.propeller.thrust_angles = angles
		var control := raw.duplicate(true)
		raw.propulsion.propeller.normal_force = tables.normal_force.duplicate(true)
		raw.propulsion.propeller.pfactor_moment = tables.pfactor_moment.duplicate(true)
		raw.propulsion.propeller.slipstream = _extra_wake(extra_model, scale)
		_add_specimen("extra-ep-all", battery, _write_specimen(directory, "extra-ep-all-" + battery, raw))
		_add_specimen("extra-ep-control", battery, _write_specimen(directory, "extra-ep-control-" + battery, control))
	# FWU-22/23: the stock EP with the same tilted axis plus the hub in-plane force (k4 of the APC Electric 12x6 row),
	# or plus the wing stations (the Big Gasser's unscaled stations, BG = EP x 2.567); control: extra-ep-control.
	var hover := _raw(TRACTOR_EXTRA)
	hover.propulsion.propeller.thrust_angles = angles
	hover.propulsion.propeller.hover_h_force = _quantity(0.021, "1", "Gill and D'Andrea APC Electric 12x6 k4")
	_add_specimen("extra-ep-hover", "ideal", _write_specimen(directory, "extra-ep-hover", hover))
	var wing := _raw(TRACTOR_EXTRA)
	wing.propulsion.propeller.thrust_angles = angles
	wing.propulsion.propeller.slipstream.wing_stations = _quantity([0.0384, 0.1155, 0.5135, 0.18237], "m",
		"body side, aileron ends and inboard hinge")
	_add_specimen("extra-ep-wing", "ideal", _write_specimen(directory, "extra-ep-wing", wing))
	# Stik electric tractor: axial shaft, each term alone and all together (no sidewash); stock file as control.
	var stik_terms := {"stik-el-nf": ["normal_force"], "stik-el-pf": ["pfactor_moment"], "stik-el-ss": ["slipstream"],
		"stik-el-all": TERMS}
	for id: String in stik_terms:
		var raw := _raw(TRACTOR_STIK)
		for key: String in stik_terms[id]:
			raw.propulsion.propeller[key] = _stik_wake(stik_model) if key == "slipstream" else tables[key].duplicate(true)
		_add_specimen(id, "ideal", _write_specimen(directory, id, raw))
	_add_specimen("stik-el-control", "ideal", _write_specimen(directory, "stik-el-control", _raw(TRACTOR_STIK)))
	# FWU-34 (2026-12-17): the stock Extra 300 EP and electric Stik now carry all three terms (EP tail wake swirl 0.6,
	# Stik swirl 0; docs/research/fixed-wing-unification/FWU-34-electric-stik.md, FWU-31-34-extra-ep-lineage.md), so the
	# stock controls above are real adopters, not key-free. The key-free control is the stock Stik with the three keys
	# erased; the keys must be its only model difference, and the stock terms must change its loads on the grid.
	var keyfree := _raw(TRACTOR_STIK)
	for key: String in TERMS:
		keyfree.propulsion.propeller.erase(key)
	var keyfree_path := _write_specimen(directory, "stik-el-keyfree", keyfree)
	_add_specimen("stik-el-keyfree", "ideal", keyfree_path)
	if not keyfree_path.is_empty():
		var stripped: Dictionary = stik_model.propulsion.duplicate(true)
		for key: String in TERMS:
			stripped.erase(key)
		if var_to_bytes(stripped) != var_to_bytes(AircraftData.load_file(keyfree_path).model.propulsion):
			_failures.append("key-free specimen differs from the stock electric Stik beyond the three keys")
	# Moonrunner X99 pusher: normal force and P-factor only (the loader refuses a wake behind a pusher). Its stock file
	# (FWU-34) carries both terms and no wake, so its control is an adopter: the pair checks a table swap, not admission.
	var pusher := _raw(PUSHER)
	for key: String in ["normal_force", "pfactor_moment"]:
		pusher.propulsion.propeller[key] = tables[key].duplicate(true)
	_add_specimen("moonrunner-nf-pf", "ideal", _write_specimen(directory, "moonrunner-nf-pf", pusher))
	_add_specimen("moonrunner-control", "ideal", _write_specimen(directory, "moonrunner-control", _raw(PUSHER)))
	_controls = {"extra-ep-all": "extra-ep-control", "extra-ep-hover": "extra-ep-control", "extra-ep-wing": "extra-ep-control",
		"stik-el-nf": "stik-el-control", "stik-el-pf": "stik-el-control",
		"stik-el-ss": "stik-el-control", "stik-el-all": "stik-el-control", "moonrunner-nf-pf": "moonrunner-control",
		"stik-el-control": "stik-el-keyfree"}
	return _failures.is_empty()


func _add_specimen(id: String, battery: String, path: String) -> void:
	if path.is_empty(): return
	if not _specimens.has(id): _specimens[id] = {}
	_specimens[id][battery] = path


## The parent's session builder, reading a specimen file instead of a catalog entry (no expected catalog id).
func _electric_session(id: String, battery: String, weather: Dictionary) -> Node:
	var session: Node = Session.new()
	session.input_enabled = true
	session.physics_enabled = true
	session.crash_auto_restart = false
	session.soft_hull_contacts = true
	session.setup(str(_specimens.get(id, {}).get(battery, "")), "")
	if not session.is_flyable():
		_failures.append("specimen session %s/%s failed: %s" % [id, battery, session.pause_reason])
		session.free()
		return null
	if not session.setup_weather(weather):
		_failures.append("specimen weather %s/%s failed: %s" % [id, battery, session.weather_error])
		session.free()
		return null
	var field: Dictionary = FieldLoader.load_from()
	var lake: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	if not field.ok or not lake.ok or not session.set_field(field.field) or not session.set_lake_context(lake.lake):
		_failures.append("specimen field/lake setup failed: %s/%s" % [id, battery])
		session.free()
		return null
	session.start_choice = Session.START_AIRBORNE
	session.reset()
	if session.sim.paused or not session.sim.fault_reason.is_empty() or not session.crash.is_empty():
		_failures.append("specimen session reset failed %s/%s: %s" % [id, battery, session.pause_reason])
		session.free()
		return null
	return session


## One grid point as [state, aux, values, throttle, running]; the same inputs drive reference, native and control.
func _grid_points(session: Node) -> Array:
	var out := []
	var rest: PackedFloat64Array = session.sim.state
	var pos := PackedFloat64Array([rest[RB.POS], rest[RB.POS + 1], rest[RB.POS + 2]])
	var rotor: int = session._rotor_index()
	var max_rpm: float = float(session.aircraft.model.propulsion.max_rpm)
	var lag: int = session.downwash_index()
	for speed: float in GRID_SPEEDS:
		for alpha_deg: float in GRID_ALPHA_DEG:
			for beta_deg: float in GRID_BETA_DEG:
				var a := deg_to_rad(alpha_deg)
				var b := deg_to_rad(beta_deg)
				var vel := M.v3(speed * cos(a) * cos(b), speed * sin(b), speed * sin(a) * cos(b))
				for rates: Array in GRID_RATES:
					var state := RB.make_state(pos, vel, M.q_from_euler(0.0, a, 0.0), M.v3(rates[0], rates[1], rates[2]))
					for power: Array in GRID_POWER:
						for servos: Array in GRID_SERVOS:
							var aux: PackedFloat64Array = session.sim.aux.duplicate()
							for k in 3: aux[Session.AUX_SERVO + k] = servos[k]
							if lag >= 0: aux[lag] = 0.4
							var values: PackedFloat64Array = session.sim.continuous.duplicate()
							values[rotor] = float(power[0]) * max_rpm
							if session.battery_is_dynamic(): values[rotor + 1] = session._battery_initial_charge()
							out.append([state, aux, values, float(power[2]), bool(power[1]),
								[speed, alpha_deg, beta_deg, rates, power, servos]])
	return out


func _evaluate_reference(session: Node, point: Array) -> Dictionary:
	session.sim.aux = point[1]
	session.sim.inputs[3] = point[3]
	session.engine_running = point[4]
	return session._coupled_evaluate(point[0], point[2], 0.0)


func _check_grid(id: String, battery: String) -> void:
	var label := "%s/%s/grid-calm" % [id, battery]
	var session := _electric_session(id, battery, ElectricWeather.preset("calm"))
	if session == null: return
	var config: Dictionary = ElectricAdapter.config_for(session)
	var prepared: Dictionary = _native.prepare_stage(config) if not config.is_empty() else {ok = false, error = "provider identity refused"}
	if not prepared.get("ok", false):
		_failures.append("grid %s prepare refused: %s" % [label, str(prepared.get("error", ""))])
		session.free()
		return
	var points := _grid_points(session)
	var finite := 0
	var mismatched := 0
	var first := {}
	var refused := []
	for i: int in points.size():
		var point: Array = points[i]
		var reference := _evaluate_reference(session, point)
		if not ElectricAdapter.set_context(session, _native, point[1], session.sim.inputs, session.sim.time()):
			_failures.append("grid context refused: " + label)
			break
		var native: Dictionary = _native.stage(point[0], point[2], 0.0)
		var inputs := [label, i, point[5]]
		var same := _compare("fwu_grid_shape", PackedFloat64Array([reference.size(), 1.0 if reference.keys() == native.keys() else 0.0]),
			PackedFloat64Array([native.size(), 1.0]), inputs)
		if not reference.is_empty() and not native.is_empty():
			for part: String in ["loads", "derivative", "rotor_momentum"]:
				var ok := _compare("fwu_grid_" + part, reference[part], native[part], inputs)
				if not ok and first.is_empty():
					first = {point = i, grid = point[5], component = part, reference = _hex(reference[part]), native = _hex(native[part])}
				same = ok and same
			same = _compare("fwu_grid_bytes", var_to_bytes(reference), var_to_bytes(native), inputs) and same
		if not same: mismatched += 1
		if _electric_finite_stage(reference, point[2].size()): finite += 1
		elif refused.size() < MAX_EXAMPLES: refused.append({point = i, grid = point[5], reference_empty = reference.is_empty()})
		_tally("fwu_grid", "states")
	# A refused (empty or nonfinite) reference stage is still compared; it must be refused identically.
	_report.fwu20.grid.append({name = label, points = points.size(), finite = finite, mismatched = mismatched,
		first_mismatch = first, refused_examples = refused})
	if mismatched > 0: _failures.append("grid %s: %d of %d points differ" % [label, mismatched, points.size()])
	if finite * 10 < points.size() * 9: _failures.append("grid %s: only %d of %d reference stages finite" % [label, finite, points.size()])
	session.free()


## The keyed specimen must load the reference differently from its control on the grid, or the grid proves nothing.
func _check_activity(id: String, control_id: String) -> void:
	var keyed := _electric_session(id, "ideal", ElectricWeather.preset("calm"))
	var control := _electric_session(control_id, "ideal", ElectricWeather.preset("calm"))
	if keyed == null or control == null:
		if keyed != null: keyed.free()
		if control != null: control.free()
		return
	var points := _grid_points(keyed)
	var differing := 0
	var static_differing := 0
	for point: Array in points:
		var a := _evaluate_reference(keyed, point)
		var b := _evaluate_reference(control, point)
		if a.is_empty() or b.is_empty(): continue
		if a.loads != b.loads:
			differing += 1
			if point[5][0] == 0.0: static_differing += 1
	_report.fwu20.activity.append({name = id, control = control_id, points = points.size(), loads_differ = differing,
		loads_differ_at_zero_speed = static_differing})
	if differing == 0: _failures.append("activity %s: the terms changed no reference load on the grid" % id)
	keyed.free()
	control.free()
