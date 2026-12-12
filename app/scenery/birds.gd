## Birds over the field (docs/plans/birds-sky-life.md, SC-BIRD-02…05 and 08; replaces SC-20's single flock). Species,
## silhouettes, gaits and closed flight circuits come from app/data/scenery/birds/birds.json; each group ("soaring",
## "small") is one MultiMesh whose species share one topology (their shapes are in CUSTOM0..3), so all birds cost two
## draws and a bird draws only its own triangles. Motion is analytic on sim_clock (sky_birds.gdshader).
## bird_director.gd decides from the committed lighting how many of each species are out; a bird that starts or stops
## flying arrives or leaves over its species' departure time (on sim_clock), never pops, and only birds that are out
## or on their way are drawn (visible_instance_count). Invalid data builds nothing and a warning names the errors.
extends RefCounted

const BirdData = preload("res://scenery/birds/bird_data.gd")
const BirdTracks = preload("res://scenery/birds/bird_tracks.gd")
const BirdPlanform = preload("res://scenery/birds/bird_planform.gd")
const BirdDirector = preload("res://scenery/birds/bird_director.gd")
const BirdsRuntime = preload("res://scenery/birds/birds_runtime.gd")
const Frames = preload("res://render/frames.gd")
const Palette = preload("res://scenery/palette.gd")
const ShaderClock = preload("res://render/shader_clock.gd")
const SHADER: Shader = preload("res://scenery/birds/sky_birds.gdshader")

const NODE_NAME := "Birds"
const SLOTS := 4 # species per MultiMesh (shader arrays, CUSTOM0..3)
const TRACK_SLOTS := 8
const SEGMENT_SLOTS := 48
const SPECIES_STRIDE := 8.0 # INSTANCE_CUSTOM.y = track + 8 * species
const HALF_WRAP_S := 512.0
const AABB_MARGIN_M := 6.0
# INSTANCE_CUSTOM.z: the bird's state. The Compatibility renderer stores MultiMesh custom data as half floats and
# truncates (measured 2026-10-24: 1000.3 reads 1000.0, 100.3 reads 100.25), so every value is exact in a half float.
const DRAWN_PRIMITIVE_LIMIT := 1000 # tools/scenery/scene_budget.json scenery_Birds
const SNAP_SUN_DEG := 2.0 # a larger sun change between commits is a jump (paused edit, restore), not time passing
const STEADY := 1500.0 # flying its circuit
const HIDDEN := 2000.0 # away (not drawn)
# departing: the half-second it started leaving, 0..1023.5; arriving: -(start + 0.5), -1024..-0.5


## The "Birds" node with one MultiMeshInstance3D per group, or null when the data is invalid.
static func build(lighting: Dictionary = {}, quality: String = "high", path: String = BirdData.DEFAULT_PATH) -> Node3D:
	var loaded: Dictionary = BirdData.load_from(path)
	if not loaded.ok:
		push_warning("birds: %s not built: %s" % [path, "; ".join(loaded.errors)])
		return null
	var root := BirdsRuntime.new()
	root.name = NODE_NAME
	var groups: Array[MultiMeshInstance3D] = []
	for group: String in BirdData.GROUPS:
		var flocks: Array[Dictionary] = []
		for f: Dictionary in loaded.flocks:
			if f.group == group:
				flocks.append(f)
		if flocks.is_empty():
			continue
		var node: MultiMeshInstance3D = _group(group, flocks, loaded.species)
		root.add_child(node)
		groups.append(node)
	root.set_meta("bird_groups", groups)
	root.set_meta("quality", quality)
	apply_lighting(root, lighting, false)
	return root


