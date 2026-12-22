## SA-04/SA-08: the planar vehicle cue for non-fixed-wing activities, and terrain-relative cue reception.
extends SceneTree

const VehicleShadowCue := preload("res://render/vehicle_shadow_cue.gd")
const Shadow := preload("res://render/shadow.gd")
const Projected := preload("res://render/projected_shadow.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const Spec := preload("res://spec.gd")
const Truck := preload("res://vehicles/ground/mt8_model.gd")
const Quad := preload("res://vehicles/multirotor/multirotor_visual.gd")
const QuadData := preload("res://physics/multirotor_data.gd")
const Catalog := preload("res://vehicles/multirotor/multirotor_catalog.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _box(parent: Node3D, node_name: String, size: Vector3, at: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


func _select(technique: String, cue: String = "auto") -> void:
	ShadowSettings.apply({"shadow_technique": technique, "shadow_aircraft_cue": cue})


func _receiving_ground() -> void:
	var flat := func(_x: float, _z: float) -> float: return 2.0
	var level := Shadow.receiving_ground(Vector3(0, 10, 0), Vector3.UP, flat, 2.0)
	_check("SA-04: flat raised terrain is found with full fit", is_equal_approx(float(level.y), 2.0) and level.fit == 1.0)
	# Light from +x at 45°: the shadow lands toward −x, on a 3 m bank that is not under the vehicle.
	var bank := func(x: float, _z: float) -> float: return 3.0 if x < -4.0 else 0.0
	var landed := Shadow.receiving_ground(Vector3(0, 10, 0), Vector3(1, 1, 0).normalized(), bank, 1.0)
	_check("SA-04: the receiver follows the light to where the shadow lands, not straight down",
		is_equal_approx(float(landed.y), 3.0), str(landed))
	var ramp := func(x: float, _z: float) -> float: return x * 0.5
	var sloped := Shadow.receiving_ground(Vector3(0, 5, 0), Vector3.UP, ramp, 3.0)
	_check("SA-04: a steep ramp across the footprint fades the planar cue", float(sloped.fit) < 0.5, str(sloped))
	var gentle := func(x: float, _z: float) -> float: return x * 0.02
	_check("SA-04: a gentle slope keeps the cue", float(Shadow.receiving_ground(Vector3(0, 5, 0), Vector3.UP, gentle, 3.0).fit) == 1.0)
	_check("SA-04: no ground query keeps the historical flat field",
		is_nan(float(Shadow.receiving_ground(Vector3(0, 5, 0), Vector3.UP, Callable(), 1.0).y)))


func _vehicle_cue() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var vehicle := Node3D.new()
	vehicle.name = "Vehicle"
	host.add_child(vehicle)
	_box(vehicle, "Body", Vector3(1.0, 0.3, 2.0), Vector3.ZERO)
	var rotor := Node3D.new()
	rotor.name = "Rotor1"
	vehicle.add_child(rotor)
	_box(rotor, "Blade", Vector3(3.0, 0.02, 0.1), Vector3(0, 0.3, 0))
	vehicle.position = Vector3(0, 4, 0)
	var ground := func(_x: float, _z: float) -> float: return 1.5
	_select("auto")
	var cue := VehicleShadowCue.attach(host, vehicle, {}, ground, [rotor])
	cue._process(0.0)
	_check("SA-08: Auto keeps the vehicle on native shadows and collects nothing",
		not cue.carrier.visible and cue.carrier.get_node_or_null("ProjectedShadow") == null)
	_select("projected", "off")
	cue._process(0.0)
	_check("Off leaves the model and rotor geometry uncollected", cue._bound == null
		and not cue.carrier.has_meta("projected_shadow_geometry") and not rotor.has_meta(Projected.ROTOR_META))
	_select("projected")
	cue._process(0.0)
	var projected: Node = cue.carrier.get_node_or_null("ProjectedShadow")
	_check("SA-08: Projected draws the vehicle cue", cue.carrier.visible and projected != null
		and (projected.get("receiver") as MeshInstance3D).visible)
	if projected != null:
		var parts: Array = projected.get("_parts")
		_check("SA-19: a parked rotor blade casts as its own live part", parts.size() == 1
			and parts[0].node == rotor.get_node("Blade") and projected.get("_drawn_part_visibility") == [true],
			str(parts.size()))
		(rotor.get_node("Blade") as Node3D).visible = false # the blur hides the model's blades once they spin fast
		vehicle.rotate_y(0.3) # force a new mask
		cue._process(0.0)
		_check("SA-19: a blurred (hidden) blade leaves the silhouette", projected.get("_drawn_part_visibility") == [false])
		(rotor.get_node("Blade") as Node3D).visible = true
		vehicle.rotation = Vector3.ZERO
		cue._process(0.0)
		_check("SA-04: the receiver sits on the terrain under the vehicle",
			is_equal_approx(float(projected.get("receiver_height")), 1.5 + Spec.SHADOW.height)
			and is_equal_approx((projected.get("receiver") as MeshInstance3D).global_position.y, 1.5 + Spec.SHADOW.height))
		var alpha_now := float((cue.carrier.material_override as StandardMaterial3D).albedo_color.a)
		_check("SA-04: height fade is terrain-relative (2.5 m above a 1.5 m bank)",
			is_equal_approx(alpha_now, Shadow.alpha(2.5) * VehicleShadowCue.Atmosphere.cloud_sunlight(vehicle.global_position)), str(alpha_now))
		ShadowSettings.apply({shadow_technique = "projected", shadow_cloud = "off"})
		cue._process(0.0)
		_check("unshaded terrain-relative cue returns with clouds off", is_equal_approx(
			float((cue.carrier.material_override as StandardMaterial3D).albedo_color.a), Shadow.alpha(2.5)))
	_select("projected", "off")
	cue._process(0.0)
	_check("SA-08: the saved Off cue hides the vehicle cue", not cue.carrier.visible
		or float((cue.carrier.material_override as StandardMaterial3D).albedo_color.a) == 0.0)
	var replacement := Node3D.new()
	host.add_child(replacement)
	_box(replacement, "Hull", Vector3(4, 1, 8), Vector3.ZERO)
	cue.set_vehicle(replacement)
	cue._process(0.0)
	_check("replacement while Off retires the old source and defers the new one", cue._bound == null
		and not cue.carrier.has_meta("projected_shadow_geometry") and not cue.carrier.has_node("ProjectedShadow"))
	replacement.visible = false
	_select("projected", "vertical")
	cue._process(0.0)
	_check("hidden replacement still defers collection", cue._bound == null)
	replacement.visible = true
	cue._process(0.0)
	projected = cue.carrier.get_node_or_null("ProjectedShadow")
	_check("SA-08: a replaced vehicle visual is rebound", projected != null and projected.get("source") == replacement
		and projected.receiver.visible and is_equal_approx(projected.receiver_height, 1.5 + Spec.SHADOW.height))
	replacement.visible = false
	cue._process(0.0)
	_check("SA-08: a hidden vehicle hides its cue", not cue.carrier.visible)
	host.free()


func _stock_vehicles() -> void:
	var truck := Truck.build()
	_check("MT8 builds for camera cuts", truck.ok)
	if truck.ok:
		_camera_cuts(truck.root)
	var admitted := QuadData.load_file(Catalog.DATA_PATH)
	var data := QuadData.prepare(admitted.data, admitted.sha256)
	var quad := Quad.new()
	_check("quad builds for camera cuts", data.ok and quad.build(data.prepared) and quad.complete_rotors)
	if quad.complete_rotors:
		_camera_cuts(quad.root, quad.rotors.map(func(rotor: Dictionary) -> Variant: return rotor.pivot), Catalog.ID)


func _camera_cuts(vehicle: Node3D, rotors: Array = [], stock_id := "") -> void:
	_select("shadowcore", "sun")
	var host := Node3D.new()
	root.add_child(host)
	host.add_child(vehicle)
	vehicle.position = Vector3(0, 4, 0)
	var cue := VehicleShadowCue.attach(host, vehicle, {}, Callable(), rotors, stock_id)
	cue._process(0.0)
	var projected: Node = cue.carrier.get_node_or_null("ProjectedShadow")
	_check("stock vehicle has a shadow to cull", projected != null and projected.redraw_count > 0)
	if projected == null:
		host.free()
		return
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.current = true
	camera.position = vehicle.position
	camera.look_at(camera.position + Vector3(0, 1, -0.1))
	var before: int = projected.redraw_count
	for step in 30:
		vehicle.rotate_y(0.15)
		cue._process(0.0)
	var draws: int = projected.redraw_count - before
	print(vehicle.name, " mask draws outside view: ", draws, "/30")
	_check("SA-08: looking above the terrain skips dirty vehicle masks", draws == 0)
	var chase := Camera3D.new()
	host.add_child(chase)
	var target: Vector3 = projected.receiver.global_position
	chase.position = target + Vector3(0, 2, 5)
	chase.look_at(target)
	chase.fov = 14
	chase.current = true
	cue._process(0.0)
	_check("SA-08: a camera cut sees the latest shadow even with the vehicle outside",
		not chase.is_position_in_frustum(vehicle.position) and projected.receiver.visible
		and projected.redraw_count == before + 1 and projected._last_signature[0] == vehicle.basis)
	camera.current = true
	cue._process(0.0)
	chase.current = true
	cue._process(0.0)
	_check("SA-08: camera cuts alone keep the same mask", projected.redraw_count == before + 1)
	camera.current = true
	chase.add_to_group(&"secondary_shadow_views")
	vehicle.rotate_y(0.4)
	cue._process(0.0)
	_check("SA-08: a reflection may still see the receiver", projected.redraw_count == before + 2)
	host.free()


func _helicopter_rotors() -> void:
	var heli: Dictionary = AirplaneBuilder.build(AirplaneBuilder.X_CELL_ID)
	if heli.is_empty() or heli.get("root") == null:
		_check("HX-700 builds for the rotor check", false)
		return
	var host := Node3D.new()
	root.add_child(host)
	_select("projected", "vertical")
	host.add_child(heli.root)
	var cue := VehicleShadowCue.attach(host, heli.root, {}, Callable(), VehicleShadowCue.helicopter_rotors(heli))
	cue._process(0.0)
	var static_rotor := 0
	var blades := 0
	for entry: Dictionary in Projected.mesh_entries(heli.root):
		var node: Node = entry.instance
		while node != null and node != heli.root:
			if node == heli.get("main_rotor_pivot") or node == heli.get("tail_rotor_pivot"):
				if entry.part == entry.instance:
					blades += 1
				else:
					static_rotor += 1
				break
			node = node.get_parent()
	_check("SA-19: helicopter rotor meshes enter only as live blade parts, never the static silhouette",
		static_rotor == 0 and blades > 0 and not Projected.mesh_entries(heli.root).is_empty(),
		"%d static rotor meshes, %d blades" % [static_rotor, blades])
	host.free() # also frees the cue and model


func _run() -> void:
	var previous: Dictionary = ShadowSettings.describe().requested
	_receiving_ground()
	_vehicle_cue()
	_stock_vehicles()
	_helicopter_rotors()
	ShadowSettings.apply(previous)
	print("Vehicle shadow cue: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
