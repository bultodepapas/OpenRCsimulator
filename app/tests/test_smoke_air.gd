extends SceneTree
## SM-29: the wake that smoke_air.gd follows and that the puff shader applies.
## --native also draws single puffs and compares them with a separate fine integration of the same laws.
const Air := preload("res://render/smoke/smoke_air.gd")
const Smoke := preload("res://render/smoke/profile_smoke.gd")
const Warmup := preload("res://render/flight_draw_warmup.gd")
const MASS := 3.6
const RHO := 1.2
const HALF := 0.75
var checks := 0
var failures := 0


func _initialize() -> void:
	_test_lift()
	_test_path()
	_test_wind()
	_test_renderer()
	if "--native" in OS.get_cmdline_user_args():
		await _native()
	print("Smoke air: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func _facts() -> Dictionary:
	return {"mass_kg": MASS, "rho_kgm3": RHO, "wing_area_m2": 0.6, "wash_mps": 10.0, "jet_radius_m": 0.14, "jet_side_m": 0.0}


## Flies `place` (seconds -> wing transform) and returns the last answer.
func _fly(air: RefCounted, place: Callable, seconds: float, fps: float, wind := Vector3.ZERO, from := 0.0) -> Dictionary:
	var answer := {}
	for i in roundi(seconds * fps) + 1:
		var t := from + i / fps
		var wing: Transform3D = place.call(t)
		answer = air.follow(t, wing * Vector3(-HALF, 0, 0), wing * Vector3(HALF, 0, 0), wind, _facts)
	return answer


static func _loop(t: float, radius := 12.0, v := 20.0) -> Transform3D:
	var a := t * v / radius
	return Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, radius * (1.0 - cos(a)) + 5.0, -radius * sin(a)))


func _test_lift() -> void:
	var level := func(t: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 10, -20.0 * t))
	var air := Air.new()
	_fly(air, level, 2.0, 60)
	var apart := PI * HALF * 0.5
	var expected := MASS * 9.80665 / (RHO * 20.0 * apart)
	check("level flight sheds the circulation that carries its weight", absf(air.circulation(Vector3(HALF, 0, 0)) - expected) < 0.01 * expected)
	var inverted := func(t: float) -> Transform3D: return Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 10, -20.0 * t))
	air = Air.new()
	_fly(air, inverted, 2.0, 60)
	check("inverted flight turns the vortices round", absf(air.circulation(Vector3(-HALF, 0, 0)) + expected) < 0.01 * expected)
	for fps: float in [30.0, 60.0, 144.0]:
		air = Air.new()
		_fly(air, _loop, 0.5 * TAU * 12.0 / 20.0, fps) # to the top
		var pull := (20.0 * 20.0 / 12.0 - 9.80665) / 9.80665 * expected
		check("the top of a loop at %d FPS pulls v2/r - g" % fps, absf(air.circulation(Vector3(HALF, 0, 0)) - pull) < 0.03 * pull)
	var slow := func(t: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 0, -5.0 * t))
	air = Air.new()
	_fly(air, slow, 1.0, 60)
	check("a taxiing wing sheds no more than it can lift", air.circulation(Vector3(HALF, 0, 0)) <= 0.5 * 5.0 * 0.6 * Air.MAX_CL / apart + 0.001)


func _test_path() -> void:
	for fps: float in [30.0, 60.0, 144.0]:
		var air := Air.new()
		var answer := _fly(air, _loop, 3.0, fps)
		var nodes: PackedVector4Array = answer.nodes
		nodes.append_array(answer.head)
		var worst := 0.0
		for i in range(0, nodes.size() - 3, 3):
			var a := nodes[i]
			var b := nodes[i + 3]
			for k in 9:
				var u := k / 8.0
				var h := b.w - a.w
				var at := Vector3(a.x, a.y, a.z) * (2 * u ** 3 - 3 * u * u + 1) + Vector3(b.x, b.y, b.z) * (3 * u * u - 2 * u ** 3) \
					+ _xyz(nodes[i + 1]) * h * (u ** 3 - 2 * u * u + u) + _xyz(nodes[i + 4]) * h * (u ** 3 - u * u)
				worst = maxf(worst, at.distance_to(_loop(a.w + u * h).origin))
		check("the path follows a 12 m loop within 1 cm at %d FPS (%.1f mm)" % [fps, worst * 1000.0], worst < 0.01)
	var air := Air.new()
	air.life_s = 8.0
	var rolling := func(t: float) -> Transform3D: return Transform3D(Basis(Vector3.BACK, 7.0 * t), Vector3(0, 50, -25.0 * t))
	var answer := _fly(air, rolling, 12.0, 60)
	check("a long roll stays within the shader's nodes", answer.nodes.size() == Air.MAX_NODES * 3)
	var shader: String = Smoke.PROCESS_SHADER.code
	check("both sides agree on the number of nodes", ("MAX_AIR_NODES = %d;" % Air.MAX_NODES) in shader)
	var before: int = answer.revision
	answer = _fly(air, rolling, 0.0, 60, Vector3.ZERO, 13.0)
	check("a jump in time starts a new path", answer.nodes.is_empty() and answer.revision != before)
	check("bad input gives no air", air.follow(13.1, Vector3(NAN, 0, 0), Vector3.ZERO, Vector3.ZERO, _facts).is_empty())


