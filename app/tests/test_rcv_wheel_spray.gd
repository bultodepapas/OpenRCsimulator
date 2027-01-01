extends SceneTree

const Wet := preload("res://vehicles/ground/ground_wet_effects.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _snapshot(depth: float, thrown: float) -> Dictionary:
	var heights := PackedFloat64Array([depth, depth, depth, depth])
	var fill := depth * 5.0
	return {
		"environment": {
			"ok": true, "body_submersion": 0.0, "water_depth_m": depth,
			"buoyancy_n": 0.0, "drag_power_w": 0.0, "power_w": 0.0,
			"wheel_submersion": PackedFloat64Array([fill, fill, fill, fill]),
			"wheel_water_height_m": heights,
			"wheel_depth_m": heights, "wheel_mud": PackedFloat64Array([0, 0, 0, 0]),
		},
		"wheel_in_contact": PackedByteArray([1, 1, 1, 1]),
		"wheel_slip_speed_m_per_s": PackedFloat64Array([1, 1, 1, 1]),
		"speed_m_per_s": 5.0, "forward_speed_m_per_s": 5.0,
		"wheel_spin_rad_s": PackedFloat64Array([60, 60, 60, 60]),
		"wheel_throw": PackedFloat64Array([thrown, thrown, thrown, thrown]),
	}


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var car := Node3D.new()
	world.add_child(car)
	var nodes := {}
	for corner: String in Wet.CORNERS:
		var wheel := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.06, 0.2, 0.2)
		wheel.mesh = mesh
		wheel.position.y = 0.1
		car.add_child(wheel)
		nodes[corner + "_WheelMesh"] = wheel
	var visual := {"root": car, "nodes": nodes}
	var effects := Wet.new()
	effects.quality = 0
	check(effects.prepare(visual, world), "off prepares")
	var wet := _snapshot(0.08, 1.0)
	var dry := _snapshot(0.0, 0.0)
	effects.update_render(0.02, wet, false)
	var state := effects.diagnostic_snapshot()
	check(state.water_active_wheels == 4 and state.audio_pulses == 1, "off keeps lens and sound")
	check(state.ring_budget == 0 and state.water_drop_budget == 0 and state.mud_drop_budget == 0
		and effects.get_child_count() == 1, "off allocates only the voice")

	for level in [1, 2, 3, 1]:
		effects.set_quality(level)
		for frame in 20:
			effects.update_render(0.02, wet, false)
		state = effects.diagnostic_snapshot()
		var budget: int = [0, 24, 64, 128][level]
		check(state.ring_budget == 8 and state.water_drop_budget == budget
			and state.mud_drop_budget == budget, "bounded pools at tier %d" % level)
		check(state.mud_instances_visible > 0 and state.mud_instances_visible <= budget
			and state.water_instances_visible > 0 and state.water_instances_visible <= budget,
			"steady spray at tier %d" % level)
		check(state.audio_pulses == 1, "no duplicate splash on live change")

	effects.set_quality(2)
	_retirement(effects)
	_tick_pulses(effects)
	effects.reset()
	effects.update_render(0.02, wet, false)
	var landings: Array[Vector3] = []
	effects.mud_landed.connect(func(p: Vector3, _v: Vector3, _r: float) -> void: landings.append(p))
	var ring := effects._rings[0]
	var ripple_start := ring.global_position
	var old_scale := ring.scale
	var before := effects._water_droplets.custom_aabb
	check(ring.visible and is_equal_approx(ripple_start.y, 0.088), "waterline in world space")
	car.position.x = 50.0
	effects.update_render(0.5, dry, true)
	check(effects._water_droplets.custom_aabb == before and ring.scale == old_scale
		and effects._clock_s == 0.02, "pause freezes airborne spray and rings")
	effects.update_render(0.04, dry, false)
	state = effects.diagnostic_snapshot()
	check(state.water_active_wheels == 0 and state.water_instances_visible > 0
		and state.mud_instances_visible > 0, "flight continues after leaving the water")
	check(effects._water_droplets.custom_aabb.end.x < 1 and effects._water_droplets.custom_aabb != before
		and effects._mud_droplets.custom_aabb.end.x < 1, "airborne spray stays behind and moves")
	check(ring.visible and ring.scale.x > old_scale.x and ring.global_position == ripple_start,
		"ripples expand around their original water contact")
	for frame in 7:
		effects.update_render(0.1, dry, false)
	state = effects.diagnostic_snapshot()
	check(state.water_instances_visible == 0 and state.mud_instances_visible == 0
		and not ring.visible, "spray retires after exit")

	check(not landings.is_empty() and landings[0].x < 1.0, "clods land away from the moved car")
	var landed := landings.size()
	effects.update_render(0.1, dry, false)
	check(landings.size() == landed, "a retired clod cannot splatter twice")

	effects.set_quality(1)
	var spin := _snapshot(0.0, 1.0)
	spin.forward_speed_m_per_s = 0.0
	spin.speed_m_per_s = 0.0
	spin.wheel_spin_rad_s = PackedFloat64Array([50, -50, 50, -50])
	effects.reset()
	effects.update_render(0.02, spin, false)
	var drops := effects._mud_flight.drops
	check(effects._mud_multimesh.visible_instance_count == 4 and drops[0].velocity.z > 0.0
		and drops[1].velocity.z < 0.0, "carried mud responds to opposite spin on dry ground")
	check(drops[0].velocity.x < 0.0 and drops[1].velocity.x > 0.0, "both sides fling outward")
	effects.reset()
	wet.environment.wheel_mud = PackedFloat64Array([1, 1, 1, 1])
	wet.wheel_throw = dry.wheel_throw
	effects.update_render(0.02, wet, false)
	check(effects._mud_activity[0] > 0 and effects._mud_multimesh.visible_instance_count == 0,
		"exhausted mud transfer suppresses clods independently of lens activity")
	effects.reset()
	var paddle := _snapshot(0.08, 0.0)
	paddle.wheel_in_contact.fill(0)
	paddle.wheel_slip_speed_m_per_s.fill(0.0)
	paddle.speed_m_per_s = 0.0
	paddle.forward_speed_m_per_s = 0.0
	effects.update_render(0.02, paddle, false)
	check(effects._water_multimesh.visible_instance_count > 0 and effects._water_activity[0] == 0.0,
		"spinning tires in water spray without road contact or changing the lens response")
	effects.reset()
	paddle.wheel_spin_rad_s.fill(0.0)
	paddle.forward_speed_m_per_s = -4.0
	paddle.speed_m_per_s = 4.0
	effects.update_render(0.02, paddle, false)
	check(effects._water_flight.drops[0].velocity.z > 0.0,
		"locked tire bow splash carries reverse travel velocity")
	effects.reset()
	effects.update_render(0.02, _snapshot(0.2, 1.0), false)
	check(effects._water_multimesh.visible_instance_count == 0
		and effects._mud_multimesh.visible_instance_count == 0, "submerged wheels cannot spray")
	effects.set_quality(0)
	check(effects.get_child_count() == 1 and effects._water_flight == null
		and effects._mud_flight == null, "off releases all visual pools")
	effects.free()

	visual.belt_speed_mps = PackedFloat64Array([-3.0, 3.0])
	effects = Wet.new()
	effects.set_quality(2)
	check(effects.prepare(visual, world), "tracked vehicle prepares")
	effects.update_render(0.005, spin, false)
	drops = effects._mud_flight.drops
	check(drops[0].velocity.z < 0.0 and drops[1].velocity.z > 0.0,
		"tracks use signed belt speed instead of the visual rocker radius")
	spin.wheel_throw = PackedFloat64Array([NAN, 1, 1, 1])
	effects.update_render(0.02, spin, false)
	check(effects._mud_multimesh.visible_instance_count == 0, "invalid samples clear the spray")
	print("RCV wheel spray: %d checks, %d failures" % [checks, failures])
	world.free()
	quit(1 if failures else 0)


