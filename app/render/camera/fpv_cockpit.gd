## Revision-bound, camera-local cockpit installations. The airframe stays in its structural frame.
extends RefCounted

const Mounts := preload("res://render/camera/fpv_stock_mounts.gd")
const Fittings := preload("res://aircraft/cockpit_fittings.gd")
const TimberCabin := preload("res://aircraft/timber_cockpit.gd")
const GlassShader := preload("res://render/camera/fpv_cockpit_glass.gdshader")
const TrimShader := preload("res://render/camera/fpv_cockpit_trim.gdshader")
const MAGNIFIER_LAYER := preload("res://render/camera/magnifier.gd").LAYER
const INTERIOR_LAYER := 1 << 15
const EXTERIOR_LAYER := 1 << 16
const MANAGED_CAMERA_LAYERS := INTERIOR_LAYER | EXTERIOR_LAYER | MAGNIFIER_LAYER
const CAMERA_MASK_META := &"fpv_cockpit_saved_camera_layers"

const CABINS := {
	# Pilot eye level from the measured bust and eyewear. The goggles/brim share the exterior only.
	"gp-extra-300s-60": {eye = Vector3(0, 0.0945, 0.284), glass = ["canopy"],
		head = ["pilot_head", "pilot_cap", "pilot_cap_brim", "pilot_eyewear", "pilot_mouth"],
		trim = ["canopy_frame"], structure = ["cockpit_floor", "instrument_panel", "pilot_torso"]},
	"p51d-mustang-120": {eye = Vector3(0, 0.19165, 0.3001), glass = ["windscreen", "canopy"],
		head = ["pilot_head", "pilot_helmet", "pilot_goggles"],
		trim = ["windscreen_frame_1", "windscreen_frame_2", "windscreen_frame_front", "canopy_frame"],
		structure = ["cockpit_tub", "hood_rail_left", "hood_rail_right", "pilot_torso"]},
	# Imported cockpit seats and crown at the eye station. The F4U hood moves on its own mechanism.
	"f4u-corsair-250": {eye = Vector3(0, 0.252, 0.600), glass = ["windshield_glass", "canopy_glass"],
		dial_panel = ["cockpit_interior"], structure = ["canopy_frame"]},
	# The front seat cushion reaches Z -0.289. The eye sits ahead of the headrest
	# so the pan-down stops see the consoles over the pilot's shoulders.
	"sebart-avanti-s-a200-p100rx": {eye = Vector3(0, 0.215, -0.295), pitch_deg = 45, glass = ["canopy_glass"],
		structure = ["cockpit", "canopy_frame"]},
	"turbo-lumber-evolution": {eye = Vector3(0, 0.047, 0.064), glass = ["canopy_glass"],
		structure = ["fuselage_core"]},
}

var _corsair_dials: ArrayMesh
var _camera: Camera3D
var _root: Node3D
var _exterior: Array[Dictionary] = []
var _interior: Array[MeshInstance3D] = []


## Uses the same aircraft/family/manifest admission as the stock front/tail mounts.
static func cockpit(airplane: Dictionary) -> Dictionary:
	var record: Dictionary = CABINS.get(airplane.get("visual_family", ""), {})
	var model := airplane.get("root") as Node3D
	if record.is_empty() or not is_instance_valid(model) or Mounts.front(airplane).is_empty() or _bindings(model, record).is_empty():
		return {}
	return {id = "cockpit", mount = Transform3D(Basis.IDENTITY, record.eye), hfov_deg = 90.0,
		near_m = 0.004, look_limits_deg = Vector2(55, record.get("pitch_deg", 25)), provenance = "derived"}


## A reflection of a cockpit view still observes the outer paint, pilot and glazing.
static func exterior_cull_mask(camera: Camera3D) -> int:
	if not camera.has_meta(CAMERA_MASK_META):
		return camera.cull_mask
	var original: int = camera.get_meta(CAMERA_MASK_META)
	return (camera.cull_mask & ~MANAGED_CAMERA_LAYERS) | (original & MAGNIFIER_LAYER) | EXTERIOR_LAYER


static func _bindings(root: Node3D, record: Dictionary) -> Dictionary:
	var found := {}
	for role: String in ["glass", "head", "trim", "structure", "dial_panel"]:
		var parts: Array[MeshInstance3D] = []
		for node_name: String in record.get(role, []):
			var part := root.find_child(node_name, true, false) as MeshInstance3D
			if part == null or part.mesh == null or part.mesh.get_surface_count() == 0:
				return {}
			parts.append(part)
		found[role] = parts
	return found


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("selection_mask", INTERIOR_LAYER | EXTERIOR_LAYER)
	material.set_shader_parameter("cockpit_layer", INTERIOR_LAYER)
	return material


