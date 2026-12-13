## VQ-04b-S04. Offline comparison of prescribed poses or native landing endpoints.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Projected := preload("res://render/projected_shadow.gd")
const DATA := "res://data/aircraft/jensen_ugly_stik_60.json"
const KEYS := ["left", "right", "nose"]
# Left, right and nose compression (mm), bank and steering (degrees). Last two cases hold and release.
const POSES := [[0,0,0,0,0], [20,0,0,0,0], [0,20,0,0,0], [0,0,42,0,0], [0,0,43,0,0],
	[0,0,44,0,0], [0,0,60,0,0], [18,8,60,12,-20], [18,8,60,12,-20], [0,0,0,0,0]]
const MAIN := ["leg0_x", "leg0_y", "leg0_z", "leg1_x", "leg1_y", "leg1_z"]
const NOSE := ["leg0_x", "leg0_y", "leg0_z", "leg0_bow"]

var _stream := StreamPeerBuffer.new()
var _parts: Array[Dictionary] = []
var _manifest: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _role(node: MeshInstance3D, gear: Dictionary) -> int:
	for i in KEYS.size():
		if gear[KEYS[i]].is_ancestor_of(node):
			return i + 1
	match node.name:
		&"main_gear_structure": return 4
		&"nose_gear_strut": return 5
		&"nose_spring": return 6
	return 0


func _collect(airplane: Dictionary) -> bool:
	# Both profiles use the opaque physical propeller, including the hub.
	for node: MeshInstance3D in airplane.root.find_children("*", "MeshInstance3D", true, false):
		if not node.is_visible_in_tree() or node.mesh == null or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var mesh := node.mesh
		var role := _role(node, airplane.gear)
		var names: Array = MAIN if role == 4 else NOSE if role == 5 else []
		if node.get_blend_shape_count() != names.size() or (not names.is_empty() and
				(mesh as ArrayMesh).blend_shape_mode != Mesh.BLEND_SHAPE_MODE_RELATIVE):
			return false
		for i in names.size():
			if (mesh as ArrayMesh).get_blend_shape_name(i) != names[i]:
				return false
		for surface in mesh.get_surface_count():
			if not Projected.surface_casts(node, surface):
				continue
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				return false
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] == null:
				indices = PackedInt32Array(range(vertices.size()))
			else:
				indices = arrays[Mesh.ARRAY_INDEX]
			var deltas: Array[PackedVector3Array] = []
			if not names.is_empty():
				for blend in mesh.surface_get_blend_shape_arrays(surface):
					deltas.append(blend[Mesh.ARRAY_VERTEX])
			if deltas.size() != names.size():
				return false
			_parts.append({node = node, vertices = vertices, indices = indices, deltas = deltas, role = role})
			_manifest.append({path = str(airplane.root.get_path_to(node)), surface = surface, role = role,
				channels = names, vertices = vertices.size(), indices = indices.size()})
	return not _parts.is_empty()


func _geometry(poses: int) -> void:
	_stream.put_u32(_parts.size())
	_stream.put_u32(poses)
	for part in _parts:
		for value in [part.role, part.vertices.size(), part.indices.size(), part.deltas.size()]:
			_stream.put_u32(value)
		_stream.put_data(part.vertices.to_byte_array())
		_stream.put_data(part.indices.to_byte_array())
		for delta in part.deltas:
			_stream.put_data(delta.to_byte_array())


func _encode(airplane: Dictionary) -> void:
	_geometry(POSES.size())
	var gear: Dictionary = airplane.gear
	var rest := [gear.left.position, gear.right.position, gear.nose.position]
	var flex: Node = airplane.root.find_child("gear_flex", false, false)
	for pose in POSES:
		airplane.root.basis = Basis(Vector3.BACK, deg_to_rad(pose[3]))
		gear.steering.rotation.y = deg_to_rad(pose[4])
		for i in KEYS.size():
			var wheel: Node3D = gear[KEYS[i]]
			var up := wheel.get_parent_node_3d().global_basis.inverse() * Vector3.UP
			wheel.position = rest[i] + up * (0.001 * pose[i])
		flex.update()
		_pose()


