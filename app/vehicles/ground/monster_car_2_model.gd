## Render boundary for the supplied Monster Car 2 Blender rig and GLB.
## Suspension/linkages are sampled from the authored rig bake; physics state is read-only.
extends RefCounted

const Frames = preload("res://render/frames.gd")
const VehiclePaint = preload("res://render/vehicle_paint.gd")
const SCENE := "res://assets/vehicles/monster-car-2/monster_truck_nitro_1.glb"
const TRIM_SCENE := "res://assets/vehicles/monster-car-2/nitro_trim.glb"
const SUSPENSION_SCENE := "res://assets/vehicles/monster-car-2/nitro_suspension.glb"
const RIG_MANIFEST := "res://assets/vehicles/monster-car-2/visual_rig.json"
const RIG_BINARY := "res://assets/vehicles/monster-car-2/visual_rig.bin"
const VEHICLE_DATA := "res://data/vehicles/ground/monster_car_2.json"
const DATUM_HEIGHT_M := 0.087
const ART_BASIS := Basis(Vector3.UP, PI / 2.0)
const CORNERS := ["FL", "FR", "RL", "RR"]
const AXLE_SUFFIXES := ["Del_Izq", "Del_Der", "Tras_Izq", "Tras_Der"]
const STATE_TRAVEL_START := 13
const STATE_WHEEL_ANGLE_START := 25
# Tooth counts from the owner's Blender Control_Avance driver (RATIO_DIF).
const FINAL_DRIVE := 43.0 / 13.0
const STEER_STATE_INDEX := 29
const ENGINE_PHASE_KEY := "engine_phase_rad"
const TRAVEL_INPUT_NAMES := ["h_FL", "h_FR", "h_RL", "h_RR"]


class TrackSampler extends RefCounted:
	var samples := PackedFloat32Array()
	var correction := Transform3D.IDENTITY
	var values := PackedFloat32Array()
	var pose := Transform3D.IDENTITY


## Tracks with the same axes and grid use the same corners and interpolation weights.
class TrackGrid extends RefCounted:
	var axis_names := PackedStringArray()
	var low_values := PackedFloat64Array()
	var steps := PackedFloat64Array()
	var counts := PackedInt32Array()
	var low_indices := PackedInt32Array()
	var high_indices := PackedInt32Array()
	var fractions := PackedFloat64Array()
	var offsets := PackedInt32Array()
	var weights := PackedFloat64Array()
	var samplers: Array[TrackSampler] = []


