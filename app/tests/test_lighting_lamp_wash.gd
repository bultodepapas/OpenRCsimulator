extends SceneTree
## FW-RGB-18C lamp wash: one omni per aircraft fed by its navigation lamps and strobes. Module checks (lamp_wash.gd),
## LightingVfx grant integration, and the player's stock kit as main.gd drives it.
const Lights := preload("res://render/world/aircraft_lights.gd")
const Vfx := preload("res://render/lighting/lighting_vfx.gd")
const LampWash := preload("res://render/lighting/lamp_wash.gd")
const Airplane := preload("res://render/airplane.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const SceneBudget := preload("res://render/lighting/lighting_scene_budget.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const RGB_STRIP := preload("res://render/lighting/rgb_strip.gdshader")

const FLASH_PEAK_S := 0.01 # inside the first 60 ms STROBE pulse
const BETWEEN_S := 0.5 # both strobe pulses are over
const SECOND_PULSE_S := 0.18
## Capture-route ticks: round(8.01 × 240) = 1922 → 8.00833 s (first pulse); round(8.5 × 240) = 2040 → 8.5 s (dark).
const STOCK_FLASH_S := 1922.0 / 240.0
const STOCK_BETWEEN_S := 2040.0 / 240.0
const NAV_POSITIONS := {"nav_left": Vector3(-1.0, 0.0, 0.0), "nav_right": Vector3(1.0, 0.0, 0.0), "nav_tail": Vector3(0.0, 0.1, 0.8)}
const NAV_NORMALS := {"nav_left": Vector3.LEFT, "nav_right": Vector3.RIGHT, "nav_tail": Vector3.BACK}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var saved := {"aircraft_lighting_quality": Policy.quality,
		"aircraft_lighting_reduced_flashes": Policy.reduced_flashes,
		"aircraft_lighting_show_vfx": Policy.show_vfx}
	ShaderClock.register()
	Policy.apply({"aircraft_lighting_quality": "standard"})
	var stage := Node3D.new()
	root.add_child(stage)
	await process_frame
	_test_module_helpers()
	_test_module_evaluate(stage)
	_test_flash_coupling_and_weighting(stage)
	_test_reduced_flashes(stage)
	_test_modes_and_no_work(stage)
	_test_lifetime(stage)
	_test_owner_grants(stage)
	_test_separate_nav_cones(stage)
	_test_directional_flash(stage)
	_test_tail_priority(stage)
	_test_two_aircraft(stage)
	_test_stock_kit(stage)
	stage.free()
	Policy.apply(saved)
	await process_frame
	print("Lighting lamp wash: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _test_flash_coupling_and_weighting(stage: Node3D) -> void:
	Policy.apply({"aircraft_lighting_quality": "standard"})
	var actor := _actor(stage, "WashFlash", true, [])
	var kit: Node3D = actor.get_node("NightKit")
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile([]))
	vfx.set_mode("all")
	_check("no wash node or grant exists before a clock sample", _wash(kit) == null and _grant(vfx) == 0
		and int(vfx.budget_info().lamp_wash.allocated) == 0)
	vfx.advance(FLASH_PEAK_S, _telemetry())
	var light := _wash(kit)
	_check("a free grant creates exactly one wash in the same advance", light != null and light.visible
		and kit.find_children("*", "Light3D", true, false).size() == 1)
	if light == null:
		vfx.dispose()
		actor.free()
		return
	_check("the wash is an internal kit child named lamp_wash", light.get_parent() == kit
		and kit.get_children().all(func(child: Node) -> bool: return child != light))
	_check("an aircraft without tape takes one spill grant for its wash", light.visible and _grant(vfx) == 1
		and int(vfx.budget_info().spill_lights_allocated) == 0 and int(vfx.budget_info().lamp_wash.allocated) == 1)
	_check("the wash is bounded and shadowless", is_equal_approx(light.omni_range, LampWash.RANGE_M)
		and not light.shadow_enabled and light.is_scale_disabled())
	var flash_energy := light.light_energy
	var flash_position := light.position
	var flash_color := light.light_color
	vfx.advance(BETWEEN_S, _telemetry())
	var between_energy := light.light_energy
	_check("flash peak is brighter than the steady navigation term", flash_energy > between_energy * 3.0 and between_energy > 0.0)
	_check("the grant is kept between flashes", light.visible and _grant(vfx) == 1)
	# Equal steady navigation lamps: the centroid and linear mean colour, pushed out along the mean normal.
	var centroid := Vector3.ZERO
	var linear := Vector3.ZERO
	for lamp_name: String in NAV_POSITIONS:
		centroid += NAV_POSITIONS[lamp_name] / 3.0
		var c := _nav_color(lamp_name).srgb_to_linear()
		linear += Vector3(c.r, c.g, c.b) / 3.0
	var expected := centroid + Vector3.BACK * LampWash.CLEARANCE_M
	_check("between flashes the wash sits at the navigation lamps' weighted centre plus clearance",
		light.position.is_equal_approx(expected))
	_check("between flashes the colour is the emission-weighted navigation mean",
		light.light_color.is_equal_approx(Color(linear.x, linear.y, linear.z).linear_to_srgb()))
	var expected_between := minf(LampWash.ENERGY, Vfx.SPILL_MAX_EXPOSED_ENERGY) * 3.0 * 0.15
	_check("steady energy is the capped base times the summed emission", absf(between_energy - expected_between) < 0.000001)
	var strobe_mid := Vector3(0.0, 0.0, 0.1)
	_check("during a flash the wash moves toward the flashing strobes and whitens",
		flash_position.distance_to(strobe_mid) < light.position.distance_to(strobe_mid)
		and flash_color.g > light.light_color.g * 0.99 and flash_color.b > light.light_color.b)
	_check("flash energy is bounded by the summed-emission cap", absf(flash_energy
		- minf(LampWash.ENERGY, Vfx.SPILL_MAX_EXPOSED_ENERGY) * LampWash.MAX_EMISSION) < 0.000001)
	vfx.advance(SECOND_PULSE_S, _telemetry())
	_check("the second strobe pulse flashes the wash too", light.light_energy > between_energy * 3.0)
	vfx.advance(FLASH_PEAK_S, _telemetry()) # a rewind resets and resamples the same clock value
	_check("the same clock value gives the same wash", is_equal_approx(light.light_energy, flash_energy)
		and light.position.is_equal_approx(flash_position) and light.light_color.is_equal_approx(flash_color))
	vfx.advance(FLASH_PEAK_S, _telemetry(0.0, 10000.0))
	_check("night exposure caps the wash like spill", absf(light.light_energy
		- Vfx.SPILL_MAX_EXPOSED_ENERGY / 10000.0 * LampWash.MAX_EMISSION) < 0.0000000001)
	vfx.advance(FLASH_PEAK_S, _telemetry(30.0))
	_check("the spill distance fade dims the wash", light.light_energy > 0.0 and light.light_energy < flash_energy)
	vfx.advance(FLASH_PEAK_S, _telemetry(40.0))
	_check("beyond the spill range the wash releases its grant", not light.visible and _grant(vfx) == 0)
	var wreck := actor.duplicate()
	_check("a wreck duplicate copies no wash", wreck.find_children("*", "Light3D", true, false).is_empty())
	wreck.free()
	vfx.dispose()
	actor.free()


func _test_reduced_flashes(stage: Node3D) -> void:
	var actor := _actor(stage, "WashReduced", true, [])
	var kit: Node3D = actor.get_node("NightKit")
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile([]))
	vfx.set_mode("all")
	Policy.reduced_flashes = true
	vfx.advance(FLASH_PEAK_S, _telemetry())
	var light := _wash(kit)
	var peak := light.light_energy
	vfx.advance(BETWEEN_S, _telemetry())
	_check("reduced flashes: the wash follows steady strobes and does not flash", light.visible and peak > 0.0
		and is_equal_approx(light.light_energy, peak))
	Policy.reduced_flashes = false
	vfx.advance(BETWEEN_S + 1.0, _telemetry())
	_check("restoring flashes restores the dark interval", light.light_energy < peak * 0.5)
	vfx.dispose()
	actor.free()


