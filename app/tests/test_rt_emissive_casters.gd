extends SceneTree
## VQ-RT-N2b (lane patch 0016): the aircraft's lit lamps and LED strips as emission-only casters
## (render/ray_tracing/emissive_casters.gd). Headless, no GPU: a fake engine records the caster and emission calls.
## Covers the marked geometry on the stock Ugly Stik's real NightKit (hardware, never the halo surface), colour and
## energy from the lens materials on the shader clock, the strobe gate, reduced flashes, ALL / NAV / OFF, updates only
## on change, unmark paths and a Neon RGB rig (legacy and fitted) whose strips emit their pattern's mean.

const Emissive := preload("res://render/ray_tracing/emissive_casters.gd")
const BenchSignals := preload("res://ui/home_bench_signals.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const Airplane := preload("res://render/airplane.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const KitLights := preload("res://render/world/aircraft_lights.gd")
const Projected := preload("res://render/projected_shadow.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Patterns := preload("res://render/lighting/lighting_patterns.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Exposure := preload("res://render/world/exposure.gd")
## test_rt_lights.gd's ticks: 1922/240 s is inside the first 60 ms strobe pulse, 2040/240 s between pulses.
const FLASH_S := 1922.0 / 240.0
const BETWEEN_S := 2040.0 / 240.0
const NIGHT_EXPOSURE := 8.0

var checks := 0
var failures := 0


## Records the lane calls; `marks` holds the caster-marked instances, `emissions` each instance's last emission call.
class FakeEngine extends RefCounted:
	var calls: Array = []
	var marks := {}
	var emissions := {} # RID -> [Color, energy, emission_only]

	func call_engine(method: StringName, arguments: Array = []) -> Variant:
		calls.append([method, arguments.duplicate()])
		if method == Emissive.MARK:
			if bool(arguments[1]):
				marks[arguments[0]] = true
			else:
				marks.erase(arguments[0])
		elif method == Emissive.EMISSION:
			emissions[arguments[0]] = [arguments[1], float(arguments[2]), bool(arguments[3])]
		return null

	func count(method: StringName) -> int:
		return calls.filter(func(call: Array) -> bool: return call[0] == method).size()


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" (" + detail + ")") if not detail.is_empty() else "")