func _pose() -> void:
	for part in _parts:
		var node: MeshInstance3D = part.node
		var t := node.global_transform
		_stream.put_data(PackedVector3Array([t.basis.x, t.basis.y, t.basis.z, t.origin]).to_byte_array())
		if part.deltas.is_empty():
			continue
		# Independent vertex witnesses for the two flexible meshes only, never drawing input.
		var reference: PackedVector3Array = part.vertices.duplicate()
		for k in part.deltas.size():
			var weight := node.get_blend_shape_value(k)
			_stream.put_float(weight)
			var delta: PackedVector3Array = part.deltas[k]
			for j in reference.size():
				reference[j] += delta[j] * weight
		_stream.put_data((t * reference).to_byte_array())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var landing := args.size() == 2 and args[1] == "--landing"
	if (not landing and args.size() != 1) or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]):
		printerr("Expected fresh absolute output directory [--landing]")
		quit(2)
		return
	var airplane: Dictionary = Airplane.build(Airplane.STIK_ID)
	if airplane.is_empty():
		quit(1)
		return
	root.add_child(airplane.root)
	var contacts: Array = JSON.parse_string(FileAccess.get_file_as_string(DATA)).landing_gear.contacts
	var ids := []
	for contact in contacts:
		ids.append(contact.id)
	if ids != ["contact_main_left", "contact_main_right", "contact_nose"] or not _collect(airplane):
		printerr("Unexpected Stik contacts or mesh layout")
		airplane.root.free()
		quit(1)
		return
	if landing:
		_geometry(4 * SAMPLES)
		for band in [false, true]:
			for east in [true, false]:
				if not _land(airplane, east, band):
					airplane.root.free()
					quit(1)
					return
	else:
		_encode(airplane)
	airplane.root.free()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(_stream.data_array)
	var sha := digest.finish()
	var dest := args[0]
	if DirAccess.make_dir_recursive_absolute(dest) != OK:
		quit(1)
		return
	var tape := FileAccess.open(dest.path_join("stik.bin"), FileAccess.WRITE)
	var manifest := FileAccess.open(dest.path_join("stik.json"), FileAccess.WRITE)
	if tape == null or manifest == null:
		quit(1)
		return
	tape.store_buffer(("ORCLAND1" if landing else "ORCSTIK1").to_ascii_buffer())
	tape.store_buffer(sha)
	tape.store_buffer(_stream.data_array)
	var sources := {}
	var inputs: Array = [DATA, "res://aircraft/ugly_stik_model.gd", "res://aircraft/ugly_stik_equipment.gd",
			"res://aircraft/ugly_stik_gear_flex.gd", "res://render/projected_shadow.gd",
			ProjectSettings.globalize_path("res://").path_join("../assets/aircraft/ugly-stik-60/geometry.json")]
	if landing:
		inputs.append_array([Field.DEFAULT_PATH, BAND, "res://tests/landing_test_driver.gd", "res://render/ground_gear.gd", "res://render/frames.gd",
			"res://physics/control_surfaces.gd", "res://tests/crosswind_landing_card.gd", "res://sim/landing_maneuver.gd",
			"res://scenarios/runway_approach.gd", "res://tests/crosswind_wheel_metrics.gd", get_script().resource_path])
	for path: String in inputs:
		var hash := FileAccess.get_sha256(path)
		if hash.is_empty():
			quit(1)
			return
		sources[path.get_file()] = hash
	manifest.store_line(JSON.stringify({payload_sha256 = sha.hex_encode(), sources = sources, contacts = ids,
		model_manifest_sha256 = airplane.model_manifest_sha256, poses_mm_deg = [] if landing else POSES, flights = _flights, parts = _manifest,
		engine = Engine.get_version_info()}, "\t"))
	tape.flush()
	manifest.flush()
	if tape.get_error() != OK or manifest.get_error() != OK:
		quit(1)
		return
	print("STIK FIXTURE ", sha.hex_encode(), " surfaces=", _parts.size(), " bytes=", tape.get_position())
	quit(0)


