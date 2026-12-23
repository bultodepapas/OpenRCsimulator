## TPD-12/13: draws the pod under the carrier and the released toys in the world. Presentation only: it receives
## detached render-space samples and never writes back. All poses come from their times, never from a clock here.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const SceneLightPolicy := preload("res://render/lighting/scene_light_policy.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Art := preload("res://render/toy_parachute_mesh.gd")
const Pod := preload("res://render/toy_parachute_pod.gd")

const SAMPLE_END := Law.PACKED_TICKS + Law.INFLATE_TICKS
## Drawn canopy width in pixels where the far version takes over, and where the full one returns.
const FAR_PX := 30.0
const NEAR_PX := 36.0
## Brightness on screen of a lit lens and of the cloth under a lantern, before the tone curve. Aircraft lamps allow 2.5.
const LENS_SCREEN := 2.0
const LANTERN_SCREEN := 0.95
const HEM_SCREEN := 3.0
const POD_SCREEN := 0.5
## Share of the glow that stays once a toy has landed, so the pilot finds it in the dark.
const LANDED_GLOW := 0.5
## A beacon at the peak of its flash: its glare, and the cloth and figure that it lights.
const BEACON_SCREEN := 2.6
const BEACON_CLOTH_SCREEN := 1.5
const BEACON_MIN_PX := 20.0 # most of it is faint glare; the bright middle is a quarter of that
const BEACON_AT := Vector3(0, 0.075, 0) # over the helmet, under the cloth
## Seconds from one blink to the next. At most two flashes a second, below the three that can trigger a seizure.
const BLINK_S := {"slow": 1.0, "fast": 0.5, "double": 1.5, "pulse": 3.0}
const BLINK_SHIFT := 0.37 # of a period from toy to toy, so a row of them twinkles
const LENS_MIN_PX := 3.0
const GRAVITY := 9.80665
const WARM := Color("ffc472")
const COOL := Color("c4ffdf")
const FITTED := {"off": Vector3.ZERO, "firefly": Vector3(1, 0, 0), "twin": Vector3(1, 1, 0), "lantern": Vector3(0, 0, 1)}
const SURFACES := {"collapsing": "grass", "landed": "grass", "resting": "grass", "sliding": "wall", "floating": "water", "hanging": "branch"}
const RISER := Vector3(0, Art.HANDS_Y, 0)


class Toy:
	var body: Node3D
	var canopy: MeshInstance3D
	var figure: MeshInstance3D
	var far: MeshInstance3D
	var beacon: MeshInstance3D # null without one
	var material: ShaderMaterial
	var diameter := 0.55
	var light := "off"
	var colors: Array = []
	var blink := "slow"
	var flash := Vector3.INF
	var cloth_flash := Vector4.INF
	var is_far := false
	var lies := false # drawn at rest: its pose and cloth stay until it moves
	# Last values sent, so a resting toy sends nothing.
	var cloth := Vector3(-1, -1, -1)
	var posture := Vector3(-1, -1, -1)
	var size := -1.0
	var cloth_y := INF
	var line_floor := INF
	var swing := Transform3D.IDENTITY # of the figure
	var level := -1.0
	var glow := -1.0
	var min_px := -1.0

	func send(name: StringName, value: Variant) -> void:
		material.set_shader_parameter(name, value)


var _art: Art
var _pod: Pod
## Linear colour times strength of each toy's beacon in the last frame. Zero between flashes.
var flashes: Array[Vector3] = []
var _dot: QuadMesh
var _world: Node3D
var _toys: Array[Toy] = []
var _lit := false # some toy carries lights
var _warm := 0


## Every setup returns "" or the reason why nothing can be shown. Then it creates nothing and presents nothing.
## `filler` is how far the airplane's skin rises above the pod roof, front and rear, in the carrier's metres.
func setup(carrier: Node3D, world_parent: Node3D, mount_local: Vector3, slots: Array, pod_scale: float = 1.0,
		filler := Vector2.ZERO) -> String:
	var fault := setup_preview(carrier, mount_local, slots, pod_scale, filler)
	if _pod == null:
		return fault
	_world = Node3D.new()
	_world.name = "ToyDrops"
	_world.top_level = true
	world_parent.add_child(_world)
	_world.transform = Transform3D.IDENTITY
	for spec: Dictionary in slots:
		_add_toy(spec)
	# Compatibility compiles a material when it is first drawn. Draw each one out of sight before the first release.
	var legacy := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_warm = 2 if legacy and DisplayServer.get_name() != "headless" else 0
	return ""