## `skin` is a stock paint id from data/vehicle_paints.json ("" or unknown = the delivered livery).
static func build(skin := "") -> Dictionary:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		return {"ok": false, "error": "Monster Car 2 GLB resource is unavailable"}
	var manifest_file := FileAccess.open(RIG_MANIFEST, FileAccess.READ)
	if manifest_file == null:
		return {"ok": false, "error": "Monster Car 2 authored visual manifest is unavailable"}
	var manifest_value: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if typeof(manifest_value) != TYPE_DICTIONARY or manifest_value.get("schema", "") != "openrc-monster-car-2-visual-rig-v1":
		return {"ok": false, "error": "Monster Car 2 visual manifest has an unsupported schema"}
	var manifest: Dictionary = manifest_value
	var binary_file := FileAccess.open(RIG_BINARY, FileAccess.READ)
	if binary_file == null:
		return {"ok": false, "error": "Monster Car 2 authored visual bake is unavailable"}
	var rig_bytes := binary_file.get_buffer(binary_file.get_length())
	binary_file.close()
	if rig_bytes.is_empty():
		return {"ok": false, "error": "Monster Car 2 authored visual bake is empty"}
	var bundle_error := _validate_bundle(manifest, rig_bytes)
	if not bundle_error.is_empty():
		return {"ok": false, "error": bundle_error}

	var imported := packed.instantiate() as Node3D
	if imported == null:
		return {"ok": false, "error": "Monster Car 2 GLB did not instantiate as Node3D"}
	var imported_nodes := {}
	var mesh_nodes := {}
	var error := _collect(imported, imported_nodes, mesh_nodes)
	if not error.is_empty():
		imported.free()
		return {"ok": false, "error": error}
	for player in _find_animation_players(imported):
		player.stop()
		player.active = false

	var nodes := {}
	var binding_error := _bind_aliases(imported_nodes, nodes)
	if not binding_error.is_empty():
		imported.free()
		return {"ok": false, "error": binding_error}
	var bindings: Dictionary = manifest.get("bindings", {})
	var body_nodes: Array[MeshInstance3D] = []
	for name: String in bindings.get("body_nodes", []):
		var body_node: Variant = mesh_nodes.get(name)
		if not body_node is MeshInstance3D:
			imported.free()
			return {"ok": false, "error": "Missing authored body mesh binding: " + name}
		body_nodes.append(body_node as MeshInstance3D)
	var headlight_nodes := _mesh_bindings(bindings.get("headlight_nodes", []), mesh_nodes)
	var brake_light_nodes := _mesh_bindings(bindings.get("brake_light_nodes", []), mesh_nodes)
	if headlight_nodes.is_empty() or brake_light_nodes.is_empty():
		imported.free()
		return {"ok": false, "error": "Monster Car 2 authored lamp bindings are incomplete"}
	var track_nodes: Dictionary = manifest.get("tracks", {})
	for name: String in track_nodes:
		if name.begins_with("@wheel_"):
			continue
		if not mesh_nodes.has(name):
			imported.free()
			return {"ok": false, "error": "Missing authored transform track node: " + name}
		if mesh_nodes[name].get_parent() != imported:
			imported.free()
			return {"ok": false, "error": "Monster Car 2 GLB is no longer flattened at: " + name}
	for corner in CORNERS:
		var wheel_group: Dictionary = bindings.get("wheel_groups", {}).get(corner, {})
		if not track_nodes.has(str(wheel_group.get("pivot_track", ""))):
			imported.free()
			return {"ok": false, "error": "Missing authored wheel pivot track for " + corner}
		for name: String in wheel_group.get("mesh_nodes", []):
			if not mesh_nodes.has(name):
				imported.free()
				return {"ok": false, "error": "Missing authored wheel assembly mesh: " + name}
	var engine_nodes: Array[MeshInstance3D] = _mesh_bindings(bindings.get("engine_nodes", []), mesh_nodes)
	if engine_nodes.is_empty() or not _matrix_is_valid(bindings.get("engine_pivot_gltf", [])):
		imported.free()
		return {"ok": false, "error": "Monster Car 2 authored engine rotation bindings are incomplete"}

	var root := Node3D.new()
	root.name = "MonsterCar2Visual"
	var art := Node3D.new()
	art.name = "AuthoredCoordinates"
	art.transform = Transform3D(ART_BASIS, Vector3(0.0, -DATUM_HEIGHT_M, 0.0))
	root.add_child(art)
	art.add_child(imported)
	var base_transforms := {}
	for name: String in mesh_nodes:
		base_transforms[name] = (mesh_nodes[name] as MeshInstance3D).transform
	var center_drives := []
	for axle in ["Del", "Tras"]:
		var shaft := "Cardan_Central_" + str(axle)
		var parts := [shaft, "Cardan_Copas_" + str(axle)]
		if axle == "Del":
			parts.append("Freno_Disco")
		for part in parts:
			if not mesh_nodes.has(part) or track_nodes.has(part):
				root.free()
				return {"ok": false, "error": "Missing or conflicting center drive binding: " + part}
		var pivot: Transform3D = base_transforms[shaft]
		var group := []
		for part in parts:
			group.append({"mesh": mesh_nodes[part], "offset": pivot.affine_inverse() * base_transforms[part]})
		center_drives.append({"pivot": pivot, "parts": group})
	var samplers := {}
	var grids := {}
	var animated := {}
	for name: String in track_nodes:
		if name.begins_with("@wheel_"):
			continue
		animated[name] = _compile_track(track_nodes[name], rig_bytes, samplers, grids)
	# A spinning part consumes the sampled pose directly. Writing that pose to the
	# mesh first would invalidate the same transform twice in a single frame.
	var spinning := {}
	var draw_wheel_groups: Array[Dictionary] = []
	var wheel_groups: Dictionary = bindings.get("wheel_groups", {})
	for index in CORNERS.size():
		var corner: String = CORNERS[index]
		var group: Dictionary = wheel_groups.get(corner, {})
		var pivot_track := str(group.get("pivot_track", ""))
		var suffix: String = AXLE_SUFFIXES[index]
		var dogbone := "Palier_" + suffix
		var cup := "Diferencial_Salida_" + suffix
		if not animated.has(dogbone) or not mesh_nodes.has(cup):
			root.free()
			return {"ok": false, "error": "Missing nitro driveshaft binding: " + suffix}
		spinning[dogbone] = true
		var draw_meshes: Array[Dictionary] = []
		for name_value in group.get("mesh_nodes", []):
			var name := str(name_value)
			spinning[name] = true
			draw_meshes.append({
				"mesh": mesh_nodes[name] as MeshInstance3D,
				"sampler": animated.get(name),
				"base": base_transforms[name],
			})
		draw_wheel_groups.append({
			"shaft": mesh_nodes[dogbone],
			"shaft_track": animated[dogbone],
			"cup": mesh_nodes[cup],
			"cup_rest": base_transforms[cup],
			"sampler": _compile_track(track_nodes[pivot_track], rig_bytes, samplers, grids),
			"spin_sign": float(group.get("spin_sign", 1.0)),
			"meshes": draw_meshes,
		})
	var draw_engine_nodes: Array[Dictionary] = []
	for engine_mesh: MeshInstance3D in engine_nodes:
		var name := str(engine_mesh.name)
		spinning[name] = true
		draw_engine_nodes.append({
			"mesh": engine_mesh,
			"sampler": animated.get(name),
			"base": base_transforms[name],
			"bell": name == "Campana_Embrague",
		})
	var springs := _install_suspension(mesh_nodes, animated, draw_wheel_groups)
	if springs.size() != CORNERS.size():
		root.free()
		return {"ok": false, "error": "Missing Monster Car 2 damper or pushrod binding"}
	var draw_tracks: Array[Dictionary] = []
	for name: String in animated:
		if not spinning.has(name) and not springs.has(name):
			draw_tracks.append({"mesh": mesh_nodes[name], "sampler": animated[name]})
	var engine_pivot := _transform_from_floats(PackedFloat32Array(bindings.engine_pivot_gltf))
	var headlight_positions: Array[Vector3] = []
	for raw_position: Array in bindings.get("headlight_positions", []):
		if raw_position.size() != 3:
			root.free()
			return {"ok": false, "error": "Monster Car 2 headlight position metadata is malformed"}
		headlight_positions.append(Vector3(float(raw_position[0]), float(raw_position[1]), float(raw_position[2])))
	if headlight_positions.size() != 2:
		root.free()
		return {"ok": false, "error": "Monster Car 2 needs two authored headlight positions"}
	var exhaust_position_values: Array = bindings.get("exhaust_position", [])
	var exhaust_direction_values: Array = bindings.get("exhaust_direction", [])
	if exhaust_position_values.size() != 3 or exhaust_direction_values.size() != 3:
		root.free()
		return {"ok": false, "error": "Monster Car 2 exhaust position metadata is malformed"}
	var cg_source := _source_cg_offsets()
	var shell_path := VehiclePaint.body_scene("monster-car-2", skin)
	if shell_path.is_empty():
		# The fittings share the shell datum and grime, but stay rigid like the authored
		# lamps and glass. Keep them off the neon-controlled paint surfaces.
		var trim_scene := load(TRIM_SCENE) as PackedScene
		if trim_scene == null:
			root.free()
			return {"ok": false, "error": "Monster Car 2 trim resource is unavailable"}
		var trim := trim_scene.instantiate()
		nodes.Body.add_child(trim)
		var fittings := trim.get_node_or_null("NitroTrim") as MeshInstance3D
		if fittings == null or fittings.mesh == null:
			root.free()
			return {"ok": false, "error": "Missing Monster Car 2 trim mesh"}
		body_nodes.append(fittings)
	elif not _replace_body(shell_path, body_nodes, mesh_nodes):
		root.free()
		return {"ok": false, "error": "Incomplete Monster Car 2 replacement shell"}
	# Paint before the lights, damage and grime layers copy the body materials.
	var paint: Dictionary = VehiclePaint.apply(root, "monster-car-2", skin)
	if not paint.ok:
		root.free()
		return {"ok": false, "error": paint.error}
	var visual := {
		"ok": true,
		"skin": str(paint.get("skin", "")),
		"error": "",
		"root": root,
		"nodes": nodes,
		"travel_outside_art": false,
		"body_nodes": body_nodes,
		"headlight_nodes": headlight_nodes,
		"brake_light_nodes": brake_light_nodes,
		"headlight_positions": headlight_positions,
		"exhaust_position": Vector3(float(exhaust_position_values[0]), float(exhaust_position_values[1]), float(exhaust_position_values[2])),
		"exhaust_direction": Vector3(float(exhaust_direction_values[0]), float(exhaust_direction_values[1]), float(exhaust_direction_values[2])).normalized(),
		"damage_basis": ART_BASIS,
		"_default_cg_right": cg_source.x,
		"_default_cg_forward": cg_source.y,
		ENGINE_PHASE_KEY: 0.0,
		"_manifest": manifest,
		"_mesh_nodes": mesh_nodes,
		"_imported": imported,
		"_base_transforms": base_transforms,
		"_animated_names": track_nodes,
		"_engine_pivot": engine_pivot,
		"_engine_pivot_inverse": engine_pivot.affine_inverse(),
		"_draw_tracks": draw_tracks,
		"_springs": springs.values(),
		"_draw_samplers": samplers.values(),
		"_draw_grids": grids.values(),
		"_draw_wheel_groups": draw_wheel_groups,
		"_center_drives": center_drives,
		"_draw_engine_nodes": draw_engine_nodes,
		"_draw_inputs": {"h_FL": 0.0, "h_FR": 0.0, "h_RL": 0.0, "h_RR": 0.0, "steer": 0.0},
	}
	return visual