func _test_wind() -> void:
	var wind := Vector3(3, 0, 1)
	var level := func(t: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 10, -20.0 * t))
	var air := Air.new()
	var answer := _fly(air, level, 2.0, 60, wind)
	var first: Vector4 = answer.nodes[0]
	check("the path drifts with the wind", (_xyz(first) + answer.drift).distance_to(level.call(first.w).origin + wind * (2.0 - first.w)) < 0.001)
	check("speed is through the air", _xyz(answer.head[1]).distance_to(Vector3(0, 0, -20) - wind) < 0.01)
	var held: Dictionary = air.follow(2.0, Vector3(-HALF, 10, -40), Vector3(HALF, 10, -40), wind, _facts)
	check("a held clock changes nothing", held.nodes == answer.nodes and held.drift == answer.drift)
	check("wind stirs the smoke more", _fly(Air.new(), level, 0.5, 60, wind * 3.0).stir > answer.stir and answer.stir > _fly(Air.new(), level, 0.5, 60).stir)
	var sheared := Air.new()
	sheared.spatial = true
	sheared.life_s = 3.0
	sheared.wind_at = func(at: Vector3, _t: float) -> Vector3: return Vector3(0.1 * at.y, 0, 0)
	var climb := func(t: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 5.0 + 5.0 * t, -20.0 * t))
	# The wind at the airplane, as main.gd samples it.
	for i in 181:
		var t := i / 60.0
		var at: Vector3 = climb.call(t).origin
		answer = sheared.follow(t, at - Vector3(HALF, 0, 0), at + Vector3(HALF, 0, 0), Vector3(0.1 * at.y, 0, 0), _facts)
	first = answer.nodes[0]
	var low: float = climb.call(first.w).origin.y * 0.1 * (3.0 - first.w)
	check("lower wind carries the older path less far (%.2f of %.2f m)" % [first.x + answer.drift.x, low], absf(first.x + answer.drift.x - low) < 0.25)
	check("each part of the plume has its own wind", answer.winds[0].x > 1.9 and answer.winds[3].x < 0.8)
	var over := Air.new()
	over.ground = func(_x: float, _z: float) -> float: return 1.5
	answer = _fly(over, level, 1.0, 60)
	check("the ground is read under low smoke", is_equal_approx(answer.winds[0].w, 1.5) and is_equal_approx(answer.winds[3].w, 1.5))


static func _xyz(v: Vector4) -> Vector3:
	return Vector3(v.x, v.y, v.z)


func _entry(slot: String) -> Dictionary:
	return {"slot": slot, "enabled": true, "color": "#FF0000FF", "amount": 1.0, "width_m": 0.6, "lifetime_s": 4.0, "shape": "ribbon",
		"mode": "hold", "burst_s": 0.0, "pulse_period_s": 0.0, "pulse_duty": 0.0, "palette": [], "step_s": 0.0}


func _smoke(entry: Dictionary) -> Node3D:
	var smoke = Smoke.new()
	root.add_child(smoke)
	var ok: bool = smoke.configure({"version": 2, "visual_seed": 6712, "schedule_policy": "ticks-240-v1", "smoke": [entry]},
		{"smoke_slots": [{"id": entry.slot, "kind": "show", "position_m": [0, 0, 0], "direction": [0, 0, -1], "radius_m": 0.0001}]})
	check("the smoke configures", ok)
	return smoke