func run() -> void:
	var saved_quality: String = Policy.quality
	var saved_flashes: bool = Policy.reduced_flashes
	var saved_exposure := Exposure.last
	ShaderClock.register()
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
	Exposure.last = NIGHT_EXPOSURE
	_test_pure()
	_test_stock_kit()
	_test_rgb_rig(false)
	_test_rgb_rig(true)
	Policy.apply({"aircraft_lighting_quality": saved_quality, "aircraft_lighting_reduced_flashes": saved_flashes})
	Exposure.last = saved_exposure
	ShaderClock.update(0.0)
	print("RT emissive casters: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_pure() -> void:
	var key := Emissive.emission_key(Color(0.5, 0.0, 0.0))
	check("N2b: a key is the hue at full brightness and the energy step", key == Vector4i(255, 0, 0, -16))
	check("N2b: black and NaN have no emission", Emissive.emission_key(Color.BLACK) == Emissive._OFF
		and Emissive.emission_key(Color(NAN, 0.0, 0.0)) == Emissive._OFF)
	var saved := Exposure.stored
	var faint := Color(0.0, pow(2.0, -22.0), 0.0)
	Exposure.stored = 1.0
	check("N2b: sub-threshold emission stays off at unit gain", Emissive.emission_key(faint) == Emissive._OFF)
	check("N2b: flight exposure preserves faint RGB without scaling its energy",
		Emissive.emission_key(faint, 823803.0) == Vector4i(0, 255, 0, -352))
	Exposure.stored = 16384.0
	check("N2b: a moonless lens survives with its original energy", Emissive.emission_key(faint) == Vector4i(0, 255, 0, -352))
	Exposure.stored = saved
	check("N2b: a change below one energy step keeps the key", Emissive.emission_key(Color(0.5, 0.0, 0.0))
		== Emissive.emission_key(Color(0.505, 0.0, 0.0)) and Emissive.emission_key(Color(0.55, 0.0, 0.0)) != key)
	var strip := Node3D.new()
	strip.set_meta("lighting_width_m", 0.015)
	strip.set_meta("lighting_led_count", 31)
	strip.set_meta("lighting_centerline", PackedVector3Array([Vector3.ZERO, Vector3(1.0, 0.0, 0.0)]))
	check("N2b: a strip's fill is its LED packages over its tape", is_equal_approx(Emissive.strip_fill(strip),
		31.0 * PI * 0.0032 * 0.0032 / 0.015))
	strip.free()
	check("N2b: the bulb fill is the lens dome over the flange", is_equal_approx(Emissive.BULB_FILL, 0.1764 / 0.2916))


## The kit children with real lamp geometry: the physical bulbs and strips whose hardware surface is opaque.
func _expected(kit: Node3D) -> Array[String]:
	var names: Array[String] = []
	for child: Node in kit.get_children():
		if child is MeshInstance3D and bool(child.get_meta("lighting_physical", false)) \
				and (child as MeshInstance3D).mesh.get_surface_count() >= 2 and Projected.surface_casts(child, 1):
			names.append(str(child.name))
	names.sort()
	return names


func _names(nodes: Array) -> Array[String]:
	var names: Array[String] = []
	for node: Node in nodes:
		names.append(str(node.name))
	names.sort()
	return names


func _emission(fake: FakeEngine, node: GeometryInstance3D) -> Array:
	return fake.emissions.get(node.get_instance(), [])


func _pulse_updates(fake: FakeEngine, start: int, kit: Node) -> bool:
	# The fin beacon and both wingtip strobes change at these two clock samples.
	var pending := {}
	for lamp in ["strobe_left", "strobe_right", "strobe_dorsal"]:
		pending[(kit.get_node(lamp) as GeometryInstance3D).get_instance()] = true
	for call: Array in fake.calls.slice(start):
		if call[0] != Emissive.EMISSION or not pending.erase(call[1][0]):
			return false
	return pending.is_empty()


func _test_bench_signals(model: Node3D, kit: Node3D) -> void:
	var fake := FakeEngine.new()
	var emissive := Emissive.new()
	emissive.engine = fake.call_engine
	var clock := ShaderClock.last_clock
	var tip := kit.get_node("strobe_left") as MeshInstance3D
	var fin := kit.get_node("strobe_dorsal") as MeshInstance3D
	var nav := kit.get_node("nav_right") as MeshInstance3D
	var original := tip.get_active_material(0)
	var signals := BenchSignals.new(kit)
	signals.advance(6.0 / 240.0)
	emissive.update(model, true)
	var pulse := float(_emission(fake, tip)[1])
	var green := _emission(fake, nav)
	var rising := float(_emission(fake, fin)[1])
	check("Home.5: focus the double flash only, keeping the red beacon and navigation halos",
		tip.get_active_material(0).get_shader_parameter("double_flash") == true
		and fin.get_active_material(0).get_shader_parameter("double_flash") == false
		and nav.get_active_material(0).get_shader_parameter("double_flash") == false)
	check("Home.5: the dome flashes and only its hardware takes the ray", pulse > 0.0
		and not Projected.surface_casts(tip, 0) and Projected.surface_casts(tip, 1) and bool(_emission(fake, tip)[2]))
	signals.advance(18.0 / 240.0)
	emissive.update(model, true)
	check("Home.5: dark gap, steady green and rising red beacon", float(_emission(fake, tip)[1]) == 0.0
		and green == _emission(fake, nav) and (green[0] as Color).g > 0.99 and float(green[1]) > 0.0
		and rising > 0.0 and float(_emission(fake, fin)[1]) > rising)
	signals.advance(20.0 / 240.0)
	emissive.update(model, true)
	check("Home.5: second pulse, same amplitude and fixed world clock", float(_emission(fake, tip)[1]) == pulse
		and ShaderClock.last_clock == clock)
	Policy.apply({"aircraft_lighting_reduced_flashes": true})
	signals.advance(0.0)
	emissive.update(model, true)
	var steady := float(_emission(fake, tip)[1])
	check("Home.5: Reduced flashes stays steady through a gap", not signals.advance(0.4) and steady > 0.0 and steady < pulse)
	Policy.apply({})
	signals.restore()
	emissive.clear()
	check("Home.5: release restores the stock lens", tip.get_active_material(0) == original)


func _test_bench_tape(model: Node3D, kit: Node3D) -> void:
	var owner := BenchSignals.Navigation.new()
	var original_mode := str(kit.get_meta("mode"))
	KitLights.set_mode(kit, "all")
	for quality in ["standard", "high"]:
		Policy.apply({"aircraft_lighting_quality": quality})
		owner.drive_stock(model, kit, 0.5, 823803.0, 2.0, 1.0, 0)
		var expected := ["strip_left", "strip_right"] if quality == "high" else ["strip_belly"]
		var valid := true
		var total_energy := 0.0
		var lights := kit.find_children("strip_spill_*", "SpotLight3D", true, false)
		for light: SpotLight3D in lights:
			total_energy += light.light_energy
			var strip := light.get_parent() as MeshInstance3D
			valid = valid and light.is_visible_in_tree() and light.light_energy > 0.0 \
				and light.global_basis.z.y > 0.0 and expected.has(str(strip.name)) \
				and light.light_color == strip.get_active_material(0).get_shader_parameter("light_color")
		check("Home.6: %s uses the installed tape and keeps both navigation grants" % quality,
			valid and lights.size() == expected.size() and owner.budget_info().scene_grant.spill_lights == 2 + lights.size())
		var nominal := BenchSignals.LampWash.spill_energy(823803.0)
		check("Home.6: %s tape shares a bounded pool, brighter than a single strip only on High" % quality,
			(total_energy > nominal and total_energy < 2.0 * nominal) if quality == "high" else
			is_equal_approx(total_energy / nominal, 1.0))
		KitLights.set_mode(kit, "nav")
		owner.drive_stock(model, kit, 0.5, 823803.0, 2.0, 1.0, 0)
		check("Home.6: NAV cuts off the tape", lights.all(func(light: Light3D) -> bool:
			return not light.visible and light.light_energy == 0.0))
		KitLights.set_mode(kit, "all")
		owner.dispose()
		check("Home.6: stock kit has no orphan lights", kit.find_children("strip_spill_*", "Light3D", true, false).is_empty())
	var right := kit.get_node("strip_right") as MeshInstance3D
	var belly := kit.get_node("strip_belly") as MeshInstance3D
	var saved := right.transform
	# Reverse the strip's span in the aircraft frame, leaving its local
	# stations untouched. The chosen LED must still be near the fuselage.
	var line: PackedVector3Array = right.get_meta("lighting_centerline")
	right.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.RIGHT * (line[0].x + line[-1].x))
	owner.drive_stock(model, kit, 0.5, 823803.0, 2.0, 1.0, 0)
	var spot := right.get_node_or_null("strip_spill_right") as SpotLight3D
	var middle := absf(line[0].x + line[-1].x) * 0.5
	check("Home.6: rotated offset strip keeps the inboard light",
		spot != null and spot.is_visible_in_tree() and absf(model.to_local(spot.global_position).x) < middle)
	owner.dispose()
	right.transform = Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO)
	owner.drive_stock(model, kit, 0.5, 823803.0, 2.0, 1.0, 0)
	check("Home.6: a strip facing away from the deck falls back to belly",
		belly.has_node("strip_spill_belly") and not right.has_node("strip_spill_right"))
	owner.dispose()
	# If one wing hangs beyond the light's useful range, keep the pool
	# centred. A missing belly must leave the stock kit alone.
	right.transform = saved
	right.position += Vector3.RIGHT * 2.0
	owner.drive_stock(model, kit, 0.5, 823803.0, 2.0, 1.0, 0)
	var spills := kit.find_children("strip_spill_*", "SpotLight3D", true, false)
	check("Home.6: overhanging wing uses the belly without adding a tail light",
		spills.size() == 1 and spills[0].get_parent() == belly and owner.budget_info().scene_grant.spill_lights == 3)
	owner.dispose()
	belly.set_meta("lighting_physical", false)
	owner.drive_stock(model, kit, 0.5, 823803.0, 2.0, 1.0, 0)
	check("Home.6: no synthetic tape light without a physical source",
		kit.find_children("strip_spill_*", "Light3D", true, false).is_empty() and owner.budget_info().scene_grant.spill_lights == 2)
	owner.dispose()
	belly.set_meta("lighting_physical", true)
	right.transform = saved
	Policy.apply({"aircraft_lighting_quality": "low"})
	check("Home.6: no tape allocation on Low", BenchSignals.Navigation.tape_slots() == 0)
	Policy.apply({})
	ScenePolicy.apply({"scene_lights": "3"})
	check("Home.6: managed levels with only two grants keep them for the tips", BenchSignals.Navigation.tape_slots() == 0)
	ScenePolicy.apply({})
	KitLights.set_mode(kit, original_mode)


