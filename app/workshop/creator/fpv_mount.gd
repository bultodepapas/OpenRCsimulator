## CAM-FPV-02b. Estimates a front camera for the verified Creator trial's static, placed model.
extends RefCounted

const CameraSettings := preload("res://render/camera/camera_settings.gd")
const InspectedSource := preload("res://workshop/creator/inspected_source.gd")
const Bytes := preload("res://workshop/creator/bytes.gd")
const Definition := preload("res://workshop/creator/definition.gd")
const Placement := preload("res://workshop/creator/placement.gd")
const Visual := preload("res://workshop/creator/visual_builder.gd")

const FORMAT := "openrc-creator-static-front v1"
const TRAVEL_DEG := Vector2(12.0, 8.0)
## Allow space for a fitted landing lamp (12 mm ahead of the skin), strips and rounding.
const CLEARANCE_M := 0.03


## Main owns verification of the frozen trial. Bind its placement to the visual actually installed.
static func front(airplane: Dictionary, trial: Dictionary) -> Dictionary:
	if airplane.get("_model_builder") != Visual or airplane.get("articulated", true) or airplane.get("has_propeller", true):
		return {}
	var creator: Dictionary = trial.get("creator", {})
	var identity: Dictionary = trial.get("identity", {})
	var source_sha: String = airplane.get("creator_source_sha256", "")
	if not Bytes.is_sha256(source_sha) or source_sha != identity.get("source_sha256") or trial.get("scale") != 1.0:
		return {}
	var resolved := Placement.resolve(creator.get("placement", {}))
	if not resolved.ok or resolved.value != identity.get("placement") or identity.get("bindings") != Visual.empty_bindings() \
			or creator.get("bindings") != identity.bindings:
		return {}
	return _estimate(airplane.root, source_sha, resolved.value)


## Only a successful preview of the original bindings may offer an installation.
static func preview(value: Dictionary, source: InspectedSource, placement: Dictionary, bindings: Dictionary) -> Dictionary:
	if source == null or not source.is_admitted() or not value.get("placed", false) or value.get("articulated", true) \
			or (not bindings.is_empty() and bindings != Visual.empty_bindings()):
		return {}
	var resolved := Placement.resolve(placement)
	return _estimate(value.root, source.sha256(), resolved.value) if resolved.ok else {}


static func _estimate(root: Node3D, source_sha: String, placement: Dictionary) -> Dictionary:
	var model := root.get_node_or_null(Visual.MODEL_NAME) as Node3D
	if model == null or model.transform != Visual.model_transform(placement):
		return {}
	# Bounds of the delivered mesh nodes in the structural frame. The import transform is already on model.
	var bounds := AABB()
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return {}
	for i in meshes.size():
		var part := meshes[i] as MeshInstance3D
		if part.mesh == null:
			return {}
		var box := Visual.relative(root, part) * part.mesh.get_aabb()
		if not box.is_finite():
			return {}
		bounds = box if i == 0 else bounds.merge(box)
	var span := bounds.size.x
	var span_range: Array = Definition.RANGES["wing/span"]
	if not bounds.has_volume() or span < span_range[0] or span > span_range[1]:
		return {}
	# A camera on the leading-edge centreline needs a plausible datum inside the placed envelope.
	if not bounds.grow(0.0001).has_point(Vector3.ZERO) or bounds.position.x >= 0.0 or bounds.end.x <= 0.0 \
			or bounds.position.z >= 0.0 or bounds.end.z <= 0.0:
		return {}
	var limit := Definition.POSITION_LIMIT
	if not AABB(-Vector3.ONE * limit, Vector3.ONE * 2.0 * limit).encloses(bounds):
		return {}
	var x_extent := maxf(-bounds.position.x, bounds.end.x)
	var y_center := bounds.get_center().y
	var yaw := deg_to_rad(TRAVEL_DEG.x)
	var pitch := deg_to_rad(TRAVEL_DEG.y)
	# For yaw then pitch, a point's forward depth divided by cos(yaw)*cos(pitch)
	# is bounded by |x|*tan(yaw) + |y|*tan(pitch)/cos(yaw) - (z - eye.z).
	# Keep the complete mesh behind the eye at every servo angle, independently of aspect and FOV.
	var margin := x_extent * tan(yaw) + 0.5 * bounds.size.y * tan(pitch) / cos(yaw) + CLEARANCE_M
	var eye := Vector3(0.0, y_center, bounds.position.z - margin)
	var revision := Bytes.encode({format = FORMAT, source_sha256 = source_sha, placement = placement, bindings = Visual.empty_bindings()})
	if not revision.ok:
		return {}
	return {id = "front", mount = Transform3D(Basis.IDENTITY, eye), hfov_deg = 90.0,
		near_m = clampf(span * 0.01, 0.005, 0.03), look_limits_deg = TRAVEL_DEG,
		provenance = "estimated", revision = revision.value.sha256, aircraft = "creator:" + source_sha,
		max_advance_mm = mini(CameraSettings.MAX_CREATOR_ADVANCE_MM, floori(100.0 * span))}


## Forward travel is in integer millimetres. It strictly increases clearance at every admitted angle.
static func with_advance(base: Dictionary, advance_mm: Variant) -> Dictionary:
	if base.get("provenance", "") != "estimated" or not advance_mm is int or advance_mm <= 0 \
			or advance_mm > base.get("max_advance_mm", 0):
		return base
	var adjusted := base.duplicate()
	var lens: Transform3D = base.mount
	lens.origin += Vector3.FORWARD * (float(advance_mm) / 1000.0)
	adjusted.mount = lens
	adjusted.provenance = "user_override"
	return adjusted