func _test_modes_and_no_work(stage: Node3D) -> void:
	var actor := _actor(stage, "WashModes", true, [])
	var kit: Node3D = actor.get_node("NightKit")
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile([]))
	_set_mode(kit, vfx, "nav")
	vfx.advance(FLASH_PEAK_S, _telemetry())
	var light := _wash(kit)
	_check("NAV lights the wash from its navigation lamps and strobes", light != null and light.visible and _grant(vfx) == 1)
	_set_mode(kit, vfx, "off")
	var updates := int(vfx.budget_info().lamp_wash.updates)
	_check("OFF synchronously hides the wash and returns its grant", not light.visible and _grant(vfx) == 0)
	for step in 5:
		vfx.advance(FLASH_PEAK_S + float(step), _telemetry())
	_check("OFF does no wash work", int(vfx.budget_info().lamp_wash.updates) == updates and not light.visible
		and is_zero_approx(light.light_energy))
	_set_mode(kit, vfx, "all")
	vfx.advance(FLASH_PEAK_S + 6.0, _telemetry())
	_check("ALL relights the wash", light.visible and _grant(vfx) == 1)
	kit.visible = false
	vfx.advance(FLASH_PEAK_S + 7.0, _telemetry())
	updates = int(vfx.budget_info().lamp_wash.updates)
	for step in 5:
		vfx.advance(FLASH_PEAK_S + 8.0 + float(step), _telemetry())
	_check("a hidden kit releases the grant and does no wash work", not light.visible and _grant(vfx) == 0
		and int(vfx.budget_info().lamp_wash.updates) == updates)
	kit.visible = true
	for lamp_name: String in ["nav_left", "nav_right", "nav_tail", "strobe_left", "strobe_right"]:
		(kit.get_node(lamp_name) as Node3D).visible = false
	vfx.advance(FLASH_PEAK_S + 14.0, _telemetry())
	_check("no shown lamp: no grant is requested", not light.visible and _grant(vfx) == 0)
	for lamp_name: String in ["nav_left", "nav_right", "nav_tail", "strobe_left", "strobe_right"]:
		(kit.get_node(lamp_name) as Node3D).visible = true
	(kit.get_node("strobe_left") as Node3D).set_meta("gate_open", false)
	(kit.get_node("strobe_right") as Node3D).set_meta("gate_open", false)
	vfx.advance(FLASH_PEAK_S + 15.0, _telemetry())
	var nav_only := light.light_energy
	(kit.get_node("strobe_left") as Node3D).set_meta("gate_open", true)
	(kit.get_node("strobe_right") as Node3D).set_meta("gate_open", true)
	vfx.advance(FLASH_PEAK_S + 16.0, _telemetry())
	_check("a gated strobe stops feeding the wash", light.visible and nav_only > 0.0 and light.light_energy > nav_only * 3.0)
	Policy.quality = "low"
	updates = int(vfx.budget_info().lamp_wash.updates)
	vfx.advance(FLASH_PEAK_S + 17.0, _telemetry())
	_check("Low has no wash and does no wash work", not light.visible and _grant(vfx) == 0
		and int(vfx.budget_info().lamp_wash.updates) == updates)
	Policy.quality = "standard"
	vfx.dispose()
	actor.free()