func _test_stock_kit() -> void:
	var built: Dictionary = Airplane.build(Catalog.DEFAULT_ID)
	if not built.get("root") is Node3D:
		check("N2b: the stock Ugly Stik builds", false)
		return
	var model: Node3D = built.root
	var world := Node3D.new()
	get_root().add_child(world)
	world.add_child(model)
	var kit: Node3D = KitLights.attach(model)
	_test_bench_signals(model, kit)
	_test_bench_tape(model, kit)
	var fake := FakeEngine.new()
	var emissive := Emissive.new()
	emissive.engine = fake.call_engine
	ShaderClock.update(BETWEEN_S)

	emissive.update(model, false)
	check("N2b: not wanted: no call, nothing scanned", fake.calls.is_empty() and emissive._entries.is_empty())
	emissive.update(null, true)
	check("N2b: no aircraft: no call", fake.calls.is_empty())

	emissive.update(model, true)
	var marked := emissive.marked_nodes()
	var names := _names(marked)
	var expected := _expected(kit)
	check("N2b: every lit lamp bulb and strip of the stock kit is marked, nothing else", names == expected
		and names.has("nav_left") and names.has("nav_right") and names.has("nav_tail") and names.has("strobe_left")
		and names.has("strobe_right") and names.has("landing_lamp") and names.has("strip_left"), str(names))
	var halo_free := true
	for node: GeometryInstance3D in marked:
		halo_free = halo_free and not Projected.surface_casts(node as MeshInstance3D, 0) and Projected.surface_casts(node as MeshInstance3D, 1)
	check("N2b: the halo/lens surface is never traced, the opaque hardware is", halo_free)
	var casters := _names(EngineScene.aircraft_casters(model))
	check("N2b: no emissive mark is an aircraft caster", names.all(func(label: String) -> bool: return not casters.has(label)))
	check("N2b: each marked node is a caster of the engine scene, emission-only", fake.marks.size() == marked.size()
		and marked.all(func(node: GeometryInstance3D) -> bool:
			return fake.marks.has(node.get_instance()) and bool(_emission(fake, node)[2])))

	var nav := kit.get_node("nav_left") as MeshInstance3D
	var red: Array = _emission(fake, nav)
	var expected_energy := minf(2.5, 0.9 / NIGHT_EXPOSURE) * Emissive.LENS_SHAPE * Emissive.BULB_FILL
	check("N2b: the port lamp emits its lens colour and energy", not red.is_empty() and (red[0] as Color).r > 0.99
		and (red[0] as Color).g < 0.1 and absf(float(red[1]) / expected_energy - 1.0) < 0.05, str(red))
	var strobe := kit.get_node("strobe_left") as MeshInstance3D
	var between: Array = _emission(fake, strobe)
	check("N2b: between pulses a strobe is marked but dark", fake.marks.has(strobe.get_instance()) and float(between[1]) == 0.0
		and bool(between[2]))

	var calls := fake.calls.size()
	emissive.update(model, true)
	check("N2b: an unchanged frame calls nothing", fake.calls.size() == calls)
	ShaderClock.update(FLASH_S)
	emissive.update(model, true)
	var pulse: Array = _emission(fake, strobe)
	check("N2b: white wingtip pulse and fin beacon update together", _pulse_updates(fake, calls, kit)
		and float(pulse[1]) > 0.0 and (pulse[0] as Color).is_equal_approx(Color8(255, 255, 255)), str(pulse))
	calls = fake.calls.size()
	emissive.update(model, true)
	check("N2b: the next frame in the same pulse calls nothing", fake.calls.size() == calls)
	ShaderClock.update(BETWEEN_S)
	emissive.update(model, true)
	check("N2b: after the pulse the strobes are dark again", float(_emission(fake, strobe)[1]) == 0.0
		and _pulse_updates(fake, calls, kit))
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": true})
	emissive.update(model, true)
	check("N2b: reduced flashes keep the strobe steady, as the bulb", float(_emission(fake, strobe)[1]) > 0.0)
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
	Exposure.last = NIGHT_EXPOSURE * 2.0
	calls = fake.calls.size()
	emissive.update(model, true)
	check("N2b: a new exposure updates the capped lamps", fake.calls.size() > calls
		and float(_emission(fake, nav)[1]) < float(red[1]) * 0.6)
	Exposure.last = NIGHT_EXPOSURE

	KitLights.set_mode(kit, "nav")
	emissive.update(model, true)
	var strip := kit.get_node("strip_left") as MeshInstance3D
	var landing := kit.get_node("landing_lamp") as MeshInstance3D
	check("N2b: NAV unmarks the strips and the landing lamp, keeps navigation and strobes",
		not fake.marks.has(strip.get_instance()) and not fake.marks.has(landing.get_instance())
		and fake.marks.has(nav.get_instance()) and fake.marks.has(strobe.get_instance())
		and _emission(fake, strip) == [Color.BLACK, 0.0, false])
	KitLights.set_mode(kit, "off")
	emissive.update(model, true)
	check("N2b: OFF unmarks every lamp", fake.marks.is_empty())
	KitLights.set_mode(kit, "all")
	emissive.update(model, true)
	check("N2b: ALL marks them again", _names(emissive.marked_nodes()) == expected and fake.marks.size() == expected.size())

	# Break-up: a lamp leaving the kit (wreck parts) is unmarked; a freed one is forgotten without a call.
	kit.remove_child(nav)
	model.add_child(nav)
	emissive.update(model, true)
	check("N2b: a lamp taken out of the kit is unmarked", not fake.marks.has(nav.get_instance()))
	var belly := kit.get_node_or_null("strip_belly") as MeshInstance3D
	if belly != null:
		var rid := belly.get_instance()
		belly.free()
		fake.marks.erase(rid) # the engine frees a freed node's instance with its marks
		calls = fake.calls.size()
		emissive.update(model, true)
		emissive.update(model, true)
		check("N2b: a freed strip is dropped with no call for it", not fake.calls.slice(calls).any(
			func(call: Array) -> bool: return call[1][0] == rid) and emissive.marked_nodes().size() == expected.size() - 2)

	calls = fake.calls.size()
	emissive.update(model, false)
	check("N2b: not wanted any more: every mark is removed, emission cleared first", fake.marks.is_empty()
		and fake.calls.size() > calls and emissive.marked_nodes().is_empty() and emissive._entries.is_empty()
		and fake.calls[calls][0] == Emissive.EMISSION)
	calls = fake.calls.size()
	emissive.update(model, false)
	emissive.clear()
	check("N2b: once cleared nothing is called again", fake.calls.size() == calls)

	var guarded := Emissive.new()
	var other := FakeEngine.new()
	guarded.engine = other.call_engine
	guarded.excluded = func(node: GeometryInstance3D) -> bool: return str(node.name) == "strobe_right"
	guarded.update(model, true)
	check("N2b: an instance the engine scene already traces is never taken over",
		not _names(guarded.marked_nodes()).has("strobe_right") and _names(guarded.marked_nodes()).has("strobe_left"))
	guarded.clear()
	var described: Dictionary = emissive.describe({"emission_slots": 3, "emission_dropped": 0, "lights_matched": 9})
	check("N2b: describe reports the engine's emission keys only", described.status == {"emission_slots": 3,
		"emission_dropped": 0} and described.marked == 0)
	world.free()


