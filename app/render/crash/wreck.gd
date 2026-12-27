class_name Wreck
extends Node3D

## Visual-only pooled aircraft breakup. No values flow back into the flight simulation.
signal secondary_impact(position: Vector3, strength: float)
signal ground_impact(position: Vector3, strength: float)
signal ground_slide(position: Vector3, velocity: Vector3)

const SLIDE_INTERVAL_S := 0.085
const MIN_SLIDE_MPS := 1.5

const SectionSplitter = preload("res://render/crash/section_splitter.gd")
const CrashBindings = preload("res://aircraft/crash_bindings.gd")
const WingFracture = preload("res://render/crash/wing_fracture.gd")
const ScuffCache = preload("res://render/crash/airframe_scuffs.gd")
const PropBreak = preload("res://render/crash/prop_break.gd")
const Severity = preload("res://render/crash/severity.gd")
const ShadowSettings = preload("res://render/shadow_settings.gd")
const ShadowCue = preload("res://render/shadow.gd")
const AircraftDetail = preload("res://render/aircraft_detail.gd")

const MAX_BODIES := 24
const DEBRIS_LAYER := 1 << 19
const MAX_INPUT_SPEED_MPS := 100.0
const MAX_POINT_SPEED_MPS := 120.0
const MAX_SCATTER_SPEED_MPS := 14.0
const MAX_ANGULAR_SPEED_RAD_S := 30.0
const MAX_SCATTER_ENERGY_J := 600.0
const MAX_SCATTER_ENERGY_FRACTION := 0.12
const SHADOW_FADE_HEIGHT_M := 7.0
const MIN_BOX_EDGE_M := 0.035
const MAX_C3_CONTACT_EXPOSURE_INDEX_J := 1000.0
# CR-09b: sections release in order of distance from the contact. Estimated presentation speed of the
# break travelling through the airframe, not a measured stress-wave speed.
const BREAK_PROPAGATION_MPS := 15.0
const MIN_PROPAGATION_DELAY_S := 0.02
const MAX_PROPAGATION_DELAY_S := 0.35
# CR-09b: horizontal momentum leads the scatter direction; the outward share only separates parts.
const SCATTER_OUTWARD_SHARE := 0.35
const SCATTER_LIFT_SHARE := 0.25

# Provisional cosmetic breakup exposure thresholds; these are not material limits.
const C3_CONTACT_RELEASE_ORDER := ["propeller", "gear", "canopy", "engine"]
const C3_CONTACT_RELEASE_THRESHOLDS_J := {
	"propeller": 4.0,
	"gear": 12.0,
	"canopy": 25.0,
	"engine": 50.0,
}

const GROUP_ORDER := [
	"wing_left", "wing_right", "wing_center", "engine", "propeller",
	"horizontal_tail", "vertical_tail", "gear", "canopy", "tail_boom",
	"aileron_left", "aileron_right", "elevator", "rudder", "wheel"
]
## CR-09e/f: parts fixed to a released section ride with it as one body (glued tail surfaces on a snapping boom,
## hinged surfaces on their stab, fin or wing half, a wheel on its leg) unless the airframe is destroyed (C4).
## Carriers are resolved in this order; a part rides with the first released carrier whose box touches it.
const CARRIERS := [
	["tail_boom", ["horizontal_tail", "vertical_tail", "elevator", "rudder"]],
	["horizontal_tail", ["elevator"]],
	["vertical_tail", ["rudder"]],
	["wing_left", ["aileron_left"]],
	["wing_right", ["aileron_right"]],
	["wing_center", ["aileron_left", "aileron_right"]],
	["gear", ["wheel"]],
]
const CARRY_TOUCH_M := 0.03
## CR-09c: an imported node may name its crash section explicitly: glTF extras "openrc_section" (set in Blender as a
## custom property) or meta "crash_section" (set by a builder or the section splitter). "core" keeps it with the body.
const SECTION_EXTRAS_KEY := "openrc_section"
const SECTION_META := "crash_section"
const CORE_SECTION := "core"
const SECTION_OVERRIDE := &"crash_section_override"

const GROUP_DELAYS_S := {
	"wing_left": 0.00,
	"wing_right": 0.00,
	"wing_center": 0.00,
	"engine": 0.00,
	"propeller": 0.04,
	"horizontal_tail": 0.12,
	"vertical_tail": 0.12,
	"gear": 0.20,
	"canopy": 0.28,
	"tail_boom": 0.10,
	"aileron_left": 0.06,
	"aileron_right": 0.06,
	"elevator": 0.14,
	"rudder": 0.14,
	"wheel": 0.22
}
const GROUP_MASS_WEIGHTS := {
	"core": 0.42,
	"wing_left": 0.15,
	"wing_right": 0.15,
	"wing_center": 0.25,
	"engine": 0.08,
	"propeller": 0.025,
	"horizontal_tail": 0.07,
	"vertical_tail": 0.045,
	"gear": 0.05,
	"canopy": 0.02,
	"tail_boom": 0.06,
	"aileron_left": 0.02,
	"aileron_right": 0.02,
	"elevator": 0.02,
	"rudder": 0.012,
	"wheel": 0.02
}

var _twin: Node3D
var _pose_sources: Array[Dictionary] = []
var _premium_parts := false
var _cluster_kernel: RefCounted
var _ground: StaticBody3D
var _bodies: Array[RigidBody3D] = []
var _shape_nodes: Array[CollisionShape3D] = []
var _shadows: Array[MeshInstance3D] = []
var _shadow_materials: Array[ShaderMaterial] = []
## Per-slot inputs to the last projected contact shadow. The pool is fixed at MAX_BODIES,
## so indexed arrays avoid a Dictionary lookup on every render frame.
var _shadow_cache_valid := PackedByteArray()
var _shadow_cache_transforms: Array[Transform3D] = []
var _shadow_cache_shape_sizes: Array[Vector3] = []
var _shadow_shader: Shader
var _shadow_mesh: PlaneMesh
var _shadow_policy_revision := -1
var _shadow_policy_enabled := true
## SA-20: these planes are the projected route's stand-in for the fragments' direct sun shadow, under the same rule as
## every planar cue: none without celestial light (this provider, 0..1; invalid keeps full strength), and in Auto
## they yield to the casting native sun, whose maps already shade the fragments, by the SA-02 fade-band handoff.
## Ambient contact darkening belongs to SSAO, not to these planes.
var shadow_strength_provider := Callable()
var _shadow_base_alpha := PackedFloat32Array()
var _shadow_drawn_alpha := PackedFloat64Array()
var _groups: Array[Dictionary] = []
var _prepared_groups: Array[Dictionary] = []
var _member_records: Array[Dictionary] = []
var _selected_roots: Array[Node] = []
var _whole_bounds := AABB()
var _core_bounds := AABB()
var _core_body: RigidBody3D
var _started := false
var _paused := false
var _elapsed_s := 0.0
var _next_release_s := INF
var _active_body_count := 0
var _secondary_count := 0
var _secondary_lockout_s := 0.0
var _max_speed_seen_mps := 0.0
var _scatter_energy_j := 0.0
var _normal_impact_energy_estimate_j := 0.0
var _scatter_energy_fraction := 0.0
var _energy_estimate_source := "unavailable"
var _last_class_level := -1
var _last_mass_kg := 0.0
var _last_group_weight_total := 0.0
var _last_component_hint := ""
var _last_cg_model := Vector3.ZERO
var _c3_contact_exposure_index_j := 0.0
var _c3_contact_release_pending := false
var _run_generation := 0
var _release_kinds: Array = []
var _hidden_members: Array = [] # E3d2/US-V11: PropBreak records of the blades broken before the crash
var _prop_broken := false
## Settling damping (s⁻¹). Physically too strong in the air (~22 m/s² at 15 m/s), but CR-09d2 found that 0.3 / 1.0 lets
## the box colliders tunnel through the ground plane and keeps pieces from sleeping within 8 s; lowering it waits for
## CR-09d3 collision shapes. Surface friction and bounce still differ per surface.
const AIR_LINEAR_DAMP := 1.5
const AIR_ANGULAR_DAMP := 2.0
## CR-09d2: the ground's contact for this crash (surface under the impact): friction and bounce.
var _ground_contact := {friction = 0.45, bounce = 0.10}
## CR-09d1: section masses and mass moments (model frame) from the aircraft inventory, {kind: {mass, moment}} with
## "core" for the remainder; empty → the fixed GROUP_MASS_WEIGHTS shares.
var _section_masses := {}
const MIN_SECTION_MASS_KG := 0.015
## Inventory positions are estimates to a few centimetres: a section's mesh box is thickened to at least this on every
## axis (thin skins: stab, fin, wing) plus 1 cm, so a thin part catches its item without fattening bulky parts.
const INVENTORY_MIN_THICKNESS_M := 0.06
const INVENTORY_MARGIN_M := 0.01
var _contact_model := Vector3.ZERO
var _has_contact := false
var _key_share := {} # CR-09e: share of its kind's weight for each group key
## CR-09e: fracture detail (splinters, torn film, broken spar stubs) that a model ships hidden with meta
## REVEAL_META = section kind; it appears only when that section breaks away. [{node, kind}]
const REVEAL_META := "crash_reveal"
var _reveal_nodes: Array = []
var construction := ""
var _rng := RandomNumberGenerator.new()
## CR-AUD-07/08/09: the core body owns the mass, first moment (model frame) and collision boxes of every section that
## is still attached, pending releases included. A release moves all three in one transaction (_activate_group).
var _core_mass_kg := 0.0
var _core_moment_model := Vector3.ZERO
var _core_origin_model := Vector3.ZERO
## CR-AUD-05: read-only [height_up, dh/dnorth, dh/deast] ground provider (the director's mark sampler). Without a valid
## sample the wreck keeps the field datum plane.
var ground_sampler: Callable
var _ground_ref_point := Vector3.ZERO
var _ground_ref_normal := Vector3.UP
var _next_slide_s := 0.0


func _ready() -> void:
	_ensure_pool()
	add_to_group("shadow_policy_consumers")
	apply_shadow_policy()


func apply_shadow_policy() -> void:
	var enabled := ShadowSettings.projected_enabled()
	if _shadow_policy_revision == ShadowSettings.revision:
		return
	_shadow_policy_revision = ShadowSettings.revision
	if not enabled:
		for shadow in _shadows:
			shadow.visible = false
		_invalidate_all_shadow_cache()
	elif not _shadow_policy_enabled:
		# Paused wrecks must restore immediately, even when their normal process is idle.
		for index in _shadows.size():
			_update_contact_shadow(index)
	_shadow_policy_enabled = enabled
	if enabled:
		_refresh_shadow_light()