func _test_lifetime(stage: Node3D) -> void:
	var actor := _actor(stage, "WashLifetime", true, [])
	var kit: Node3D = actor.get_node("NightKit")
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile([]))
	vfx.set_mode("all")
	vfx.advance(FLASH_PEAK_S, _telemetry())
	var light := _wash(kit)
	kit.reparent(stage)
	vfx.advance(FLASH_PEAK_S + 1.0, _telemetry())
	_check("a detached kit releases the wash grant", not light.visible and _grant(vfx) == 0)
	kit.reparent(actor)
	vfx.advance(FLASH_PEAK_S + 2.0, _telemetry())
	_check("a reattached kit reacquires it", light.visible and _grant(vfx) == 1)
	var light_ref: WeakRef = weakref(light)
	var budget: RefCounted = SceneBudget.for_world(actor.get_world_3d())
	kit.free() # The kit is replaced: its internal wash goes with it.
	_check("a replaced kit leaves no wash node", light_ref.get_ref() == null
		and actor.find_children("*", "Light3D", true, false).is_empty() and int(vfx.budget_info().lamp_wash.allocated) == 0)
	vfx.dispose() # AircraftLightingRig3D.advance disposes its VFX once the kit is gone.
	_check("the rig's disposal of a replaced kit returns the grant", _owner_total(budget) == 0)
	actor.free()
	actor = _actor(stage, "WashDispose", true, [])
	kit = actor.get_node("NightKit")
	vfx.configure(actor, kit, _profile([]))
	vfx.set_mode("all")
	vfx.advance(FLASH_PEAK_S, _telemetry())
	light_ref = weakref(_wash(kit))
	_check("a fresh configuration grants the wash again", _owner_total(budget) == 1)
	vfx.dispose()
	_check("disposal frees the wash and returns the grant", light_ref.get_ref() == null
		and actor.find_children("*", "Light3D", true, false).is_empty() and _owner_total(budget) == 0)
	actor.free()


func _test_owner_grants(stage: Node3D) -> void:
	Policy.apply({"aircraft_lighting_quality": "standard"})
	var actor := _actor(stage, "WashTape", true, ["strip_left", "strip_right"])
	var kit: Node3D = actor.get_node("NightKit")
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile(["strip_left", "strip_right"]))
	vfx.set_mode("all")
	vfx.advance(FLASH_PEAK_S, _telemetry())
	var light := _wash(kit)
	var spills := kit.find_children("strip_spill_*", "OmniLight3D", true, false)
	_check("Standard: two tape spills keep both grants and no wash is created", spills.size() == 2
		and spills.all(func(spill: OmniLight3D) -> bool: return spill.visible)
		and light == null and _grant(vfx) == 2)
	Policy.quality = "high"
	vfx.advance(FLASH_PEAK_S + 1.0, _telemetry())
	light = _wash(kit)
	_check("High: the per-owner limit of two still excludes the wash", light == null and _grant(vfx) == 2)
	Policy.quality = "standard"
	vfx.set_mode("nav")
	vfx.advance(FLASH_PEAK_S + 2.0, _telemetry())
	light = _wash(kit)
	_check("NAV turns tape off; the wash uses the grant the tape would have used", light != null and light.visible
		and spills.all(func(spill: OmniLight3D) -> bool: return not spill.visible) and _grant(vfx) == 1)
	vfx.dispose()
	actor.free()
	actor = _actor(stage, "WashOneTape", true, ["strip_left"])
	kit = actor.get_node("NightKit")
	vfx.configure(actor, kit, _profile(["strip_left"]))
	vfx.set_mode("all")
	vfx.advance(FLASH_PEAK_S, _telemetry())
	light = _wash(kit)
	_check("one tape spill leaves its second grant to the wash", light != null and light.visible and _grant(vfx) == 2
		and int(vfx.budget_info().spill_lights_allocated) == 1)
	vfx.dispose()
	actor.free()


