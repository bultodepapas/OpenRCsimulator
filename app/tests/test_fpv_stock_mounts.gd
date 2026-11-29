## CAM-FPV-02: exercise the installed stock models, including hidden configurations and the X99 alias.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Mounts := preload("res://render/camera/fpv_stock_mounts.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const PropellerBlur := preload("res://render/propeller_blur.gd")
const Retraction := preload("res://aircraft/retractable_model.gd")
const ExtraGeometry := preload("res://aircraft/extra_300s_geometry.gd")
const MustangGeometry := preload("res://aircraft/p51d_geometry.gd")
const HingePoses := preload("res://physics/control_surfaces.gd")

const TAIL_PARTS := {
	"gp-extra-300s-60": {fin = "fin", wing = "wing_%s_ahead_of_aileron"},
	"p51d-mustang-120": {fin = "fin", wing = "wing_%s_ahead_of_aileron"},
	"f4u-corsair-250": {fin = "fin_fixed", wing = "wing_%s_fixed"},
	"sebart-avanti-s-a200-p100rx": {fin = "vertical_tail_fixed", wing = "wing_%s_fixed"},
	"turbo-lumber-evolution": {fin = "fin_fixed", wing = "wing_%s_fixed"},
}

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		printerr("FAIL ", label)
		failures += 1


## Every vertex of every drawn triangle is in its transformed mesh box. Proving the whole
## model is behind the eye clears all forward rays without relying on depth clipping.
func _check_clearance(model: Node3D, eye_z: float, label: String) -> void:
	var nearest := INF
	var limiting_mesh := ""
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var bounds := PropellerBlur.relative(model, part) * part.mesh.get_aabb()
		if bounds.position.z < nearest:
			nearest = bounds.position.z
			limiting_mesh = str(part.name)
	var gap := nearest - eye_z
	_check(is_finite(gap) and gap > 0.010 and gap < 0.080,
		"%s: virtual lens close to and clear of nose (%s, %.5f m)" % [label, limiting_mesh, gap])


## The minimum model Z of a point rotated around the local propeller shaft is the
## shaft centre at its axial station minus its radial projection along model Z.
func _swept_z(shaft: Transform3D, radius: float, axial: float) -> float:
	return shaft.origin.z + axial * shaft.basis.z.z - radius * Vector2(shaft.basis.x.z, shaft.basis.y.z).length()


func _check_swept_prop(airplane: Dictionary, eye_z: float, label: String) -> void:
	var prop: Node3D = airplane.propeller
	var shaft := PropellerBlur.relative(airplane.root, prop)
	var nearest := INF
	for node: Node in prop.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var box := part.mesh.get_aabb()
		var in_prop := PropellerBlur.relative(prop, part)
		for i in 8:
			var point := in_prop * box.get_endpoint(i)
			nearest = minf(nearest, _swept_z(shaft, Vector2(point.x, point.y).length(), point.z))
	_check(is_finite(nearest) and nearest - eye_z > 0.010, label + ": entire installed propeller revolution clears the lens")
	var blur := PropellerBlur.profile(prop)
	_check(not blur.is_empty(), label + ": installed blades yield a blur disc")
	if not blur.is_empty():
		_check(_swept_z(shaft, blur.radius, blur.plane_z) - eye_z > 0.010, label + ": complete blur disc clears the lens")