## Mean of the rig's pattern at the module's stations, from the lighting code's own sampler (sRGB, envelope applied).
func _sampled_mean(binding: Dictionary, seconds: float, sequence: Array) -> Color:
	var total := Color(0.0, 0.0, 0.0, 0.0)
	for k in Emissive.STRIP_STATIONS:
		var sampled := Patterns.sample(binding.pattern, seconds, (float(k) + 0.5) / Emissive.STRIP_STATIONS, sequence,
			str(binding.zone_id))
		total += sampled.srgb_to_linear()
	return total / float(Emissive.STRIP_STATIONS)


func _test_rgb_rig(fitted: bool) -> void:
	var label := "fitted" if fitted else "legacy"
	var built: Dictionary = Airplane.build(Catalog.DEFAULT_ID)
	if not built.get("root") is Node3D:
		check("N2b: the stock Ugly Stik builds", false)
		return
	var model: Node3D = built.root
	var world := Node3D.new()
	get_root().add_child(world)
	world.add_child(model)
	var profile: Dictionary = Profile.preset("neon_rgb")
	if fitted:
		profile.version = 2
		profile["installation"] = "fitted"
	var rig := Rig.new()
	world.add_child(rig)
	var configured: Dictionary = rig.configure(model, profile)
	check("N2b: %s Neon RGB rig configures" % label, bool(configured.get("ok", false)), str(configured.get("errors", [])))
	rig.set_mode("all", 1.0)
	var seconds := 3.3
	rig.advance(seconds, {"exposure": NIGHT_EXPOSURE, "distance_m": 0.0, "effects_allowed": false})
	ShaderClock.update(seconds)
	var fake := FakeEngine.new()
	var emissive := Emissive.new()
	emissive.engine = fake.call_engine
	emissive.update(model, true)
	var marked := emissive.marked_nodes()
	var kit := model.get_node("NightKit") as Node3D
	var strips := marked.filter(func(node: Node) -> bool: return str(node.name).begins_with("strip_"))
	check("N2b: %s rig: lamps and strips are marked, one mark each" % label, marked.size() >= 6 and strips.size() >= 2
		and _names(marked).size() == fake.marks.size(), str(_names(marked)))
	if fitted:
		check("N2b: fitted rig: the passive shells are marked, never the halo-only lamp nodes", marked.all(
			func(node: Node) -> bool: return node.get_parent().name == "PassiveHardware")
			and marked.all(func(node: Node) -> bool: return not fake.marks.has((kit.get_node(NodePath(str(node.name))) as GeometryInstance3D).get_instance())))
	else:
		check("N2b: legacy rig: the lamp nodes themselves (halo + hardware) are marked", marked.all(
			func(node: Node) -> bool: return node.get_parent() == kit))
	var compared := 0
	var agree := true
	for binding: Dictionary in rig._materials:
		if str(binding.get("kind", "")) != "strip" or not bool(binding.get("enabled", false)):
			continue
		var material: ShaderMaterial = binding.material
		var mine := Emissive.pattern_mean(material)
		var theirs := _sampled_mean(binding, seconds, rig._profile.get("sequence", []))
		agree = agree and absf(mine.r - theirs.r) < 0.01 and absf(mine.g - theirs.g) < 0.01 and absf(mine.b - theirs.b) < 0.01
		compared += 1
		var node := binding.node as MeshInstance3D
		var target: GeometryInstance3D = (node.get_meta("passive_shell") as WeakRef).get_ref() if node.has_meta("passive_shell") else node
		var sent: Array = _emission(fake, target)
		var radiance := Emissive.strip_radiance(material, NIGHT_EXPOSURE)
		var key := Emissive.emission_key(Color(radiance.r, radiance.g, radiance.b) * (Emissive.LENS_SHAPE * Emissive.strip_fill(node)))
		agree = agree and not sent.is_empty() and (sent[0] as Color).is_equal_approx(Color8(key.x, key.y, key.z)) and bool(sent[2])
	check("N2b: %s rig: each strip emits its pattern's mean (the lighting sampler's, within 0.01), one emission per strip" % label,
		compared >= 2 and agree, str(compared))
	var calls := fake.calls.size()
	emissive.update(model, true)
	check("N2b: %s rig: an unchanged frame calls nothing" % label, fake.calls.size() == calls)
	Exposure.last = 823803.0
	rig.advance(4.02, {"exposure": Exposure.last, "distance_m": 0.0, "effects_allowed": false})
	emissive.update(model, true)
	var tip := kit.get_node("strobe_right") as MeshInstance3D
	var shell := tip.get_meta("passive_shell") as WeakRef if fitted else null
	var target_tip: GeometryInstance3D = shell.get_ref() if fitted else tip
	var lit := float(_emission(fake, target_tip)[1])
	rig.advance(4.1, {"exposure": Exposure.last, "distance_m": 0.0, "effects_allowed": false})
	emissive.update(model, true)
	check("N2b: %s moonless RGB strobe follows its local pulse and gap" % label, lit > 0.0
		and float(_emission(fake, target_tip)[1]) == 0.0 and ShaderClock.last_clock == seconds)
	Exposure.last = NIGHT_EXPOSURE
	rig.set_mode("off", 1.0)
	emissive.update(model, true)
	check("N2b: %s rig: OFF unmarks everything" % label, fake.marks.is_empty())
	rig.dispose()
	emissive.update(model, true)
	if fitted:
		check("N2b: fitted rig disposed with its kit: nothing marked", fake.marks.is_empty() and emissive.marked_nodes().is_empty())
	else:
		check("N2b: legacy rig disposed: the stock kit's lamps glow again with their own materials",
			_names(emissive.marked_nodes()) == _expected(kit) and fake.marks.size() == _expected(kit).size())
	emissive.clear()
	rig.free()
	world.free()