## Make a hidden, shared-mesh copy and precompute natural separation groups before flight.
func prepare(airplane: Node3D) -> bool:
	if airplane == null or not is_instance_valid(airplane):
		push_error("Wreck.prepare: expected a valid airplane Node3D")
		return false
	reset()
	_clear_prepared_copy()
	_ensure_pool()
	_twin = airplane.duplicate() as Node3D
	if _twin == null:
		push_error("Wreck.prepare: airplane could not be duplicated")
		return false
	_twin.name = "WreckAirframeCopy"
	_twin.transform = Transform3D.IDENTITY
	_twin.visible = false
	add_child(_twin)
	var model_scale := Transform3D(Basis.IDENTITY.scaled(airplane.scale), Vector3.ZERO)
	_premium_parts = airplane.get_meta(&"premium_crash_parts", false)
	if _premium_parts:
		for copy: Node3D in _twin.find_children("*", "Node3D", true, false):
			if copy is MeshInstance3D:
				AircraftDetail.expose_wreck_mesh(copy)
			if copy.get_meta(&"crash_pose_source", false):
				var live := airplane.get_node_or_null(_twin.get_path_to(copy)) as Node3D
				if live != null:
					var prefix := model_scale if copy.get_parent() == _twin else Transform3D.IDENTITY
					_pose_sources.append({live = live, copy = copy, prefix = prefix,
						rest = prefix * copy.transform})
	if ClassDB.class_exists(&"OpenRCNativeKernel"):
		var kernel: RefCounted = ClassDB.instantiate(&"OpenRCNativeKernel")
		if kernel != null and kernel.has_method(&"wreck_cluster_labels"):
			_cluster_kernel = kernel
	# CR-09c: merged imported meshes with a generated section map become real section meshes in the twin only.
	CrashBindings.bind_twin(_twin)
	var split := SectionSplitter.apply(_twin)
	if not bool(split.ok):
		push_warning("Wreck.prepare: crash section map ignored: %s" % "; ".join(split.errors))
	_mount_followers(_twin)
	# The flight root may carry a uniform Workshop presentation scale. Bake it into
	# the detached copy before measuring groups; rigid bodies themselves stay unscaled.
	if not airplane.scale.is_equal_approx(Vector3.ONE):
		for child: Node in _twin.get_children():
			if child is Node3D:
				child.transform = model_scale * child.transform
	_groups.clear()
	_member_records.clear()
	_selected_roots.clear()
	_collect_fragment_groups(_twin)
	_build_group_records()
	_prepared_groups = _copy_groups(_groups)
	_reveal_nodes.clear()
	_collect_reveal_nodes(_twin)
	_configure_pool_shapes()
	return true


## CR-09: prepare only on the disposable twin, after all mass and collision
## bounds are measured. The fitted panels ride with their actual wing meshes.
func prepare_fractures(material_hint: String, scuffs: ScuffCache) -> void:
	if _twin == null or _started or _premium_parts or not construction.is_empty() \
			or material_hint not in ["wood", "foam", "composite"]:
		return
	construction = material_hint
	var authored := []
	for record: Dictionary in _reveal_nodes:
		authored.append(record.kind)
	var count := 0
	for group: Dictionary in _prepared_groups:
		if group.kind not in ["wing_left", "wing_right"] or group.kind in authored:
			continue
		var bounds: AABB = group.bounds
		if bounds.size.x < _whole_bounds.size.x * 0.20:
			continue # disconnected fittings, flaps, etc.
		var panels: Array[Dictionary] = []
		for member: Node3D in group.members:
			_wing_panels(member, scuffs, panels)
		var cut := WingFracture.new().build(panels, bounds, group.kind, construction)
		if cut == null:
			continue
		cut.set_meta(NO_BOUNDS_META, true)
		cut.set_meta(REVEAL_META, group.kind)
		_reveal_nodes.append({node = cut, kind = group.kind})
		count += 1
		if count == 4: # two biplane pairs at most
			break


func _wing_panels(node: Node, scuffs: ScuffCache, panels: Array[Dictionary]) -> void:
	if node.has_meta(NO_BOUNDS_META) or (node is Node3D and not node.visible):
		return
	if node is MeshInstance3D and node.mesh != null:
		var panel := scuffs.prepared_panel(node, _relative_transform_to_root(node, _twin))
		if not panel.is_empty():
			panels.append(panel)
	for child: Node in node.get_children():
		if not _selected_roots.has(child):
			_wing_panels(child, scuffs, panels)


## Start a presentation-only breakup at the supplied rendered aircraft pose.
func start(pose: Transform3D, velocity: Vector3, angular_velocity: Vector3, severity: Dictionary) -> void:
	if _twin == null:
		push_error("Wreck.start: call prepare(airplane) before start")
		return
	if _started:
		reset()
	# Copy only the authored moving parts, once at impact. The hidden twin is
	# prepared before takeoff, so its elevator, rods and wheels otherwise jump
	# back to their neutral positions when the flying model disappears.
	for pair: Dictionary in _pose_sources:
		if is_instance_valid(pair.live):
			pair.copy.transform = (pair.prefix as Transform3D) * (pair.live as Node3D).transform
	_run_generation += 1
	_c3_contact_release_pending = false
	_c3_contact_exposure_index_j = 0.0
	# Use a fresh runtime copy of the prepared section descriptors on every crash.
	_groups = _copy_groups(_prepared_groups)
	_started = false
	_paused = false
	_elapsed_s = 0.0
	_next_release_s = INF
	_next_slide_s = SLIDE_INTERVAL_S
	_active_body_count = 0
	_secondary_count = 0
	_secondary_lockout_s = 0.0
	_max_speed_seen_mps = 0.0
	_scatter_energy_j = 0.0
	_normal_impact_energy_estimate_j = 0.0
	_scatter_energy_fraction = 0.0
	_energy_estimate_source = "unavailable"
	_rng.seed = int(severity.get("seed", 0x4D595DF4))
	var safe_velocity := _clamp_vector(_finite_vector(velocity), MAX_INPUT_SPEED_MPS)
	var safe_angular := _clamp_vector(_finite_vector(angular_velocity), MAX_ANGULAR_SPEED_RAD_S)
	var cg_model: Vector3 = _finite_vector(severity.get("cg_model", Vector3.ZERO))
	var class_level := _class_level(severity)
	var total_mass := clampf(_finite_number(severity.get("mass_kg", severity.get("aircraft_mass_kg", 2.5)), 2.5), 0.1, 80.0)
	var severity_scale := clampf(_finite_number(severity.get("scale", severity.get("severity", 1.0)), 1.0), 0.0, 4.0)
	var scatter_budget := _scatter_energy_budget(severity, total_mass, safe_velocity)
	if class_level < 3:
		scatter_budget = 0.0
	var component_hint := _component_description(severity).to_lower()
	_prop_broken = bool(severity.get("prop_broken", false))
	_set_ground_surface(str(severity.get("surface", "unknown")))
	var local_sections := _graded_sections(class_level, component_hint, severity)
	_release_kinds = _available_sections(local_sections) if not local_sections.is_empty() else _release_kinds_for(class_level, component_hint)
	_has_contact = severity.get("contact_point_world") is Vector3 and _finite_vector(severity.contact_point_world) == severity.contact_point_world
	_contact_model = pose.affine_inverse() * Vector3(severity.contact_point_world) if _has_contact else Vector3.ZERO
	_last_class_level = class_level
	_last_mass_kg = total_mass
	_last_component_hint = component_hint
	_last_cg_model = cg_model
	var total_weight := _group_weight("core")
	_groups[0].undetached_weight = 0.0
	for i in range(1, _groups.size()):
		var group: Dictionary = _groups[i]
		total_weight += _group_weight(String(group.key))
		group.detached = _should_detach(String(group.kind), class_level, component_hint, not local_sections.is_empty())
		group.activated = false
		_groups[i] = group
	# CR-09e: choose the nearest physical part at C2. A local C3 can hit one
	# nacelle or leg without tearing off its twin. A gear CG proxy has no side.
	var localized_hit := class_level == 3 and not local_sections.is_empty() and not bool(severity.get("kinematics_is_proxy", false))
	if _has_contact and (class_level == 2 or localized_hit):
		var kinds := GROUP_ORDER if class_level == 2 else ["engine", "propeller", "gear"]
		for kind in kinds:
			var nearest := -1
			for i in range(1, _groups.size()):
				if String(_groups[i].kind) == kind and bool(_groups[i].detached):
					if nearest < 0 or Vector3(_groups[i].center).distance_squared_to(_contact_model) < Vector3(_groups[nearest].center).distance_squared_to(_contact_model):
						nearest = i
			for i in range(1, _groups.size()):
				if String(_groups[i].kind) == kind and i != nearest:
					_groups[i].detached = false
	_carry_attached(class_level)
	for i in range(1, _groups.size()):
		if not bool(_groups[i].detached) and not bool(_groups[i].get("carried", false)):
			_groups[0].undetached_weight += _group_weight(String(_groups[i].key))
	_last_group_weight_total = total_weight
	_section_masses = _inventory_masses(severity.get("inventory_boxes", []), total_mass)
	# CR-AUD-07/08/09: at impact the core owns every section, including those scheduled to leave later. Each release
	# then moves the section's mass, first moment and box out of the core in one transaction.
	var core_bounds: AABB = _core_bounds
	var parts_mass := 0.0
	var parts_moment := Vector3.ZERO
	for i in range(1, _groups.size()):
		var part: Dictionary = _groups[i]
		part.on_core = false
		if not bool(part.get("carried", false)):
			part.mass = _group_mass(part, total_mass, total_weight)
			var part_moment: Variant = _group_moment(part)
			part.moment = Vector3(part_moment) if part_moment != null else Vector3(part.center) * float(part.mass)
			part.on_core = true
			parts_mass += float(part.mass)
			parts_moment += Vector3(part.moment)
			core_bounds = core_bounds.merge(part.bounds)
		_groups[i] = part
	var own_mass: float
	var own_moment: Vector3
	if _section_masses.is_empty():
		# Fixed shares: the core's own share is whatever the (floored) sections leave of the aircraft mass.
		own_mass = maxf(total_mass - parts_mass, MIN_SECTION_MASS_KG)
		own_moment = _core_bounds.get_center() * own_mass
	else:
		own_mass = maxf(float(_section_masses.core.mass), 0.0)
		own_moment = Vector3(_section_masses.core.moment)
	_core_mass_kg = own_mass + parts_mass
	_core_moment_model = own_moment + parts_moment
	_groups[0].bounds = core_bounds
	_groups[0].center = core_bounds.get_center()
	var core_center: Vector3 = _groups[0].center
	_core_origin_model = core_center
	_core_body = _bodies[0]
	_configure_core_shapes()
	_core_body.mass = maxf(_core_mass_kg, MIN_SECTION_MASS_KG)
	_set_center_of_mass(_core_body, _core_moment_model, _core_mass_kg, core_center)
	_set_ground_reference(pose, severity)
	_core_body.global_transform = pose * Transform3D(Basis.IDENTITY, core_center)
	_twin.reparent(_core_body, false)
	_twin.transform = Transform3D(Basis.IDENTITY, -core_center)
	_twin.visible = true
	var detached_weight_total := 0.0
	for i in range(1, _groups.size()):
		if bool(_groups[i].get("detached", false)):
			detached_weight_total += _group_weight_with_carried(_groups[i])
	for i in range(1, _groups.size()):
		var group: Dictionary = _groups[i]
		var body: RigidBody3D = _bodies[i]
		if not bool(group.detached):
			body.freeze = true
			body.visible = false
			body.collision_layer = 0
			body.collision_mask = 0
			continue
		_set_shape_bounds(i, group.bounds) # a carrying boom's box from this crash, not a previous one
		# Mass and centre of mass move to this body only when it is released (_activate_group).
		group.due_s = float(GROUP_DELAYS_S.get(group.kind, 0.10))
		if _component_matches(String(group.kind), component_hint):
			group.due_s = 0.0
		elif _has_contact:
			# The break travels from the contact: nearer sections let go first.
			var distance: float = (Vector3(group.center) - _contact_model).length()
			group.due_s = clampf(distance / BREAK_PROPAGATION_MPS, MIN_PROPAGATION_DELAY_S, MAX_PROPAGATION_DELAY_S)
		elif class_level == 3:
			group.due_s = 0.14 if String(group.kind).begins_with("wing_") else 0.32
		group.base_velocity = safe_velocity
		group.base_angular_velocity = safe_angular
		var detached_share := _group_weight_with_carried(group) / maxf(detached_weight_total, 0.0001) if detached_weight_total > 0.0 else 0.0
		group.scatter_energy_j = scatter_budget * detached_share
		group.severity_scale = severity_scale
		_groups[i] = group
		body.freeze = true
		body.visible = false
		body.collision_layer = 0
		body.collision_mask = 0
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	# E3d2: blades already broken by a prop strike stay broken (_should_detach keeps them on the core); US-V11: the
	# twin shows the same stubs as the flying model.
	if _prop_broken:
		for i in range(1, _groups.size()):
			if String(_groups[i].kind) == "propeller":
				for member: Node3D in _groups[i].members:
					if is_instance_valid(member) and member.visible:
						_hidden_members.append_array(PropBreak.break_blades(member))
	# Low classes keep all sections attached to the core body. These mass weights are presentation estimates.
	_groups[0].mass = _core_body.mass
	_groups[0].base_velocity = safe_velocity
	_groups[0].base_angular_velocity = safe_angular
	# Keep the intact core free of artificial separation impulses. Delayed parts inherit
	# its physical point velocity, then consume only their share of the one scatter budget.
	_groups[0].scatter_energy_j = 0.0
	_groups[0].severity_scale = severity_scale
	_apply_launch(_core_body, _groups[0], pose, safe_velocity, safe_angular, cg_model, true)
	_started = true
	_activate_due_groups()