func _check_look(front: Dictionary, label: String) -> void:
	var stops: Vector2 = front.look_limits_deg
	_check(stops == Vector2(12, 8), label + ": both look axes are available")
	# Square is the widest vertical FOV among supported landscape displays. The extrema
	# of model Z on our small yaw/pitch intervals occur at these outside edges.
	var edge := tan(deg_to_rad(float(front.hfov_deg)) * 0.5)
	for yaw: float in [-stops.x, stops.x]:
		for pitch: float in [-stops.y, stops.y]:
			var axes := Basis(Vector3.UP, deg_to_rad(-yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
			for x: float in [-edge, edge]:
				for y: float in [-edge, edge]:
					_check((axes * Vector3(x, y, -1.0)).z < 0.0, label + ": corner ray at joint stop clears aircraft")


## Cross-check the companion against the builder or authoring landmark in three dimensions.
func _check_station(airplane: Dictionary, mount: Transform3D) -> void:
	var model: Node3D = airplane.root
	var shaft := PropellerBlur.relative(model, airplane.propeller)
	var reference: Vector3
	match airplane.visual_family:
		Mounts.BASIC_STIK, "stik-electric-6s":
			reference = shaft.origin
		"gp-extra-300s-60", "p51d-mustang-120":
			var spinner: Dictionary = ExtraGeometry.DATA.spinner if airplane.visual_family == "gp-extra-300s-60" else MustangGeometry.DATA.spinner
			var frame := model.find_child("thrust_frame", true, false) as Node3D
			reference = PropellerBlur.relative(model, frame) * Vector3(0.0, 0.0, spinner.tip_z - spinner.back_z)
		"f4u-corsair-250":
			# Shaft centre, foremost point of the spinning mesh (in model space).
			var rotor := model.find_child("propeller_rotor", true, false) as MeshInstance3D
			var box := PropellerBlur.relative(model, rotor) * rotor.mesh.get_aabb()
			reference = Vector3(shaft.origin.x, shaft.origin.y, box.position.z)
		"sebart-avanti-s-a200-p100rx":
			# The measured collision probe is presentation geometry data; it need not be a rendered node.
			for probe: Dictionary in airplane.data.collision_probes:
				if probe.id == "probe_nose_tip":
					reference = Vector3(probe.model_position[0], probe.model_position[1], probe.model_position[2])
					break
		"turbo-lumber-evolution", "moonrunner-x99", "skywalker-x8":
			var vertex: Array = airplane.data.landmarks.nose_spinner_tip.measured if airplane.visual_family == "turbo-lumber-evolution" else airplane.data.landmarks.nose_tip.model_m
			reference = Vector3(vertex[0], vertex[1], vertex[2])
	_check(mount.origin.distance_to(reference + Vector3.FORWARD * 0.040) < 0.001,
		str(airplane.aircraft_id) + ": virtual lens sits 40 mm forward of its structural landmark")


func _check_articulation(airplane: Dictionary, mount: Transform3D, id: String) -> void:
	var model: Node3D = airplane.root
	var builder: Script = airplane._model_builder
	for q: float in [0.0, 0.5, 1.0]:
		var degrees := lerpf(-15.0, 15.0, q)
		var rotations := HingePoses.hinge_rotations_from_surfaces({
			aileron_left = -degrees, aileron_right = degrees, elevator = degrees, rudder = -degrees})
		Airplane.apply_surfaces(airplane, rotations)
		Airplane.apply_flaps(airplane, 30.0 * q)
		Airplane.apply_gear(airplane, {left = q, right = q, nose = q, tail = q}, degrees * PI / 180.0)
		for group: String in ["folds", "mechanisms"]:
			var pose := {}
			for key: String in airplane.get(group, {}):
				pose[key] = q
			if group == "folds":
				Airplane.apply_folds(airplane, pose)
			else:
				Airplane.apply_mechanisms(airplane, pose)
		if not airplane.get("gear_retraction", {}).is_empty():
			Retraction.apply(airplane.gear_retraction, q)
		elif builder.has_method("set_gear"):
			builder.call("set_gear", airplane, q)
		(airplane.propeller as Node3D).rotation.z = 1.3 * q
		_check_clearance(model, mount.origin.z, "%s moving installation %.1f" % [id, q])
		_check((Mounts.front(airplane).mount as Transform3D).is_equal_approx(mount), id + ": mount stays bolted to structure")


## Find the foremost vertex in the upper 5 mm of the built fixed fin, in structural metres.
func _check_tail_geometry(model: Node3D, id: String, tail: Dictionary) -> void:
	var fins: Dictionary = TAIL_PARTS[id]
	var fin := model.find_child(fins.fin, true, false) as MeshInstance3D
	var hinge := model.find_child("rudder_hinge", true, false)
	_check(fin != null and hinge != null and not hinge.is_ancestor_of(fin), id + ": fixed fin is outside the rudder assembly")
	if fin == null:
		return
	var vertices: PackedVector3Array = PropellerBlur.relative(model, fin) * fin.mesh.get_faces()
	var top := -INF
	for vertex: Vector3 in vertices:
		top = maxf(top, vertex.y)
	var cap := Vector3(0, 0, INF)
	for vertex: Vector3 in vertices:
		if vertex.y >= top - 0.005 and vertex.z < cap.z:
			cap = vertex
	var mount: Transform3D = tail.mount
	var bracket := mount.origin - Vector3(0.0, cap.y, cap.z)
	_check(bracket.distance_to(Vector3(0.0, 0.026, -0.027)) < 0.002, id + ": lens is just above and ahead of the fixed cap")
	# At 21:9 both wings must still put useful airframe geometry in the forward image.
	for side: String in ["left", "right"]:
		var wing := model.find_child(fins.wing % side, true, false) as MeshInstance3D
		var in_picture := false
		if wing != null:
			var to_eye := mount.affine_inverse() * PropellerBlur.relative(model, wing)
			var horizontal_edge := tan(deg_to_rad(float(tail.hfov_deg) * 0.5))
			for vertex: Vector3 in wing.mesh.get_faces():
				var p := to_eye * vertex
				if absf(p.x) > 0.1 and absf(p.x) < -p.z * horizontal_edge and absf(p.y) < -p.z * horizontal_edge * 9.0 / 21.0:
					in_picture = true
					break
		_check(in_picture, id + ": tail lens frames the " + side + " wing")


## Sample the actual flight control binding from stop to stop. An eye bolted to the fin
## traces a circular arc in the rotating rudder's coordinates.
func _tail_rudder_path(airplane: Dictionary, tail: Dictionary) -> PackedVector3Array:
	var id: String = airplane.aircraft_id
	var model: Node3D = airplane.root
	var rudder := model.find_child("rudder", true, false) as MeshInstance3D
	var path := PackedVector3Array()
	var physical := AircraftData.load_file(str(Catalog.entry(id).data))
	_check(rudder != null and physical.ok, id + ": installed rudder and its flight throws resolve")
	if rudder == null or not physical.ok:
		return path
	var limit: float = physical.model.controls.throw_deg.rudder
	var steps := ceili(2.0 * limit / 5.0)
	var mount: Transform3D = tail.mount
	var surfaces := {aileron_left = 0.0, aileron_right = 0.0, elevator = 0.0, rudder = 0.0}
	for i in range(steps + 1):
		surfaces.rudder = lerpf(-limit, limit, float(i) / steps)
		Airplane.apply_surfaces(airplane, HingePoses.hinge_rotations_from_surfaces(surfaces))
		var rudder_pose := PropellerBlur.relative(model, rudder)
		_check(rudder_pose.basis.get_scale().is_equal_approx(Vector3.ONE), id + ": clearance uses metres")
		path.append(rudder_pose.affine_inverse() * mount.origin)
		_check((Mounts.tail(airplane).mount as Transform3D).is_equal_approx(mount), id + ": rudder input preserves the structural eye")
	surfaces.rudder = 0.0
	Airplane.apply_surfaces(airplane, HingePoses.hinge_rotations_from_surfaces(surfaces))
	_check(path[0].distance_to(path[-1]) > 0.003, id + ": both rudder stops moved relative to the fixed lens")
	return path


## Enclose each solid triangle in its local AABB. The near-plane corners fit inside the
## checked radius down to square aspect. Between samples (at most 5°), every point on the
## arc lies within 0.51 times the endpoint chord of its closer sample.
func _check_rudder_clear(model: Node3D, tail: Dictionary, path: PackedVector3Array, label: String) -> void:
	var mesh := model.find_child("rudder", true, false) as MeshInstance3D
	_check(mesh != null and path.size() >= 2, label + ": rudder sweep is available")
	if mesh == null or path.size() < 2:
		return
	var step := 0.0
	var sweep := AABB(path[0], Vector3.ZERO)
	for i in range(1, path.size()):
		sweep = sweep.expand(path[i])
		step = maxf(step, path[i].distance_to(path[i - 1]))
	var edge := tan(deg_to_rad(float(tail.hfov_deg) * 0.5))
	var radius := float(tail.near_m) * sqrt(1.0 + 2.0 * edge * edge) + 0.51 * step
	sweep = sweep.grow(radius + 0.00001)
	var faces := mesh.mesh.get_faces()
	_check(not faces.is_empty(), label + ": rudder has solid geometry")
	for i in range(0, faces.size(), 3):
		var lo := faces[i].min(faces[i + 1]).min(faces[i + 2])
		var hi := faces[i].max(faces[i + 1]).max(faces[i + 2])
		if not sweep.intersects(AABB(lo, hi - lo)):
			continue
		for eye: Vector3 in path:
			if eye.distance_squared_to(eye.clamp(lo, hi)) <= radius * radius:
				_check(false, label + ": moving rudder can reach the tail lens near plane")
				return


func _check_liveries(airplane: Dictionary, eye_z: float, tail: Dictionary, rudder_path: PackedVector3Array) -> void:
	var manifest: Dictionary = airplane.model_manifest
	for livery: Dictionary in manifest.get("liveries", []):
		if livery.path == manifest.asset.path:
			continue # The default installation was built above.
		var asset := load(str(livery.path)) as PackedScene
		_check(asset != null, str(livery.id) + ": stock livery loads")
		if asset != null:
			var model := asset.instantiate() as Node3D
			var label := "%s/%s" % [airplane.aircraft_id, livery.id]
			_check_clearance(model, eye_z, label)
			if not tail.is_empty():
				_check_tail_geometry(model, airplane.aircraft_id, tail)
				var base_rudder := (airplane.root as Node3D).find_child("rudder", true, false) as Node3D
				var painted_rudder := model.find_child("rudder", true, false) as Node3D
				var same_rest := base_rudder != null and painted_rudder != null and PropellerBlur.relative(
					airplane.root, base_rudder).is_equal_approx(PropellerBlur.relative(model, painted_rudder))
				_check(same_rest, label + ": livery shares the neutral rudder frame of the checked sweep")
				if same_rest:
					_check_rudder_clear(model, tail, rudder_path, label)
			model.free()


func _check_installation(id: String) -> void:
	var airplane := Airplane.build(id)
	if airplane.is_empty():
		_check(false, id + ": stock visual builds")
		return
	var model: Node3D = airplane.root
	var front := Mounts.front(airplane)
	if front.is_empty():
		_check(false, id + ": stock nose is installed")
		model.free()
		return
	var mount: Transform3D = front.mount
	_check(front.id == "front" and front.provenance == "derived", id + ": stable mount identity")
	_check(mount.basis == Basis.IDENTITY and is_equal_approx(front.hfov_deg, 90.0) and is_equal_approx(front.near_m, 0.03),
		id + ": level rectilinear optics")
	_check_station(airplane, mount)
	_check_clearance(model, mount.origin.z, id)
	_check_look(front, id)
	if id == Mounts.BASIC_STIK:
		for skin: Dictionary in Paint.choices(id):
			var painted := Paint.apply(model, id, str(skin.id))
			_check(painted.ok, "apply stock paint " + str(skin.id))
			_check_clearance(model, mount.origin.z, str(skin.id))
	if airplane.get("has_propeller", true):
		_check_swept_prop(airplane, mount.origin.z, id)
		if id in ["stik-glow-55ax-2t", "stik-glow-fs64v-4t", "stik-electric-6s"]:
			# The two glow models ship alternate APC 13x6 installations. Also exercise
			# diameter changes on the electric builder at the same size.
			_check(Airplane.apply_propeller_diameter(airplane, 0.3302), id + ": install 13-inch blades")
			_check_swept_prop(airplane, mount.origin.z, id + " 13-inch")
	else:
		_check(id == "sebart-avanti-s-a200-p100rx", id + ": rotorless Vantage Jet installation")
	var tail := Mounts.tail(airplane)
	var rudder_path := PackedVector3Array()
	_check(tail.is_empty() == (not TAIL_PARTS.has(id)), id + ": tail eligibility matches the catalog matrix")
	if not tail.is_empty():
		_check(tail.id == "tail" and tail.provenance == "derived" and tail.look_limits_deg == Vector2.ZERO, id + ": rigid tail optics")
		_check(is_equal_approx(tail.hfov_deg, 90.0) and is_equal_approx(tail.near_m, 0.012), id + ": tail projection")
		_check_tail_geometry(model, id, tail)
		rudder_path = _tail_rudder_path(airplane, tail)
		_check_rudder_clear(model, tail, rudder_path, id)
	_check_liveries(airplane, mount.origin.z, tail, rudder_path)
	_check_articulation(airplane, mount, id)
	var changed := airplane.duplicate()
	for key: String in ["aircraft_id", "visual_family", "model_manifest_sha256"]:
		changed[key] = "other"
		_check(Mounts.front(changed).is_empty() and Mounts.tail(changed).is_empty(), id + ": refuses unadmitted " + key)
		changed[key] = airplane[key]
	model.free()


func _run() -> void:
	var ids := Catalog.airplane_flyable_ids()
	_check(ids.size() == 11 and ids.has("moonrunner-x99") and not ids.has("skywalker-x8"), "11 distinct catalog airplane configurations")
	for id: String in ids:
		_check_installation(id)
	_check(Catalog.canonical_id("skywalker-x8") == "moonrunner-x99" and Catalog.visual_family("skywalker-x8") == "skywalker-x8",
		"legacy flight ID resolves to the X99 and still supports its separately admitted historical visual")
	_check_installation("skywalker-x8")
	_check(Mounts.front({}).is_empty() and Mounts.tail({}).is_empty(), "unbound visual has no view")
	print("Stock FPV nose mount: %d failed" % failures)
	quit(1 if failures else 0)