## Only the untracked body meshes are interchangeable. Keep the delivered
## pivots and lamp names, and remove unused fittings from the visibility list.
static func _replace_body(path: String, body: Array[MeshInstance3D], meshes: Dictionary) -> bool:
	var scene := load(path) as PackedScene
	if scene == null: return false
	var shell := scene.instantiate()
	var fitted: Array[MeshInstance3D] = []
	for part in shell.get_children():
		var target: MeshInstance3D = meshes.get(str(part.name))
		if not part is MeshInstance3D or part.mesh == null or target not in body:
			shell.free()
			return false
		target.mesh = part.mesh
		target.transform = meshes.Carroceria_Casco.transform
		fitted.append(target)
	shell.free()
	for group: Array in preload("res://vehicles/ground/monster_car_2_lights.gd").GROUPS.values():
		for required: String in group:
			if meshes.get(required) not in fitted: return false
	for old in body:
		if old not in fitted:
			meshes.erase(str(old.name))
			old.free()
	body.assign(fitted)
	return true


## Share the imported meshes across the corners. The spring nodes keep
## their authored names for the stock paint rules and their independent weights.
static func _install_suspension(nodes: Dictionary, animated: Dictionary, groups: Array[Dictionary]) -> Dictionary:
	var packed := load(SUSPENSION_SCENE) as PackedScene
	if packed == null:
		return {}
	var kit := packed.instantiate()
	var meshes := {}
	for child in kit.get_children():
		if child is MeshInstance3D and child.mesh != null:
			meshes[str(child.name)] = child.mesh
	kit.free()
	var boot_mesh: Mesh = meshes.get("DriveBoot")
	if boot_mesh == null or boot_mesh.get_blend_shape_count() != 1 or boot_mesh.get_blend_shape_name(0) != &"Bend":
		return {}
	var springs := {}
	for i in AXLE_SUFFIXES.size():
		var corner: String = AXLE_SUFFIXES[i]
		var prefix := "Amort_" + corner
		var name := prefix + "_Resorte"
		var coil: Mesh = meshes.get("FrontCoil" if corner.begins_with("Del") else "RearCoil")
		if not animated.has(name) or coil == null or coil.get_blend_shape_count() != 2 \
				or coil.get_blend_shape_name(0) != &"Bump" or coil.get_blend_shape_name(1) != &"Droop":
			return {}
		var spring := nodes[name] as MeshInstance3D
		spring.mesh = coil
		springs[name] = {"mesh": spring, "sampler": animated[name]}
		# Replace geometry only. The original wheel group still owns the
		# twelve fasteners, their dark sockets, paint bindings and axle roll.
		var ring_parts := {"ClampRing": "Rin_Beadlock_" + corner,
			"ClampHeads": "Herraje_Rueda_" + corner + "_acero",
			"ClampSockets": "Herraje_Rueda_" + corner + "_hueco"}
		for part: String in ring_parts:
			if not meshes.has(part) or not nodes.has(ring_parts[part]):
				return {}
			nodes[ring_parts[part]].mesh = meshes[part]
		var mounts := {"Preload": prefix + "_Cuerpo_Malla", "Retainer": prefix + "_Copa",
			"Pushrod": "Varilla_Empuje_" + corner, "WheelFace": "Rin_" + corner,
			"DriveBoot": "Diferencial_Salida_" + corner}
		if corner.begins_with("Del"):
			mounts["TieSleeve"] = "Bieleta_Direccion_" + corner.get_slice("_", 1)
		for part: String in mounts:
			if not meshes.has(part) or not nodes.has(mounts[part]):
				return {}
			if part != "DriveBoot" and not animated.has(mounts[part]):
				return {}
			var fitting := MeshInstance3D.new()
			fitting.name = part
			fitting.mesh = meshes[part]
			nodes[mounts[part]].add_child(fitting)
			if part == "DriveBoot":
				groups[i].boot = fitting
	return springs