## Detached groups share a short release window. Contact-triggered breaks
## bypass the timer and activate directly on impact.
func _activate_due_groups() -> void:
	_next_release_s = INF
	for i in range(1, _groups.size()):
		var group: Dictionary = _groups[i]
		if not bool(group.get("detached", false)) or bool(group.activated):
			continue
		var due := float(group.due_s)
		if _elapsed_s >= due:
			_activate_group(i)
		else:
			_next_release_s = minf(_next_release_s, due)


## Freeze visual bodies and delayed release timers while the sim pause menu is open.
func set_paused(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	for body in _bodies:
		if body == null or not body.visible:
			continue
		if paused:
			body.set_meta("wreck_pause_linear", body.linear_velocity)
			body.set_meta("wreck_pause_angular", body.angular_velocity)
			body.set_meta("wreck_pause_sleeping", body.sleeping)
			body.freeze = true
		else:
			var was_sleeping: bool = bool(body.get_meta("wreck_pause_sleeping", false))
			body.freeze = false
			body.linear_velocity = _finite_vector(body.get_meta("wreck_pause_linear", Vector3.ZERO))
			body.angular_velocity = _finite_vector(body.get_meta("wreck_pause_angular", Vector3.ZERO))
			body.sleeping = was_sleeping
	_queue_c3_contact_release()


## Return the mesh twin and pooled bodies to a clean pre-crash state.
func reset() -> void:
	_run_generation += 1
	_c3_contact_release_pending = false
	_c3_contact_exposure_index_j = 0.0
	_invalidate_all_shadow_cache()
	# SA-20: no stale light share or plane opacity carries into the next crash.
	_shadow_drawn_alpha.fill(-1.0)
	_shadow_base_alpha.fill(0.0)
	if _bodies.is_empty():
		_started = false
		_paused = false
		_last_group_weight_total = 0.0
		return
	for body in _bodies:
		if body == null:
			continue
		body.freeze = true
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.sleeping = true
		body.visible = false
		body.collision_layer = 0
		body.collision_mask = 0
		body.global_transform = Transform3D.IDENTITY
		var body_index := _bodies.find(body)
		if body_index >= 0 and body_index < _shadows.size():
			_shadows[body_index].visible = false
	if _twin != null and is_instance_valid(_twin):
		_member_records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a.parent.get_instance_id() == b.parent.get_instance_id():
				return int(a.index) < int(b.index)
			return int(a.parent.get_instance_id()) < int(b.parent.get_instance_id())
		)
		for record: Dictionary in _member_records:
			var node: Node3D = record.node
			var original_parent: Node = record.parent
			if not is_instance_valid(node) or not is_instance_valid(original_parent):
				continue
			if node.get_parent() != original_parent:
				node.reparent(original_parent, false)
			node.transform = record.transform
			original_parent.move_child(node, mini(int(record.index), original_parent.get_child_count() - 1))
		if _twin.get_parent() != self:
			_twin.reparent(self, false)
		_twin.transform = Transform3D.IDENTITY
		_twin.visible = false
		for pair: Dictionary in _pose_sources:
			pair.copy.transform = pair.rest
		for record: Dictionary in _reveal_nodes:
			if is_instance_valid(record.node):
				(record.node as Node3D).visible = false
	_started = false
	_paused = false
	_elapsed_s = 0.0
	_next_release_s = INF
	_active_body_count = 0
	_secondary_count = 0
	_secondary_lockout_s = 0.0
	_max_speed_seen_mps = 0.0
	_scatter_energy_j = 0.0
	_normal_impact_energy_estimate_j = 0.0
	_scatter_energy_fraction = 0.0
	_energy_estimate_source = "unavailable"
	if not _prepared_groups.is_empty():
		_groups = _copy_groups(_prepared_groups)
	_core_body = null
	_last_class_level = -1
	_last_mass_kg = 0.0
	_last_group_weight_total = 0.0
	_last_component_hint = ""
	_last_cg_model = Vector3.ZERO
	_release_kinds = []
	PropBreak.restore(_hidden_members)
	_hidden_members.clear()
	_prop_broken = false
	_section_masses = {}
	for body in _bodies:
		if body != null:
			body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_AUTO
	_has_contact = false
	_contact_model = Vector3.ZERO
	_core_mass_kg = 0.0
	_core_moment_model = Vector3.ZERO
	_core_origin_model = Vector3.ZERO
	if not _shape_nodes.is_empty():
		_shape_nodes[0].position = Vector3.ZERO
	_ground_ref_point = Vector3.ZERO
	_ground_ref_normal = Vector3.UP
	_apply_ground_plane()


func get_stats() -> Dictionary:
	var sleeping := 0
	for body in _bodies:
		if body.visible and body.sleeping:
			sleeping += 1
	return {
		"prepared": _twin != null,
		"started": _started,
		"paused": _paused,
		"pool_size": _bodies.size(),
		"contact_shadow_count": _shadows.size(),
		"active_body_count": _active_body_count,
		"detached_group_count": _detached_group_count(),
		"sleeping_body_count": sleeping,
		"fragment_groups": _group_names(),
		"elapsed_s": _elapsed_s,
		"secondary_impacts": _secondary_count,
		"max_speed_seen_mps": _max_speed_seen_mps,
		"scatter_energy_j": _scatter_energy_j,
		"normal_impact_energy_estimate_j": _normal_impact_energy_estimate_j,
		"scatter_energy_fraction": _scatter_energy_fraction,
		"energy_estimate_source": _energy_estimate_source,
		"secondary_impact_strength_unit": "J",
		"c3_contact_exposure_index_j": _c3_contact_exposure_index_j,
		"c3_contact_exposure_unit": "provisional relative kinetic-energy index J",
		"c3_contact_exposure_kind": "cosmetic post-crash exposure index; not measured dissipated energy",
		"c3_contact_release_thresholds_j": C3_CONTACT_RELEASE_THRESHOLDS_J.duplicate(),
		"c3_contact_release_pending": _c3_contact_release_pending,
		"class_level": _last_class_level,
		"mass_kg": _last_mass_kg,
		"component_hint": _last_component_hint,
		"release_kinds": _release_kinds.duplicate(),
		"contact_point_model": _contact_model if _has_contact else null,
		"cg_model": _last_cg_model
	}


func stats() -> Dictionary:
	return get_stats()


func active_body_count() -> int:
	return _active_body_count


func sleeping_body_count() -> int:
	return int(get_stats().sleeping_body_count)


## CAM-27: the core wreck's centre (render), for cameras; null before start and after reset. Read-only.
func core_position() -> Variant:
	if not _started or _core_body == null or not is_instance_valid(_core_body) or not _core_body.is_inside_tree():
		return null
	return _core_body.global_position


func _process(delta: float) -> void:
	if _shadow_policy_revision != ShadowSettings.revision:
		apply_shadow_policy()
	if not _started:
		return
	if _paused:
		_refresh_shadow_light() # the camera and the light can still change
		return
	var dt := maxf(_finite_number(delta, 0.0), 0.0)
	_elapsed_s += dt
	_secondary_lockout_s = maxf(0.0, _secondary_lockout_s - dt)
	# Reuse the core's collision monitor. A bounce, falling piece or scrape
	# against a building must not extend the track across empty ground.
	if _last_class_level > 0 and _elapsed_s >= _next_slide_s and not _core_body.sleeping:
		_next_slide_s = _elapsed_s + SLIDE_INTERVAL_S
		var slide := _core_body.linear_velocity.slide(_ground_normal_world())
		if slide.length_squared() >= MIN_SLIDE_MPS * MIN_SLIDE_MPS and _ground in _core_body.get_colliding_bodies():
			ground_slide.emit(_core_body.global_position, slide)
	if _elapsed_s >= _next_release_s:
		_activate_due_groups()
	for i in _bodies.size():
		var body := _bodies[i]
		if body.visible:
			var speed_sq := body.linear_velocity.length_squared()
			if is_finite(speed_sq):
				_max_speed_seen_mps = maxf(_max_speed_seen_mps, sqrt(speed_sq))
		if _shadow_policy_enabled and (body.visible or _shadow_cache_valid[i] != 0):
			_update_contact_shadow(i)
	_refresh_shadow_light()