## The pod with its packed toys, for Home and the Workshop.
func setup_preview(carrier: Node3D, mount_local: Vector3, slots: Array, pod_scale: float = 1.0,
		filler := Vector2.ZERO) -> String:
	dispose()
	if slots.is_empty():
		return ""
	var fault := _load_art()
	if fault.is_empty():
		_pod = Pod.new(_art, carrier, mount_local, slots, pod_scale, filler)
	return fault


## One toy at its real size in the isolated Workshop world. No pod, session, field or controller.
func setup_sample(parent: Node3D, spec: Dictionary) -> String:
	dispose()
	var fault := _load_art()
	if not fault.is_empty():
		return fault
	_world = Node3D.new()
	_world.name = "ToyCanopyPreview"
	parent.add_child(_world)
	_add_toy(spec)
	_toys[0].body.show()
	return ""


func _load_art() -> String:
	_art = Art.new()
	if not _art.fault.is_empty():
		push_error("Toy parachutes are not shown: " + _art.fault)
	return _art.fault


func present_sample(tick: int, night: float, exposure: float) -> void:
	if _toys.is_empty():
		return
	var elapsed := clampi(tick, 0, SAMPLE_END)
	var fill := Law._fill(elapsed)
	_shape(_toys[0], 0, "", fill, 0.0, elapsed * Law.H, 0.0, "")
	_light(_toys[0], night, SceneLightPolicy.level, fill, exposure)
	_beacon(0, night, LightingPolicy.reduced_flashes, SceneLightPolicy.level, fill, exposure, elapsed * Law.H)


func preview_opening(value: float) -> void:
	if _pod != null and is_instance_valid(_pod.node) and not is_instance_valid(_world):
		_pod.slide(value)


func dispose() -> void:
	if _pod != null and is_instance_valid(_pod.node):
		_pod.node.free()
	if is_instance_valid(_world):
		_world.free()
	_pod = null
	_world = null
	_toys.clear()
	flashes.clear()
	_dot = null
	_lit = false
	_art = null


func _add_toy(spec: Dictionary) -> void:
	var toy := Toy.new()
	toy.diameter = spec.diameter
	toy.light = spec.get("light", "off")
	_lit = _lit or toy.light != "off"
	toy.material = ShaderMaterial.new()
	toy.material.shader = _art.toy_shader
	toy.send(&"shapes", _art.shapes)
	toy.send(&"normals", _art.normals)
	toy.send(&"atlas", _art.atlas)
	toy.send(&"riser_column", _art.riser)
	toy.send(&"primary", spec.primary)
	toy.send(&"secondary", spec.secondary)
	toy.send(&"lamps", FITTED.get(toy.light, Vector3.ZERO))
	toy.body = Node3D.new()
	toy.body.name = "Toy%d" % _toys.size()
	toy.body.hide()
	_world.add_child(toy.body)
	var box := _art.bounds(toy.diameter)
	toy.canopy = _part(toy, "Canopy", box, true)
	toy.figure = _part(toy, "Figure", AABB(Vector3.ONE * -0.065, Vector3.ONE * 0.13), true)
	toy.far = _part(toy, "Far", box, false)
	toy.far.hide()
	toy.colors = spec.get("beacon", [])
	toy.blink = spec.get("blink", "slow")
	if not toy.colors.is_empty():
		_add_beacon(toy)
	_toys.append(toy)
	flashes.append(Vector3.ZERO)


func _add_beacon(toy: Toy) -> void:
	if _dot == null:
		_dot = QuadMesh.new()
	toy.beacon = MeshInstance3D.new()
	toy.beacon.name = "Beacon"
	toy.beacon.mesh = _dot
	var material := ShaderMaterial.new()
	material.shader = load("res://render/toy_parachute_beacon.gdshader")
	toy.beacon.material_override = material
	toy.beacon.position = BEACON_AT
	toy.beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	toy.body.add_child(toy.beacon)


func _part(toy: Toy, mesh: String, box: AABB, shadow: bool) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = mesh
	piece.mesh = _art.meshes[mesh]
	piece.material_override = toy.material
	piece.custom_aabb = box
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	toy.body.add_child(piece)
	return piece