func _test_separate_nav_cones(stage: Node3D) -> void:
	Policy.apply({"aircraft_lighting_quality": "standard"})
	var actor := _actor(stage, "SeparateNavCones", true, [])
	var kit := actor.get_node("NightKit") as Node3D
	var left := kit.get_node("nav_left") as MeshInstance3D
	var right := kit.get_node("nav_right") as MeshInstance3D
	kit.get_node("nav_tail").visible = false
	left.set_meta("lamp_aperture_offset_m", 0.003)
	var profile := _profile(["nav_left", "nav_right"])
	profile.version = 2
	profile["installation"] = "fitted"
	var vfx := Vfx.new()
	vfx.configure(actor, kit, profile)
	vfx.set_mode("nav")
	_check("explicit nav cones are lazy until eligible", int(vfx.budget_info().nav_spots_allocated) == 0)
	vfx.advance(BETWEEN_S, _telemetry())
	var port := left.get_node_or_null("nav_spill") as SpotLight3D
	var starboard := right.get_node_or_null("nav_spill") as SpotLight3D
	_check("one grant per navigation aperture, with no centroid wash", port != null and starboard != null and _wash(kit) == null and _grant(vfx) == 2)
	if port != null and starboard != null:
		_check("each cone retains its lens color", port.light_color.is_equal_approx(_nav_color("nav_left")) and starboard.light_color.is_equal_approx(_nav_color("nav_right")))
		_check("port starts at the aperture and each cone faces outboard", port.global_position.is_equal_approx(left.global_position + Vector3.LEFT * 0.003)
			and (-port.global_basis.z).dot(Vector3.LEFT) > 0.999 and (-starboard.global_basis.z).dot(Vector3.RIGHT) > 0.999)
		var traced := _telemetry()
		traced["raster_navigation"] = false
		vfx.advance(BETWEEN_S, traced)
		_check("traced aircraft ownership withdraws both raster-only cones", _grant(vfx) == 0 and not port.visible and not starboard.visible)
		vfx.advance(BETWEEN_S, _telemetry())
		vfx.set_mode("off")
		_check("power off releases both grants immediately", _grant(vfx) == 0 and not port.visible and not starboard.visible)
		# At a night exposure the energy is about 0.000001: switching back on must still light the lamp.
		var night := _telemetry(0.0, 49000.0)
		vfx.set_mode("nav")
		vfx.advance(BETWEEN_S, night)
		var night_energy := starboard.light_energy
		vfx.set_mode("off")
		vfx.set_mode("nav")
		vfx.advance(BETWEEN_S, night)
		_check("a night spill relights after power off", starboard.visible and night_energy > 0.0 and night_energy < 0.00001
			and absf(starboard.light_energy / night_energy - 1.0) < 0.001)
		vfx.set_mode("off")
		vfx.advance(BETWEEN_S, _telemetry())
		left.visible = false
		vfx.set_mode("nav")
		_check("hidden port stays dark independently while starboard reuses its light", _grant(vfx) == 1 and not port.visible and starboard.visible and right.get_node("nav_spill") == starboard)
		vfx.advance(BETWEEN_S, _telemetry(10000.0))
		_check("distance releases the remaining receiver light", _grant(vfx) == 0 and not starboard.visible)
	vfx.dispose()
	_check("source-owned cone nodes are released on dispose", not left.has_node("nav_spill") and not right.has_node("nav_spill"))
	actor.free()


func _test_tail_priority(stage: Node3D) -> void:
	Policy.apply({"aircraft_lighting_quality": "standard"})
	var actor := _actor(stage, "TailPriority", true, ["strip_left"])
	var kit := actor.get_node("NightKit") as Node3D
	var profile := _profile(["nav_left", "nav_right", "nav_tail", "strip_left"])
	profile.version = 2
	profile["installation"] = "fitted"
	var vfx := Vfx.new()
	vfx.configure(actor, kit, profile)
	vfx.set_mode("all")
	vfx.advance(BETWEEN_S, _telemetry())
	var tape := kit.get_node_or_null("strip_left/strip_spill_left") as SpotLight3D
	_check("in ALL the fitted strip takes priority over tail projection", tape != null and tape.visible
		and not kit.has_node("nav_tail/nav_spill") and _grant(vfx) == 3)
	vfx.set_mode("nav")
	vfx.advance(BETWEEN_S, _telemetry())
	var tail := kit.get_node_or_null("nav_tail/nav_spill") as SpotLight3D
	_check("NAV uses the spare fitted slot for the white aft aperture", tail != null and tail.visible and tail.light_color == Color.WHITE
		and (-tail.global_basis.z).dot(Vector3.BACK) > 0.999 and not tape.visible and _grant(vfx) == 3)
	vfx.set_mode("all")
	vfx.advance(BETWEEN_S, _telemetry())
	_check("returning the tape grant extinguishes the tail projection", tail != null and not tail.visible and tape.visible and _grant(vfx) == 3)
	vfx.dispose()
	actor.free()