# The impact at 614.9 ms falls between the 600 and 633 ms samples at 30 Hz.
# It must be dispatched once even though the next draw is after expiry.
func _retirement(effects: Wet) -> void:
	var landed: Array[Vector3] = []
	var on_hit := func(point: Vector3, _v: Vector3, _r: float) -> void: landed.append(point)
	effects.mud_landed.connect(on_hit)
	var once := _snapshot(0, 0)
	once.forward_speed_m_per_s = 0.0
	once.wheel_throw[0] = 0.1
	once.wheel_spin_rad_s[0] = 120
	var dry := _snapshot(0, 0)
	var first := Vector3.ZERO
	for rate: int in [30, 60, 120]:
		effects.reset()
		landed.clear()
		for frame in rate:
			effects.update_render(1.0 / rate, once if frame == 0 else dry, false)
		check(landed.size() == 1, "single impact through expiry at %d Hz" % rate)
		if landed.size() == 1:
			if rate == 30:
				first = landed[0]
			check(landed[0].is_equal_approx(first), "same ballistic crossing at %d Hz" % rate)
	effects.mud_landed.disconnect(on_hit)


func _tick_pulses(effects: Wet) -> void:
	var sample := Wet.Surface.new()
	var state := PackedFloat64Array()
	state.resize(31)
	sample.sample_valid = true
	sample.gravity = 4.9
	for i in 4:
		sample.hubs_world.append(Vector3(1.0, 0.1, 0.0))
		sample.hub_velocities.append(Vector3(3.0, 0.4, -2.0))
		sample.right_axes.append(Vector3.RIGHT)
		sample.ground_planes.append(Plane(Vector3.UP, 0))
		sample.rim_speed.append(5.0)
	var dry := _snapshot(0.0, 0.0)
	var wet := _snapshot(0.08, 0.0)
	effects.tick_driven = true
	var first := Vector3.ZERO
	for interval: int in [8, 4, 2]:
		effects.reset()
		for tick in 16:
			sample.throwing = tick == 2
			sample.throw_level[0] = 1.0 if sample.throwing else 0.0
			effects.accept_tick(1.0 / 240, state, wet if tick == 1 else dry, sample)
			if (tick + 1) % interval == 0:
				effects.update_render(interval / 240.0, dry, false)
		var drop := effects._mud_flight.drops[0]
		check(effects._mud_flight.serial == 1 and effects._water_flight.serial == 4,
			"isolated pulses survive %d ticks per draw" % interval)
		check(effects._audio_player.pulses == 1, "entry voice survives a dry final sample")
		check(drop.velocity.x > 2.0 and drop.velocity.y > 1.7 and drop.gravity == 4.9,
			"accepted lateral and vertical motion plus local gravity")
		if interval == 8:
			first = drop.origin
		check(drop.origin.is_equal_approx(first) and is_equal_approx(drop.born, 2.0 / 240),
			"draw cadence preserves release position and time")
		check(is_equal_approx(effects._clock_s, 16.0 / 240), "draw never advances accepted time")
	effects.reset()
	var hits: Array[Vector3] = []
	var on_hit := func(p: Vector3, _v: Vector3, _r: float) -> void: hits.append(p)
	effects.mud_landed.connect(on_hit)
	var bank := Plane(Vector3(-0.25, 1, 0).normalized(), Vector3.RIGHT)
	sample.ground_planes[0] = bank
	for tick in 160:
		sample.throwing = tick == 0
		sample.throw_level[0] = 1.0 if sample.throwing else 0.0
		effects.accept_tick(1.0 / 240, state, dry, sample)
	check(hits.size() == 1 and hits[0].y > 0.1 and absf(bank.distance_to(hits[0])) < 0.0001,
		"lateral clod hits the rising bank at its local elevation")
	effects.mud_landed.disconnect(on_hit)
	effects.tick_driven = false
	effects.reset()
	sample.free()