static func _bind_aliases(imported_nodes: Dictionary, aliases: Dictionary) -> String:
	var required := {
		"Body": "Carroceria_Casco",
		"Bumper_F": "Parachoques_Del.001",
		"Bumper_R": "Parachoques_Tras.001",
		"FL_WheelMesh": "Llanta_Del_Izq",
		"FR_WheelMesh": "Llanta_Del_Der",
		"RL_WheelMesh": "Llanta_Tras_Izq",
		"RR_WheelMesh": "Llanta_Tras_Der",
	}
	for alias: String in required:
		var source_name: String = required[alias]
		var node: Variant = imported_nodes.get(source_name)
		if not node is MeshInstance3D:
			return "Missing Monster Car 2 binding %s (%s)" % [alias, source_name]
		aliases[alias] = node
	return ""


static func _collect(node: Node, nodes: Dictionary, meshes: Dictionary) -> String:
	if node is CollisionObject3D or node is CollisionShape3D:
		return "Monster Car 2 render asset must not own simulation: " + str(node.name)
	var imported_name := str(node.name)
	var source_name := _restore_blender_suffix(imported_name)
	if node is Node3D and not nodes.has(imported_name):
		nodes[imported_name] = node
		if not source_name.is_empty():
			nodes[source_name] = node
	if node is MeshInstance3D:
		if meshes.has(imported_name):
			return "Duplicate Monster Car 2 mesh binding: " + imported_name
		meshes[imported_name] = node
		if not source_name.is_empty():
			meshes[source_name] = node
	for child in node.get_children():
		var error := _collect(child, nodes, meshes)
		if not error.is_empty():
			return error
	return ""