## Committed lighting → which birds fly. With `animate`, a bird whose state changes arrives or leaves over its
## species' departure time starting now (ShaderClock.last_clock); without it (build) it simply is or is not there.
## A jump of the sun (more than SNAP_SUN_DEG since the last call) or an animation that would draw more than the
## budget snaps instead. Only writes MultiMesh buffers and counts, so it is safe at the checkpoint boundary.
## `clouds` < 0 reads the rendered weather's cover.
static func apply_lighting(root: Node, lighting: Dictionary, animate: bool = true, clouds: float = -1.0) -> void:
	if root == null or not root.has_meta("bird_groups"):
		return
	var c: Dictionary = BirdDirector.conditions(lighting, str(root.get_meta("quality", "high")), clouds)
	var previous: Dictionary = root.get_meta("conditions", {})
	(root as BirdsRuntime).record_lighting(lighting, c, clouds >= 0.0)
	# A settled zero-density flock is entirely hidden. Keep its lighting current for live re-enable.
	if c.density == 0.0 and previous.get("density", -1.0) == 0.0 and not pending(root):
		return
	if animate and (previous.is_empty() or absf(float(c.sun_deg) - float(previous.sun_deg)) > SNAP_SUN_DEG):
		animate = false
	if _try_apply(root, c, animate):
		return
	# Oversized packs can still animate when their budgeted targets fit alongside departures.
	var fraction := _budget_fraction(root, c)
	if animate and fraction < 1.0 and _try_apply(root, c, true, fraction):
		return
	_try_apply(root, c, false, fraction)


static func _shares(species: Array, c: Dictionary) -> Array[float]:
	var shares: Array[float] = []
	for s: Dictionary in species:
		shares.append(BirdDirector.activity(s, c))
	return shares


## A bird enters when its hash falls below activity * density. Keep the lowest
## thresholds across both groups, so reducing density can only remove birds.
## This runs only after an over-budget update. Equal thresholds stay together.
static func _budget_fraction(root: Node, c: Dictionary) -> float:
	var costs: Array[Array] = []
	for node: MultiMeshInstance3D in root.get_meta("bird_groups"):
		var cost: int = node.get_meta("triangles")
		var shares := _shares(node.get_meta("species_data"), c)
		for item: Dictionary in node.get_meta("instances"):
			var share := shares[item.species]
			if float(item.hash) < share:
				costs.append([float(item.hash) / share, cost])
	costs.sort()
	var remaining := DRAWN_PRIMITIVE_LIMIT
	for entry: Array in costs:
		remaining -= int(entry[1])
		if remaining < 0:
			return entry[0]
	return 1.0


## Stage changed states until we know the whole layer fits. A retry must start
## from the original transitions, including departures that are reversing.
static func _try_apply(root: BirdsRuntime, c: Dictionary, animate: bool, fraction: float = 1.0) -> bool:
	var updates: Dictionary[MultiMeshInstance3D, PackedFloat32Array] = {}
	var remaining := DRAWN_PRIMITIVE_LIMIT
	for node: MultiMeshInstance3D in root.get_meta("bird_groups"):
		var species: Array = node.get_meta("species_data")
		var shares := _shares(species, c)
		var layout: Array = node.get_meta("instances")
		var states: PackedFloat32Array = node.get_meta("states")
		var changed := false
		for i: int in layout.size():
			var item: Dictionary = layout[i]
			var share := shares[item.species]
			var want: bool = float(item.hash) < share
			if fraction < 1.0 and want:
				want = float(item.hash) / share < fraction
			var state := STEADY if want else HIDDEN
			if state == states[i]:
				continue
			if animate:
				state = next_state(states[i], want, ShaderClock.last_clock, species[item.species].departure.duration)
			if state != states[i]:
				if not changed:
					states = states.duplicate() # get_meta returns the published array by reference
					changed = true
				states[i] = state
		if changed:
			updates[node] = states
		remaining -= (states.size() - states.count(HIDDEN)) * int(node.get_meta("triangles"))
		if remaining < 0:
			return false
	for node: MultiMeshInstance3D in updates:
		node.set_meta("states", updates[node])
		_write_buffer(root, node)
	return true