## frame = {door, slots: [{phase, fill, collapse, age, position, flow, normal, settle_s}]}. Two optional slot keys:
## `edge` (true where the cloth hangs over a roof edge downwind) and `from` (the phase that a second landing starts from).
## `still` tells that the toy has rested in the same place for a while, so its cloth has settled. In a tree and on the water
## its figure and its position still move.
## `clock` is the flight's time in seconds, for the beacons.
func present(frame: Dictionary, night: float, reduced_flashes: bool, detail: int = 0, exposure: float = 1.0) -> void:
	if _pod == null or not is_instance_valid(_pod.node) or not is_instance_valid(_world):
		return
	_pod.slide(frame.door)
	var loaded := []
	loaded.resize(_toys.size())
	var camera := _world.get_viewport().get_camera_3d() if _world.is_inside_tree() else null
	var eye := camera.global_position if camera != null else Vector3.ZERO
	var pixels := _pixels(camera) if camera != null else 0.0 # of one metre, at one metre from a perspective camera
	var flat := camera != null and camera.projection != Camera3D.PROJECTION_PERSPECTIVE
	var clock: float = frame.get("clock", 0.0)
	night = clampf(night, 0.0, 1.0)
	for i in _toys.size():
		var toy := _toys[i]
		var sample: Dictionary = frame.slots[i]
		var phase: String = sample.phase
		var stowed := phase == "stowed"
		loaded[i] = stowed
		flashes[i] = Vector3.ZERO
		var shown := not stowed and phase != "lost" and phase != "retired"
		if _warm > 0 and not shown:
			toy.body.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _pod.node.global_position)
			toy.body.show()
			toy.lies = false
			continue
		if toy.body.visible != shown:
			toy.body.visible = shown
		if not shown:
			toy.lies = false
			continue
		var fill := clampf(sample.fill, 0.0, 1.0)
		if toy.lies and sample.get("still", false):
			if camera != null:
				_choose_mesh(toy, pixels if flat else pixels / maxf(eye.distance_to(sample.position), 0.01))
			if phase == "hanging" or phase == "floating":
				if not toy.is_far: # too small to see it otherwise
					_rock(toy, i, phase, sample.settle_s)
				if toy.body.position != sample.position:
					toy.body.position = sample.position
			_light(toy, night, detail, fill * LANDED_GLOW, exposure)
			_beacon(i, night, reduced_flashes, detail, fill, exposure, clock)
			continue
		toy.lies = sample.get("still", false)
		var settled: float = sample.get("settle_s", 0.0)
		var normal: Vector3 = sample.get("normal", Vector3.UP)
		var state: String = SURFACES.get(phase, "")
		if state == "wall" and normal.y > 0.35:
			state = "grass" # A steep roof, not a wall.
		elif phase == "resting" and sample.get("edge", false):
			state = "edge"
		var moment := clampf(sample.collapse, 0.0, 1.0)
		if state != "" and settled > 0.0:
			moment = minf(moment, settled / Art.SETTLE_S[state])
		_shape(toy, i, state, fill, moment, sample.age, settled, SURFACES.get(sample.get("from", ""), ""))
		var pose := Transform3D(_stance(state, moment, fill, sample.age, sample.flow, normal, i), sample.position)
		if toy.body.transform != pose:
			toy.body.transform = pose
		_light(toy, night, detail, fill * lerpf(1.0, LANDED_GLOW, moment), exposure)
		_beacon(i, night, reduced_flashes, detail, fill, exposure, clock)
		if camera != null:
			_choose_mesh(toy, pixels if flat else pixels / maxf(eye.distance_to(pose.origin), 0.01))
	_pod.load_slots(loaded)
	_pod.light(_linear(WARM) * (POD_SCREEN * float(_lit) * night / maxf(exposure, Exposure.DAY)))
	_warm = maxi(0, _warm - 1)