static func _restore_blender_suffix(imported_name: String) -> String:
	var separator := imported_name.rfind("_")
	if separator <= 0:
		return ""
	var suffix := imported_name.substr(separator + 1)
	if suffix.length() != 3 or not suffix.is_valid_int():
		return ""
	return imported_name.substr(0, separator) + "." + suffix


static func _find_animation_players(node: Node) -> Array[AnimationPlayer]:
	var result: Array[AnimationPlayer] = []
	if node is AnimationPlayer:
		result.append(node as AnimationPlayer)
	for child in node.get_children():
		result.append_array(_find_animation_players(child))
	return result


static func _mesh_bindings(names: Array, mesh_nodes: Dictionary) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for name: String in names:
		var value: Variant = mesh_nodes.get(name)
		if value is MeshInstance3D:
			result.append(value as MeshInstance3D)
	return result


static func _source_cg_offsets() -> Vector2:
	var file := FileAccess.open(VEHICLE_DATA, FileAccess.READ)
	if file == null:
		return Vector2.ZERO
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("parameters"):
		return Vector2.ZERO
	var parameters: Dictionary = parsed.parameters
	var right: Dictionary = parameters.get("cg_right_from_datum_m", {})
	var forward: Dictionary = parameters.get("cg_forward_from_datum_m", {})
	return Vector2(float(right.get("value", 0.0)), float(forward.get("value", 0.0)))


static func _validate_bundle(manifest: Dictionary, bytes: PackedByteArray) -> String:
	var expected_hash := str(manifest.get("binary_sha256", "")).to_lower()
	if expected_hash.is_empty() or _sha256(bytes) != expected_hash:
		return "Monster Car 2 visual bake SHA-256 does not match its manifest"
	# In source builds, verify the supplied file bytes directly. Exported PCKs
	# remap this path to Godot's imported scene resource, which is not the GLB.
	var raw_glb_path := ProjectSettings.globalize_path(SCENE)
	if FileAccess.file_exists(raw_glb_path):
		var glb_bytes := FileAccess.get_file_as_bytes(raw_glb_path)
		if glb_bytes.is_empty() or _sha256(glb_bytes) != str(manifest.get("source_glb_sha256", "")).to_lower():
			return "Monster Car 2 GLB SHA-256 does not match its visual manifest"
	var tracks: Dictionary = manifest.get("tracks", {})
	if tracks.is_empty():
		return "Monster Car 2 visual manifest has no authored transform tracks"
	for name: String in tracks:
		var track: Dictionary = tracks[name]
		var axes: Array = track.get("axes", [])
		var ranges: Array = track.get("ranges", [])
		if axes.size() != ranges.size() or axes.size() > 4 or not _matrix_is_valid(track.get("correction", [])):
			return "Malformed Monster Car 2 transform track: " + name
		var sample_count := 1
		for axis_index in ranges.size():
			var axis_name := str(axes[axis_index])
			if axis_name not in ["h_FL", "h_FR", "h_RL", "h_RR", "steer"]:
				return "Unknown Monster Car 2 track input in: " + name
			var range_values: Array = ranges[axis_index]
			if range_values.size() != 4:
				return "Malformed Monster Car 2 track range in: " + name
			var low := float(range_values[0])
			var high := float(range_values[1])
			var step := float(range_values[2])
			var count := int(range_values[3])
			if not is_finite(low) or not is_finite(high) or not is_finite(step) or count < 1 or high < low:
				return "Invalid Monster Car 2 track range in: " + name
			if count > 1 and step <= 0.0:
				return "Invalid Monster Car 2 track step in: " + name
			sample_count *= count
		var float_count := int(track.get("float_count", -1))
		var offset := int(track.get("offset", -1))
		if float_count != sample_count * 12 or offset < 0 or offset + float_count * 4 > bytes.size():
			return "Monster Car 2 track bounds/count mismatch: " + name
		for value_index in float_count:
			if not is_finite(bytes.decode_float(offset + value_index * 4)):
				return "Non-finite Monster Car 2 transform sample: " + name
	var steer_map: Array = manifest.get("steer_inverse_map", [])
	if steer_map.size() < 2:
		return "Monster Car 2 visual manifest has no steering transfer table"
	var previous_angle := -INF
	var previous_control := -INF
	for row: Dictionary in steer_map:
		var angle := float(row.get("wheel_angle_rad", NAN))
		var control := float(row.get("control_rad", NAN))
		if not is_finite(angle) or not is_finite(control) or angle <= previous_angle or control <= previous_control:
			return "Monster Car 2 steering transfer table is invalid"
		previous_angle = angle
		previous_control = control
	return ""