func _test_directional_flash(stage: Node3D) -> void:
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
	var actor := _actor(stage, "DirectionalFlash", true, [])
	var kit := actor.get_node("NightKit") as Node3D
	var nav := kit.get_node("nav_left") as MeshInstance3D
	var paired := kit.get_node("strobe_left") as MeshInstance3D
	paired.transform = nav.transform
	paired.set_meta("lamp_aperture_offset_m", 0.001)
	nav.set_meta("lamp_aperture_offset_m", 0.001)
	kit.get_node("strobe_right").visible = false
	for id: String in ["strobe_dorsal", "strobe_ventral"]:
		var normal := Vector3.UP if id == "strobe_dorsal" else Vector3.DOWN
		var beacon := Lights.bulb(id, Color.RED, normal * 0.1, 0.01, Lights.LED_RADIANCE, Lights.STROBE)
		beacon.basis = Lights._mount_basis(normal)
		beacon.visible = false
		kit.add_child(beacon)
	var vfx := Vfx.new()
	vfx.drive_stock(actor, kit, BETWEEN_S, 1.0, 0.0, 1.0, 100)
	var port := nav.get_node_or_null("nav_spill") as SpotLight3D
	var steady := port.light_energy if port != null else 0.0
	vfx.drive_stock(actor, kit, FLASH_PEAK_S, 1.0, 0.0, 1.0, 100)
	_check("a shared aperture adds white pulse radiance to the real port source", steady > 0.0 and port.light_energy > steady * 1.9
		and port.light_color.g > 0.5 and not paired.has_node("strobe_spill") and not vfx.budget_info().scene_grant.has("strobe"))
	for id: String in ["strobe_dorsal", "strobe_ventral"]:
		var beacon := kit.get_node(id) as MeshInstance3D
		beacon.visible = true
		vfx.drive_stock(actor, kit, SECOND_PULSE_S, 1.0, 0.0, 1.0, 100)
		var spot := beacon.get_node_or_null("strobe_spill") as SpotLight3D
		_check(id + " uses the independent flash slot at its own red aperture", spot != null and spot.visible and spot.light_color == Color.RED
			and (-spot.global_basis.z).dot(beacon.global_basis.y) > 0.999 and _grant(vfx) == 2)
		vfx.drive_stock(actor, kit, BETWEEN_S, 1.0, 0.0, 1.0, 100)
		_check(id + " releases the flash slot between pulses", spot != null and not spot.visible and not vfx.budget_info().scene_grant.has("strobe"))
		Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": true})
		vfx.drive_stock(actor, kit, BETWEEN_S, 1.0, 0.0, 1.0, 100)
		_check(id + " remains steady when reduced flashes holds the visible diode on", spot != null and spot.visible and spot.light_energy > 0)
		Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
		beacon.visible = false
	vfx.dispose()
	actor.free()


func _test_two_aircraft(stage: Node3D) -> void:
	for quality: String in ["low", "standard", "high"]:
		Policy.apply({"aircraft_lighting_quality": quality})
		var near := _actor(stage, "WashNear" + quality, true, ["strip_left", "strip_right"])
		var far := _actor(stage, "WashFar" + quality, true, [])
		var near_vfx := Vfx.new()
		var far_vfx := Vfx.new()
		near_vfx.configure(near, near.get_node("NightKit"), _profile(["strip_left", "strip_right"]))
		far_vfx.configure(far, far.get_node("NightKit"), _profile([]))
		near_vfx.set_mode("all")
		far_vfx.set_mode("all")
		near_vfx.advance(FLASH_PEAK_S, _telemetry(1.0))
		far_vfx.advance(FLASH_PEAK_S, _telemetry(5.0))
		near_vfx.advance(FLASH_PEAK_S, _telemetry(1.0))
		var budget: RefCounted = SceneBudget.for_world(near.get_world_3d())
		var limit := {"low": 0, "standard": 2, "high": 4}[quality] as int
		var visible := _visible_lights(near) + _visible_lights(far)
		_check("%s: world spill total stays %d with two aircraft (tape + wash)" % [quality, limit],
			_owner_total(budget) <= limit and visible == _owner_total(budget)
			and int(budget.receipt().get("spill_limit", -1)) == limit)
		_check("%s: per-owner grants stay within two" % quality, _grant(near_vfx) <= 2 and _grant(far_vfx) <= 2)
		var expected_far := 0 if quality != "high" else 1
		_check("%s: the far wash uses only what the near tape left" % quality, _grant(near_vfx) == mini(2, limit)
			and _grant(far_vfx) == expected_far)
		near_vfx.set_mode("nav")
		near_vfx.advance(FLASH_PEAK_S, _telemetry(1.0))
		far_vfx.advance(FLASH_PEAK_S, _telemetry(5.0))
		visible = _visible_lights(near) + _visible_lights(far)
		_check("%s: two washes in NAV never exceed the world total" % quality, _owner_total(budget) <= limit
			and visible == _owner_total(budget) and _grant(near_vfx) == mini(1, limit) and _grant(far_vfx) == mini(1, limit))
		near_vfx.dispose()
		far_vfx.dispose()
		near.free()
		far.free()
	Policy.apply({"aircraft_lighting_quality": "standard"})