func _shape(toy: Toy, slot: int, state: String, fill: float, moment: float, age: float, settled: float, from: String) -> void:
	var cloth: Vector3
	var hanging := _art.pose_row("hanging")
	var posture := Vector3(hanging, _art.pose_row("kicking"), 0.5 + 0.5 * sin(age * 3.1 + 2.0 * slot))
	var size := toy.diameter
	var cloth_y := Art.HANDS_Y
	var line_floor := -10.0
	var swing := Transform3D.IDENTITY
	if state.is_empty():
		cloth = _art.air_rows(fill, age, slot)
	else:
		cloth = _art.surface_rows(state, moment, fill, from)
		if fill < 0.1:
			size *= lerpf(1.0, 0.45, moment) # Barely unpacked: a small heap.
		if state == "branch":
			swing = _swing(toy.diameter, moment, settled, slot)
			posture.z = 0.5 + 0.5 * sin(settled * 1.9 + slot)
		elif state != "wall":
			cloth_y = lerpf(Art.HANDS_Y, Art.GROUND_Y, moment)
			line_floor = lerpf(-0.2, Art.GROUND_Y, moment)
			posture = Vector3(hanging, _art.pose_row("floating" if state == "water" else "sitting"), smoothstep(0.0, 0.75, moment))
			if state == "water":
				swing = _bob(moment, settled, slot)
	if cloth != toy.cloth:
		toy.cloth = cloth
		toy.send(&"cloth_rows", cloth)
	if posture != toy.posture:
		toy.posture = posture
		toy.send(&"figure_rows", posture)
	if size != toy.size:
		toy.size = size
		toy.send(&"size", size)
	if cloth_y != toy.cloth_y or line_floor != toy.line_floor:
		toy.cloth_y = cloth_y
		toy.line_floor = line_floor
		toy.send(&"cloth_y", cloth_y)
		toy.send(&"line_floor", line_floor)
	_swing_figure(toy, swing)


static func _swing_figure(toy: Toy, swing: Transform3D) -> void:
	if swing == toy.swing:
		return
	toy.swing = swing
	toy.send(&"tow", swing * RISER - RISER)
	toy.figure.transform = swing


## What still moves once the cloth has settled in a tree or on the water.
static func _rock(toy: Toy, slot: int, phase: String, settled: float) -> void:
	if phase == "hanging":
		toy.posture.z = 0.5 + 0.5 * sin(settled * 1.9 + slot)
		toy.send(&"figure_rows", toy.posture)
		_swing_figure(toy, _swing(toy.diameter, 1.0, settled, slot))
	else:
		_swing_figure(toy, _bob(1.0, settled, slot))


## In a tree the cloth holds still and only the figure swings, more at first and then gently.
static func _swing(diameter: float, moment: float, settled: float, slot: int) -> Transform3D:
	var rate := sqrt(GRAVITY / (0.6 * diameter))
	var reach := moment * (0.045 + 0.16 * exp(-0.35 * settled))
	var turn := Basis(Vector3.BACK, reach * sin(rate * settled + slot)) \
			* Basis(Vector3.RIGHT, 0.6 * reach * sin(0.83 * rate * settled + 2.0 * slot))
	var pivot := Vector3(0, 0.6 * diameter, 0)
	return Transform3D(turn, pivot - turn * pivot)


static func _bob(moment: float, settled: float, slot: int) -> Transform3D:
	var turn := Basis(Vector3.BACK, 0.10 * moment * sin(1.6 * settled + slot)) \
			* Basis(Vector3.RIGHT, 0.08 * moment * sin(2.1 * settled + 2.0 * slot))
	return Transform3D(turn, Vector3(0, 0.003 * moment * sin(1.9 * settled + slot), 0))


## The toy's whole attitude: along the airflow in flight, then upright on the surface with the cloth (+X) downwind.
static func _stance(state: String, moment: float, fill: float, age: float, flow: Vector3, normal: Vector3, slot: int) -> Basis:
	var speed := flow.length()
	var lateral := Vector3(flow.x, 0, flow.z)
	# The narrow tail follows the slipstream much closer to horizontal than an open canopy.
	var trail := lateral / maxf(1.0, absf(flow.y) + 0.06 * speed)
	var turn := trail.lerp(lateral * (0.75 / maxf(0.5, speed)), sqrt(fill))
	var sway := Vector3(sin(age * 3.5 + slot), 0, cos(age * 4.1 + 2 * slot))
	var tilt := (Vector3.UP + turn + sway * (0.09 * fill * minf(speed, 1.0))).normalized()
	if state.is_empty():
		return Basis(Quaternion(Vector3.UP, tilt))
	var up := Vector3.UP
	if state in ["grass", "edge"] and normal.y > 0.2:
		up = normal.normalized()
	var downwind := Vector3(-normal.x, 0, -normal.z) if state == "wall" else lateral
	var eased := smoothstep(0.0, 0.6, moment)
	var lean := Basis(Quaternion(Vector3.UP, tilt.slerp(up, eased)))
	if downwind.length_squared() > 0.0001:
		lean *= Basis(Vector3.UP, atan2(-downwind.z, downwind.x) * eased)
	return lean