static func _sha256(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256) != OK or hashing.update(bytes) != OK:
		return ""
	return hashing.finish().hex_encode()


## Render-only poses. The received state is never mutated; physics may stop outside the art table.
static func draw(visual: Dictionary, state: PackedFloat64Array, cg_height_m: float) -> bool:
	if state.size() < 31 or not bool(visual.get("ok", false)) or not is_finite(cg_height_m):
		return false
	for value in state:
		if not is_finite(value):
			return false
	var root: Node3D = visual.get("root") as Node3D
	if root == null:
		return false
	var rotation := Frames.quat_to_render(state.slice(6, 10))
	var position := Frames.ned_to_render([state[0], state[1], state[2]])
	var default_right := float(visual.get("_default_cg_right", 0.0))
	var default_forward := float(visual.get("_default_cg_forward", 0.0))
	var default_cg_offset := Vector3(default_right, cg_height_m, -default_forward)
	var cg_offset: Variant = visual.get("cg_offset", default_cg_offset)
	if not cg_offset is Vector3 or not is_finite(cg_offset.x) or not is_finite(cg_offset.y) or not is_finite(cg_offset.z):
		return false
	root.transform = Frames.root_transform(rotation, position, cg_offset as Vector3)

	var inputs: Dictionary = visual.get("_draw_inputs", {})
	if inputs.is_empty():
		return false
	var outside := false
	for corner_index in CORNERS.size():
		var authored_travel := clampf(state[STATE_TRAVEL_START + corner_index], -0.044, 0.036)
		inputs[TRAVEL_INPUT_NAMES[corner_index]] = authored_travel
		outside = outside or absf(authored_travel - state[STATE_TRAVEL_START + corner_index]) > 0.000001
	var manifest: Dictionary = visual.get("_manifest", {})
	var steer_map: Array = manifest.get("steer_inverse_map", [])
	var requested_source_wheel_angle := -state[STEER_STATE_INDEX]
	var authored_steer := _inverse_steer_map(steer_map, requested_source_wheel_angle)
	inputs["steer"] = authored_steer
	var source_angle_limit := clampf(requested_source_wheel_angle,
		float(steer_map[0].wheel_angle_rad), float(steer_map[steer_map.size() - 1].wheel_angle_rad))
	outside = outside or absf(source_angle_limit - requested_source_wheel_angle) > 0.000001
	visual.travel_outside_art = outside

	for grid: TrackGrid in visual._draw_grids:
		if not _sample_grid(grid, inputs):
			return false
	for track_item: Dictionary in visual._draw_tracks:
		var mesh: MeshInstance3D = track_item.mesh
		var sampler: TrackSampler = track_item.sampler
		mesh.transform = sampler.pose

	# The bake stretches Blender +Y (glTF -Z). Apply that travel to coil
	# spacing alone. The two Blender shapes span 60% to 140% of seat distance.
	for item: Dictionary in visual._springs:
		var spring: MeshInstance3D = item.mesh
		var pose: Transform3D = item.sampler.pose
		var extension := (pose.basis.z.length() - 1.0) / 0.4
		spring.transform = pose.orthonormalized()
		spring.set_blend_shape_value(0, clampf(-extension, 0.0, 1.0))
		spring.set_blend_shape_value(1, clampf(extension, 0.0, 1.0))

	var draw_wheel_groups: Array = visual.get("_draw_wheel_groups", [])
	for corner_index in CORNERS.size():
		var group: Dictionary = draw_wheel_groups[corner_index]
		var sampler: TrackSampler = group.sampler
		var pivot := sampler.pose
		var spin_sign := float(group.spin_sign)
		var angle := spin_sign * fmod(state[STATE_WHEEL_ANGLE_START + corner_index], TAU)
		# Control_Avance uses Blender local +Y (glTF -Z) on all three
		# components. Keep the baked plunge and pin alignment at zero roll.
		var roll := Transform3D(Basis(Vector3.FORWARD, angle), Vector3.ZERO)
		var shaft_track: TrackSampler = group.shaft_track
		group.shaft.transform = shaft_track.pose * roll
		group.cup.transform = group.cup_rest * roll
		# The boot's wide cuff stays on the cup. Aim its bend plane at the
		# shaft in cup coordinates, then flex the ribs around the ball centre.
		var boot: MeshInstance3D = group.boot
		var cup: MeshInstance3D = group.cup
		var axis := cup.basis.transposed() * -shaft_track.pose.basis.z
		boot.basis = Basis(Vector3.BACK, atan2(axis.y, axis.x))
		boot.set_blend_shape_value(0, minf(1.0, axis.angle_to(Vector3.FORWARD) / deg_to_rad(24.0)))
		var wheel_spin := pivot * roll * pivot.affine_inverse()
		for mesh_item: Dictionary in group.meshes:
			var wheel_mesh := mesh_item.mesh as MeshInstance3D
			var base: Transform3D = mesh_item.sampler.pose if mesh_item.sampler != null else mesh_item.base
			wheel_mesh.transform = wheel_spin * base

	# Both output shafts share the gearbox. Use the same four-wheel mean as
	# the clutch, including under cross-axle slip. Preserve whole wheel turns
	# through the non-integer reduction. The imported shafts point opposite ways.
	var mean_angle := 0.0
	for corner_index in 4:
		mean_angle += state[STATE_WHEEL_ANGLE_START + corner_index] * 0.25
	var phase := fmod(mean_angle, 13.0 * TAU) * FINAL_DRIVE
	for axle in 2:
		var drive: Dictionary = visual._center_drives[axle]
		var roll := Basis(Vector3.FORWARD, phase if axle == 0 else -phase)
		var pose: Transform3D = drive.pivot * Transform3D(roll, Vector3.ZERO)
		for part: Dictionary in drive.parts:
			part.mesh.transform = pose * part.offset

	var engine_phase := float(visual.get(ENGINE_PHASE_KEY, 0.0))
	if not is_finite(engine_phase):
		return false
	var engine_pivot: Transform3D = visual.get("_engine_pivot", Transform3D.IDENTITY)
	var engine_pivot_inverse: Transform3D = visual["_engine_pivot_inverse"]
	var engine_spin := engine_pivot * Transform3D(Basis(Vector3.FORWARD, engine_phase), Vector3.ZERO) * engine_pivot_inverse
	# The authored bell shares the crank pivot but belongs to the transmission
	# output. At idle it stays still while the flywheel rotates inside it.
	var bell_phase := mean_angle * float(visual.get("gear_ratio", 0.0))
	var bell_spin := engine_pivot * Transform3D(Basis(Vector3.FORWARD, fposmod(bell_phase, TAU)), Vector3.ZERO) * engine_pivot_inverse
	for engine_item: Dictionary in visual.get("_draw_engine_nodes", []):
		var engine_mesh := engine_item.mesh as MeshInstance3D
		var base: Transform3D = engine_item.sampler.pose if engine_item.sampler != null else engine_item.base
		engine_mesh.transform = (bell_spin if engine_item.bell else engine_spin) * base
	return true