func _add_interior(parent: Node3D, label: String, mesh: Mesh, finish: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = finish
	instance.layers = INTERIOR_LAYER
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.set_meta("crash_no_bounds", true)
	parent.add_child(instance)
	_interior.append(instance)


## In model metres, the imported Corsair panel's aft face is at Z 0.483423.
## These printed scale markings sit inside its existing padded rim.
static func _corsair_instruments() -> ArrayMesh:
	const FACE_Z := 0.4836
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	Fittings.dial(surface, Vector3(-0.029, 0.166, FACE_Z), 0.0102, 2.38)
	Fittings.dial(surface, Vector3(0.0, 0.173, FACE_Z), 0.0107, 1.68)
	Fittings.dial(surface, Vector3(0.029, 0.166, FACE_Z), 0.0102, 0.91)
	Fittings.dial(surface, Vector3(-0.030, 0.140, FACE_Z), 0.0088, 1.14)
	Fittings.dial(surface, Vector3(0.0, 0.145, FACE_Z), 0.0098, 2.80)
	Fittings.dial(surface, Vector3(0.030, 0.140, FACE_Z), 0.0088, 2.17)
	for x: float in [-0.052, 0.052]:
		Fittings.fastener(surface, Vector3(x, 0.148, FACE_Z), 0.0017)
	surface.index()
	return surface.commit()


func _exterior_only(part: MeshInstance3D) -> void:
	# Preserve the magnifier's live ownership of its own bit, even if it changes during flight.
	var prior := part.layers
	if not (prior & _camera.cull_mask):
		return
	var applied := EXTERIOR_LAYER | (prior & MAGNIFIER_LAYER)
	_exterior.append({part = part, prior = prior, applied = applied})
	part.layers = applied


## Installs only after every required binding and option resolves. Can switch camera, aircraft
## or strength in place; paints can freely replace exterior surface overrides while active.
func enter(airplane: Dictionary, camera: Camera3D, glass := "clear", strength := 0.5) -> bool:
	if cockpit(airplane).is_empty() or not is_instance_valid(camera) or glass not in ["clear", "realistic"] \
			or not is_finite(strength) or strength < 0.0 or strength > 1.0:
		return false
	if camera != _camera and camera.has_meta(CAMERA_MASK_META):
		return false
	var model := airplane.get("root") as Node3D
	if not is_instance_valid(model):
		return false
	var bindings := _bindings(model, CABINS[airplane.visual_family])
	if bindings.is_empty():
		return false
	leave()
	_camera = camera
	_root = model
	var saved_mask := camera.cull_mask
	camera.set_meta(CAMERA_MASK_META, saved_mask & MANAGED_CAMERA_LAYERS)
	_root.tree_exiting.connect(_on_owner_exiting)
	_camera.tree_exiting.connect(_on_owner_exiting)
	var glass_finish: ShaderMaterial
	if glass == "realistic" and strength > 0.0:
		glass_finish = _material(GlassShader)
		glass_finish.set_shader_parameter("strength", strength)
	for part: MeshInstance3D in bindings.glass:
		if glass_finish != null and (part.layers & saved_mask):
			_add_interior(part, "FPVGlazing", part.mesh, glass_finish)
		_exterior_only(part)
	for part: MeshInstance3D in bindings.head:
		_exterior_only(part)
	if not bindings.trim.is_empty():
		# These thin procedural shells have only outward faces. Retain their exterior
		# paint and draw the inner face of the same frame from the cockpit camera only.
		var inner_trim := _material(TrimShader)
		inner_trim.set_shader_parameter("back_faces_only", true)
		inner_trim.set_shader_parameter("finish", Color(0.16, 0.17, 0.18))
		for part: MeshInstance3D in bindings.trim:
			if part.layers & saved_mask:
				_add_interior(part, "FPVFrameLining", part.mesh, inner_trim)
	for panel: MeshInstance3D in bindings.dial_panel:
		if panel.layers & saved_mask:
			if _corsair_dials == null:
				_corsair_dials = _corsair_instruments()
			_add_interior(panel, "FPVCorsairInstruments", _corsair_dials, _material(TrimShader))
	if airplane.visual_family == "turbo-lumber-evolution":
		_add_interior(model, "FPVCabinLiner", TimberCabin.build(), _material(TrimShader))
	camera.cull_mask = (saved_mask & ~MANAGED_CAMERA_LAYERS) | INTERIOR_LAYER
	return true


func _on_owner_exiting() -> void:
	# The tree can be locked during recursive exit. Hide temporary meshes now and
	# release them after notification traversal if the parent survives the detach.
	_restore(true)


func leave() -> void:
	_restore(false)


func _restore(exiting: bool) -> void:
	if is_instance_valid(_camera) and _camera.has_meta(CAMERA_MASK_META):
		var prior: int = _camera.get_meta(CAMERA_MASK_META)
		_camera.cull_mask = (_camera.cull_mask & ~MANAGED_CAMERA_LAYERS) | prior
		_camera.remove_meta(CAMERA_MASK_META)
	if is_instance_valid(_camera) and _camera.tree_exiting.is_connected(_on_owner_exiting):
		_camera.tree_exiting.disconnect(_on_owner_exiting)
	if is_instance_valid(_root) and _root.tree_exiting.is_connected(_on_owner_exiting):
		_root.tree_exiting.disconnect(_on_owner_exiting)
	for entry: Dictionary in _exterior:
		if is_instance_valid(entry.part):
			var part: MeshInstance3D = entry.part
			var added: int = part.layers & ~int(entry.applied)
			var removed: int = int(entry.applied) & ~part.layers
			part.layers = (int(entry.prior) | added) & ~removed
	for instance: MeshInstance3D in _interior:
		if is_instance_valid(instance):
			if exiting:
				instance.hide()
				instance.queue_free()
			else:
				instance.free()
	_exterior.clear()
	_interior.clear()
	_root = null
	_camera = null