## Primitives the drawn birds cost (visible instances x the group's triangles).
static func drawn_primitives(root: Node) -> int:
	var total := 0
	for node: MultiMeshInstance3D in root.get_meta("bird_groups", []):
		total += node.multimesh.visible_instance_count * int(node.get_meta("triangles"))
	return total


## A bird's next state at shader clock `clock` when its species wants it out (`want`) or not. A bird already on its
## way turns round where it is: smoothstep is symmetric, so the start is set back by the time still to go.
static func next_state(state: float, want: bool, clock: float, duration: float) -> float:
	var p: float = progress(state, clock, duration)
	if want:
		if state == STEADY:
			return STEADY
		if state == HIDDEN:
			return -(_start(clock) + 0.5)
		if state >= 0.0:
			return -(_start(clock - (1.0 - p) * duration) + 0.5)
		return state
	if state == HIDDEN:
		return HIDDEN
	if state == STEADY:
		return _start(clock)
	if state < 0.0:
		return _start(clock - (1.0 - p) * duration)
	return state


## Transition progress in [0, 1] (1 = arrived or gone); STEADY and HIDDEN are complete. The clock difference is
## wrapped to [-512, 512) s, so a start a moment ahead (half-second rounding) or after a rewind waits at 0 instead of
## reading as finished (transitions last at most 300 s and settle when done).
static func progress(state: float, clock: float, duration: float) -> float:
	if state == STEADY or state == HIDDEN:
		return 1.0
	var start: float = state if state >= 0.0 else -state - 0.5
	return clampf((fposmod(clock - start + HALF_WRAP_S, ShaderClock.WRAP_S) - HALF_WRAP_S) / duration, 0.0, 1.0)


## Share of the departure offset applied (0 = on its circuit, 1 = away), as sky_birds.gdshader computes it.
static func departure_share(state: float, clock: float, duration: float) -> float:
	if state == STEADY:
		return 0.0
	if state == HIDDEN:
		return 1.0
	var eased: float = smoothstep(0.0, 1.0, progress(state, clock, duration))
	return eased if state >= 0.0 else 1.0 - eased


## Finishes transitions that have run their time (or all of them when the clock never moves, as on Home). Returns true
## when a buffer changed. Called by birds_runtime.gd every frame while a transition is pending.
static func settle(root: Node, clock: float, force: bool = false) -> bool:
	var changed := false
	var transitions := (root as BirdsRuntime).transitions
	for node: MultiMeshInstance3D in root.get_meta("bird_groups"):
		if not transitions.has(node):
			continue
		if not force and not _group_due(transitions[node], clock):
			continue
		var species: Array = node.get_meta("species_data")
		var layout: Array = node.get_meta("instances")
		var states: PackedFloat32Array = node.get_meta("states")
		for i: int in layout.size():
			var s: float = states[i]
			if s == STEADY or s == HIDDEN:
				continue
			if force or progress(s, clock, species[layout[i].species].departure.duration) >= 1.0:
				states[i] = HIDDEN if s >= 0.0 else STEADY
		node.set_meta("states", states)
		_write_buffer(root, node)
		changed = true
	return changed


## Birds sharing an encoded state have the same start. If the shortest transition hasn't finished, none has.
static func _group_due(durations: Dictionary, clock: float) -> bool:
	for state: float in durations:
		if progress(state, clock, durations[state]) >= 1.0:
			return true
	return false


static func pending(root: Node) -> bool:
	return root is BirdsRuntime and not (root as BirdsRuntime).transitions.is_empty()