const Session := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Driver := preload("res://tests/landing_test_driver.gd")
const Wind := preload("res://physics/wind_config.gd")
const Frames := preload("res://render/frames.gd")
const Controls := preload("res://physics/control_surfaces.gd")
const Cadence := preload("res://render/presentation_cadence.gd")
const Gear := preload("res://render/ground_gear.gd")
const BAND := "res://data/scenarios/traveling_crosswind_final_v1.json"
const AFTER := [0, 3, 12, 48, 240]
const SAMPLES := 6
var _flights := []


class Landing extends "res://tests/crosswind_landing_card.gd":
	signal endpoint(session: Node, phase: float, compression: PackedFloat64Array)
	var phase := 0.0
	var touchdown := -1
	var samples := []
	var crossings := []
	var previous := PackedFloat64Array()
	var accepted_inputs := HashingContext.new()
	var kernel: Object
	var initial_answers := 0
	var initial_stages := 0

	func start_recording(session: Node) -> String:
		var error := super.start_recording(session)
		if not error.is_empty() or result.backend.get("backend") != "native":
			return "native landing backend unavailable"
		previous = session.gear_compressions(session.sim.state)
		kernel = session._native_stage._native
		initial_answers = kernel.tick_stats().answers
		initial_stages = kernel.stage_stats().stage_calls
		return ""

	func accepted_tick(session: Node, pilot: RefCounted) -> void:
		super.accepted_tick(session, pilot)
		if not session.crash.is_empty() or not session.sim.fault_reason.is_empty():
			return
		var tick: int = session.sim.tick
		accepted_inputs.update(session.sim.inputs.to_byte_array())
		# Prescribed 240 Hz presentation with instantaneous opaque blades.
		phase = fposmod(phase + TAU * (session.sim.aux[0] / 60.0) * session.sim.dt(), TAU)
		var compression: PackedFloat64Array = session.gear_compressions(session.sim.state)
		for i in previous.size():
			if previous[i] <= 0.0 and compression[i] > 0.0:
				crossings.append({ordinal = crossings.size(), wheel = i, before_tick = tick - 1, tick = tick,
					clearance_before_m = -previous[i], clearance_after_m = -compression[i]})
		previous = compression
		var depth := maxf(compression[0], maxf(compression[1], compression[2]))
		if touchdown < 0 and depth > 0:
			touchdown = tick
		if (samples.is_empty() and depth >= -0.06 and depth < 0) or (touchdown >= 0 and tick - touchdown in AFTER):
			samples.append({tick = tick, compression_m = Array(compression),
				cg_ned_m = Array(session.sim.state.slice(0, 3)), phase_rad = phase,
				wind_ned_mps = Array(session.wind_at(session.sim.time(), session.sim.state))})
			endpoint.emit(session, phase, compression)


func _endpoint(session: Node, phase: float, compression: PackedFloat64Array, airplane: Dictionary, gear: Node, rest: Array) -> void:
	var state: PackedFloat64Array = session.sim.state
	var datum := Airplane.datum(Airplane.STIK_ID)
	var cg := Frames.cg_in_model_frame(session.aircraft.model.cg_le, datum.x, datum.y)
	# Follow the CG horizontally. Keep the exact height above the flat runway.
	var attitude := Frames.quat_to_render(state.slice(6, 10))
	airplane.root.transform = Frames.root_transform(attitude, Vector3(0, -state[2], 0), cg)
	airplane.root.scale = Vector3.ONE
	airplane.propeller.rotation.z = phase * float(airplane.get("propeller_spin_sign", 1.0))
	Airplane.apply_controls(airplane, Controls.hinge_rotations_from_surfaces(session.surface_angles_deg()),
		session.surfaces().get("throttle", 0.0))
	gear.present_at(1.0)
	airplane.root.find_child("gear_flex", false, false).update()
	_stream.put_u32(session.sim.tick)
	for value in [state[0], state[1], state[2], phase, compression[0], compression[1], compression[2]]:
		_stream.put_double(value)
	for i in KEYS.size():
		var wheel: Node3D = airplane.gear[KEYS[i]]
		var unloaded: Vector3 = wheel.get_parent_node_3d().global_transform * rest[i]
		_stream.put_data(PackedVector3Array([unloaded]).to_byte_array())
	_pose()


