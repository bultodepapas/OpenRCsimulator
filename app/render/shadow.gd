# Ground shadow (D7, L3, VQ-04a): stable carrier API for the RC height cue.
# bind_model() upgrades the legacy generic mask to an isolated mesh-derived silhouette
# and height-softened receiver. The legacy transform/helpers remain for fallback and
# existing visual consumers; they never feed simulation state.
extends RefCounted

const Atmosphere := preload("res://render/atmosphere.gd")
const Projected = preload("res://render/projected_shadow.gd")
const AircraftShadowProxy = preload("res://render/aircraft_shadow_proxy.gd")
const ContactPatch = preload("res://render/contact_patch.gd")
const CookedCaster = preload("res://render/cooked_shadow_caster.gd")
const ShadowSettings = preload("res://render/shadow_settings.gd")

const Spec := preload("res://spec.gd")

const SIZE := 128 # silhouette texture, pixels
## Silhouette layout in the quad (u across the span, v from nose 0 to tail 1), from the model's proportions.
const WING_V := Vector2(0.22, 0.45)
const FUSELAGE_U := Vector2(0.46, 0.54)
const STAB := Rect2(0.30, 0.85, 0.40, 0.13)
## The wing's mid-chord sits at this v: the quad is shifted so it lies under the airplane's CG.
const WING_CENTER_V := 0.335
## One immutable CPU mip chain; returned images and carrier GPU textures stay independent.
static var _silhouette_bytes := PackedByteArray()


class _CuePolicy:
	extends Node
	var carrier: MeshInstance3D
	var allow_depth := false
	var track_planar_camera := false
	var shadow_api: Script
	var last_update: Array = []
	var revision := -1
	# Geometry is captured synchronously at bind time; only renderer nodes are deferred.
	var pending: Dictionary = {}

	func defer_binding(model: Node3D, shape: Dictionary, geometry: Dictionary) -> void:
		clear_pending()
		pending = {source = weakref(model), shape = shape.duplicate(), geometry = geometry.duplicate()}
		model.visibility_changed.connect(_pending_source_changed)
		model.tree_entered.connect(_pending_source_changed)

	func clear_pending() -> void:
		var model: Node3D = pending.source.get_ref() if not pending.is_empty() else null
		if is_instance_valid(model):
			model.visibility_changed.disconnect(_pending_source_changed)
			model.tree_entered.disconnect(_pending_source_changed)
		pending.clear()

	func materialize() -> void:
		if pending.is_empty():
			return
		var model: Node3D = pending.source.get_ref()
		if not is_instance_valid(model):
			clear_pending()
			carrier.set_meta("projected_shadow_geometry", {representation = "unavailable", triangles = 0, source_triangles = 0})
			return # A vanished bound source must never turn into a generic shadow.
		if (carrier.is_inside_tree() and not model.is_inside_tree()) \
				or not (model.is_visible_in_tree() if model.is_inside_tree() else model.visible):
			return
		var shape: Dictionary = pending.shape
		var geometry: Dictionary = pending.geometry
		clear_pending()
		shadow_api.call("_install_shape", carrier, model, shape, geometry)

	func _pending_source_changed() -> void:
		if not last_update.is_empty():
			apply_shadow_policy()

	func _ready() -> void:
		add_to_group("shadow_policy_consumers")
		apply_shadow_policy()

	func _process(_delta: float) -> void:
		if not is_instance_valid(carrier):
			clear_pending()
			queue_free()
			return
		if not pending.is_empty() and not is_instance_valid(pending.source.get_ref()):
			clear_pending()
			carrier.set_meta("projected_shadow_geometry", {representation = "unavailable", triangles = 0, source_triangles = 0})
		if revision != ShadowSettings.revision:
			apply_shadow_policy()

	func apply_shadow_policy() -> void:
		ShadowSettings.aircraft_cue() # initialize before reading the revision
		revision = ShadowSettings.revision
		if not last_update.is_empty() and is_instance_valid(carrier):
			shadow_api.call("update", carrier, last_update[0], last_update[1], last_update[2],
				last_update[3], last_update[4], last_update[5], last_update[6], last_update[7], last_update[8])
		elif is_instance_valid(carrier) and (not ShadowSettings.projected_enabled() or ShadowSettings.aircraft_cue() == "off"):
			(carrier.material_override as StandardMaterial3D).albedo_color.a = 0.0
			var projected := carrier.get_node_or_null("ProjectedShadow")
			if projected != null:
				projected.refresh(0.0, Vector3.UP, 0.0, false)

	func visibility_changed() -> void:
		# Projectors remember their last request and also react to source visibility.
		# Update that request when the carrier hides, even if its owner does not tick.
		if not last_update.is_empty():
			apply_shadow_policy()


