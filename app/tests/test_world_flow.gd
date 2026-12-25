# FW-61: time flows. The time scale resolves from arguments and from the Home "evening" choice; the sky advances in
# quantised steps of simulation time (same time, same sky); golden hour reaches night with the club lights on and the
# stars turned by sidereal time; haze materials, the light and the environment follow; the tonemapper never switches;
# frozen sessions never step.
# Run: godot --headless --path . --script res://tests/test_world_flow.gd
extends SceneTree

const LightingConfig := preload("res://environment/time_of_day_config.gd")
const SnapshotLighting := preload("res://render/time_of_day_lighting.gd")

const World := preload("res://render/world/world.gd")
const Conditions := preload("res://render/world/conditions.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const LandscapeOptions := preload("res://render/landscape_upgrade/options.gd")

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_test_shared_haze_shader()
	# Resolution.
	var c := Conditions.resolve(PackedStringArray(["--time_of_day=golden_hour", "--time_scale=20"]))
	_check("time scale from arguments", is_equal_approx(float(c.time_scale), 20.0))
	_check("frozen by default", float(Conditions.resolve(PackedStringArray(["--time_of_day=night"])).time_scale) == 0.0)
	_check("bad scale stays frozen", float(Conditions.resolve(PackedStringArray(["--time_of_day=night", "--time_scale=-3"])).time_scale) == 0.0)
	Conditions.session_preset = "evening"
	var evening := Conditions.resolve(PackedStringArray())
	_check("Home evening = golden hour at ×20", evening.preset == "golden_hour" and is_equal_approx(float(evening.time_scale), 20.0), str(evening))
	# LGT-36: a sunrise to fly in starts with the last stars and keeps the day's tone curve from the start.
	Conditions.session_preset = "daybreak"
	var daybreak := Conditions.resolve(PackedStringArray())
	var first: Dictionary = World.SkyState.state(World.Ephemeris.sky(daybreak.when))
	var later: Dictionary = daybreak.when.duplicate()
	later.hour += 4.5 * 60.0 * float(daybreak.time_scale) / 3600.0
	var last: Dictionary = World.SkyState.state(World.Ephemeris.sky(later))
	_check("Home dawn starts dark at ×20", is_equal_approx(float(daybreak.time_scale), 20.0) and absf(first.sun_elevation_deg + 8.0) < 0.1, str(daybreak))
	_check("the sun is up well within five minutes of flight", last.sun_elevation_deg > 5.0, str(last.sun_elevation_deg))
	var day_curve := "aces" if Atmosphere.SkyLight.enabled else "agx"
	_check("a flow into the day keeps the day's curve", World._flow_tonemapper(first) == day_curve and World._flow_tonemapper(last) == day_curve)
	Conditions.session_preset = "evening"
	var dusk: Dictionary = Conditions.resolve(PackedStringArray(["--time_of_day=blue_hour", "--time_scale=20"])).when.duplicate()
	dusk.hour += 0.5
	_check("a flow into the night does not", World._flow_tonemapper(World.SkyState.state(World.Ephemeris.sky(dusk))) == "agx")
	Conditions.session_preset = ""

	var field: Dictionary = FieldLoader.load_from().field
	var holder := Node3D.new()
	var built := World.build(holder, field, Callable(), c)
	var env: Environment = built.environment
	var start_el: float = Atmosphere.state.sun_elevation_deg
	var lights: Node3D = holder.get_node_or_null("FieldLights")
	var stars: Node3D = holder.get_node_or_null("Stars")
	_check("flowing session builds stars and lights at once", lights != null and stars != null)
	_check("lights off in golden hour", lights != null and (is_zero_approx((lights.get_node("flood_west") as SpotLight3D).light_energy) if LandscapeOptions.enabled() else not (lights.get_node("flood_west") as SpotLight3D).visible))
	# LGT-25: natural light keeps ACES until the end of civil twilight.
	var curve := Environment.TONE_MAPPER_ACES if Atmosphere.SkyLight.enabled else Environment.TONE_MAPPER_AGX
	_check("one tonemapper for the session, from a 6° start", env.tonemap_mode == curve)
	var mats := World.haze_materials(holder)
	_check("haze materials found (ground and grass)", mats.size() >= 2, str(mats.size()))

	_check("no step within the first 30 s of sky time", not World.flow_to(1.0))
	_check("a step at 1.5 s (30 s of sky at ×20)", World.flow_to(1.5) and absf(World.flow_hour() - (float(c.when.hour) + 30.0 / 3600.0)) < 1e-9)
	var after_step := str(Atmosphere.state)
	World.flow_to(1.6)
	_check("same step, same sky", str(Atmosphere.state) == after_step)

	World.flow_to(300.0) # 100 minutes of sky later
	var night_el: float = Atmosphere.state.sun_elevation_deg
	_check("golden hour reaches deep dusk", night_el < -6.0 and night_el < start_el, "%f -> %f" % [start_el, night_el])
	_check("club lights on below 3°", lights.visible and (lights.get_node("flood_west") as SpotLight3D).light_energy > 0.0)
	_check("tonemapper unchanged", env.tonemap_mode == curve
		and Atmosphere.state.tonemapper == ("aces" if Atmosphere.SkyLight.enabled else "agx"))
	_check("haze materials follow the light", (mats[0] as ShaderMaterial).get_shader_parameter("sun_dir") == Atmosphere.sun_direction())
	_check("environment follows the haze", env.fog_light_color.is_equal_approx(Color(Atmosphere.state.haze_lin.x, Atmosphere.state.haze_lin.y, Atmosphere.state.haze_lin.z).linear_to_srgb()))
	var sun_light: DirectionalLight3D = built.sun
	_check("the light points along the new sun/moon direction", (sun_light.transform.basis.z).distance_to(Atmosphere.sun_direction()) < 1e-4)
	_check("stars turned by sidereal time", not stars.basis.is_equal_approx(Basis.IDENTITY))
	var replay := str(Atmosphere.state)
	World.flow_to(0.0)
	World.flow_to(300.0)
	_check("deterministic: replaying the clock gives the same sky", str(Atmosphere.state) == replay)
	holder.free()

	# Frozen sessions never step.
	var frozen := Node3D.new()
	World.build(frozen, field, Callable(), Conditions.resolve(PackedStringArray(["--time_of_day=sunset"])))
	_check("frozen preset: no flow", not World.flow_to(300.0) and World.flow_hour() < 0.0)
	frozen.free()
	# Merge regression: a scene-local snapshot must retire the previous flowing world.
	var flowing_holder := Node3D.new()
	World.build(flowing_holder, field, Callable(), c)
	var config: Dictionary = LightingConfig.defaults()
	config.mode = "astronomical"
	var snapshot: Dictionary = SnapshotLighting.snapshot(config)
	var snapshot_holder := Node3D.new()
	var snapshot_world: Dictionary = World.build(snapshot_holder, field, Callable(), c, snapshot)
	_check("explicit snapshot retires prior world flow", not World.flow_to(300.0) and World.flow_hour() < 0.0)
	# LGT-14: a chosen clock time shows the sky that the same moment has as a time of day, standing still.
	var same_moment := World.SkyState.state(World.Ephemeris.sky(snapshot.when), World.moon_config())
	_check("a snapshot shows the Field World sky of its moment", str(Atmosphere.state) == str(same_moment)
		and is_equal_approx(snapshot_world.environment.tonemap_exposure, same_moment.exposure))
	_check("a snapshot is marked: its clock may be edited", snapshot_world.conditions.get("snapshot", false) and snapshot_world.conditions.time_scale == 0.0)
	_check("snapshot composition owns one environment", snapshot_world.world_environment.environment == snapshot_world.environment)
	_check("snapshot light uses the selected solar direction", (snapshot_world.sun as DirectionalLight3D).transform.basis.z.distance_to(Atmosphere.sun_direction(snapshot)) < 1e-4)
	_check("snapshot composition has no stale stars", snapshot_holder.get_node_or_null("Stars") == null)
	_check("snapshot retains permanent field hardware", snapshot_holder.get_node_or_null("FieldLights") != null)
	snapshot_holder.free()
	flowing_holder.free()
	_test_snapshot_night(field)
	_test_following_shadows(field)
	Atmosphere.state = {}
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


## LGT-14: a chosen night has the moon, stars, lamps without a view gain, and an eye that adapts.
func _test_snapshot_night(field: Dictionary) -> void:
	var full_moon: Dictionary = LightingConfig.defaults()
	full_moon.merge({"mode": "astronomical", "date": "2026-09-27", "local_seconds": 22 * 3600, "utc_offset_minutes": 120,
		"latitude_deg": 40.0, "longitude_deg": -3.7}, true)
	_check("the night is valid", LightingConfig.validate(full_moon).ok, str(LightingConfig.validate(full_moon).errors))
	var night: Dictionary = SnapshotLighting.snapshot(full_moon)
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Dictionary = World.build(holder, field, Callable(), {}, night)
	var moonlight := world.sun as DirectionalLight3D
	_check("moonlight falls from the moon", Atmosphere.state.light_source == "moon" and moonlight.light_energy > 0.0
		and moonlight.basis.z.distance_to(Atmosphere.state.moon_dir) < 0.01)
	_check("the disc is drawn", (world.environment.sky.sky_material as ShaderMaterial).get_shader_parameter("moon_lin") != Vector3.ZERO)
	_check("stars are out", holder.get_node_or_null("Stars") != null)
	var gains := []
	for node: Node in holder.find_children("*", "", true, false):
		if node.has_meta("sdr_local_gain"):
			gains.append(node.get_meta("sdr_local_gain"))
	_check("field lamps have their real strength", gains == [1.0], str(gains))
	var far := World.adapt(world.environment, Vector3(0, 60, -400), 0.0)
	var floodlit := World.adapt(world.environment, Vector3(0, 2, -15), 10.0)
	_check("the eye adapts between the floods and the dark", floodlit < far * 0.8, "%f %f" % [floodlit, far])
	holder.free()


## LGT-16: baked scenery shadows keep up with a flowing sun, two cells per sky step.
func _test_following_shadows(field: Dictionary) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Dictionary = World.build(holder, field, Callable(), Conditions.resolve(PackedStringArray(["--time_of_day=golden_hour", "--time_scale=20"])))
	var scenery := (world.field as Node3D).get_node("Scenery") as Node3D
	var cells := scenery.get_children().filter(func(node: Node) -> bool: return str(node.name).begins_with("shadows_") and node.visible)
	var before := cells.map(func(node: MeshInstance3D) -> Mesh: return node.mesh)
	_check("some baked cells are visible", cells.size() > 4, str(cells.size()))
	World.flow_to(1.6)
	var changed := range(cells.size()).filter(func(i: int) -> bool: return cells[i].mesh != before[i]).size()
	_check("one sky step rebuilds two cells", changed == 2, str(changed))
	_test_frame_water(holder)
	for step in cells.size():
		World.flow_to(1.6 + 1.5 * (step + 1))
	_check("a cycle rebuilds every cell", range(cells.size()).all(func(i: int) -> bool: return cells[i].mesh != before[i]))
	World.flow_to(0.0)
	for step in cells.size():
		World.SceneryLayer.follow_light(world.field)
	World.flow_to(105.0) # a jump of 6 degrees in azimuth, to a sun near 0.5 degrees
	var held := World.SceneryLayer.prepare_lighting(world.field, {})
	var same := true
	for batch: Dictionary in held.batches:
		if cells.has(batch.node) and batch.mesh.get_surface_count() > 0:
			same = same and batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == batch.node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check("after a jump the shadows match a held sunset", same)
	_check("their strength is the hour's", is_equal_approx((scenery.get_meta("directional_shadow_material") as StandardMaterial3D).albedo_color.a, Atmosphere.shadow_strength()))
	holder.free()


## The lake's water waits for the sky step only where its probe takes a picture (High). On the other renderers it moves
## in every frame like the shore around it.
func _test_frame_water(holder: Node3D) -> void:
	var seen := 0
	for probe: ReflectionProbe in holder.find_children("*", "ReflectionProbe", true, false):
		var water: Variant = probe.get("water_material")
		if not water is ShaderMaterial or not World._flow.materials.has(water):
			continue
		seen += 1
		var shown := probe.visible
		for drawn: bool in [true, false]:
			probe.visible = drawn
			World._flow.erase("frame_materials")
			_check("probe %s: the water %s" % (["on", "waits for the step"] if drawn else ["off", "follows every frame"]),
				World._frame_materials().has(water) != drawn)
		probe.visible = shown
		World._flow.erase("frame_materials")
	_check("the field has a lake to check", seen > 0)


func _test_shared_haze_shader() -> void:
	var holder := Node.new()
	var shader := Shader.new()
	shader.code = "shader_type spatial; uniform vec3 ground_color;"
	var a := ShaderMaterial.new()
	var b := ShaderMaterial.new()
	a.shader = shader
	b.shader = shader
	for material: ShaderMaterial in [a, a, b]:
		var instance := MeshInstance3D.new()
		instance.material_override = material
		holder.add_child(instance)
	_check("shared shader without haze is skipped", World.haze_materials(holder).is_empty())
	shader.code = "shader_type spatial; uniform vec3 haze_lin;"
	_check("after a shader edit each haze material appears once in traversal order", World.haze_materials(holder) == [b, a])
	holder.free()