func _test_module_helpers() -> void:
	_check("module cap and fade constants are LightingVfx's spill values", LampWash.ENERGY == Vfx.SPILL_ENERGY
		and LampWash.MAX_EXPOSED_ENERGY == Vfx.SPILL_MAX_EXPOSED_ENERGY and LampWash.SPECULAR == Vfx.SPILL_SPECULAR
		and LampWash.FULL_DISTANCE_M == Vfx.SPILL_FULL_DISTANCE_M and LampWash.OFF_DISTANCE_M == Vfx.SPILL_OFF_DISTANCE_M
		and LampWash.RANGE_M > Vfx.SPILL_RANGE_M)
	var cap_ok := true
	for exposure: float in [0.0, 0.5, 1.0, 8.0, 10000.0]:
		cap_ok = cap_ok and is_equal_approx(LampWash.exposure_cap(exposure),
			minf(Vfx.SPILL_ENERGY, Vfx.SPILL_MAX_EXPOSED_ENERGY / maxf(exposure, 0.0001)))
	_check("the exposure cap is LightingVfx's spill formula", cap_ok)
	Policy.quality = "standard"
	_check("distance fade: full to 20 m, half at 30 m, none from 40 m", is_equal_approx(LampWash.distance_fade(0.0), 1.0)
		and is_equal_approx(LampWash.distance_fade(20.0), 1.0) and absf(LampWash.distance_fade(30.0) - 0.5) < 0.000001
		and is_zero_approx(LampWash.distance_fade(40.0)) and is_zero_approx(LampWash.distance_fade(NAN)))
	Policy.quality = "low"
	_check("Low has no wash at any distance", is_zero_approx(LampWash.distance_fade(0.0)))
	Policy.quality = "standard"
	var strobe: Vector4 = Lights.STROBE
	_check("strobe gate: lit in both 60 ms pulses, dark between", LampWash.flash_on(strobe, 0.0) == 1.0
		and LampWash.flash_on(strobe, 0.059) == 1.0 and LampWash.flash_on(strobe, 0.061) == 0.0
		and LampWash.flash_on(strobe, 0.1) == 0.0 and LampWash.flash_on(strobe, 0.161) == 1.0
		and LampWash.flash_on(strobe, 0.219) == 1.0 and LampWash.flash_on(strobe, 0.225) == 0.0
		and LampWash.flash_on(strobe, 0.5) == 0.0 and LampWash.flash_on(strobe, 1925.0 / 240.0) == 1.0)
	var wrap_ok := true
	for seconds: float in [1923.0 / 240.0, 1030.17, 2047.5, 4096.03]:
		wrap_ok = wrap_ok and LampWash.flash_on(strobe, seconds) == LampWash.flash_on(strobe, ShaderClock.value(seconds))
	_check("the gate agrees with the bulbs' wrapped sim_clock", wrap_ok)
	_check("steady and absent flash vectors stay lit", LampWash.flash_on(Vector4(1.0, 0.0, 0.0, 0.0), 0.5) == 1.0
		and LampWash.flash_on(null, 0.5) == 1.0)
	Policy.reduced_flashes = true
	_check("reduced flashes hold the strobe steady, as the bulb does", LampWash.flash_on(strobe, 0.5) == 1.0)
	Policy.reduced_flashes = false


func _test_module_evaluate(stage: Node3D) -> void:
	var actor := _actor(stage, "ModuleEvaluate", true, [])
	var kit: Node3D = actor.get_node("NightKit")
	var lamps := LampWash.collect(kit)
	_check("collect finds three navigation lamps and two strobes", lamps.size() == 5)
	kit.set_meta("supported_light_groups", ["navigation"])
	_check("an unsupported group is not collected", LampWash.collect(kit).size() == 3)
	kit.remove_meta("supported_light_groups")
	var wash := LampWash.create(kit)
	_check("create adds one hidden, bounded, shadowless internal kit child", wash != null and not wash.visible
		and wash.name == LampWash.NAME and wash.get_parent() == kit and kit.get_children().all(func(child: Node) -> bool: return child != wash)
		and is_equal_approx(wash.omni_range, LampWash.RANGE_M) and not wash.shadow_enabled and wash.is_scale_disabled())
	var cap := LampWash.exposure_cap(1.0)
	var ok := LampWash.evaluate(wash, kit, lamps, BETWEEN_S, cap, 1.0)
	var centroid := Vector3.ZERO
	var linear := Vector3.ZERO
	for lamp_name: String in NAV_POSITIONS:
		centroid += NAV_POSITIONS[lamp_name] / 3.0
		var c := _nav_color(lamp_name).srgb_to_linear()
		linear += Vector3(c.r, c.g, c.b) / 3.0
	_check("between flashes: the navigation lamps' centre pushed out along their mean normal", ok
		and wash.position.is_equal_approx(centroid + Vector3.BACK * LampWash.CLEARANCE_M))
	_check("between flashes: the emission-weighted linear mean colour",
		wash.light_color.is_equal_approx(Color(linear.x, linear.y, linear.z).linear_to_srgb()))
	_check("between flashes: capped base times the steady navigation sum", absf(wash.light_energy - cap * 3.0 * 0.15) < 0.000001)
	var between_position := wash.position
	LampWash.evaluate(wash, kit, lamps, FLASH_PEAK_S, cap, 0.5)
	_check("a flash moves the wash toward the strobes; bounded emission times the fade",
		wash.position.distance_to(Vector3(0, 0, 0.1)) < between_position.distance_to(Vector3(0, 0, 0.1))
		and absf(wash.light_energy - cap * LampWash.MAX_EMISSION * 0.5) < 0.000001)
	var flash_state := [wash.position, wash.light_color, wash.light_energy]
	LampWash.evaluate(wash, kit, lamps, FLASH_PEAK_S, cap, 0.5)
	_check("the same clock gives the same wash", [wash.position, wash.light_color, wash.light_energy] == flash_state)
	for lamp_name: String in NAV_POSITIONS:
		(kit.get_node(lamp_name) as Node3D).visible = false
	LampWash.evaluate(wash, kit, lamps, FLASH_PEAK_S, cap, 1.0)
	_check("opposite strobe normals cancel: the wash drops below their centre",
		wash.position.is_equal_approx(Vector3(0, 0, 0.1) + Vector3.DOWN * LampWash.CLEARANCE_M))
	_check("between flashes with only strobes the wash is dark but placeable",
		LampWash.evaluate(wash, kit, lamps, BETWEEN_S, cap, 1.0) and is_zero_approx(wash.light_energy))
	for lamp_name: String in NAV_POSITIONS:
		(kit.get_node(lamp_name) as Node3D).visible = true
	actor.transform = Transform3D(Basis.from_euler(Vector3(0.3, 0.5, -0.2)).scaled(Vector3(2.0, 0.5, 1.2)), Vector3(3, 1, -2))
	LampWash.evaluate(wash, kit, lamps, BETWEEN_S, cap, 1.0)
	var world_offset := wash.global_position - kit.global_transform * centroid
	var world_normal := (kit.global_transform.basis.inverse().transposed() * Vector3.BACK).normalized()
	_check("nonuniform scale keeps a world-space clearance along the transformed normal",
		absf(world_offset.length() - LampWash.CLEARANCE_M) < 0.000001 and world_offset.normalized().distance_to(world_normal) < 0.00001)
	wash.free()
	actor.free()