func _test_renderer() -> void:
	var smoke := _smoke(_entry("a"))
	var live: GPUParticles3D = smoke._emitters.a
	var seed_before := live.seed
	var daylight := {"sun": Vector3(0.6, 0.8, 0), "ground_m": 0.0, "strength": 0.6}
	var sample := Warmup._smoke_sample(smoke, daylight)
	check("covered smoke uses one particle with the real puff and shadow shaders",
		sample != live and sample.amount == 1 and sample.draw_pass_1 == live.draw_pass_1
		and sample.process_material == live.process_material and sample.draw_order == live.draw_order
		and sample.draw_passes == 2 and sample.draw_pass_2 != null)
	sample.free()
	sample = Warmup._smoke_sample(smoke, {})
	check("disabled shadows need no second pass", sample.draw_passes == 1)
	sample.free()
	check("warmup leaves the live pool unprimed", live.seed == seed_before and not live.emitting
		and not live.visible and live.draw_passes == 1 and smoke._shadow_mesh == null and smoke._last_tick == -1)
	var air := Air.new()
	air.life_s = smoke.lifetime_s()
	var pose := {}
	for i in 61:
		var at := Transform3D(Basis.IDENTITY, Vector3(0, 10, -i / 3.0))
		pose = {"tick": i * 4, "slot_transforms": {"a": at}, "shadow": {"sun": Vector3(0.6, 0.8, 0), "ground_m": 0.0, "strength": 0.6},
			"air": air.follow(i / 60.0, at * Vector3(-HALF, 0, 0), at * Vector3(HALF, 0, 0), Vector3.RIGHT, _facts)}
		smoke.advance(1.0 / 60.0 if i > 0 else 0.0, pose, Vector3.RIGHT, 1.0, {})
	var material: ShaderMaterial = smoke._emitters.a.process_material
	check("the shader gets the path", material.get_shader_parameter("air_node_count") == pose.air.nodes.size() / 3 and pose.air.nodes.size() >= 12
		and material.get_shader_parameter("air_nodes") == pose.air.nodes and material.get_shader_parameter("air_now").slice(0, 3) == pose.air.head)
	check("the clock of the path is the shader's", is_equal_approx(material.get_shader_parameter("air_now")[3].w, 1.0))
	check("low smoke in the sun is drawn a second time as its shadow", smoke._emitters.a.draw_passes == 2 and smoke._emitters.a.draw_pass_2 == smoke._shadow_mesh)
	check("the bounds reach the shadow", smoke.get_plume_bounds().has_point(Vector3(-7.5, 0.0, -10.0)))
	check("smoke is in the air", smoke.has_smoke())
	var laid: Vector2 = material.get_shader_parameter("trail_m")
	check("the billows follow the flown path", is_equal_approx(laid.y - laid.x, 1.0 / 3.0) and material.get_shader_parameter("carrier_acceleration").length() < 0.1)
	var clock: float = pose.air.clock_s
	smoke.advance_residuals(0.1, Vector3(2, 0, 0))
	check("after a crash the wake drifts on without the airplane", is_equal_approx(material.get_shader_parameter("air_now")[3].w, clock + 0.1)
		and material.get_shader_parameter("air_now")[5].x == 2.0)
	smoke.reset()
	check("a reset leaves no wake and no shadow", smoke._air.is_empty() and smoke._emitters.a.draw_passes == 1 and not smoke.has_smoke())
	smoke.advance(0.0, {"tick": 0, "slot_transforms": {"a": Transform3D.IDENTITY}}, Vector3.ZERO, 1.0, {})
	smoke.advance(1.0 / 60.0, {"tick": 4, "slot_transforms": {"a": Transform3D.IDENTITY}}, Vector3.ZERO, 1.0, {})
	material = smoke._emitters.a.process_material
	check("without an airplane the smoke flies as before", material.get_shader_parameter("air_node_count") == 0
		and material.get_shader_parameter("air_now")[4].w == 1.0 and smoke._emitters.a.draw_passes == 1)
	smoke.free()


# --- single puffs against a separate integration -----------------------------------------------------------------------

const V := 20.0
const GAMMA := 3.0
const WIDTH := 1.0 # a fifth of it is the puff that the vortices turn as one


## Velocity across the wake at (s, h), `age` seconds after the wing passed. Written from the laws, not from the shader.
static func _vortices(p: Vector2, age: float) -> Vector2:
	var span := 2.0 * HALF
	var rolled := 1.0 - exp(-age * GAMMA / (0.178 * span * span))
	var apart := HALF * lerpf(1.0, PI / 4.0, rolled)
	var sink := GAMMA / (4.0 * PI * apart)
	var strength := GAMMA * lerpf(0.5, 1.0, rolled) * exp(-age / (4.0 * 2.0 * apart / sink))
	var core2 := pow(0.04 * span, 2.0) + 4.0 * 1.2564 * (1.5e-5 + 2.0e-4 * GAMMA) * age + pow(0.2 * WIDTH / 2.0, 2.0)
	var result := Vector2.ZERO
	for side: float in [1.0, -1.0]:
		var d := p - Vector2(side * apart, -sink * age)
		result += Vector2(-d.y, d.x) * side * strength / (TAU * (d.length_squared() + core2))
	return result