## Birds that are out or on their way first, then visible_instance_count = their number: away birds cost nothing.
static func _write_buffer(root: BirdsRuntime, node: MultiMeshInstance3D) -> void:
	var mm: MultiMesh = node.multimesh
	var layout: Array = node.get_meta("instances")
	var species: Array = node.get_meta("species_data")
	var states: PackedFloat32Array = node.get_meta("states")
	var slot := 0
	var durations: Dictionary[float, float] = {}
	for i: int in layout.size():
		var state := states[i]
		if state == HIDDEN:
			continue
		var item: Dictionary = layout[i]
		if state != STEADY:
			var duration: float = species[item.species].departure.duration
			durations[state] = minf(durations.get(state, duration), duration)
		mm.set_instance_transform(slot, item.transform)
		mm.set_instance_custom_data(slot, Color(item.offset, item.track + SPECIES_STRIDE * item.species, state, item.hash))
		slot += 1
	mm.visible_instance_count = slot
	if durations.is_empty():
		root.transitions.erase(node)
	else:
		root.transitions[node] = durations


## Drawn birds per group (tests and budget checks).
static func drawn(root: Node) -> Dictionary:
	var out := {}
	for node: MultiMeshInstance3D in root.get_meta("bird_groups", []):
		out[str(node.name)] = node.multimesh.visible_instance_count
	return out