func _land(airplane: Dictionary, east: bool, band: bool) -> bool:
	var field := Field.load_from()
	var session := Session.new()
	var weather := Wind.defaults()
	if band:
		weather = JSON.parse_string(FileAccess.get_file_as_string(BAND))
	if not field.ok or Engine.physics_ticks_per_second != 240 or not session.setup_stage_backend("native") or not session.setup_weather(weather):
		session.free()
		return false
	session.setup()
	root.add_child(session)
	session.crash_auto_restart = false
	var previous := Cadence.override_every_frames
	Cadence.override_every_frames = 0 # Integrate wheel spin at each accepted step.
	var gear := Gear.attach(airplane, session)
	Cadence.override_every_frames = previous
	var rest := [airplane.gear.left.position, airplane.gear.right.position, airplane.gear.nose.position]
	var card := Landing.new(east)
	card.accepted_inputs.start(HashingContext.HASH_SHA256)
	card.endpoint.connect(_endpoint.bind(airplane, gear, rest))
	var result := Driver.fly(session, field.field, east, 0.0, 0.0, 0.0, 46.0, 6.0, card)
	var backend: Dictionary = session.stage_backend_identity()
	var answers := int(card.kernel.tick_stats().answers) - card.initial_answers if card.kernel != null else 0
	var stages := int(card.kernel.stage_stats().stage_calls) - card.initial_stages if card.kernel != null else 0
	var ok: bool = result.get("completed", false) and session.crash.is_empty() and session.sim.fault_reason.is_empty() \
		and backend.get("backend") == "native" and backend == card.result.backend and card.samples.size() == SAMPLES and card.touchdown > 0
	ok = ok and answers == session.sim.tick and stages >= 4 * session.sim.tick
	ok = ok and card.crossings.size() == result.get("contacts", []).size() and card.crossings.size() >= 3
	var wheels := {}
	for i in card.crossings.size():
		if not ok:
			break
		var event: Dictionary = result.contacts[i]
		var crossing: Dictionary = card.crossings[i]
		ok = ok and event.wheel == crossing.wheel and event.tire.get("ok", false) and event.tire.touching \
			and roundi(event.time_s * 240.0) == crossing.tick and absf(event.tire.compression_m + crossing.clearance_after_m) < 1e-9
		crossing.id = "contact_" + event.wheel_name
		ok = ok and crossing.id == ["contact_main_left", "contact_main_right", "contact_nose"][crossing.wheel]
		crossing.compression_m = event.tire.get("compression_m")
		wheels[crossing.id] = true
	ok = ok and wheels.size() == 3
	print("LANDING east=", east, " band=", band, " native_ticks=", answers, " stages=", stages,
		" crossings=", card.crossings.size(), " backend=", backend.get("backend"), " accepted=", ok,
		" touchdown=", card.touchdown, " samples=", card.samples.size(), " error=", result.get("error"))
	_flights.append({inputs_sha256 = card.accepted_inputs.finish().hex_encode(), tick_hz = Engine.physics_ticks_per_second,
		camera = "cg_horizontal", propeller = "instantaneous_opaque", east = east, backend = backend, crossings = card.crossings,
		weather = weather, band_sha256 = FileAccess.get_sha256(BAND) if band else "", touchdown = card.touchdown, samples = card.samples,
		native_ticks = answers, stage_calls = stages, end_tick = session.sim.tick, field = field.field.id, aircraft = session.aircraft.input_identity.sha256})
	for i in KEYS.size():
		airplane.gear[KEYS[i]].position = rest[i]
	gear.free()
	session.free()
	return ok