static func _reference(start: Vector2, seconds: float) -> Vector2:
	var p := start
	var h := 0.001
	for i in roundi(seconds / h):
		var t := i * h
		var k1 := _vortices(p, t)
		var k2 := _vortices(p + k1 * h / 2, t + h / 2)
		var k3 := _vortices(p + k2 * h / 2, t + h / 2)
		var k4 := _vortices(p + k3 * h, t + h)
		p += (k1 + 2 * k2 + 2 * k3 + k4) * h / 6
	return p


func _native() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(480, 480)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 4.0
	camera.look_at_from_position(Vector3(0, 0, 8), Vector3.ZERO) # from behind: right is right
	for start: Vector2 in [Vector2(0.95, 0.1), Vector2(0.0, 0.0), Vector2(0.45, 0.2)]:
		for fps: int in [30, 60, 144]:
			var at: Vector3 = await _puff(camera, Vector3(start.x, start.y, 0), fps, 2.0, false)
			var expected := _reference(start, 2.0)
			var error := Vector2(at.x, at.y).distance_to(expected)
			print("  vortices from %v at %3d FPS: %v, integration %v, %.0f mm apart" % [start, fps, Vector2(at.x, at.y), expected, error * 1000.0])
			check("a puff from %v turns with the vortices at %d FPS" % [start, fps], error <= 0.015)
	# The jet of an airplane that flies through 1 s old smoke along -Z, seen from its right.
	camera.look_at_from_position(Vector3(8, 0, 1), Vector3(0, 0, 1))
	# Smoke that is blown back lies where the airplane passed earlier, so its wake is older than the clock says.
	var travel := 0.0
	for i in 1000:
		var age := (i + 0.5) * 0.001 + travel / V
		travel += 10.0 * 0.14 * 0.14 / pow(0.14 ** 3 + 0.45 * 10.0 * 0.14 * 0.14 * age, 2.0 / 3.0) * 0.001
	for fps: int in [30, 60, 144]:
		var at: Vector3 = await _puff(camera, Vector3.ZERO, fps, 2.0, true)
		print("  jet at %3d FPS: %.3f m back, integration %.3f m" % [fps, at.z, travel])
		check("the propeller blows old smoke back at %d FPS" % fps, absf(at.z - travel) <= 0.05)
	# SM-30: smoke from a wingtip in a 4.5 g loop. Where in a frame a puff was born must not show in the trail.
	camera.size = 22.0
	camera.look_at_from_position(Vector3(30, 9, 0), Vector3(0, 9, 0))
	var trails := {}
	for fps: int in [40, 60, 144]:
		trails[fps] = await _loop_trail(fps)
	for fps: int in [40, 60, 144]:
		var trail: PackedFloat32Array = trails[fps]
		var apart := 0.0
		var rough := 0.0
		for i in range(1, trail.size() - 1):
			apart += (trail[i] - trails[144][i]) ** 2 / (trail.size() - 2)
			rough += (trail[i + 1] - 2.0 * trail[i] + trail[i - 1]) ** 2 / (trail.size() - 2)
		print("  loop at %3d FPS: %.0f mm rough, %.0f mm from the trail at 144 FPS" % [fps, sqrt(rough) * 1000.0, sqrt(apart) * 1000.0])
		check("a trail in a loop has no gaps at %d FPS" % fps, not trail.has(0.0))
		check("a trail in a loop has no steps at %d FPS" % fps, sqrt(rough) <= 0.07) # 0.084 at 40 FPS before SM-30
		check("a trail in a loop has one shape at %d FPS" % fps, sqrt(apart) <= 0.08)
	camera.free()