static func _pixels(camera: Camera3D) -> float:
	var window := camera.get_viewport().get_visible_rect().size
	var span := camera.size
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		span = 2.0 * tan(deg_to_rad(camera.fov) * 0.5)
	return (window.x if camera.keep_aspect == Camera3D.KEEP_WIDTH else window.y) / span


static func _choose_mesh(toy: Toy, pixels_per_metre: float) -> void:
	var far := toy.diameter * pixels_per_metre < (NEAR_PX if toy.is_far else FAR_PX)
	if far != toy.is_far:
		toy.is_far = far
		toy.canopy.visible = not far
		toy.figure.visible = not far
		toy.far.visible = far


## Steady lamps, so reduced flashes need nothing here (the beacon has its own rule). They light only their own cloth and take no shared light.
## Dividing by exposure keeps a lens equally bright on screen at every hour, like Exposure.lens_energy().
static func _light(toy: Toy, night: float, detail: int, open: float, exposure: float) -> void:
	if toy.light == "off":
		return
	var warm := toy.light == "lantern"
	var level := night / maxf(exposure, Exposure.DAY)
	if level != toy.level:
		toy.level = level
		toy.send(&"lamp_light", _linear(WARM if warm else COOL) * (LENS_SCREEN * level))
	var min_px := LENS_MIN_PX if night > 0.0 and detail != 1 else 0.0
	if min_px != toy.min_px:
		toy.min_px = min_px
		toy.send(&"lamp_min_px", min_px)
	var glow := open * level
	if glow != toy.glow:
		toy.glow = glow
		toy.send(&"lantern", _linear(WARM) * (LANTERN_SCREEN * glow))
		toy.send(&"hem_lights", _linear(WARM) * (HEM_SCREEN * glow))


func _beacon(slot: int, night: float, reduced_flashes: bool, detail: int, open: float, exposure: float, clock: float) -> void:
	var toy := _toys[slot]
	if toy.beacon == null:
		return
	var light := blink_light(toy.colors, "pulse" if reduced_flashes else toy.blink, clock, slot) if night > 0.0 else Vector3.ZERO
	flashes[slot] = light
	if light == Vector3.ZERO and toy.flash == Vector3.ZERO:
		return # still dark
	light *= night / maxf(exposure, Exposure.DAY)
	toy.beacon.visible = light != Vector3.ZERO
	var at := toy.swing * BEACON_AT
	if toy.beacon.position != at:
		toy.beacon.position = at
	if light != toy.flash:
		toy.flash = light
		toy.beacon.material_override.set_shader_parameter(&"light", light * BEACON_SCREEN)
		toy.beacon.material_override.set_shader_parameter(&"min_px", BEACON_MIN_PX if detail != 1 else 0.5 * BEACON_MIN_PX)
	var strength := maxf(flashes[slot].x, maxf(flashes[slot].y, flashes[slot].z)) * open
	var cloth := Vector4(light.x, light.y, light.z, 0.0) * (BEACON_CLOTH_SCREEN * open) + Vector4(0, 0, 0, strength)
	if cloth != toy.cloth_flash:
		toy.cloth_flash = cloth
		toy.send(&"beacon", cloth)


## Linear colour times strength (0 to 1) of a beacon at `clock`. The next flash takes the next colour.
static func blink_light(colors: Array, blink: String, clock: float, slot: int) -> Vector3:
	var period: float = BLINK_S[blink]
	var at := clock / period + BLINK_SHIFT * slot
	var since := fposmod(at, 1.0) * period
	var strength := _flash(since)
	if blink == "double":
		strength = maxf(strength, _flash(since - 0.35))
	elif blink == "pulse":
		strength = 0.5 - 0.5 * cos(TAU * since / period)
	return _linear(colors[posmod(floori(at) + slot, colors.size())]) * strength if strength > 0.002 else Vector3.ZERO


## Full for an eighth of a second, long enough to show at 30 frames a second, and then a quick fade.
static func _flash(since: float) -> float:
	return 1.0 - smoothstep(0.12, 0.30, since) if since >= 0.0 else 0.0


static func _linear(color: Color) -> Vector3:
	var light := color.srgb_to_linear()
	return Vector3(light.r, light.g, light.b)