func _test_stock_kit(stage: Node3D) -> void:
	Policy.apply({"aircraft_lighting_quality": "standard"})
	var built: Dictionary = Airplane.build(Catalog.DEFAULT_ID)
	_check("the stock Ugly Stik builds", built.get("root") is Node3D)
	if not built.get("root") is Node3D:
		return
	var model: Node3D = built.root
	stage.add_child(model)
	var raster := Vfx.new()
	raster.drive_stock(model, null, STOCK_BETWEEN_S, 8.0, 5.0, 1.0, 100)
	_check("stock raster daylight leaves the kit and lights unallocated", not model.has_node("NightKit") and _grant(raster) == 0)
	var stock := LampWash.new()
	stock.drive(model, null, STOCK_FLASH_S, 8.0, 5.0)
	_check("no kit (never night yet): nothing is created", stock.light == null)
	var kit: Node3D = Lights.attach(model)
	raster.drive_stock(model, kit, STOCK_BETWEEN_S, 8.0, 5.0, 1.0, 100)
	var port := kit.get_node_or_null("nav_left/nav_spill") as SpotLight3D
	var starboard := kit.get_node_or_null("nav_right/nav_spill") as SpotLight3D
	_check("stock raster flight uses both world grants for opposite colors", _grant(raster) == 2
		and port != null and starboard != null and port.visible and starboard.visible
		and port.light_color.r > port.light_color.g and starboard.light_color.g > starboard.light_color.r)
	Lights.set_mode(kit, "off")
	raster.drive_stock(model, kit, STOCK_BETWEEN_S, 8.0, 5.0, 0.0, 100)
	_check("turning off stock returns its grants", _grant(raster) == 0)
	raster.dispose()
	_check("switching to legacy traced lighting releases raster children", not kit.has_node("nav_left/nav_spill"))
	Lights.set_mode(kit, "all")
	var strobe := kit.get_node_or_null("strobe_left") as MeshInstance3D
	_check("the stock strobe bulbs carry the STROBE vector on sim_clock", strobe != null
		and strobe.get_surface_override_material(0) == null
		and strobe.mesh.surface_get_material(0).get_shader_parameter("flash") == Lights.STROBE)
	for quality: String in ["standard", "high"]:
		Policy.quality = quality
		for mode: String in ["all", "nav"]:
			Lights.set_mode(kit, mode)
			stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
			var washes := kit.find_children(LampWash.NAME, "OmniLight3D", false, false)
			_check("%s %s: one lit wash under the stock kit" % [quality, mode], washes.size() == 1 and washes[0] == stock.light
				and stock.light.visible and stock.light.light_energy > 0.0)
	Lights.set_mode(kit, "all")
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	var flash := stock.light.light_energy
	stock.drive(model, kit, STOCK_BETWEEN_S, 8.0, 5.0)
	var between := stock.light.light_energy
	_check("flash coupling on the kit clock: tick 1922 flashes, tick 2040 is the steady navigation term",
		absf(flash - LampWash.exposure_cap(8.0) * LampWash.MAX_EMISSION) < 0.0000001 and between > 0.0 and flash > between * 3.0)
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	_check("the same kit clock gives the same stock wash", is_equal_approx(stock.light.light_energy, flash))
	Lights.set_mode(kit, "off")
	var updates := stock.updates
	for step in 5:
		stock.drive(model, kit, STOCK_FLASH_S + float(step), 8.0, 5.0)
	_check("OFF (also AUTO daylight): hidden and no wash work", not stock.light.visible and stock.updates == updates)
	Lights.set_mode(kit, "all")
	Policy.quality = "low"
	for step in 3:
		stock.drive(model, kit, STOCK_FLASH_S + float(step), 8.0, 5.0)
	_check("Low: hidden and no wash work", not stock.light.visible and stock.updates == updates)
	var fresh := LampWash.new()
	fresh.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	_check("Low creates nothing", fresh.light == null and kit.find_children(LampWash.NAME, "OmniLight3D", false, false).size() == 1)
	Policy.quality = "standard"
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 40.0)
	_check("beyond the spill range the stock wash is hidden", not stock.light.visible)
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	model.visible = false # the crash director hides the source aircraft when the wreck takes over
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	var wreck := model.duplicate()
	_check("crash hand-over: the hidden source's wash goes dark and the wreck copies none", not stock.light.visible
		and wreck.find_children(LampWash.NAME, "OmniLight3D", true, false).is_empty())
	wreck.free()
	model.visible = true
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	_check("a visible kit relights it", stock.light.visible)
	stock.release() # a lighting rig took over this aircraft
	_check("release frees the stock wash", stock.light == null
		and kit.find_children(LampWash.NAME, "OmniLight3D", false, false).is_empty())
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	var light_ref: WeakRef = weakref(stock.light)
	model.free() # aircraft replaced or flight closed: the kit and its wash go together
	stock.drive(model, kit, STOCK_FLASH_S, 8.0, 5.0)
	_check("freed with the kit; a freed kit is ignored and leaves no orphan", light_ref.get_ref() == null
		and not is_instance_valid(stock.light) and stage.find_children(LampWash.NAME, "OmniLight3D", true, false).is_empty())