static func create(parent: Node3D, cue_override: String = "auto", allow_depth := false,
		track_planar_camera := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = "AircraftShadow" # a stable path for tools and reports
	var quad := PlaneMesh.new() # 1 × 1 in the XZ plane; UV u along +X, v along +Z
	quad.size = Vector2(1, 1)
	m.mesh = quad
	m.set_meta("legacy_shadow_mesh", quad)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0, 0, 0, 0.6)
	var enabled := _cue_enabled(cue_override)
	if enabled:
		mat.albedo_texture = ImageTexture.create_from_image(silhouette())
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var policy := _CuePolicy.new()
	policy.name = "ShadowCuePolicy"
	policy.carrier = m
	policy.allow_depth = allow_depth
	policy.track_planar_camera = track_planar_camera
	policy.shadow_api = load("res://render/shadow.gd")
	m.set_meta("shadow_cue_policy", policy)
	m.visibility_changed.connect(policy.visibility_changed)
	if not enabled:
		mat.albedo_color.a = 0.0
	parent.add_child(m)
	parent.add_child(policy)
	return m


## Retire a previous source even if its replacement is not ready to draw.
static func unbind_model(shadow: MeshInstance3D) -> void:
	var policy := shadow.get_meta("shadow_cue_policy", null) as _CuePolicy
	if policy != null:
		policy.clear_pending()
	var old := shadow.get_node_or_null("ProjectedShadow")
	if old != null:
		shadow.remove_child(old)
		old.queue_free()
	shadow.remove_meta("projected_shadow_geometry")


## Bind the built model without modifying its meshes, materials or hinges.
## A precomputed shape is valid only for the same unchanged neutral model (e.g. a static Home preview).
## Only an explicitly admitted stock flight context may select the qualified aircraft proxy.
## Cached Home geometry and callers without that context retain full collection.
static func bind_model(shadow: MeshInstance3D, model: Node3D, shape: Dictionary = {}, proxy_context: Dictionary = {}, cue_override: String = "auto") -> void:
	unbind_model(shadow)
	ContactPatch.bind(shadow.get_parent(), model) # LGT-43: on every shadow route, with or without a cue
	var policy := shadow.get_meta("shadow_cue_policy", null) as _CuePolicy
	var mode := AircraftShadowProxy.requested()
	if shape.is_empty():
		if AircraftShadowProxy.qualified(model, proxy_context):
			shape = AircraftShadowProxy.collect(model, AircraftShadowProxy.MAX_LOD_DISTANCE)
		elif mode == "full":
			shape = Projected.collect(model)
		else:
			shape = CookedCaster.collect(model, CookedCaster.stock_id(model, proxy_context))
	var geometry := {
		representation = shape.get("representation", "full" if not shape.is_empty() else "legacy"),
		triangles = shape.get("triangles", 0), source_triangles = shape.get("source_triangles", shape.get("triangles", 0)),
		lod_surfaces = shape.get("lod_surfaces", 0), max_lod_distance = shape.get("max_lod_distance", 0.0),
		requested = mode,
		model_manifest_sha256 = str(proxy_context.get("model_manifest_sha256", "")),
	}
	if shape.has("cooked_carriers"):
		geometry.cooked_carriers = shape.cooked_carriers
	if policy != null and not _cue_enabled(cue_override):
		# Preserve the bind-time geometry, including mutable visual observers, but
		# avoid an unused offscreen target, receiver and shader materials.
		policy.defer_binding(model, shape, geometry)
		var deferred := geometry.duplicate()
		deferred.pending_representation = geometry.representation
		deferred.pending_triangles = geometry.triangles
		deferred.representation = "deferred"
		deferred.triangles = 0
		shadow.set_meta("projected_shadow_geometry", deferred)
		shadow.mesh = null
		return
	_install_shape(shadow, model, shape, geometry)