func _ensure_pool() -> void:
	if _ground == null:
		_ground = StaticBody3D.new()
		_ground.name = "WreckGroundOnly"
		_ground.collision_layer = DEBRIS_LAYER
		_ground.collision_mask = 0
		var ground_shape := CollisionShape3D.new()
		ground_shape.name = "WreckPlaneShape"
		var plane := WorldBoundaryShape3D.new()
		plane.plane = Plane(Vector3.UP, 0.0)
		ground_shape.shape = plane
		_ground.add_child(ground_shape)
		add_child(_ground)
		_ground.global_transform = Transform3D.IDENTITY
	if _shadow_mesh == null:
		_shadow_mesh = PlaneMesh.new()
		_shadow_mesh.size = Vector2.ONE
	while _bodies.size() < MAX_BODIES:
		var body := RigidBody3D.new()
		body.name = "WreckPool_%02d" % _bodies.size()
		body.mass = 0.1
		body.gravity_scale = 1.0
		body.linear_damp = AIR_LINEAR_DAMP
		body.angular_damp = AIR_ANGULAR_DAMP
		body.can_sleep = true
		body.continuous_cd = true
		body.contact_monitor = true
		body.max_contacts_reported = 4
		body.collision_layer = 0
		body.collision_mask = 0
		body.freeze = true
		body.visible = false
		var shape_node := CollisionShape3D.new()
		shape_node.name = "WreckBox"
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * MIN_BOX_EDGE_M
		shape_node.shape = box
		body.add_child(shape_node)
		body.body_entered.connect(_on_body_entered.bind(body))
		add_child(body)
		_bodies.append(body)
		_shape_nodes.append(shape_node)
		_shadow_cache_valid.append(0)
		_shadow_cache_transforms.append(Transform3D.IDENTITY)
		_shadow_cache_shape_sizes.append(Vector3.ZERO)
		_shadow_base_alpha.append(0.0)
		_shadow_drawn_alpha.append(-1.0)
		var shadow := MeshInstance3D.new()
		shadow.name = "WreckContactShadow_%02d" % _shadows.size()
		shadow.mesh = _shadow_mesh
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadow.visible = false
		var shadow_material := _make_shadow_material()
		shadow.material_override = shadow_material
		add_child(shadow)
		_shadows.append(shadow)
		_shadow_materials.append(shadow_material)


func _clear_prepared_copy() -> void:
	if _twin != null and is_instance_valid(_twin):
		_twin.free()
	_twin = null
	construction = ""
	_pose_sources.clear()
	_cluster_kernel = null
	_premium_parts = false
	_groups.clear()
	_prepared_groups.clear()
	_member_records.clear()
	_selected_roots.clear()


func _collect_fragment_groups(node: Node) -> void:
	var groups_by_kind: Dictionary = {}
	_collect_candidate_nodes(_twin, groups_by_kind)
	for kind in GROUP_ORDER:
		var members: Array = groups_by_kind.get(kind, [])
		if members.is_empty():
			continue
		var has_mesh := false
		for member: Node3D in members:
			if _subtree_has_mesh(member):
				has_mesh = true
				break
		if has_mesh:
			# CR-09e: members of one kind that do not touch are separate parts (a nose leg and the main strap are
			# not one rigid V); members whose boxes overlap (a strap and its wheels) stay one body.
			var clusters := _connected_members(members)
			for c in clusters.size():
				_groups.append({"kind": kind, "members": clusters[c], "key": kind if c == 0 else "%s#%d" % [kind, c]})
			for member: Node3D in members:
				_selected_roots.append(member)
	# Preserve all remaining copied nodes and hinges inside the central airframe body.
	var whole := {"has": false, "bounds": AABB()}
	_collect_mesh_bounds(_twin, _twin, [], whole)
	_whole_bounds = whole.bounds if bool(whole.has) else AABB(Vector3(-0.15, -0.1, -0.4), Vector3(0.3, 0.2, 0.8))
	var core_bounds := {"has": false, "bounds": AABB()}
	_collect_mesh_bounds(_twin, _twin, _selected_roots, core_bounds)
	if not bool(core_bounds.has):
		core_bounds.bounds = AABB(Vector3(-0.15, -0.1, -0.4), Vector3(0.3, 0.2, 0.8))
	_core_bounds = core_bounds.bounds
	var core_center: Vector3 = core_bounds.bounds.get_center()
	var records: Array[Dictionary] = [{
		"kind": "core",
		"members": [],
		"bounds": core_bounds.bounds,
		"center": core_center,
		"due_s": 0.0,
		"activated": false,
	}]
	for group: Dictionary in _groups:
		var aggregate := {"has": false, "bounds": AABB()}
		var member_bounds: Array = [] # CR-09d1: each member's own box (a nose leg and a main leg are not one block)
		for member: Node3D in group.members:
			var nested := _selected_roots.filter(func(n: Node) -> bool: return n != member) # CR-09f: a nested part's box is its own
			var own := {"has": false, "bounds": AABB()}
			_collect_mesh_bounds(member, _twin, nested, own)
			if bool(own.has):
				member_bounds.append(own.bounds)
				aggregate.bounds = (aggregate.bounds as AABB).merge(own.bounds) if bool(aggregate["has"]) else own.bounds
				aggregate.has = true
		if not bool(aggregate.has):
			continue
		var bounds: AABB = aggregate.bounds
		records.append({
			"kind": group.kind,
			"key": group.get("key", group.kind),
			"volume": maxf(bounds.get_volume(), 1.0e-9),
			"members": group.members,
			"mount": group.members[0].get_meta(&"crash_carrier", "") if group.members.size() == 1 else "",
			"member_bounds": member_bounds,
			"bounds": bounds,
			"center": bounds.get_center(),
			"due_s": float(GROUP_DELAYS_S.get(group.kind, 0.1)),
			"activated": false,
		})
	_groups = records
	# CR-09e: same-kind parts share their kind's weight by box volume.
	_key_share.clear()
	var kind_volume := {}
	for i in range(1, _groups.size()):
		kind_volume[_groups[i].kind] = float(kind_volume.get(_groups[i].kind, 0.0)) + float(_groups[i].volume)
	for i in range(1, _groups.size()):
		_key_share[_groups[i].key] = float(_groups[i].volume) / float(kind_volume[_groups[i].kind])
	_member_records.clear()
	for group: Dictionary in _groups:
		for member: Node3D in group.members:
			_member_records.append({
				"node": member,
				"parent": member.get_parent(),
				"index": member.get_index(),
				"transform": member.transform,
			})


## FW-35b: add-on nodes (the night kit's lights) that name the part they are mounted on ride with that part in the
## twin. A host replaced by the section splitter no longer exists; that light stays on the airframe body.
const FOLLOW_META := "crash_follow"
const NO_BOUNDS_META := "crash_no_bounds"

func _mount_followers(twin: Node3D) -> void:
	var followers: Array = []
	for node in twin.find_children("*", "Node3D", true, false):
		if node.has_meta(FOLLOW_META):
			followers.append(node)
	for node: Node3D in followers:
		var host := twin.get_node_or_null(node.get_meta(FOLLOW_META) as NodePath) as Node3D
		if host != null and host != node.get_parent():
			node.reparent(host, true)


