## BL / CR-09. A terminal visual event must never change the flight or stock mesh.
extends SceneTree

const Visual := preload("res://vehicles/airship/airship_visual.gd")
const CrashFx := preload("res://vehicles/airship/airship_crash.gd")
const Catalog := preload("res://vehicles/airship/airship_catalog.gd")
const Activity := preload("res://vehicles/airship/airship_scene.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.DATA_PATH))
	for skin_id: String in ["tiburon-blanco", "historico", "cromo-carbono-azul", "tidal_bloom"]:
		var visual := Visual.new()
		_check(visual.build(data.presentation, skin_id), skin_id + " builds")
		root.add_child(visual.root)
		_exercise(visual)
		visual.root.free()
	_ground()
	_activity()
	await process_frame
	print("Blimp aftermath: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _exercise(visual: Visual) -> void:
	var report := {"state": PackedFloat64Array([0, 0, -0.5, 0, 0, 6, 1, 0, 0, 0, 0, 0, 0])}
	var motors := PackedFloat64Array([0.8, 0.7, 0.4, 0.1, 0.25])
	var before := var_to_bytes([report, motors])
	var rest := visual.model.transform
	var shell := visual.model.find_child("airship_mesh", true, false) as MeshInstance3D
	var slot := int(CrashFx._envelope_target(visual.active_skin).surface)
	var paint := shell.get_active_material(slot)
	var original := shell.mesh
	var fx := CrashFx.new()
	var reason := "Hard envelope impact (6.0 m/s)"
	fx.start(visual, reason, report, {hull_contact = true, hull_approach_mps = 6.0}, motors)
	_check(fx.fabric != null, visual.active_skin + " has a separate flexible envelope")
	if fx.fabric != null:
		_check(fx.fabric.mesh.surface_get_material(0) == paint and shell.mesh == original, "paint and source mesh survive")
		var shape: Array = fx.fabric.mesh.surface_get_blend_shape_arrays(0)[0]
		var moved: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
		var stock: PackedVector3Array = original.surface_get_arrays(slot)[Mesh.ARRAY_VERTEX]
		var dent := 0.0
		var far_side := 0.0
		for i in stock.size():
			dent = maxf(dent, moved[i].y - stock[i].y)
			if stock[i].y > 0.0:
				far_side = maxf(far_side, stock[i].distance_to(moved[i]))
		_check(dent > 0.1 and far_side < 0.001, "only the impact side is dented")
		fx.advance(0.1, false)
		var crease := fx.fabric.get_blend_shape_value(0)
		fx.advance(0.3, true)
		_check(is_equal_approx(fx.age, 0.1) and crease == fx.fabric.get_blend_shape_value(0), "hold freezes compression")
		fx.advance(5.0, false)
		_check(fx.continuous[0] == 0.0 and fx.continuous[4] == motors[4], "only shaft speeds coast down")
	fx.reset()
	_check(shell.get_active_material(slot) == paint and visual.model.transform == rest, "reset restores paint and pose")
	for kind: String in ["Water contact", "Propeller strike", "Obstacle strike: wall"]:
		fx.start(visual, kind, report, {hull_contact = true, hull_approach_mps = 6.0}, motors)
		fx.advance(0.1, false)
		_check(fx.fabric == null and visual.model.transform != rest, kind + " rocks without fabric damage")
		fx.reset()
	_check(before == var_to_bytes([report, motors]), "accepted inputs unchanged")


func _ground() -> void:
	var body := PackedFloat64Array([5, 7, -0.55, 3, 0, 6, 1, 0, 0, 0, 0, 0, 0])
	var probes := PackedFloat64Array([0, 0, 0.48, 1.3, 0, 0.64])
	var sample := func(_n: float, _e: float) -> PackedFloat64Array: return PackedFloat64Array([0, 0, 0.25])
	var hit := CrashFx.ground_contact(body, probes, sample)
	_check(not hit.is_empty() and hit.point.is_equal_approx(Vector3(7, 0, -6.3)), "scuff follows the buried gondola")
	body[2] = -2.0
	_check(CrashFx.ground_contact(body, probes, sample).is_empty(), "clear probes produce no scuff")
	var parent := Node3D.new()
	root.add_child(parent)
	var fx := CrashFx.new()
	fx.strength = 1.0
	fx.show_ground(parent, hit, {}, false)
	var ground := fx.ground_fx
	_check(ground.global_basis.y.is_equal_approx(hit.up) and ground.marks.size() == 1 and ground.stats().marks == 1
		and ground.stats().particles == 24 and ground.light == null, "one slope-aligned patch and a small dust pool")
	fx.advance(0.1, true)
	_check(ground.touch_dust.speed_scale == 0.0, "focus loss holds the puff")
	fx.reset()
	_check(parent.get_child_count() == 0, "scuff removed on reset")
	parent.free()


func _activity() -> void:
	var scene := Activity.new()
	scene.enable_audio = false
	scene.enable_world = false
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	var session: Node = scene.session
	session.crash = {tick = session.sim.tick}
	scene._on_crash("Tree strike")
	scene._process(0.02)
	_check(scene._crash_fx == null and scene.repair_report.is_empty(), "a reason alone cannot supply a pose or costs")
	session.crash = {}
	var body: PackedFloat64Array = session.sim.state.duplicate()
	body[2] = -0.48
	body[5] = 6.0
	body[6] = 1.0
	for i in range(7, 10):
		body[i] = 0.0
	var controls: PackedFloat64Array = session.sim.continuous.duplicate()
	var accepted := PackedByteArray()
	for enabled: bool in [true, false]:
		scene.crash_effects_enabled = enabled
		_check(session.restore_checkpoint(body, controls), "near-ground checkpoint accepted")
		_check(session.tick_once(PackedFloat64Array([0, 0, 0, 0]))
			and str(session.crash.get("reason", "")).begins_with("Hard envelope impact"), "real impact ends flight")
		_check(not scene.repair_report.is_empty() and scene.repair_report.lines[0].id == "envelope"
			and scene.repair_report.total_minor == null, "envelope inspection independent of fabric effect")
		if enabled:
			accepted = var_to_bytes(session.crash)
			_check(scene._crash_fx != null and scene._crash_fx.fabric != null, "accepted impact drives compression")
			scene._process(0.25)
			scene._swap_skin("historico")
			_check(scene._crash_fx != null and scene._crash_fx.fabric != null and scene._crash_fx.age == 0.25,
				"skin change keeps the deformation at the same age")
		else:
			_check(scene._crash_fx == null and accepted == var_to_bytes(session.crash),
				"effects off preserves the accepted event without a display")
		scene.handle_action("restart")
		_check(scene._crash_fx == null and session.crash.is_empty() and scene.repair_report.is_empty(), "restart clears the display")
	scene.free()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL " + message)
