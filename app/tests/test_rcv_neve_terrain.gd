## RCV-53. Terrain articulation, track impressions and running gear, render only.
extends SceneTree

const Model := preload("res://vehicles/ground/neve_360_model.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Effects := preload("res://vehicles/ground/ground_effects.gd")
const Wet := preload("res://vehicles/ground/ground_wet_effects.gd")

var checks := 0
var failures := 0
var surface := "rc_dirt"
var grade := 0.0
var ledge := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _road(north: float, east: float) -> Dictionary:
	var height := grade * north
	if north > 0.056 and east < 0.0:
		height += ledge
	return {"height_m": height, "surface_id": surface, "normal_ned": PackedFloat64Array([grade, 0.0, -1.0])}


func _ridge(north: float, east: float) -> Dictionary:
	# Two slopes cross the left belt first, then a 30 mm slot at the exit.
	var height := maxf(0.0, 0.011 - absf(north - 0.5 * east) * 0.35)
	if absf(north - 0.18) < 0.015:
		height = -0.025
	return {"height_m": height}


func _run() -> void:
	_print_history()
	for skin: String in ["", "apex_86", "paramo", "selene", "titan_900", "veloce_gt", "khepri"]:
		var rig := Model.build(skin)
		_check(rig.ok, "build " + skin)
		if not rig.ok:
			continue
		root.add_child(rig.root)
		var body: MeshInstance3D = rig.nodes.Body
		var shoe: Mesh = rig.nodes.Belt_L.multimesh.mesh
		var upper := Model.DRIVE.y + Model.RADIUS + shoe.get_aabb().end.y
		_check(body.position.y + body.get_aabb().position.y + Model.DATUM > upper,
			"shell clears the upper belt run " + skin)
		_check_shell(rig, skin)
		if skin == "khepri":
			_motion(rig)
			_effects(rig)
		rig.root.free()
	print("RCV Névé terrain: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_shell(rig: Dictionary, skin: String) -> void:
	var model: Dictionary = Data.load_vehicle("neve-360").model
	var body: MeshInstance3D = rig.nodes.Body
	var bounds := body.transform * body.get_aabb()
	var roof := Model.DATUM + bounds.end.y
	var side := maxf(absf(bounds.position.x), absf(bounds.end.x))
	var proxy_roof := 0.0
	var proxy_side := 0.0
	for i in model.hull_probe_radii_m.size():
		var r: float = model.hull_probe_radii_m[i]
		var z: float = model.hull_probe_centers_frd_m[3 * i + 2]
		var y: float = model.hull_probe_centers_frd_m[3 * i + 1]
		proxy_roof = maxf(proxy_roof, Model.DATUM + model.cg_height_above_chassis_datum_m - z + r)
		proxy_side = maxf(proxy_side, absf(y) + r)
	print("Body %s roof %.1f mm, half width %.1f mm, common hull %.1f / %.1f mm" % [
		skin, roof * 1000, side * 1000, proxy_roof * 1000, proxy_side * 1000])
	# Keep decorative equipment inside the trail's clearance budget. Report
	# overhang separately because paint cannot affect collision or replay.
	_check(roof < 0.30 and side < 0.18, "shell fits inside the open precision gates " + skin)


func _motion(rig: Dictionary) -> void:
	var state := PackedFloat64Array()
	state.resize(31)
	state[6] = 1.0
	state[25] = 0.47
	var original := state.duplicate()
	var contacts := PackedByteArray([1, 1, 1, 1])
	var pose := Transform3D(Basis.IDENTITY, Vector3.UP * Model.DATUM)
	var n: Dictionary = rig.nodes
	var left: MeshInstance3D = n.Rocker_L_front
	var rear: MeshInstance3D = n.Roller_L_front_A
	var front: MeshInstance3D = n.Roller_L_front_B
	ledge = 0.021
	_check(Model.draw(rig, state, 0.023, _road, pose, contacts), "read a step at one front roller")
	_check(is_equal_approx(left.rotation.x, Model.ROCKER_LIMIT)
		and n.Rocker_L_rear.basis == Basis.IDENTITY and n.Rocker_R_front.basis == Basis.IDENTITY,
		"the loaded link rocks only at the step and respects the Blender sweep")
	_check(front.position.y > rear.position.y and ((front.position + rear.position) * 0.5).is_equal_approx(left.position)
		and is_equal_approx(front.position.distance_to(rear.position), Model.ROCKER_SPAN),
		"both roller axles remain on their pins")
	_check(n.Idler_L.position.z != n.Idler_R.position.z and _closed(rig), "idler takes up the changed path")
	contacts[0] = 0
	Model.draw(rig, state, 0.023, _road, pose, contacts)
	_check(left.basis == Basis.IDENTITY and is_equal_approx(front.position.y, rear.position.y),
		"unsupported station cannot see through a gap")
	contacts[0] = 1
	ledge = 0.0
	grade = 0.5
	pose.basis = Basis(Vector3.RIGHT, atan(grade))
	Model.draw(rig, state, 0.023, _road, pose, contacts)
	_check(absf(left.rotation.x) < 0.00001 and rig.root.transform.is_equal_approx(pose),
		"aligned bank does not add the chassis pitch twice")
	_check(state == original, "terrain queries leave the simulation snapshot intact")
	var closed := true
	for slope: float in [-0.45, 0.45]:
		grade = slope
		for lift: float in [Model.MIN_LIFT, Model.MAX_LIFT]:
			state[13] = lift
			state[15] = Model.MIN_LIFT + Model.MAX_LIFT - lift
			Model.draw(rig, state, 0.023, _road, Transform3D.IDENTITY, contacts)
			closed = closed and _closed(rig)
	_check(closed, "pitch and shoe orientation survive opposing bump and droop")
	grade = 0.0
	# Prescribed crawl. Only the rendered linkage is under test. This cannot
	# establish how a four-station solver would load the individual rollers.
	var independent := false
	var spans := false
	var clear := true
	for i in 81:
		var north := -0.18 + 0.005 * i
		var drawn := Transform3D(Basis.IDENTITY, Vector3(0.0, Model.DATUM, -north))
		state[13] = 0.0
		state[15] = 0.0
		state[25] = north / Model.RADIUS
		state[26] = state[25]
		Model.draw(rig, state, 0.023, _ridge, drawn, contacts)
		independent = independent or absf(left.rotation.x - n.Rocker_R_front.rotation.x) > 0.1
		if absf(north + 0.056 - 0.18) < 0.002:
			spans = absf(left.rotation.x) < 0.00001
		clear = clear and _closed(rig) and n.Idler_L.position.distance_to(n.Roller_L_rear_A.position) > 0.048 \
			and n.Sprocket_R.position.distance_to(n.Roller_R_front_B.position) > 0.0531
	_check(independent and spans and clear, "roller pairs follow a diagonal ridge and bridge a narrow slot")


func _closed(rig: Dictionary) -> bool:
	for belt: Array in rig.shoe_poses.values():
		for i in Model.COUNT:
			var a: Transform3D = belt[i]
			var b: Transform3D = belt[(i + 1) % Model.COUNT]
			var gap := a.origin.distance_to(b.origin)
			if gap < 0.0137 or gap > 0.01401 or not is_equal_approx(a.basis.determinant(), 1.0):
				return false
	return true


func _print_history() -> void:
	var prints := Effects.TrackPrints.new()
	var capacity := Effects.TrackPrints.CAPACITY
	var step := Effects.TrackPrints.STEP
	prints.press(0, Vector3.ZERO, Basis.IDENTITY, {}, 0.0, 1.0)
	prints.advance(0.01)
	# Leave one slot at the end so the next four marks straddle the wrap.
	for i in capacity - 1:
		prints.press(0, Vector3.RIGHT * ((i + 1.1) * step), Basis.IDENTITY, {}, 0.0, 1.0)
	for i in 4:
		prints.advance(0.09)
		prints.press(0, Vector3.RIGHT * ((capacity + i + 0.1) * step), Basis.IDENTITY, {}, 0.5, (i + 1) * 0.25)
	_check(prints.count == capacity and prints.multimesh.visible_instance_count == capacity,
		"a burst fills the pool and wraps")
	prints.advance(1.68)
	_check(prints.count == 4 and prints.multimesh.visible_instance_count == 4,
		"only the four fading marks remain submitted after the burst")
	# The headless renderer discards MultiMesh buffers. Check the records
	# used to restore each transform and opacity, oldest first.
	for i in 4:
		var x := (capacity + i - 0.5) * step
		_check(is_equal_approx(prints._poses[i].origin.x, x)
			and is_equal_approx(prints._birth[i], 0.1 + i * 0.09)
			and is_equal_approx(prints._alpha[i], 0.38 * (i + 1) * 0.25)
			and is_equal_approx(prints._fade(i), (0.05 + i * 0.09) / Effects.TrackPrints.FADE),
			"wrapped mark %d keeps its position, age and fade" % i)
	prints.advance(0.1)
	_check(prints.count == 3 and prints.multimesh.visible_instance_count == 4,
		"a single expiry leaves a mostly occupied prefix in place")
	prints.press(0, Vector3.RIGHT * ((capacity + 3.1) * step), Basis.IDENTITY, {}, 0.0, 1.0)
	var bounded := true
	for i in 60:
		prints.advance(0.09)
		prints.press(0, Vector3.RIGHT * ((capacity + i + 4.1) * step), Basis.IDENTITY, {}, 0.0, 1.0)
		var submitted := prints.multimesh.visible_instance_count
		bounded = bounded and prints.count > 0 and prints.count <= submitted and submitted <= 2 * prints.count
	_check(bounded and prints.count == 23, "a continuous trickle keeps the submitted prefix bounded")
	prints.free()


func _effects(rig: Dictionary) -> void:
	var fx := Effects.new()
	var wet := Wet.new()
	wet.audio_enabled = false
	_check(fx.prepare(rig, root) and wet.prepare(rig, root), "prepare tracked effects")
	var sample := fx.begin_surface_draw()
	_check(sample != null and sample.multimesh.use_custom_data, "covered draw primes dust")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var mark := sample.get_child(0) as MultiMeshInstance3D
		_check(mark.multimesh.mesh == fx._prints.multimesh.mesh and not mark.multimesh.use_custom_data
			and mark.multimesh.use_colors and mark.multimesh.instance_count == 1,
			"covered draw uses the single tread with the live vertex layout")
	sample.free()
	fx.end_surface_draw()
	_check(fx._prints.count == 0 and fx._prints.multimesh.visible_instance_count == 0
		and rig.nodes.Belt_L.material_overlay == null, "warmup leaves no tread marks or grime")
	var n: Dictionary = rig.nodes
	var ring := n.Body.get_node_or_null("EyeRingL") as MeshInstance3D
	_check(ring != null and ring.get_active_material(0) == rig.bumper_lamps.head
		and rig.bumper_lamps.head.emission_energy_multiplier > 0.0, "Khepri rings follow the headlight circuit")
	_check(fx._wheel_nodes[0] == n.Rocker_L_front and wet._wheel_nodes[1] == n.Rocker_R_front
		and is_equal_approx(wet._wheel_radii[0], Model.DATUM - Model.DROP), "dust and spray share the bogie centre")
	var state := PackedFloat64Array()
	state.resize(31)
	state[6] = 1.0
	state[2] = -0.085
	state[21] = 20.0
	state[22] = -20.0
	Model.draw(rig, state, 0.023)
	var data := {"speed_m_per_s": 0.0, "wheel_in_contact": PackedByteArray([1, 1, 1, 1]),
		"wheel_slip_speed_m_per_s": PackedFloat64Array([0.65, 0.65, 0.65, 0.65])}
	fx.update_render(0.05, data, {}, _road, false, 0.0)
	rig.root.rotation.y = 0.41
	fx.update_render(0.05, data, {}, _road, false, 0.0)
	var marks: int = fx.diagnostic_snapshot().track_prints
	_check(marks == 4 and fx._emitters[0].direction.z > 0.0 and fx._emitters[1].direction.z < 0.0,
		"opposed belts disturb the soil during a stationary pivot")
	_check(n.Belt_L.material_overlay is ShaderMaterial and n.Belt_R.material_overlay == n.Belt_L.material_overlay
		and n.Roller_L_rear_A.material_overlay == n.Roller_L_rear_B.material_overlay
		and n.Roller_L_rear_A.material_overlay == n.Belt_L.material_overlay,
		"all rollers and both belts share a local grime overlay")
	for i in 25:
		fx.update_render(0.1, data, {}, _road, true, 0.0)
	_check(fx.diagnostic_snapshot().track_prints == marks and fx._prints.multimesh.visible_instance_count == marks,
		"garage pause freezes track history")
	data.wheel_in_contact.fill(0)
	rig.root.position.z += 0.1
	fx.update_render(0.05, data, {}, _road, false, 0.0)
	_check(fx.diagnostic_snapshot().track_prints == marks, "no marks in flight")
	data.wheel_in_contact.fill(1)
	fx.update_render(0.05, data, {}, _road, false, 0.0)
	_check(fx.diagnostic_snapshot().track_prints == marks, "landing leaves a gap in the trail")
	surface = "bridge_deck"
	for i in 22:
		rig.root.position.z += 0.1
		fx.update_render(0.1, data, {}, _road, false, 0.0)
	_check(fx.diagnostic_snapshot().track_prints == 0 and fx._prints.multimesh.visible_instance_count == 0,
		"no marks on deck and old impressions fade")
	surface = "rc_dirt"
	for i in 50:
		rig.root.position.z += 0.09
		fx.update_render(0.02, data, {}, _road, false, 0.0)
	_check(fx.diagnostic_snapshot().track_prints == Effects.TrackPrints.CAPACITY, "bounded impression pool")
	fx.reset()
	_check(fx.diagnostic_snapshot().track_prints == 0 and fx._prints.multimesh.visible_instance_count == 0
		and n.Belt_L.material_overlay == null
		and n.Roller_R_front_B.material_overlay == null, "reset restores clean running gear")
	wet.free()
	fx.free()