func _collect_reveal_nodes(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D and child.has_meta(REVEAL_META):
			(child as Node3D).visible = false
			_reveal_nodes.append({node = child, kind = String(child.get_meta(REVEAL_META))})
		_collect_reveal_nodes(child)


func _reveal(kind: String) -> void:
	for record: Dictionary in _reveal_nodes:
		if String(record.kind) == kind and is_instance_valid(record.node):
			(record.node as Node3D).visible = true


## CR-09e: union of members whose mesh boxes touch (within CONNECT_MARGIN_M), in member order; deterministic.
const CONNECT_MARGIN_M := 0.02

func _connected_members(members: Array) -> Array:
	var boxes: Array = []
	for member: Node3D in members:
		var own := {"has": false, "bounds": AABB()}
		_collect_mesh_bounds(member, _twin, [], own)
		boxes.append((own.bounds as AABB).grow(CONNECT_MARGIN_M) if bool(own.has) else null)
	var label := PackedInt32Array()
	if _cluster_kernel != null and boxes.size() > 1:
		label = _cluster_kernel.call(&"wreck_cluster_labels", boxes)
	if label.size() != boxes.size():
		label = _cluster_labels(boxes)
	var order: Array = []
	var clusters: Array = []
	var boxless: Array = [] # hidden detail (e.g. fracture splinters) rides with the kind's first part
	for i in members.size():
		if boxes[i] == null:
			boxless.append(members[i])
			continue
		var at := order.find(label[i])
		if at < 0:
			order.append(label[i])
			clusters.append([members[i]])
		else:
			clusters[at].append(members[i])
	if clusters.is_empty():
		return [boxless] if not boxless.is_empty() else []
	clusters[0].append_array(boxless)
	return clusters


## Reference for older packages and platforms without the optional native kernel.
static func _cluster_labels(boxes: Array) -> PackedInt32Array:
	var label := PackedInt32Array()
	for i in boxes.size(): label.append(i if boxes[i] != null else -1)
	for i in boxes.size():
		if boxes[i] == null: continue
		for j in range(i + 1, boxes.size()):
			if boxes[j] == null or label[i] == label[j]: continue
			if (boxes[i] as AABB).intersects(boxes[j]):
				var keep := mini(label[i], label[j])
				var drop := maxi(label[i], label[j])
				for k in boxes.size():
					if label[k] == drop: label[k] = keep
	return label


func _collect_candidate_nodes(node: Node, groups_by_kind: Dictionary) -> void:
	for child in node.get_children():
		if child is Node3D:
			var part_kind := _section_of(child)
			if not part_kind.is_empty() and part_kind != CORE_SECTION:
				if not groups_by_kind.has(part_kind):
					groups_by_kind[part_kind] = []
				groups_by_kind[part_kind].append(child)
				# A selected model subtree already contains its wing, tail, propeller or gear meshes; only parts it
				# names explicitly (a hinged aileron in a wing half, a wheel on a leg) become their own sections.
				_collect_nested_explicit(child, groups_by_kind, part_kind)
				continue
		_collect_candidate_nodes(child, groups_by_kind)


func _collect_nested_explicit(node: Node, groups_by_kind: Dictionary, parent_kind: String) -> void:
	for child in node.get_children():
		var owner_kind := parent_kind
		if child is Node3D and _has_explicit_section(child):
			var kind := _section_of(child)
			if not kind.is_empty() and kind != CORE_SECTION and (not _premium_parts or kind != parent_kind):
				if not groups_by_kind.has(kind):
					groups_by_kind[kind] = []
				groups_by_kind[kind].append(child)
				owner_kind = kind
		_collect_nested_explicit(child, groups_by_kind, owner_kind)


func _has_explicit_section(node: Node) -> bool:
	var extras: Variant = node.get_meta("extras") if node.has_meta("extras") else null
	return node.has_meta(SECTION_OVERRIDE) or node.has_meta(SECTION_META) or (extras is Dictionary and (extras as Dictionary).has(SECTION_EXTRAS_KEY))


## CR-09c: the crash section of a twin node: glTF extras, then builder/splitter meta, then the name rules.
## An unknown explicit name is reported once and ignored (the name rules still apply).
func _section_of(node: Node) -> String:
	var explicit := ""
	var extras: Variant = node.get_meta("extras") if node.has_meta("extras") else null
	if node.has_meta(SECTION_OVERRIDE):
		explicit = String(node.get_meta(SECTION_OVERRIDE))
	elif extras is Dictionary and (extras as Dictionary).has(SECTION_EXTRAS_KEY):
		explicit = String(extras[SECTION_EXTRAS_KEY])
	elif node.has_meta(SECTION_META):
		explicit = String(node.get_meta(SECTION_META))
	if not explicit.is_empty():
		if explicit == CORE_SECTION or GROUP_ORDER.has(explicit):
			return explicit
		push_warning("Wreck: unknown crash section '%s' on %s" % [explicit, node.name])
	return _fragment_kind(String(node.name))


func _fragment_kind(raw_name: String) -> String:
	var name := raw_name.to_lower()
	if name == "wing_frame_left" or name == "wing_left" or name.begins_with("wing_left_") or name == "aileron_frame_left":
		return "wing_left"
	if name == "wing_frame_right" or name == "wing_right" or name.begins_with("wing_right_") or name == "aileron_frame_right":
		return "wing_right"
	if name == "wing" or name == "wing_frame":
		return "wing_center"
	if name == "tail_frame" or name == "stab" or name.begins_with("stab_") or name == "elevator_hinge":
		return "horizontal_tail"
	if name == "fin_frame" or name == "fin" or name == "rudder_hinge" or name == "ventral_fin" or name == "rudder":
		return "vertical_tail"
	if name == "engine_assembly" or name == "engine" or name == "motor_assembly":
		return "engine"
	if name == "propeller":
		return "propeller"
	if name == "canopy" or name == "canopy_frame":
		return "canopy"
	if name.begins_with("main_gear") or name.begins_with("nose_gear") or name.begins_with("landing_gear") or name.begins_with("wheel_") or name == "tail_skid":
		return "gear"
	return ""


func _build_group_records() -> void:
	# Group construction currently occurs while preparing the hidden twin; keep a small defensive cap.
	if _groups.size() > MAX_BODIES - 1:
		_groups.resize(MAX_BODIES - 1)


func _configure_pool_shapes() -> void:
	for i in range(_bodies.size()):
		var body := _bodies[i]
		body.freeze = true
		body.visible = false
		body.collision_layer = 0
		body.collision_mask = 0
		_shadows[i].visible = false
		if i < _groups.size():
			var bounds: AABB = _groups[i].bounds
			_set_shape_bounds(i, bounds)
		else:
			_set_shape_bounds(i, AABB(Vector3.ZERO, Vector3.ONE * MIN_BOX_EDGE_M))
		_shape_nodes[i].position = Vector3.ZERO


func _activate_group(index: int) -> void:
	if index <= 0 or index >= _groups.size() or _core_body == null:
		return
	var group: Dictionary = _groups[index]
	if bool(group.activated):
		return
	var body: RigidBody3D = _bodies[index]
	_reveal(String(group.kind))
	var aircraft_pose: Transform3D = _core_body.global_transform * _twin.transform
	var center: Vector3 = group.center
	# CR-AUD-07/08: one ownership transaction. Mass, first moment and box leave the core together; both bodies take
	# the rigid point velocity at their own new centre of mass, v = v_COM + ω × (r − r_COM). Without a scatter
	# impulse this conserves mass, first moment and linear momentum exactly.
	var section_mass := maxf(_finite_number(group.get("mass", 0.0), 0.0), 0.0)
	var section_moment: Vector3 = group.get("moment", center * section_mass)
	var omega := _core_body.angular_velocity
	var section_velocity := _core_body.linear_velocity
	if bool(group.get("on_core", false)) and _core_mass_kg > 0.0:
		var available := _core_mass_kg - MIN_SECTION_MASS_KG
		if section_mass > available:
			# Infeasible allocation (floors on a tiny airframe): the core keeps its floor; the section keeps its centre.
			var keep := maxf(available, 0.0) / section_mass if section_mass > 0.0 else 0.0
			section_mass *= keep
			section_moment *= keep
		var core_com := _core_moment_model / _core_mass_kg
		var remaining_mass := _core_mass_kg - section_mass
		var remaining_moment := _core_moment_model - section_moment
		var basis := aircraft_pose.basis
		if section_mass > 0.0:
			section_velocity += omega.cross(basis * (section_moment / section_mass - core_com))
		var remaining_velocity := _core_body.linear_velocity
		if remaining_mass > 0.0:
			remaining_velocity += omega.cross(basis * (remaining_moment / remaining_mass - core_com))
		_core_mass_kg = remaining_mass
		_core_moment_model = remaining_moment
		_core_body.mass = maxf(remaining_mass, MIN_SECTION_MASS_KG)
		_set_center_of_mass(_core_body, remaining_moment, remaining_mass, _core_origin_model)
		_core_body.linear_velocity = remaining_velocity
		_groups[0].mass = _core_body.mass
		group.on_core = false
		_groups[index] = group
		_configure_core_shapes()
	group.mass = section_mass
	group.moment = section_moment
	_groups[index] = group
	_set_shape_bounds(index, group.bounds)
	body.global_transform = aircraft_pose * Transform3D(Basis.IDENTITY, center)
	body.mass = maxf(section_mass, MIN_SECTION_MASS_KG * 0.01)
	_set_center_of_mass(body, section_moment, section_mass, center)
	for member: Node3D in group.members:
		if is_instance_valid(member):
			member.reparent(body, true)
	_apply_launch(body, group, aircraft_pose, section_velocity, omega, Vector3.ZERO, false)


func _apply_launch(body: RigidBody3D, group: Dictionary, aircraft_pose: Transform3D, inherited_velocity: Vector3, inherited_angular: Vector3, cg_model: Vector3, is_core: bool) -> void:
	body.visible = true
	body.collision_layer = DEBRIS_LAYER
	body.collision_mask = DEBRIS_LAYER
	body.freeze = _paused
	body.sleeping = false
	body.can_sleep = true
	body.linear_damp = AIR_LINEAR_DAMP
	body.angular_damp = AIR_ANGULAR_DAMP
	var center: Vector3 = group.center
	# CR-AUD-06: a rigid body's linear velocity is its centre-of-mass velocity, so the core takes the incoming motion
	# at its own (inventory) centre of mass, not at its box centre. Sections arrive with their COM velocity already.
	var com_model := _core_moment_model / _core_mass_kg if is_core and _core_mass_kg > 0.0 else center
	var world_offset: Vector3 = aircraft_pose.basis * (com_model - cg_model)
	var point_velocity: Vector3 = inherited_velocity + inherited_angular.cross(world_offset) if is_core else inherited_velocity
	body.linear_velocity = _clamp_vector(_finite_vector(point_velocity), MAX_POINT_SPEED_MPS)
	body.angular_velocity = _clamp_vector(_finite_vector(inherited_angular), MAX_ANGULAR_SPEED_RAD_S)
	body.set_meta("wreck_group_kind", group.kind)
	var scatter_energy := maxf(_finite_number(group.get("scatter_energy_j", 0.0), 0.0), 0.0)
	if scatter_energy > 0.0 and body.mass > 0.0:
		var outward: Vector3 = (aircraft_pose.basis * (center - _groups[0].center)).normalized()
		if outward.length_squared() < 0.01:
			outward = Vector3.UP
		var variation := Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(-0.08, 0.20), _rng.randf_range(-0.18, 0.18))
		# CR-09b: debris trails along the horizontal momentum instead of bursting from the core centre.
		var travel := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
		var lead: Vector3 = outward
		if travel.length_squared() > 1.0:
			lead = travel.normalized() + outward * SCATTER_OUTWARD_SHARE + Vector3.UP * SCATTER_LIFT_SHARE
		var direction: Vector3 = (lead + aircraft_pose.basis * variation).normalized()
		if direction.length_squared() > 0.5:
			var before_velocity := body.linear_velocity
			var parallel_speed := before_velocity.dot(direction)
			var delta_speed := sqrt(parallel_speed * parallel_speed + 2.0 * scatter_energy / body.mass) - parallel_speed
			body.linear_velocity = _clamp_vector(before_velocity + direction * minf(delta_speed, MAX_SCATTER_SPEED_MPS), MAX_POINT_SPEED_MPS)
			var actual_delta_energy := 0.5 * body.mass * (body.linear_velocity.length_squared() - before_velocity.length_squared())
			_scatter_energy_j += maxf(actual_delta_energy, 0.0)
	body.linear_velocity = _clamp_vector(body.linear_velocity, MAX_POINT_SPEED_MPS)
	_limit_ground_rebound(body)
	_max_speed_seen_mps = maxf(_max_speed_seen_mps, body.linear_velocity.length())
	if not bool(group.get("activated", false)):
		group.activated = true
		_active_body_count += 1
	_groups[0 if is_core else _group_index_for_body(body)] = group


## CR-09d1: distributes each inventory box {mass, center, size} (model frame) over the section bounds by per-axis overlap
## (a zero-size axis counts as inside or outside); what no section holds stays with the core. Every section keeps at
## least MIN_SECTION_MASS_KG, taken from the core, so the total is conserved exactly. Empty input → {}.
func _inventory_masses(boxes: Variant, total_mass: float) -> Dictionary:
	if not boxes is Array or (boxes as Array).is_empty():
		return {}
	var out := {"core": {mass = 0.0, moment = Vector3.ZERO}}
	var sum := 0.0
	for box: Dictionary in boxes:
		var mass := float(box.get("mass", 0.0))
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var size: Vector3 = box.get("size", Vector3.ZERO)
		if not is_finite(mass) or mass <= 0.0:
			continue
		sum += mass
		var fractions := {}
		var assigned := 0.0
		for i in range(1, _groups.size()):
			var f := 0.0
			for member_box: AABB in _groups[i].get("member_bounds", [_groups[i].bounds]):
				f += _overlap_fraction(center, size, _inventory_region(member_box))
			f = minf(f, 1.0)
			if f > 0.0:
				fractions[String(_groups[i].key)] = f
				assigned += f
		var scale := 1.0 / assigned if assigned > 1.0 else 1.0 # overlapping section bounds never create mass
		for kind: String in fractions:
			_add_mass(out, kind, mass * float(fractions[kind]) * scale, center)
		_add_mass(out, "core", mass * (1.0 - minf(assigned, 1.0)), center)
	if not is_finite(sum) or sum <= 0.0:
		return {}
	# Scale to the simulation's mass (the inventory defines it; guard rounding) and apply the per-section floor.
	var k := total_mass / sum
	for kind: String in out:
		out[kind].mass *= k
		out[kind].moment *= k
	for i in range(1, _groups.size()):
		var kind := String(_groups[i].key)
		if not out.has(kind):
			out[kind] = {mass = 0.0, moment = Vector3.ZERO}
		var missing := MIN_SECTION_MASS_KG - float(out[kind].mass)
		if missing > 0.0:
			out[kind].mass += missing
			out[kind].moment += Vector3(_groups[i].center) * missing
			out.core.mass -= missing
			out.core.moment -= Vector3(_groups[i].center) * missing
	return out