static func _cue_enabled(cue_override: String) -> bool:
	var cue := cue_override if cue_override in ["sun", "vertical", "off"] else ShadowSettings.aircraft_cue()
	return ShadowSettings.projected_enabled() and cue != "off"


static func _install_shape(shadow: MeshInstance3D, model: Node3D, shape: Dictionary, geometry: Dictionary) -> void:
	shadow.set_meta("projected_shadow_geometry", geometry)
	if shape.is_empty():
		shadow.mesh = shadow.get_meta("legacy_shadow_mesh")
		return # legacy mask remains a supported fallback
	var projected := Projected.new()
	projected.name = "ProjectedShadow"
	var policy := shadow.get_meta("shadow_cue_policy", null) as _CuePolicy
	projected.track_planar_camera = policy != null and policy.track_planar_camera
	shadow.add_child(projected)
	projected.vehicle_contact = true
	projected.setup(model, shape)
	if policy != null and policy.allow_depth:
		projected.process_priority = 99
		projected.set_process(true)
	# A source visibility change must never replay an unqualified request after bind.
	projected.refresh(0.0, Vector3.UP, 0.0, false)
	shadow.mesh = null # carrier keeps the public transform/visibility contract


## Ground transform of the shadow quad for an airplane with model basis `b` (nose −Z, right +X) at render
## position `pos`: the span and length axes projected onto the ground along `along` (a unit vector pointing up toward
## the light: Vector3.UP for the vertical pilot aid, the sun direction for the sun shadow), so banking narrows it.
## `ground_y` is the receiving terrain height (SA-04); NAN keeps the historical flat field at y = 0.
static func footprint(b: Basis, pos: Vector3, span: float, length: float, along := Vector3.UP,
		ground_y: float = NAN) -> Transform3D:
	var s := along.normalized()
	s.y = maxf(s.y, 0.05) # a sun on the horizon would cast an infinitely long shadow
	var ground := ground_y if is_finite(ground_y) else 0.0
	var right := b.x - s * (b.x.y / s.y)
	var aft := b.z - s * (b.z.y / s.y) # model +Z = toward the tail
	var center := pos - s * ((pos.y - ground) / s.y)
	center.y = ground + Spec.SHADOW.height
	var aft_len := aft.length()
	if aft_len > 1e-6:
		center += aft / aft_len * (0.5 - WING_CENTER_V) * length * aft_len
	return Transform3D(Basis(right * span, Vector3.UP, aft * length), center)


## Shadow opacity at a height above ground (m): darkest low down, fading but never vanishing.
static func alpha(height: float) -> float:
	var k := clampf(height / Spec.SHADOW.fade_height, 0.0, 1.0)
	return lerpf(Spec.SHADOW.alpha_low, Spec.SHADOW.alpha_high, k)


## Span (x) and length (z) of a built airplane, from its meshes' bounding boxes in the root's frame.
static func model_extent(root: Node3D) -> Vector2:
	var box := model_bounds(root)
	return Vector2(box.size.x, box.size.z)


