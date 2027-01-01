extends SceneTree

const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Env := preload("res://physics/ground_vehicle/vehicle_environment.gd")
const Interaction := preload("res://vehicles/ground/surface_interaction.gd")
const VEHICLES := {
	"mt8-bisonte": preload("res://vehicles/ground/mt8_model.gd"),
	"sendero-318": preload("res://vehicles/ground/sendero_318_model.gd"),
	"neve-360": preload("res://vehicles/ground/neve_360_model.gd"),
	"monster-car-2": preload("res://vehicles/ground/monster_car_2_model.gd"),
}
var failures := 0


func check(value: bool, label: String) -> void:
	if not value:
		printerr("FAIL: ", label)
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _road(_north: float, _east: float) -> Dictionary:
	return {"surface_id": "mud", "normal_ned": PackedFloat64Array([0, 0, -1]), "height_m": 0.0}


func _image() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _capture(frame: Image, name: String) -> void:
	var directory := OS.get_environment("RCV_CAPTURE_DIR")
	if not directory.is_empty():
		check(frame.save_png(directory.path_join(name + ".png")) == OK, "save " + name)


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(-0.88, 0.23, -0.52)
	camera.look_at(Vector3.ZERO)
	camera.fov = 34.0
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.look_at(Vector3(0.8, -1, 0.5))
	var rendered := DisplayServer.get_name() != "headless"
	for id: String in VEHICLES:
		var visual: Dictionary = VEHICLES[id].build()
		check(visual.ok, id + " builds")
		if not visual.ok:
			continue
		root.add_child(visual.root)
		var model: Dictionary = Data.load_vehicle(id).model
		var view := Interaction.new()
		root.add_child(view)
		view.setup(visual, model, _road, null, null, 3)
		var wheel := visual.nodes.FL_WheelMesh as MeshInstance3D
		if id == "sendero-318" or id == "mt8-bisonte":
			var neutral := wheel.transform
			wheel.rotate_y(deg_to_rad(21))
			wheel.rotate_object_local(Vector3.RIGHT, 0.6)
			var steered := Interaction.new()
			root.add_child(steered)
			steered.setup(visual, model, _road, null, null, 1)
			check(is_equal_approx(steered._widths[0], view._widths[0]), id + " constant print width at lock")
			if id == "sendero-318":
				check(absf(steered._widths[0] - 0.048) < 0.001, "Sendero uses its 48 mm tire width")
			steered.free()
			wheel.transform = neutral
		var before: Image
		if rendered:
			before = await _image()
			_capture(before, id + "-clean")
		var state := PackedFloat64Array()
		state.resize(32)
		state[2] = -0.14
		state[3] = 3.0
		state[6] = 1
		state[21] = 5.0 / model.tire_radius_m
		var telemetry := {"wheel_load_n": PackedFloat64Array([30, 0, 0, 0]),
			"wheel_in_contact": PackedByteArray([1, 0, 0, 0]),
			"wheel_slip_speed_m_per_s": PackedFloat64Array([2, 0, 0, 0]), "environment": Env.dry()}
		telemetry.environment.wheel_mud[0] = 1.0
		for tick in 240:
			state[0] += 3.0 / 240
			state[25] += state[21] / 240
			view.accept(tick, state, telemetry)
		view.draw(1.0)
		var saved := view.transport.stocks.duplicate()
		check(saved[0] > 0.25 and saved[1] > 0.1 and saved[2] > 0.05 and saved[Interaction.Transport.STRIDE] == 0, id + " local uptake")
		check(wheel.material_overlay != null and view._chunks.multimesh.visible_instance_count > 0, id + " tread and liners")
		if rendered:
			var dirty := await _image()
			check(before.get_data() != dirty.get_data(), id + " visible coating")
			_capture(dirty, id + "-coat")
		var arm := view._arms[0]
		var initial := arm.transform
		arm.position.y += 0.01
		view.draw(0.0)
		var mount: Transform3D = visual.root.global_transform.affine_inverse() * arm.global_transform
		var packed := view._chunks.multimesh.get_instance_transform(0)
		# The headless dummy renderer does not retain instance transforms.
		if rendered:
			check(packed.origin.is_equal_approx(mount * view._anchors[0][0]), id + " attached to the articulated link")
		arm.transform = initial
		view.set_quality(1)
		view.draw(0.0)
		check(view._chunks == null and view.transport.stocks == saved, id + " low retains stores")
		telemetry.environment.wheel_mud[0] = 0
		telemetry.environment.wheel_submersion[0] = 0.72
		for tick in range(240, 300):
			view.accept(tick, state, telemetry)
		var rinsed := view.transport.stocks
		check(rinsed[0] < saved[0] and rinsed[2] > 0 and rinsed[2] < saved[2]
			and rinsed[1] / saved[1] > rinsed[2] / saved[2], id + " pockets outlast the exposed film")
		if rendered:
			view.set_quality(3)
			view.draw(0.25)
			var wet := await _image()
			check(before.get_data() != wet.get_data(), id + " some deposits survive the first rinse")
			_capture(wet, id + "-rinse")
		view.clean()
		check(wheel.material_overlay == null and view.transport.stocks[0] == 0, id + " wash")
		if rendered:
			var washed := await _image()
			check(before.get_data() == washed.get_data(), id + " restores clean paint")
		view.free()
		visual.root.free()
	print("RCV-33 four rigs, rendered=", rendered, " failures=", failures)
	quit(0 if failures == 0 else 1)