static func _inventory_region(box: AABB) -> AABB:
	var grown := box
	for axis in 3:
		var pad := maxf(INVENTORY_MARGIN_M, 0.5 * (INVENTORY_MIN_THICKNESS_M - box.size[axis]))
		grown.position[axis] -= pad
		grown.size[axis] += 2.0 * pad
	return grown


static func _overlap_fraction(center: Vector3, size: Vector3, bounds: AABB) -> float:
	var fraction := 1.0
	for axis in 3:
		var lo := center[axis] - 0.5 * size[axis]
		var hi := center[axis] + 0.5 * size[axis]
		var b_lo := bounds.position[axis]
		var b_hi := bounds.end[axis]
		if size[axis] <= 1.0e-6:
			fraction *= 1.0 if center[axis] >= b_lo and center[axis] <= b_hi else 0.0
		else:
			fraction *= clampf((minf(hi, b_hi) - maxf(lo, b_lo)) / size[axis], 0.0, 1.0)
	return fraction


static func _add_mass(out: Dictionary, kind: String, mass: float, at: Vector3) -> void:
	if mass <= 0.0:
		return
	if not out.has(kind):
		out[kind] = {mass = 0.0, moment = Vector3.ZERO}
	out[kind].mass += mass
	out[kind].moment += at * mass


func _section_mass(kind: String, total_mass: float, total_weight: float) -> float:
	if _section_masses.has(kind):
		return maxf(float(_section_masses[kind].mass), MIN_SECTION_MASS_KG)
	return maxf(total_mass * _group_weight(kind) / maxf(total_weight, 0.0001), MIN_SECTION_MASS_KG)


## CR-09e/f: a released section carries the parts fixed to it (CARRIERS) whether or not they were struck themselves:
## their members, box, mass and weight join its group and their own bodies stay unused. C4 destroys every joint.
func _carry_attached(class_level: int) -> void:
	if class_level >= 4:
		return
	for rule in CARRIERS:
		for c in range(1, _groups.size()):
			var carrier: Dictionary = _groups[c]
			if String(carrier.kind) != String(rule[0]) or not bool(carrier.detached) or bool(carrier.get("carried", false)):
				continue
			var reach: AABB = (carrier.bounds as AABB).grow(CARRY_TOUCH_M)
			var members: Array = carrier.members.duplicate()
			var bounds: AABB = carrier.bounds
			var carried: Array = carrier.get("carried_keys", []).duplicate()
			for i in range(1, _groups.size()):
				var part: Dictionary = _groups[i]
				if i == c or bool(part.get("carried", false)):
					continue
				# A wing-mounted retract follows its own panel unless the
				# impact separately released the leg. Never infer this by proximity.
				var mounted: bool = part.get("mount", "") == carrier.kind and not bool(part.detached)
				if not mounted and not (rule[1] as Array).has(String(part.kind)):
					continue
				if not reach.intersects(part.bounds):
					continue
				members.append_array(part.members)
				bounds = bounds.merge(part.bounds)
				carried.append(String(part.key))
				carried.append_array(part.get("carried_keys", []))
				part.detached = false
				part.carried = true
				_groups[i] = part
			carrier.members = members
			carrier.bounds = bounds
			carrier.center = bounds.get_center()
			carrier.carried_keys = carried
			_groups[c] = carrier
			_set_shape_bounds(c, bounds)


func _group_mass(group: Dictionary, total_mass: float, total_weight: float) -> float:
	var mass := _section_mass(String(group.key), total_mass, total_weight)
	for key: String in group.get("carried_keys", []):
		mass += _section_mass(key, total_mass, total_weight)
	return mass


func _group_moment(group: Dictionary) -> Variant:
	var moment: Variant = _section_moment(String(group.key))
	if moment == null:
		return null
	for key: String in group.get("carried_keys", []):
		var extra: Variant = _section_moment(key)
		if extra == null:
			return null
		moment = Vector3(moment) + Vector3(extra)
	return moment


func _group_weight_with_carried(group: Dictionary) -> float:
	var weight := _group_weight(String(group.key))
	for key: String in group.get("carried_keys", []):
		weight += _group_weight(key)
	return weight


func _section_moment(kind: String) -> Variant:
	return Vector3(_section_masses[kind].moment) if _section_masses.has(kind) else null


## CR-09d1: a body's centre of mass at its inventory moment (model frame), relative to the body origin `origin`.
static func _set_center_of_mass(body: RigidBody3D, moment: Variant, mass: float, origin: Vector3) -> void:
	if moment == null or mass <= 0.0:
		body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_AUTO
		return
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(moment) / mass - origin


## CR-09d2: the wreck slides and rebounds on the surface it hit (grass absorbs, paving returns a little).
func _set_ground_surface(surface: String) -> void:
	_ground_contact = Severity.surface_contact(surface)
	if _ground == null:
		return
	var material := PhysicsMaterial.new()
	material.friction = float(_ground_contact.friction)
	material.bounce = float(_ground_contact.bounce)
	_ground.physics_material_override = material


func _group_index_for_body(body: RigidBody3D) -> int:
	return _bodies.find(body)


## Weight of a section kind or of one group key ("gear#1"): same-kind groups split the kind's weight by volume.
func _group_weight(key: String) -> float:
	var kind := key.get_slice("#", 0)
	return float(GROUP_MASS_WEIGHTS.get(kind, 0.03)) * float(_key_share.get(key, 1.0))


func _scatter_energy_budget(severity: Dictionary, total_mass: float, impact_velocity: Vector3) -> float:
	var explicit_energy := -1.0
	var explicit_source := ""
	for key in ["dissipated_normal_energy_j", "normal_impact_energy_j", "normal_energy_j"]:
		if severity.has(key):
			explicit_energy = _finite_number(severity[key], -1.0)
			if explicit_energy >= 0.0:
				explicit_source = key
				break
	var normal_energy := explicit_energy
	if normal_energy < 0.0:
		var normal: Vector3 = _finite_vector(severity.get("contact_normal", Vector3.UP))
		if normal.length_squared() < 1e-6:
			normal = Vector3.UP
		else:
			normal = normal.normalized()
		var supplied_speed := _finite_number(severity.get("normal_speed_mps", -1.0), -1.0)
		var normal_speed := supplied_speed if supplied_speed >= 0.0 else absf(impact_velocity.dot(normal))
		normal_energy = 0.5 * total_mass * normal_speed * normal_speed
		_energy_estimate_source = "normal_speed_mps" if supplied_speed >= 0.0 else "cg_velocity_projection"
	else:
		_energy_estimate_source = explicit_source
	_normal_impact_energy_estimate_j = clampf(normal_energy, 0.0, 1_000_000.0)
	var requested_fraction := _finite_number(severity.get("scatter_energy_fraction", MAX_SCATTER_ENERGY_FRACTION), MAX_SCATTER_ENERGY_FRACTION)
	_scatter_energy_fraction = clampf(requested_fraction, 0.0, MAX_SCATTER_ENERGY_FRACTION)
	return minf(_normal_impact_energy_estimate_j * _scatter_energy_fraction, MAX_SCATTER_ENERGY_J)


func _make_shadow_material() -> ShaderMaterial:
	if _shadow_shader == null:
		_shadow_shader = Shader.new()
		_shadow_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float opacity : hint_range(0.0, 0.35) = 0.0;