## Instance layout for one group: [{flock, track (group index), species (slot), transform, offset, hash}].
static func instances(flocks: Array[Dictionary], species_order: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var track_base := 0
	for fi: int in flocks.size():
		var f: Dictionary = flocks[fi]
		var ntracks: int = (f.tracks as Array).size()
		var origin: Vector3 = Frames.ned_to_render(f.origin)
		for i: int in f.count:
			var h1: float = Palette.hash01(i, fi + 11, 1)
			var basis := Basis.IDENTITY
			if f.rotate_instances:
				basis = Basis(Vector3.UP, TAU * h1)
			if f.mirror_instances and Palette.hash01(i, fi + 11, 2) < 0.5:
				basis = basis * Basis.from_scale(Vector3(-1.0, 1.0, 1.0))
			var offset := Vector3((Palette.hash01(i, fi + 11, 3) - 0.5) * 2.0 * f.spread_offset,
				float(f.base_height) + (Palette.hash01(i, fi + 11, 4) - 0.5) * 2.0 * f.spread_height,
				(Palette.hash01(i, fi + 11, 5) - 0.5) * 2.0 * f.spread_offset)
			out.append({
				flock = f.id,
				track = track_base + i % ntracks,
				species = species_order.find(f.species),
				transform = Transform3D(basis, origin + offset),
				offset = time_offset(float(i) / f.count * f.spread_time + h1 * 3.0),
				hash = floorf(Palette.hash01(i, fi + 11, 6) * 1024.0) / 1024.0,
			})
		track_base += ntracks
	return out


## Per-bird time offsets are whole half-seconds in [0, 1024) and hashes multiples of 1/1024 below 1: both exact in a
## half float, so the GPU sees the very values the CPU reference uses even if custom data is stored at 16 bits.
static func time_offset(seconds: float) -> float:
	return fposmod(roundf(seconds * 2.0) * 0.5, 1024.0)


## Each flock leaves away from its own origin, even when two flocks share a species.
static func departure_vector(species: Dictionary, flock: Dictionary) -> Vector3:
	var d: Dictionary = species.departure
	if d.mode == "climb":
		return Vector3(0.0, float(d.distance), 0.0)
	var away: Vector3 = Frames.ned_to_render(flock.origin)
	away.y = 0.0
	return away.normalized() * float(d.distance) if away.length() > 1.0 else Vector3(float(d.distance), 0.0, 0.0)


## A transition start: the nearest half-second on the 1024 s clock (exact in a half float).
static func _start(seconds: float) -> float:
	return fposmod(roundf(seconds * 2.0) * 0.5, ShaderClock.WRAP_S)


static func _group(group: String, flocks: Array[Dictionary], species: Dictionary) -> MultiMeshInstance3D:
	var order: Array[String] = []
	var tracks: Array = []
	var departures := PackedVector4Array()
	var bounds: Array[AABB] = []
	for f: Dictionary in flocks:
		if not order.has(f.species):
			order.append(f.species)
		var away := departure_vector(species[f.species], f)
		for track: Dictionary in f.tracks:
			tracks.append(track)
			departures.append(Vector4(away.x, away.y, away.z, 0.0))
			bounds.append(AABB(_track_render(track.bbox_min), Vector3.ZERO).expand(_track_render(track.bbox_max)))
	var slots := 0
	for id: String in order:
		slots = maxi(slots, int(species[id].planform.fingers))
	var builds: Array = []
	var species_data: Array = []
	for id: String in order:
		builds.append(BirdPlanform.build(species[id].planform, species[id].span, slots))
		species_data.append(species[id])
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_set_tables(material, tracks, species_data, builds, departures)
	var layout: Array[Dictionary] = instances(flocks, order)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BirdPlanform.group_mesh(builds)
	mm.instance_count = layout.size()
	mm.visible_instance_count = 0 # states start HIDDEN, including a group built while Birds is Off
	var box := AABB()
	for i: int in layout.size():
		var item: Dictionary = layout[i]
		var world: AABB = item.transform * bounds[item.track]
		var shift := departures[item.track]
		world = world.merge(AABB(world.position + Vector3(shift.x, shift.y, shift.z), world.size))
		box = world if i == 0 else box.merge(world)
	var node := MultiMeshInstance3D.new()
	node.name = "Birds_" + group
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = box.grow(AABB_MARGIN_M)
	var states := PackedFloat32Array()
	states.resize(layout.size())
	states.fill(HIDDEN)
	node.set_meta("species", order)
	node.set_meta("species_data", species_data)
	node.set_meta("instances", layout)
	node.set_meta("states", states)
	node.set_meta("tracks", tracks)
	node.set_meta("triangles", builds[0].triangles)
	return node


static func _set_tables(material: ShaderMaterial, tracks: Array, species: Array, builds: Array,
		departures: PackedVector4Array) -> void:
	var packed: Dictionary = BirdTracks.pack(tracks)
	var gait_a := PackedVector4Array()
	var gait_b := PackedVector4Array()
	var gait_c := PackedVector4Array()
	var rig := PackedVector4Array()
	var top := PackedVector4Array()
	var under := PackedVector4Array()
	var tip := PackedVector4Array()
	for i: int in species.size():
		var s: Dictionary = species[i]
		var g: Dictionary = s.gait
		gait_a.append(Vector4(g.flap_frequency_clock, deg_to_rad(g.flap_amplitude), g.burst_period, g.burst_duty))
		gait_b.append(Vector4(deg_to_rad(g.dihedral), deg_to_rad(g.hand_lag), deg_to_rad(g.tip_curl), g.fold))
		gait_c.append(Vector4(g.tail_twist, deg_to_rad(g.tail_wobble), s.departure.duration, 0.0))
		rig.append(builds[i].rig)
		# Packed arrays are values in GDScript: append to each one directly (appending through a list of them would
		# fill copies and leave the uniforms black).
		top.append(_rgba(s.colors.top))
		under.append(_rgba(s.colors.under))
		tip.append(_rgba(s.colors.tip))
	material.set_shader_parameter("depart", _pad(departures, TRACK_SLOTS))
	material.set_shader_parameter("seg_a", _pad(packed.seg_a, SEGMENT_SLOTS))
	material.set_shader_parameter("seg_b", _pad(packed.seg_b, SEGMENT_SLOTS))
	material.set_shader_parameter("track_info", _pad(packed.track_info, TRACK_SLOTS))
	for pair: Array in [["gait_a", gait_a], ["gait_b", gait_b], ["gait_c", gait_c], ["rig", rig],
			["color_top", top], ["color_under", under], ["color_tip", tip]]:
		material.set_shader_parameter(pair[0], _pad(pair[1], SLOTS))


static func _rgba(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, 1.0)


static func _pad(values: PackedVector4Array, size: int) -> PackedVector4Array:
	var out := values.duplicate()
	out.resize(size)
	return out


## Track (x east, y north, z up) to the MultiMesh's render axes (x east, y up, z south), as the shader does.
static func _track_render(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)