static func _compile_track(track: Dictionary, bytes: PackedByteArray, samplers: Dictionary, grids: Dictionary = {}) -> TrackSampler:
	# Flattened meshes often follow exactly the same baked transform as their wheel or linkage.
	# Compare complete sample bytes and sampling metadata once while binding the imported model.
	var offset := int(track.offset)
	var samples := bytes.slice(offset, offset + int(track.float_count) * 4)
	var axes: Array = track.get("axes", [])
	var ranges: Array = track.get("ranges", [])
	var key := [var_to_bytes([axes, ranges, track.correction]), samples]
	var existing: TrackSampler = samplers.get(key)
	if existing != null:
		return existing
	var sampler := TrackSampler.new()
	samplers[key] = sampler
	sampler.samples = samples.to_float32_array()
	sampler.correction = _transform_from_floats(PackedFloat32Array(track.correction))
	sampler.values.resize(12)
	var grid_key := var_to_bytes([axes, ranges])
	var grid: TrackGrid = grids.get(grid_key)
	if grid == null:
		grid = _compile_grid(axes, ranges)
		grids[grid_key] = grid
	grid.samplers.append(sampler)
	return sampler


static func _compile_grid(axes: Array, ranges: Array) -> TrackGrid:
	var grid := TrackGrid.new()
	grid.offsets.resize(1 << axes.size())
	grid.weights.resize(1 << axes.size())
	grid.axis_names.resize(axes.size())
	grid.low_values.resize(axes.size())
	grid.steps.resize(axes.size())
	grid.counts.resize(axes.size())
	grid.low_indices.resize(axes.size())
	grid.high_indices.resize(axes.size())
	grid.fractions.resize(axes.size())
	for axis_index in axes.size():
		var range_values: Array = ranges[axis_index]
		grid.axis_names[axis_index] = str(axes[axis_index])
		grid.low_values[axis_index] = float(range_values[0])
		grid.steps[axis_index] = float(range_values[2])
		grid.counts[axis_index] = int(range_values[3])
	return grid