void fragment() {
	float radius = length(UV - vec2(0.5)) * 2.0;
	float soft_edge = 1.0 - smoothstep(0.16, 1.0, radius);
	ALBEDO = vec3(0.0); // unshaded: any other colour would glow at a night exposure
	ALPHA = soft_edge * opacity;
}
"""
	var material := ShaderMaterial.new()
	material.shader = _shadow_shader
	material.set_shader_parameter("opacity", 0.0)
	return material


func _update_contact_shadow(index: int) -> void:
	if index < 0 or index >= _bodies.size() or index >= _shadows.size():
		return
	var body := _bodies[index]
	var shadow := _shadows[index]
	if not ShadowSettings.projected_enabled() or not body.visible:
		if shadow.visible:
			shadow.visible = false
		if _shadow_cache_valid[index] != 0:
			_shadow_cache_valid[index] = 0
		return
	var local := _body_local_bounds(index)
	var body_transform := body.global_transform
	var shape_size := local.size
	if _shadow_cache_valid[index] != 0 \
		and _shadow_cache_transforms[index] == body_transform \
		and _shadow_cache_shape_sizes[index] == shape_size:
		return
	var half := local.size * 0.5
	var basis := body_transform.basis
	var center: Vector3 = body_transform * local.get_center()
	var horizontal_x := absf(basis.x.x) * half.x + absf(basis.y.x) * half.y + absf(basis.z.x) * half.z
	var horizontal_z := absf(basis.x.z) * half.x + absf(basis.y.z) * half.y + absf(basis.z.z) * half.z
	var vertical_extent := absf(basis.x.y) * half.x + absf(basis.y.y) * half.y + absf(basis.z.y) * half.z
	var ground_y := _ground_y_at(center)
	var height := maxf(center.y - vertical_extent - ground_y, 0.0)
	var fade := clampf(1.0 - height / SHADOW_FADE_HEIGHT_M, 0.0, 1.0)
	var shrink := lerpf(1.0, 0.35, clampf(height / SHADOW_FADE_HEIGHT_M, 0.0, 1.0))
	var alpha := 0.22 * fade
	shadow.global_transform = Transform3D(
		Basis.IDENTITY.scaled(Vector3(maxf(horizontal_x * 2.0 + 0.35, 0.65) * shrink, 1.0, maxf(horizontal_z * 2.0 + 0.35, 0.65) * shrink)),
		Vector3(center.x, ground_y + 0.012, center.z)
	)
	_apply_shadow_alpha(index, alpha)
	_shadow_cache_transforms[index] = body_transform
	_shadow_cache_shape_sizes[index] = shape_size
	_shadow_cache_valid[index] = 1


## Both wreck families publish geometric coverage before resolving the light.
func _apply_shadow_alpha(index: int, alpha: float) -> void:
	_shadow_base_alpha[index] = alpha
	if not _started:
		_publish_shadow(index, alpha)


func _publish_shadow(index: int, shown: float) -> void:
	var visible_now := shown > 0.002
	if _shadows[index].visible != visible_now:
		_shadows[index].visible = visible_now
	if _shadow_drawn_alpha[index] != shown:
		_shadow_drawn_alpha[index] = shown
		_shadow_materials[index].set_shader_parameter("opacity", shown)


## SA-20: evaluate the native fade at each final contact, including sleeping fragments.
func _refresh_shadow_light() -> void:
	if not _started or not ShadowSettings.projected_enabled() or not is_inside_tree():
		return
	var strength := 1.0
	if shadow_strength_provider.is_valid():
		strength = clampf(float(shadow_strength_provider.call()), 0.0, 1.0)
	var sun := ShadowSettings.casting_sun(get_world_3d())
	var camera := get_viewport().get_camera_3d()
	var view := camera.global_transform.affine_inverse() if camera != null else Transform3D.IDENTITY
	for index in mini(_shadows.size(), _bodies.size()):
		if _bodies[index].visible:
			var shown := _shadow_base_alpha[index] * strength
			if shown > 0.0 and sun != null:
				var depth := -(view * _shadows[index].global_position).z if camera != null else 0.0
				shown *= ShadowCue.native_handoff_depth(depth, sun, camera)
			_publish_shadow(index, shown)


func _invalidate_shadow_cache(index: int) -> void:
	if index >= 0 and index < _shadow_cache_valid.size() and _shadow_cache_valid[index] != 0:
		_shadow_cache_valid[index] = 0


func _invalidate_all_shadow_cache() -> void:
	for index in range(_shadow_cache_valid.size()):
		_shadow_cache_valid[index] = 0


func _group_names() -> Array[String]:
	var names: Array[String] = []
	for group: Dictionary in _groups:
		names.append(String(group.kind))
	return names


func _detached_group_count() -> int:
	var count := 0
	for i in range(1, _groups.size()):
		if bool(_groups[i].get("detached", false)):
			count += 1
	return count


func _class_level(severity: Dictionary) -> int:
	var raw: Variant = severity.get("class", severity.get("severity_class", "C3"))
	if raw is int or raw is float:
		return clampi(int(raw), 0, 4)
	var label := String(raw).to_upper().strip_edges()
	if label.begins_with("C"):
		label = label.substr(1)
	return clampi(int(label) if label.is_valid_int() else 3, 0, 4)


func _component_description(severity: Dictionary) -> String:
	var description := String(severity.get("component", ""))
	var estimated: Variant = severity.get("estimated_components", [])
	if estimated is Array:
		for item in estimated:
			description += " " + String(item)
	elif estimated is Dictionary:
		for key in estimated:
			description += " " + String(key) + " " + String(estimated[key])
	return description


func _should_detach(kind: String, class_level: int, component_hint: String, localized: bool) -> bool:
	if class_level < 2 or (kind == "propeller" and _prop_broken):
		return false
	# An unavailable local part on a merged model must not cost the unrelated tail.
	if localized or class_level == 2 or not _release_kinds.is_empty():
		return _release_kinds.has(kind)
	if class_level >= 4:
		return true
	if _component_matches(kind, component_hint):
		return true
	return kind in ["wing_left", "wing_right", "wing_center", "horizontal_tail", "vertical_tail"]


## CR-09: use the two normal channels separately. The fractions of the C4 reference
## are visual estimates for spread across assemblies, never joint strengths.
## Class-only callers and the helicopter retain their own section rules.
func _graded_sections(level: int, hint: String, severity: Dictionary) -> Array:
	if level < 3 or severity.has("rotor_release_class") or not severity.has("specific_energy_j_per_kg"):
		return []
	var front := hint in ["spinner", "nose", "propeller", "engine"]
	var direct := _finite_number(severity.specific_energy_j_per_kg, 0.0)
	var heavy_slap := int(severity.get("slapdown_class", 0)) >= 3
	if level == 4:
		# A concentrated nose-in can destroy the front and both wings but leave
		# an intact aft fuselage. A severe follow-through defeats that protection.
		if front and not heavy_slap and direct <= 2.0 * Severity.C4_REFERENCE_J_PER_KG:
			return ["propeller", "engine", "canopy", "gear", "wheel", "wing_left", "wing_center", "wing_right",
				"aileron_left", "aileron_right"]
		return []
	var spread := heavy_slap or direct > 0.5 * Severity.C4_REFERENCE_J_PER_KG
	var wings := ["wing_left", "wing_center", "wing_right"]
	if front:
		var drive: Array = []
		for kind: String in ["propeller", "engine"]:
			if hint != "nose" or _forward_section(kind):
				drive.append(kind)
		# A canopy can pop off a jet or flying wing with no nose-mounted drive.
		if drive.is_empty() or spread:
			drive.append("canopy")
		return drive + wings if spread else drive
	if hint in ["belly", "fuselage", "gear"]:
		return ["gear"] + wings if spread else ["gear"]
	if hint in ["left_wing_tip", "right_wing_tip", "left_wing_root", "right_wing_root"]:
		if heavy_slap and int(severity.get("normal_class", 0)) >= 3:
			return wings
		var half := "wing_left" if hint.begins_with("left") else "wing_right"
		return [half, "wing_center"] if hint.ends_with("_root") else [half]
	if not spread:
		if hint.contains("stab"):
			return ["horizontal_tail"]
		if hint == "fin_top":
			return ["vertical_tail"]
		if hint == "canopy":
			return ["canopy"]
	return []


## The turbine/exhaust and a pusher drive can have the same section IDs as a
## tractor's motor. Resolve their position on the prepared twin, in model −Z.
func _forward_section(kind: String) -> bool:
	for group: Dictionary in _prepared_groups:
		if group.kind == kind and Vector3(group.center).z < _whole_bounds.get_center().z:
			return true
	return false


## CR-09b: sections a named struck component releases. C2 loses only the small struck part; C3 the struck
## section and its usual load-path neighbours. An empty C3 list keeps the legacy wings-and-tails set (fuselage,
## belly or unnamed hits). Presentation estimates of typical RC outcomes, not material limits.
func _release_kinds_for(class_level: int, hint: String) -> Array:
	var h := hint.replace("-", "_").replace(" ", "_")
	var kinds: Array = []
	if class_level == 2:
		if _premium_parts and h.contains("wheel"):
			kinds = ["wheel|gear"]
		elif h.contains("spinner") or h.contains("propeller") or (h.contains("nose") and _forward_section("propeller")):
			kinds = ["propeller"]
		elif h.contains("aileron"):
			kinds = ["aileron_left"] if h.contains("left") else ["aileron_right"] if h.contains("right") else ["aileron_left", "aileron_right"]
		elif h.contains("elevator"):
			kinds = ["elevator|horizontal_tail"] # "a|b": the first one this model has (a fixed elevator → its tailplane)
		elif h.contains("rudder"):
			kinds = ["rudder|vertical_tail"]
		elif h.contains("stab"):
			kinds = ["horizontal_tail"]
		elif h.contains("fin"):
			kinds = ["vertical_tail"]
		elif h.contains("canopy") or h.contains("hatch"):
			kinds = ["canopy"]
		elif h.contains("gear") or h.contains("wheel"):
			kinds = ["gear"]
	elif class_level == 3:
		if h.contains("left_wing_root"):
			kinds = ["wing_center", "wing_left"]
		elif h.contains("right_wing_root"):
			kinds = ["wing_center", "wing_right"]
		elif h.contains("left_wing") or h.contains("wing_left") or h.contains("left_tip"):
			kinds = ["wing_left"]
		elif h.contains("right_wing") or h.contains("wing_right") or h.contains("right_tip"):
			kinds = ["wing_right"]
		elif h.contains("spinner") or h.contains("propeller") or h.contains("nose") or h.contains("engine"):
			kinds = ["propeller", "engine", "canopy"]
		elif h.contains("stab") or h.contains("fin") or h.contains("tail") or h.contains("rudder") or h.contains("elevator"):
			kinds = ["horizontal_tail", "vertical_tail", "tail_boom"]
		elif h.contains("canopy"):
			kinds = ["canopy", "vertical_tail"]
		elif h.contains("gear") or h.contains("wheel"):
			kinds = ["gear", "propeller"]
	return _available_sections(kinds)


## CR-09c1: release only sections this model has. Without split wing halves the single wing section stands in.
func _available_sections(kinds: Array) -> Array:
	var present: Array = []
	for group: Dictionary in _prepared_groups:
		present.append(String(group.get("kind", "")))
	var available: Array = []
	for kind in kinds:
		var resolved := String(kind)
		for option in resolved.split("|"):
			if present.has(option):
				resolved = option
				break
		if resolved.begins_with("wing_") and not present.has(resolved) and present.has("wing_center"):
			resolved = "wing_center"
		if present.has(resolved) and not available.has(resolved):
			available.append(resolved)
	return available


func _component_matches(kind: String, component_hint: String) -> bool:
	if component_hint.is_empty():
		return false
	var normalized := component_hint.replace("-", "_").replace(" ", "_")
	if kind == "wing_left":
		return normalized.contains("left_wing") or normalized.contains("wing_left") or normalized.contains("left_tip")
	if kind == "wing_right":
		return normalized.contains("right_wing") or normalized.contains("wing_right") or normalized.contains("right_tip")
	if kind == "wing_center":
		return normalized.contains("wing")
	if kind == "horizontal_tail":
		return normalized.contains("tail") or normalized.contains("elevator") or normalized.contains("stab")
	if kind == "vertical_tail":
		return normalized.contains("fin") or normalized.contains("rudder") or normalized.contains("tail")
	if kind == "gear":
		return normalized.contains("gear") or normalized.contains("wheel")
	if kind == "propeller":
		return normalized.contains("propeller") or normalized.contains("spinner")
	return normalized.contains(kind)


func _copy_groups(source: Array[Dictionary]) -> Array[Dictionary]:
	var copies: Array[Dictionary] = []
	for group: Dictionary in source:
		var copy := group.duplicate(false)
		if copy.has("members"):
			copy["members"] = copy["members"].duplicate()
		copies.append(copy)
	return copies


func _set_shape_bounds(index: int, bounds: AABB) -> void:
	if index < 0 or index >= _shape_nodes.size():
		return
	var shape := _shape_nodes[index].shape as BoxShape3D
	shape.size = Vector3(maxf(bounds.size.x, MIN_BOX_EDGE_M), maxf(bounds.size.y, MIN_BOX_EDGE_M), maxf(bounds.size.z, MIN_BOX_EDGE_M))
	_invalidate_shadow_cache(index)


func _limit_ground_rebound(body: RigidBody3D) -> void:
	var body_index := _bodies.find(body)
	if body_index < 0:
		return
	var local := _body_local_bounds(body_index)
	var basis := body.global_transform.basis
	var half := local.size * 0.5
	var center: Vector3 = body.global_transform * local.get_center()
	var vertical_extent := absf(basis.x.y) * half.x + absf(basis.y.y) * half.y + absf(basis.z.y) * half.z
	# CR-AUD-05: measured from the supporting ground under the box, not from the field datum.
	var height := center.y - _ground_y_at(center)
	var clear_y := vertical_extent + 0.015
	if height < clear_y:
		body.global_position += Vector3.UP * minf(clear_y - height, 0.35)
	if height <= vertical_extent + 0.15 and body.linear_velocity.y < 0.0:
		body.linear_velocity.y = minf(-body.linear_velocity.y * float(_ground_contact.bounce), 5.0)


## A body's collision box in its own frame (the core's box can sit off its origin).
func _body_local_bounds(index: int) -> AABB:
	var shape_node := _shape_nodes[index]
	var size := (shape_node.shape as BoxShape3D).size
	return AABB(shape_node.position - size * 0.5, size)


## CR-AUD-09: the core's box is the bounds of its own meshes merged with every section it still carries, in the core
## body's frame; it is rebuilt at each release, so a released section's space leaves and an attached one stays covered.
## One box keeps the tuned slide/rebound behaviour of an intact wreck; per-section compound proxies are later work.
func _configure_core_shapes() -> void:
	var bounds := _core_bounds
	for part in range(1, _groups.size()):
		if bool(_groups[part].get("on_core", false)):
			bounds = bounds.merge(_groups[part].bounds)
	var own := _shape_nodes[0]
	(own.shape as BoxShape3D).size = Vector3(maxf(bounds.size.x, MIN_BOX_EDGE_M), maxf(bounds.size.y, MIN_BOX_EDGE_M), maxf(bounds.size.z, MIN_BOX_EDGE_M))
	own.position = bounds.get_center() - _core_origin_model
	_invalidate_shadow_cache(0)


## CR-AUD-05: the wreck's ground plane follows the terrain sampled under the impact (height and slope), falling back
## to the field datum without a valid sample. One plane per crash: a bounded local stand-in, not the full terrain.
func _set_ground_reference(pose: Transform3D, severity: Dictionary) -> void:
	var at: Vector3 = severity.contact_point_world if _has_contact else pose.origin
	_ground_ref_point = Vector3(at.x, 0.0, at.z)
	_ground_ref_normal = Vector3.UP
	if ground_sampler.is_valid() and at.is_finite():
		var sample: Variant = ground_sampler.call(at)
		if sample is PackedFloat64Array and (sample as PackedFloat64Array).size() == 3 \
				and is_finite(sample[0]) and is_finite(sample[1]) and is_finite(sample[2]):
			_ground_ref_point.y = float(sample[0])
			var normal := Vector3(-float(sample[2]), 1.0, float(sample[1])).normalized()
			if normal.is_finite() and normal.y > 0.2:
				_ground_ref_normal = normal
	_apply_ground_plane()


func _apply_ground_plane() -> void:
	if _ground == null:
		return
	var plane_shape := _ground.get_node("WreckPlaneShape") as CollisionShape3D
	(plane_shape.shape as WorldBoundaryShape3D).plane = Plane(_ground_ref_normal, 0.0)
	if _ground.is_inside_tree():
		_ground.global_transform = Transform3D(Basis.IDENTITY, _ground_ref_point)
	else:
		_ground.transform = Transform3D(Basis.IDENTITY, _ground_ref_point)


## Height of the wreck's ground plane under a world point.
func _ground_y_at(point: Vector3) -> float:
	return _ground_ref_point.y - (_ground_ref_normal.x * (point.x - _ground_ref_point.x) + _ground_ref_normal.z * (point.z - _ground_ref_point.z)) / _ground_ref_normal.y


func _ground_normal_world() -> Vector3:
	return _ground_ref_normal


func _on_body_entered(other: Node, fragment: RigidBody3D) -> void:
	if not _started or _paused or _secondary_lockout_s > 0.0 or not is_instance_valid(fragment):
		return
	if other == null or (other != _ground and not _is_pool_body(other) and not _is_scenery_contact(other)):
		return
	var relative_speed := fragment.linear_velocity.length()
	if other is RigidBody3D:
		relative_speed = (fragment.linear_velocity - other.linear_velocity).length()
	var energy := clampf(0.5 * fragment.mass * relative_speed * relative_speed, 0.0, 250.0)
	if energy < 0.35:
		return
	_secondary_lockout_s = 0.08
	_secondary_count += 1
	if fragment == _core_body:
		_record_c3_contact_exposure(energy)
	if other == _ground:
		ground_impact.emit(fragment.global_position, energy)
	secondary_impact.emit(fragment.global_position, energy)


func _record_c3_contact_exposure(contact_energy_j: float) -> void:
	if not _started or _paused or _last_class_level != 3:
		return
	var safe_energy := clampf(_finite_number(contact_energy_j, 0.0), 0.0, 250.0)
	_c3_contact_exposure_index_j = minf(
		_c3_contact_exposure_index_j + safe_energy,
		MAX_C3_CONTACT_EXPOSURE_INDEX_J
	)
	_queue_c3_contact_release()


func _queue_c3_contact_release() -> void:
	if _c3_contact_release_pending or not _started or _paused or _last_class_level != 3:
		return
	var index := _next_c3_contact_release_index()
	if index < 1:
		return
	var kind := String(_groups[index].kind)
	var threshold := float(C3_CONTACT_RELEASE_THRESHOLDS_J.get(kind, INF))
	if _c3_contact_exposure_index_j + 0.0001 < threshold:
		return
	_c3_contact_release_pending = true
	# body_entered is raised while the physics server may be flushing; defer tree changes.
	call_deferred("_release_pending_c3_contact_group", _run_generation)


func _release_pending_c3_contact_group(generation: int) -> void:
	if generation != _run_generation:
		return
	_c3_contact_release_pending = false
	if not _started or _paused or _last_class_level != 3 or _core_body == null:
		return
	var index := _next_c3_contact_release_index()
	if index < 1:
		return
	var group: Dictionary = _groups[index]
	var kind := String(group.kind)
	var threshold := float(C3_CONTACT_RELEASE_THRESHOLDS_J.get(kind, INF))
	if _c3_contact_exposure_index_j + 0.0001 < threshold:
		return
	var group_weight := _group_weight(String(group.get("key", kind)))
	var release_mass := _finite_number(group.get("mass", 0.0), 0.0)
	if not bool(group.get("on_core", false)) or release_mass <= 0.0 or release_mass >= _core_mass_kg:
		return
	# The release transaction moves the section's mass, moment and box out of the core; no scatter impulse is added.
	var core_group: Dictionary = _groups[0]
	core_group.undetached_weight = maxf(float(core_group.get("undetached_weight", 0.0)) - group_weight, 0.0)
	_groups[0] = core_group
	group.detached = true
	group.activated = false
	group.due_s = 0.0
	group.scatter_energy_j = 0.0
	group.severity_scale = 0.0
	_groups[index] = group
	_activate_group(index)


func _next_c3_contact_release_index() -> int:
	for kind in C3_CONTACT_RELEASE_ORDER:
		if kind == "propeller" and _prop_broken:
			continue
		for i in range(1, _groups.size()):
			var group: Dictionary = _groups[i]
			if String(group.kind) != String(kind) or bool(group.get("carried", false)):
				continue
			if bool(group.get("detached", false)) or bool(group.get("activated", false)):
				break
			return i
	return -1


## CR-AUD-10: a provisioned wreck-scenery body (LU-05 SceneryBodies) is a valid secondary contact: a static body on
## the isolated debris layer that names its authoritative obstacle. Any other body stays ignored.
func _is_scenery_contact(candidate: Node) -> bool:
	return candidate is StaticBody3D and is_instance_valid(candidate) \
		and ((candidate as StaticBody3D).collision_layer & DEBRIS_LAYER) != 0 \
		and candidate.has_meta("obstacle_id")


func _is_pool_body(candidate: Node) -> bool:
	for body in _bodies:
		if body == candidate:
			return true
	return false


func _subtree_has_mesh(node: Node) -> bool:
	if node is MeshInstance3D and node.mesh != null:
		return true
	for child in node.get_children():
		if _subtree_has_mesh(child):
			return true
	return false


func _collect_mesh_bounds(node: Node, root: Node3D, excluded: Array, aggregate: Dictionary) -> void:
	if excluded.has(node) or node.has_meta(NO_BOUNDS_META): # light quads are scaled in their shader, not boxes
		return
	if node is MeshInstance3D and node.mesh != null and node.visible:
		var local_bounds: AABB = node.get_aabb()
		var relative: Transform3D = _relative_transform_to_root(node, root)
		for corner_index in range(8):
			var corner := Vector3(
				local_bounds.position.x + (local_bounds.size.x if (corner_index & 1) != 0 else 0.0),
				local_bounds.position.y + (local_bounds.size.y if (corner_index & 2) != 0 else 0.0),
				local_bounds.position.z + (local_bounds.size.z if (corner_index & 4) != 0 else 0.0)
			)
			var point := relative * corner
			if not bool(aggregate.has):
				aggregate.bounds = AABB(point, Vector3.ZERO)
				aggregate.has = true
			else:
				aggregate.bounds = aggregate.bounds.expand(point)
	for child in node.get_children():
		_collect_mesh_bounds(child, root, excluded, aggregate)


func _relative_transform_to_root(node: Node, root: Node3D) -> Transform3D:
	var path: Array[Transform3D] = []
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			path.append((cursor as Node3D).transform)
		cursor = cursor.get_parent()
	if cursor != root:
		return Transform3D.IDENTITY
	var result := Transform3D.IDENTITY
	for i in range(path.size() - 1, -1, -1):
		result = result * path[i]
	return result


func _finite_number(value: Variant, fallback: float) -> float:
	if not (value is int or value is float):
		return fallback
	var number := float(value)
	return number if is_finite(number) else fallback


func _finite_vector(value: Vector3) -> Vector3:
	return value if is_finite(value.x) and is_finite(value.y) and is_finite(value.z) else Vector3.ZERO


func _clamp_vector(value: Vector3, maximum: float) -> Vector3:
	var safe := _finite_vector(value)
	var length_sq := safe.length_squared()
	if not is_finite(length_sq) or length_sq <= maximum * maximum:
		return safe
	return safe * (maximum / sqrt(length_sq))