func _actor(stage: Node3D, actor_name: String, lamps: bool, strips: Array) -> Node3D:
	var actor := Node3D.new()
	actor.name = actor_name
	stage.add_child(actor)
	var kit := Node3D.new()
	kit.name = "NightKit"
	actor.add_child(kit)
	if lamps:
		for lamp_name: String in NAV_POSITIONS:
			var nav := Lights.bulb(lamp_name, _nav_color(lamp_name), NAV_POSITIONS[lamp_name], Lights.NAV_SIZE_M)
			nav.basis = Lights._mount_basis(NAV_NORMALS[lamp_name])
			kit.add_child(nav)
		for side: String in ["left", "right"]:
			var sign := -1.0 if side == "left" else 1.0
			var strobe := Lights.bulb("strobe_" + side, Color.WHITE, Vector3(sign, 0.0, 0.1), Lights.NAV_SIZE_M * 1.4,
				Lights.LED_RADIANCE, Lights.STROBE)
			strobe.basis = Lights._mount_basis(Vector3.LEFT if side == "left" else Vector3.RIGHT)
			kit.add_child(strobe)
	for strip_name: String in strips:
		var sign := -1.0 if str(strip_name).ends_with("left") else 1.0
		var line := PackedVector3Array([Vector3(0.2 * sign, 0, 0), Vector3(0.8 * sign, 0, 0)])
		var strip := Lights.strip(strip_name, line, Color.WHITE, Vector3.UP, true, 0.015)
		var material := ShaderMaterial.new()
		material.shader = RGB_STRIP
		material.set_shader_parameter("face_dir", Vector3.UP)
		material.set_shader_parameter("width_m", 0.015)
		material.set_shader_parameter("use_path_uv", true)
		strip.set_surface_override_material(0, material)
		kit.add_child(strip)
	return actor


func _nav_color(lamp_name: String) -> Color:
	match lamp_name:
		"nav_left": return Color(1.0, 0.06, 0.04)
		"nav_right": return Color(0.08, 1.0, 0.25)
	return Color.WHITE


func _set_mode(kit: Node3D, vfx: RefCounted, mode: String) -> void:
	kit.visible = mode != "off" # NightKit OFF hides the kit; the rig applies it before the VFX.
	vfx.set_mode(mode)


func _wash(kit: Node3D) -> OmniLight3D:
	var found := kit.find_children("lamp_wash", "OmniLight3D", false, false)
	return found[0] as OmniLight3D if found.size() == 1 else null


func _grant(vfx: RefCounted) -> int:
	return int(vfx.budget_info().scene_grant.spill_lights)


func _owner_total(budget: RefCounted) -> int:
	var total := 0
	for grant: Dictionary in budget.receipt().get("grants", []):
		total += int(grant.get("spill_lights", 0))
	return total


func _visible_lights(actor: Node3D) -> int:
	var count := 0
	for node: Node in actor.find_children("*", "OmniLight3D", true, false):
		if (node as OmniLight3D).visible:
			count += 1
	return count


func _profile(enabled_zones: Array) -> Dictionary:
	var profile := Profile.preset("custom")
	profile.brightness = 1.0
	for zone: Dictionary in profile.zones:
		zone.enabled = zone.id in enabled_zones
		zone.brightness = 1.0
		zone.reactive = {"source": "none", "gain": 0.0}
	for effect: Dictionary in profile.effects:
		effect.enabled = false
	return profile


func _telemetry(distance := 0.0, exposure := 1.0) -> Dictionary:
	return {"distance_m": distance, "exposure": exposure, "effects_allowed": false}


func _check(label: String, ok: bool) -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: _failures += 1