static func _sample_grid(grid: TrackGrid, inputs: Dictionary) -> bool:
	var axis_count := grid.axis_names.size()
	var used := 0
	for axis_index in axis_count:
		var count := grid.counts[axis_index]
		if count < 1:
			return false
		if count == 1:
			grid.low_indices[axis_index] = 0
			grid.high_indices[axis_index] = 0
			grid.fractions[axis_index] = 0.0
			continue
		var value := float(inputs.get(grid.axis_names[axis_index], 0.0))
		var grid_position := clampf(
			(value - grid.low_values[axis_index]) / grid.steps[axis_index],
			0.0,
			float(count - 1),
		)
		var lower := int(floor(grid_position))
		var upper := mini(lower + 1, count - 1)
		grid.low_indices[axis_index] = lower
		grid.high_indices[axis_index] = upper
		grid.fractions[axis_index] = grid_position - float(lower)
	for mask in (1 << axis_count):
		var weight := 1.0
		var flat_index := 0
		for axis_index in axis_count:
			var choose_upper := (mask & (1 << axis_index)) != 0
			var sample_index := grid.high_indices[axis_index] if choose_upper else grid.low_indices[axis_index]
			weight *= grid.fractions[axis_index] if choose_upper else 1.0 - grid.fractions[axis_index]
			flat_index = flat_index * grid.counts[axis_index] + sample_index
		if weight <= 0.0:
			continue
		grid.offsets[used] = flat_index * 12
		grid.weights[used] = weight
		used += 1
	for sampler in grid.samplers:
		var values := sampler.values
		var samples := sampler.samples
		values.fill(0.0)
		for index in used:
			var offset := grid.offsets[index]
			if offset < 0 or offset + 12 > samples.size():
				return false
			var weight := grid.weights[index]
			for component in 12:
				values[component] += samples[offset + component] * weight
		sampler.pose = sampler.correction * _transform_from_floats(values)
	return true


static func _inverse_steer_map(steer_map: Array, wheel_angle_rad: float) -> float:
	if steer_map.size() < 2:
		return 0.0
	if wheel_angle_rad <= float(steer_map[0].wheel_angle_rad):
		return float(steer_map[0].control_rad)
	if wheel_angle_rad >= float(steer_map[steer_map.size() - 1].wheel_angle_rad):
		return float(steer_map[steer_map.size() - 1].control_rad)
	for index in range(steer_map.size() - 1):
		var lower: Dictionary = steer_map[index]
		var upper: Dictionary = steer_map[index + 1]
		if wheel_angle_rad <= float(upper.wheel_angle_rad):
			var fraction := (wheel_angle_rad - float(lower.wheel_angle_rad)) / (float(upper.wheel_angle_rad) - float(lower.wheel_angle_rad))
			return lerpf(float(lower.control_rad), float(upper.control_rad), fraction)
	return 0.0


static func _matrix_is_valid(values: Variant) -> bool:
	if typeof(values) != TYPE_ARRAY or values.size() != 12:
		return false
	for value in values:
		if not is_finite(float(value)):
			return false
	return true


static func _transform_from_floats(values: PackedFloat32Array) -> Transform3D:
	var basis := Basis(
		Vector3(float(values[0]), float(values[1]), float(values[2])),
		Vector3(float(values[3]), float(values[4]), float(values[5])),
		Vector3(float(values[6]), float(values[7]), float(values[8])),
	)
	return Transform3D(basis, Vector3(float(values[9]), float(values[10]), float(values[11])))