## The radius of the drawn trail around the middle of the loop for every two degrees of it, 0 where there is no smoke.
func _loop_trail(fps: int) -> PackedFloat32Array:
	var entry := _entry("one")
	entry.merge({"lifetime_s": 6.0, "width_m": 1.0, "mode": "hold", "burst_s": 0.0}, true)
	entry.merge({"density": 2.0, "emission_rate_hz": 38.0, "jet_speed_mps": 0.0, "dispersion_m2_s": 0.01, "buoyancy_mps": 0.0,
		"turbulence_mps": 0.0})
	var smoke := _smoke(entry)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	var air := Air.new()
	air.life_s = 6.0
	var last := 0
	var i := 0
	while last < roundi(2.6 * 240):
		var tick := floori(i * 240.0 / fps)
		var angle := tick / 240.0 * V / 9.0
		var place := Transform3D(Basis(Vector3.RIGHT, angle), Vector3(0, 9.0 - 9.0 * cos(angle), -9.0 * sin(angle)))
		smoke.advance((tick - last) / 240.0, {"tick": tick, "slot_transforms": {"one": Transform3D(place.basis, place * Vector3(HALF, 0, 0))},
			"air": air.follow(tick / 240.0, place * Vector3(-HALF, 0, 0), place * Vector3(HALF, 0, 0), Vector3.ZERO, _facts)}, Vector3.ZERO, 1.0, {})
		last = tick
		i += 1
		await process_frame
		await RenderingServer.frame_post_draw
	for wait in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var radius := PackedFloat32Array()
	var weight := PackedFloat32Array()
	radius.resize(100)
	weight.resize(100)
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			var red := maxf(color.r - color.g - 0.02, 0.0)
			if red > 0.0:
				var from := (Vector2(x + 0.5, y + 0.5) - image.get_size() * 0.5) / image.get_height() * 22.0
				var sector := floori(rad_to_deg(fposmod(atan2(from.x, from.y), TAU)) / 2.0) - 20
				if sector >= 0 and sector < 100:
					radius[sector] += from.length() * red
					weight[sector] += red
	var sorted := weight.duplicate()
	sorted.sort()
	for k in 100:
		radius[k] = radius[k] / weight[k] if weight[k] > 0.2 * sorted[50] else 0.0
	smoke.free()
	light.free()
	await process_frame
	return radius


## One puff born at `start` with no speed of its own. The wing passes it at birth, or 1 s later without lift.
func _puff(camera: Camera3D, start: Vector3, fps: int, seconds: float, crossing: bool) -> Vector3:
	var entry := _entry("one")
	entry.merge({"lifetime_s": 8.0, "width_m": WIDTH, "mode": "burst", "burst_s": 0.05}, true)
	entry.merge({"density": 2.0, "emission_rate_hz": 1.0, "jet_speed_mps": 0.0, "dispersion_m2_s": 0.0, "buoyancy_mps": 0.0,
		"turbulence_mps": 0.0, "drag_s": 0.4, "velocity_inheritance": 0.0})
	var smoke := _smoke(entry)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	var passes := 5.0 + (1.0 if crossing else 0.0) # clock of the path when the wing is at z = 0
	var rows := func(t: float) -> PackedVector4Array:
		return PackedVector4Array([Vector4(0, 0, -V * (t - passes), t), Vector4(0, 0, -V, 0.0 if crossing else GAMMA), Vector4(HALF, 0, 0, 10.0 if crossing else 0.0)])
	var nodes: PackedVector4Array = rows.call(4.0)
	if crossing:
		nodes = rows.call(5.6)
	var tick := 0
	var last := 0
	var i := 0
	while last < roundi(seconds * 240):
		tick = floori(i * 240.0 / fps)
		var clock := 5.0 + tick / 240.0
		smoke.advance((tick - last) / 240.0, {"tick": tick, "slot_transforms": {"one": Transform3D(Basis.IDENTITY, start)},
			"air": {"clock_s": clock, "drift": Vector3.ZERO, "nodes": nodes, "revision": 1, "head": rows.call(maxf(clock, 7.0) + 2.0),
				"winds": PackedVector4Array([Vector4(0, 0, 0, -1e6), Vector4(0, 0, 0, -1e6), Vector4(0, 0, 0, -1e6), Vector4(0, 0, 0, -1e6)]),
				"age_step_s": 2.0, "stir": 1.0, "jet": Vector2(0.14, 0.0)}}, Vector3.ZERO, 1.0, {})
		last = tick
		i += 1
		await process_frame
		await RenderingServer.frame_post_draw
	for wait in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var sum := Vector2.ZERO
	var weight := 0.0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var color := image.get_pixel(x, y)
			var red := maxf(color.r - color.g - 0.02, 0.0)
			sum += Vector2(x, y) * red
			weight += red
	smoke.free()
	light.free()
	await process_frame
	if weight <= 0.0:
		return Vector3.INF
	return camera.project_position(sum / weight, 8.0)