static func model_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var t := root.global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else _relative(root, mi)
		var b := t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _relative(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## SA-09: one cue-strength rule for Home and flight. The Vertical cue is a pilot height aid and keeps full strength
## whatever the celestial light; every other cue (Sun, Auto) follows the celestial direct-shadow strength.
## `cue` is a flight-local mode or "auto", which resolves to the saved cue.
static func cue_strength(cue: String, celestial_strength: float) -> float:
	var resolved := cue if cue in ["sun", "vertical", "off"] else ShadowSettings.aircraft_cue()
	return 1.0 if resolved == "vertical" else clampf(celestial_strength, 0.0, 1.0)


## The flight's local cue can override the saved cue; the global projected route
## still decides whether any cue may be drawn. Other callers use the saved policy.
## SA-04: `ground_y` (from receiving_ground()) puts the receiver on the terrain under the shadow and makes the
## height fade and blur terrain-relative; NAN keeps the historical flat field at y = 0.
static func update(shadow: MeshInstance3D, b: Basis, pos: Vector3, span: float, length: float,
		along := Vector3.UP, strength: float = 1.0, cue_override: String = "auto", ground_y: float = NAN,
		lighting: Variant = null) -> void:
	var cue := cue_override if cue_override in ["sun", "vertical", "off"] else ShadowSettings.aircraft_cue()
	var enabled := ShadowSettings.projected_enabled() and cue != "off"
	var policy := shadow.get_meta("shadow_cue_policy", null) as _CuePolicy
	if policy != null:
		policy.last_update = [b, pos, span, length, along, strength, cue_override, ground_y, lighting]
		policy.revision = ShadowSettings.revision
	var direction: Vector3 = along
	if cue == "vertical":
		direction = Vector3.UP
	var ground := ground_y if is_finite(ground_y) else 0.0
	shadow.transform = footprint(b, pos, span, length, direction, ground_y)
	var height := pos.y - ground
	# SA-02: beside a casting native sun the Sun cue yields to it; the Vertical aid is a declared aid and stays.
	var handoff := native_handoff(shadow) if enabled and cue != "vertical" else 1.0
	var depth_shadow := policy != null and policy.allow_depth and cue != "vertical" and ShadowSettings.shadow_core_enabled()
	var density := float(Spec.SHADOW.alpha_low) if depth_shadow else alpha(height)
	var opacity := density * clampf(strength, 0.0, 1.0) * handoff if enabled else 0.0
	# One small-caster estimate, only for the planar Sun cue. The vertical
	# pilot aid, native shadow maps and ShadowCore have independent owners.
	if lighting != null and cue != "vertical" and not depth_shadow and opacity > 0.0 and shadow.visible:
		opacity *= Atmosphere.cloud_sunlight(pos, lighting)
	(shadow.material_override as StandardMaterial3D).albedo_color.a = opacity
	var shown := shadow.is_visible_in_tree() if shadow.is_inside_tree() else shadow.visible
	if enabled and shown and opacity > 0.0:
		if policy != null:
			policy.materialize()
		if shadow.mesh != null:
			var material := shadow.material_override as StandardMaterial3D
			if material.albedo_texture == null:
				material.albedo_texture = ImageTexture.create_from_image(silhouette())
	var projected := shadow.get_node_or_null("ProjectedShadow")
	if projected != null:
		projected.depth_shadow = depth_shadow and enabled
		if projected.depth_shadow:
			projected.core_profile = ShadowSettings.core_profile()
		projected.receiver_height = ground + Spec.SHADOW.height
		projected.refresh(height, direction.normalized(), opacity, enabled and shown and opacity > 0.0)


## SA-02: the planar Sun cue's share (0..1) of the aircraft-to-ground shadow at its footprint. While a native sun
## casts into the same world, the engine owns that shadow (with self-shadowing and contact) wherever it draws one;
## the cue takes over only across the engine's own fade band at the receiving point,
## smoothstep(fade_start * max, max, view depth), the complement of the native fade, so the two never stack at full
## strength. 1 without a casting native sun (Projected, Off, night, renderers without maps). Without a camera the
## carrier is treated as near (a static preview built before its camera). Below the cue's 12° bound the two
## weighted shadows sit apart within that band only, because the cue keeps its bounded direction.
static func native_handoff(shadow: Node3D) -> float:
	if not shadow.is_inside_tree():
		return 1.0
	var light := ShadowSettings.casting_sun(shadow.get_world_3d())
	if light == null:
		return 1.0
	var camera := shadow.get_viewport().get_camera_3d()
	var depth := -(camera.global_transform.affine_inverse() * shadow.global_position).z if camera != null else 0.0
	return native_handoff_depth(depth, light, camera)


## Share the camera transform across receivers, but resolve each depth separately.
static func native_handoff_depth(depth: float, light: DirectionalLight3D, camera: Camera3D) -> float:
	var far := light.directional_shadow_max_distance
	if camera != null:
		far = minf(far, camera.far)
	return smoothstep(far * clampf(light.directional_shadow_fade_start, 0.0, 0.999), far, depth)


## For fixed pose and light the projected centre is affine in terrain height.
## Bound its entire camera-depth interval before skipping a terrain query.
static func native_covers_ground(parent: Node3D, b: Basis, pos: Vector3, span: float, length: float,
		along: Vector3, height_bound: float) -> bool:
	if not parent.is_inside_tree():
		return false
	var light := ShadowSettings.casting_sun(parent.get_world_3d())
	var camera := parent.get_viewport().get_camera_3d()
	if light == null or camera == null:
		return false
	var view := camera.global_transform.affine_inverse() * parent.global_transform
	var center := footprint(b, pos, span, length, along).origin
	var s := along.normalized()
	s.y = maxf(s.y, 0.05)
	var reach := absf((view.basis * s).z) * height_bound / s.y
	return native_handoff_depth(-(view * center).z + reach + 0.01, light, camera) == 0.0


## SA-04: where a planar cue lands. Follows the light from `pos` to the terrain (`ground` maps render x, z to y, or
## NAN), refined twice so a slope or ramp under the shadow is found, and rates how flat the terrain is across the
## footprint: `fit` falls from 1 to 0 as it departs 0.15–0.6 m from one plane (estimate), so a planar receiver
## never floats over a bank or sinks into a ramp. Without a ground query the historical flat field is kept.
## Roofs and other nearer surfaces have no query here and remain uncovered.
static func receiving_ground(pos: Vector3, along: Vector3, ground: Callable, extent: float) -> Dictionary:
	if not ground.is_valid():
		return {y = NAN, fit = 1.0}
	var s := along.normalized()
	s.y = maxf(s.y, 0.05)
	var y: float = ground.call(pos.x, pos.z)
	if not is_finite(y):
		return {y = NAN, fit = 1.0}
	var hit := pos
	for refinement in 2:
		hit = pos - s * ((pos.y - y) / s.y)
		var next: float = ground.call(hit.x, hit.z)
		if not is_finite(next):
			break
		y = next
	var r := maxf(extent, 0.1) * 0.5
	var deviation := 0.0
	for offset: Vector2 in [Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var sample: float = ground.call(hit.x + offset.x, hit.z + offset.y)
		if is_finite(sample):
			deviation = maxf(deviation, absf(sample - y))
	return {y = y, fit = 1.0 - smoothstep(0.15, 0.6, deviation)}


## White silhouette with soft edges in the alpha channel (deterministic; a 2-pass box blur).
static func silhouette() -> Image:
	if not _silhouette_bytes.is_empty():
		return Image.create_from_data(SIZE, SIZE, true, Image.FORMAT_RGBA8, _silhouette_bytes)
	var mask := PackedFloat32Array()
	mask.resize(SIZE * SIZE)
	for j in SIZE:
		var v := (j + 0.5) / SIZE
		for i in SIZE:
			var u := (i + 0.5) / SIZE
			var wing := v >= WING_V.x and v <= WING_V.y and u >= 0.02 and u <= 0.98
			var body := u >= FUSELAGE_U.x and u <= FUSELAGE_U.y and v >= 0.02 and v <= 0.98
			var stab := STAB.has_point(Vector2(u, v))
			mask[j * SIZE + i] = 1.0 if wing or body or stab else 0.0
	for _round in 2:
		mask = _blur(mask)
	var img := Image.create(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	for j in SIZE:
		for i in SIZE:
			img.set_pixel(i, j, Color(1, 1, 1, mask[j * SIZE + i]))
	img.generate_mipmaps()
	_silhouette_bytes = img.get_data()
	return img


## Keep the original row-major sum order; hoist repeated edge clamping out of the nine taps.
static func _blur(m: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(m.size())
	for j in SIZE:
		var previous_row := maxi(j - 1, 0) * SIZE
		var current_row := j * SIZE
		var next_row := mini(j + 1, SIZE - 1) * SIZE
		for i in SIZE:
			var left := maxi(i - 1, 0)
			var right := mini(i + 1, SIZE - 1)
			var acc := 0.0
			acc += m[previous_row + left]
			acc += m[previous_row + i]
			acc += m[previous_row + right]
			acc += m[current_row + left]
			acc += m[current_row + i]
			acc += m[current_row + right]
			acc += m[next_row + left]
			acc += m[next_row + i]
			acc += m[next_row + right]
			out[current_row + i] = acc / 9.0
	return out
