## BL-19c: the RC blimp as a Workshop presentation family (paint, markings, lighting, preview).
extends SceneTree

const Catalog := preload("res://vehicles/airship/airship_catalog.gd")
const AirshipPresentation := preload("res://vehicles/airship/airship_presentation.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const Customization := preload("res://render/aircraft_customization.gd")
const Presentation := preload("res://workshop/presentation.gd")
const Lighting := preload("res://render/lighting/lighting_profile.gd")
const PreviewScript := preload("res://ui/workshop_preview.gd")
const Activity := preload("res://vehicles/airship/airship_scene.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const SkinQuality := preload("res://render/skin_quality.gd")

const REST := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
const DAY := {"local_seconds": 12.0 * 3600.0, "sun_elevation_deg": 40.0}
const NIGHT := {"local_seconds": 21.0 * 3600.0, "sun_elevation_deg": -12.0}

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _run() -> void:
	_test_describe()
	_test_stock_covering()
	_test_builds_and_paint()
	_test_flutter_tiers()
	_test_pond()
	_test_coolant()
	_test_expected_presentation()
	_test_activity_views_and_skin()
	_test_rotors()
	_test_wind_lighting()
	await _test_lighting()
	await _test_preview()
	print("airship presentation: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_wind_lighting() -> void:
	var activity := Activity.new()
	activity.enable_audio = false
	activity.enable_world = false
	root.add_child(activity)
	var profile := Lighting.preset("classic_rc")
	profile.selection = "custom"
	for zone: Dictionary in profile.zones:
		zone.reactive = {"source": "airspeed", "gain": 1.0}
		zone.brightness = 1.0
	var visual = activity.visual
	var configured: Dictionary = visual.configure_lighting(profile, {"mode": "all", "rig_parent": activity})
	_check("airspeed profile admitted", configured.ok, str(configured.errors))
	if configured.ok:
		var rig: Node = visual._light_rig
		for start in 2:
			for wind in 3:
				activity.start_index = start
				activity.wind_index = wind
				_check("wind start ready", activity._restart())
				visual.set_light_mode("all")
				activity._process(0.0)
				var telemetry: Dictionary = activity.session.telemetry()
				var expected: float = telemetry.air_speed_mps
				var label := "start %d, wind %d" % [start, wind]
				_check(label + " separates ground and air speeds",
					is_equal_approx(rig._last_telemetry.speed_mps, telemetry.ground_speed_mps)
					and is_equal_approx(rig._last_telemetry.airspeed, expected))
				var lamps := 0
				var correct := true
				for binding: Dictionary in rig._materials:
					if binding.get("material") is ShaderMaterial and binding.node.is_visible_in_tree():
						lamps += 1
						var gain: float = binding.material.get_shader_parameter("effect_gain")
						correct = correct and is_equal_approx(gain, rig._zone_gain(binding.zone_id) * (1.0 + expected / 40.0))
				_check(label + " reactive lamps match accepted airspeed", lamps > 0 and correct, str(lamps))
		# From 4 m/s north to 2 m/s east in a 3 m/s easterly drift.
		var sim: Node = activity.session.sim
		sim.previous = PackedFloat64Array(REST)
		sim.previous[3] = 4.0
		sim.state = PackedFloat64Array(REST)
		sim.state[3] = 2.0
		sim.state[6] = sqrt(0.5)
		sim.state[9] = sqrt(0.5)
		activity._update_lights(sim.interpolated(0.5), 0.0, 0.5)
		_check("mid-frame velocity uses each endpoint attitude",
			is_equal_approx(rig._last_telemetry.speed_mps, sqrt(5.0))
			and is_equal_approx(rig._last_telemetry.airspeed, sqrt(8.0)))
	activity.free()


func _test_rotors() -> void:
	var previous: Dictionary = ShadowSettings.describe().requested
	ShadowSettings.apply({"shadow_technique": "projected", "shadow_aircraft_cue": "vertical"})
	var activity := Activity.new()
	activity.enable_audio = false
	activity.enable_world = false
	root.add_child(activity)
	var cue := activity.get_node("VehicleShadowCue")
	var body := PackedFloat64Array(REST)
	body[2] = -4.0
	var controls := PackedFloat64Array()
	controls.resize(10)
	for skin: String in Catalog.SKIN_IDS:
		if activity.skin_id != skin:
			activity._swap_skin(skin)
		var visual = activity.visual
		controls.fill(0.0)
		visual.pose(body, controls, 0.0)
		# This fixture moves the blimp away from the activity's launch pose.
		# Frame its vertical shadow explicitly after each skin resets the rig.
		activity.camera.global_position = Vector3(0, 6, 6)
		activity.camera.look_at(Vector3.ZERO)
		cue._process(0.0)
		var shadow := cue.carrier.get_node("ProjectedShadow") as Node
		_check(skin + " frames the rotor shadow", shadow.receiver.visible
			and activity.camera.is_position_in_frustum(shadow.receiver.global_position))
		var tracked: bool = shadow.get("source") == visual.root
		for key: String in visual.ROTOR_KEYS:
			var pivot: Node3D = visual._bindings[key].node
			tracked = tracked and shadow._parts.any(func(part: Dictionary) -> bool: return part.node == pivot)
		_check(skin + " tracks all four shafts", tracked)
		var discs: Array = visual._discs
		_check(skin + " shares blur geometry only between matching radii",
			discs[0].mesh == discs[1].mesh and discs[0].mesh == discs[2].mesh
			and discs[0].mesh != discs[3].mesh)
		controls[0] = 0.9
		visual.pose(body, controls, 0.0)
		_check(skin + " keeps blur opacity independent per shaft",
			discs[0].material_override.albedo_color.a > 0 and discs[1].material_override.albedo_color.a == 0)
		controls[0] = 0.0
		visual.pose(body, controls, 0.0)
		for speed: float in [0.125, -0.125, 0.25, 0.251, -0.25, -0.251, 0.0]:
			for i in 4:
				controls[i] = speed
			var before: int = shadow.redraw_count
			visual.pose(body, controls, 1.0 / 60.0)
			cue._process(0.0)
			var visible := absf(speed) > 0.25
			var match_discs := true
			for disc: MeshInstance3D in visual._discs:
				var material := disc.material_override as StandardMaterial3D
				match_discs = match_discs and disc.visible == visible and (material.albedo_color.a > 0.0) == visible
			_check(skin + " blur at " + str(speed), match_discs)
			if absf(speed) == 0.125 or visible:
				_check(skin + " projects rotating blades at " + str(speed), shadow.redraw_count > before)
	activity.free()
	ShadowSettings.apply(previous)


func _test_activity_views_and_skin() -> void:
	var activity := Activity.new()
	activity.enable_audio = false
	activity.enable_world = false
	activity.camera_preferences = {"camera_view": "pilot"}
	get_root().add_child(activity)
	_check("blimp scene admits the selected pilot view", activity.startup_error.is_empty()
		and activity.camera != null and activity._rig.view == "pilot", activity.startup_error)
	if activity.camera == null:
		activity.free()
		return
	var before: PackedFloat64Array = activity.session.sim.state.duplicate()
	var choices: OptionButton = activity.hud.choices.camera
	var views := ["pilot", "chase", "flyby", "orbit", "closeup"]
	_check("blimp menu offers all flight views", choices.item_count == views.size() + 1 and choices.get_item_text(views.size()) == "FPV")
	for i in views.size():
		choices.select(i)
		choices.item_selected.emit(i)
		activity._process(0.0)
		var center: Vector3 = activity.visual.root.global_position
		_check("blimp %s view frames the envelope" % views[i], activity._rig.view == views[i]
			and activity.camera.global_transform.is_finite() and activity.camera.is_position_in_frustum(center))
	var nose_index := views.size()
	choices.select(nose_index)
	choices.item_selected.emit(nose_index)
	activity._process(0.0)
	_check_blimp_fpv(activity)
	var previous: Node3D = activity.visual.root
	var changes: Array[String] = []
	activity.skin_changed.connect(func(id: String) -> void: changes.append(id))
	var skin: OptionButton = activity.hud.choices.skin
	skin.select(1)
	skin.item_selected.emit(1)
	_check("switching skin replaces the model once and keeps the chosen view", changes == ["historico"]
		and activity.visual.root != previous and previous.get_parent() == null and activity._rig.view == "fpv")
	_check_blimp_fpv(activity)
	skin.select(2)
	skin.item_selected.emit(2)
	_check("third stock skin keeps the FPV view", activity.skin_id == "cromo-carbono-azul" and choices.selected == nose_index)
	_check_blimp_fpv(activity)
	skin.select(3)
	skin.item_selected.emit(3)
	_check("painted stock skin keeps the accepted tick and view", activity.skin_id == "open_horizon"
		and activity.visual.active_skin == "open_horizon" and choices.selected == nose_index
		and activity.session.sim.tick == 0)
	_check_blimp_fpv(activity)
	# A malformed binding in a subsequent candidate must release its partial model and roll back the selection.
	activity.presentation = activity.presentation.duplicate(true)
	activity.presentation.bindings.erase("vector_port")
	skin.select(0)
	skin.item_selected.emit(0)
	_check("a refused skin keeps the last working model and selector", skin.selected == 3 and activity.skin_id == "open_horizon"
		and activity.visual.active_skin == "open_horizon" and changes == ["historico", "cromo-carbono-azul", "open_horizon"])
	_check_blimp_fpv(activity)
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_1
	activity._unhandled_input(key)
	key.physical_keycode = KEY_3
	activity._unhandled_input(key)
	_check("key 3 selects the admitted blimp FPV in the same list", activity._rig.view == "fpv" and choices.selected == nose_index)
	_check("presentation changes preserve the accepted flight state", activity.session.sim.state == before)
	_test_readout(activity)
	activity.free()


func _check_blimp_fpv(activity: Node) -> void:
	var visual_root: Node3D = activity.visual.root
	var lens := visual_root.to_local((activity.camera as Camera3D).global_position)
	# Independent measurement of the static assembly on all three original GLBs.
	_check("FPV clears the forward shell fitting in %s" % activity.skin_id,
		lens.distance_to(Vector3(0.0, 0.0, -2.605867)) < 0.002
		and (-activity.camera.global_basis.z).dot(-visual_root.global_basis.z) > 0.9999, str(lens))


func _test_readout(activity: Node) -> void:
	var session: Node = activity.session
	_check("hidden telemetry stays unevaluated through camera and skin changes",
		activity.hud.menu_visible and session._info_tick == -1 and activity.hud.readout.text.is_empty())
	activity.handle_action("resume")
	activity.hud.update(session.telemetry, {}, activity._rig.view_name(), "", 0)
	_check("resuming refreshes the readout on its first frame", not session.paused
		and session._info_tick == session.sim.tick and not activity.hud.readout.text.is_empty())
	var zero := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	var updated := 0
	for frame in 60:
		for tick in 4:
			session.tick_once(zero)
		var frame_usec := roundi((frame + 1) * 1_000_000.0 / 60.0)
		activity.hud.update(session.telemetry, {}, activity._rig.view_name(), "", frame_usec)
		if session._info_tick == session.sim.tick:
			updated += 1
	_check("one second of flight samples the visible readout twelve times", updated == 12, str(updated))
	session.tick_once(zero)
	activity._rig.set_view("pilot")
	activity._process(0.0)
	_check("changing view refreshes the camera label immediately", session._info_tick == session.sim.tick
		and activity.hud.readout.text.contains("camera: " + activity._rig.view_name()))
	activity.hud.flash("Recording saved.")
	var expires: int = activity.hud._message_until_usec
	activity.hud.update(session.telemetry, {}, "pilot", "", expires)
	_check("a flash stays visible through its deadline", activity.hud.message.text == "Recording saved.")
	activity.hud.update(session.telemetry, {}, "pilot", "", expires + 1)
	_check("an expired flash clears on the next frame", activity.hud.message.text.is_empty())


func _test_describe() -> void:
	var described := AirshipPresentation.describe()
	_check("default describe validates", bool(described.ok) and described.skin_id == Catalog.DEFAULT_SKIN, str(described.get("errors")))
	if not described.ok:
		return
	var bindings: Dictionary = described.bindings
	_check("companion passes the shared customization validator",
		Customization.validate_bindings(bindings, Catalog.VISUAL_FAMILY, str(described.model_manifest_sha256)).ok)
	_check("slot hash agrees with the Workshop hash helper", Presentation.bindings_sha256(bindings) == described.slots_sha256)
	_check("no smoke outlets are offered", (bindings.smoke_slots as Array).is_empty())
	var again := AirshipPresentation.describe(Catalog.DEFAULT_SKIN)
	_check("model and slot identities are stable", again.model_manifest_sha256 == described.model_manifest_sha256
		and again.slots_sha256 == described.slots_sha256)
	var hashes := {}
	for skin: String in Catalog.SKIN_IDS:
		var each := AirshipPresentation.describe(skin)
		_check("describe validates skin " + skin, bool(each.ok), str(each.get("errors")))
		if each.ok:
			hashes[str(each.model_manifest_sha256)] = true
			var ids: Array = []
			for slot: Dictionary in each.bindings.paint_slots:
				ids.append(str(slot.id))
			_check("skin %s offers envelope, fins, rudders and gondola" % skin,
				ids.has("envelope") and ids.has("fins") and ids.has("rudders") and ids.has("gondola"), str(ids))
	_check("each skin has its own model identity", hashes.size() == Catalog.SKIN_IDS.size())
	_check("unknown skin is refused", not AirshipPresentation.describe("no-such-skin").ok)
	var anchors: Array = []
	for row: Dictionary in bindings.lighting_layout.anchors:
		anchors.append(str(row.id))
	for wanted: String in ["nav_left", "nav_right", "nav_tail", "strobe_left", "strobe_right", "strobe_dorsal", "strobe_ventral", "landing"]:
		_check("lighting anchor " + wanted, anchors.has(wanted))
	# GLB pins in the authored source copy the exporter's generated manifest.
	var manifest_path := ProjectSettings.globalize_path("res://").path_join("../assets/aircraft/rc-blimp-5m/source-manifest.json")
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(AirshipPresentation.SOURCE_PATH))
	var pins_match := manifest is Dictionary and source is Dictionary
	if pins_match:
		for record: Dictionary in source.skins:
			# A stock paint can reuse an exported GLB without duplicating its mesh.
			var asset_id := str(record.asset.path).get_file().get_basename()
			pins_match = pins_match and manifest.skins.has(asset_id) \
				and str(record.asset.sha256) == str(manifest.skins[asset_id].glb.sha256)
	_check("GLB pins match the exporter manifest", pins_match)
	var profile := _painted_profile(bindings)
	var checked := Presentation.validate(profile, bindings)
	_check("painted profile validates through workshop/presentation.gd", bool(checked.ok) and bool(checked.available), str(checked.get("errors")))
	var record := Presentation.identity_record(checked.get("profile", {}), bindings)
	_check("identity record pins the blimp companion", not record.is_empty()
		and record.binding.visual_family == Catalog.VISUAL_FAMILY and record.binding.slots_sha256 == described.slots_sha256)


func _painted_profile(bindings: Dictionary) -> Dictionary:
	var profile := Presentation.defaults(bindings)
	var colors := ["#FF0000FF", "#00FF00FF", "#0000FFFF", "#FFFF00FF", "#FF00FFFF", "#00FFFFFF"]
	var index := 0
	for slot: Dictionary in bindings.paint_slots:
		profile.paint.append({"slot": str(slot.id), "color": colors[index % colors.size()], "pattern": "solid", "accent": "none"})
		index += 1
	profile.markings.append({"slot": "registration", "text": "OPENRC 1", "color": "#202020FF"})
	return profile


func _test_flutter_tiers() -> void:
	var previous := SkinQuality.mode
	var seeds := PackedColorArray()
	for tier: String in ["high", "medium", "low"]:
		SkinQuality.mode = tier
		var built := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "prism_flutter")
		_check("Prism Flutter builds at " + tier, built.get("root") is Node3D)
		if not built.get("root") is Node3D: continue
		var root_node: Node3D = built.root
		var wings := root_node.get_node("Model/Butterflies") as MultiMeshInstance3D
		var glow := root_node.get_node("Model/Aureoles") as MultiMeshInstance3D
		var swarm := wings.multimesh
		var mesh := swarm.mesh as ArrayMesh
		var count := 44 if tier == "low" else 68
		var vertices := mesh.surface_get_array_len(0) * swarm.instance_count
		var triangles := mesh.surface_get_array_index_len(0) / 3 * swarm.instance_count
		_check(tier + " wing and halo geometry", swarm.instance_count == count
			and vertices == {"low": 6688, "medium": 12512, "high": 16864}[tier]
			and triangles == {"low": 8624, "medium": 16592, "high": 23120}[tier]
			and glow.multimesh.instance_count == count and glow.multimesh.mesh.get_faces().size() == 6,
			"%d instanced vertices and %d wing triangles" % [vertices, triangles])
		# The headless renderer does not store MultiMesh instance data.
		if DisplayServer.get_name() != "headless":
			var paired := swarm.use_custom_data and glow.multimesh.use_custom_data
			for i in swarm.instance_count:
				var seed := swarm.get_instance_custom_data(i)
				if tier == "high": seeds.append(seed)
				paired = paired and absf(seed.r - (i + 0.5) / count) < 0.001 and seed == glow.multimesh.get_instance_custom_data(i)
				if tier == "medium": paired = paired and i < seeds.size() and seed == seeds[i]
			_check(tier + " keeps halos on their butterflies and preserves the full swarm's paths", paired)
		var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var flex := 0
		var tips := 0
		for point in uv:
			if point.is_equal_approx(Vector2(0.25, 1.0)): tips += 1
			if point.is_equal_approx(Vector2(0.25, 1.0) * 0.56): flex += 1
		_check(tier + " keeps the quarter-span tail and flex samples on all four lobes", tips == 4 and flex == 4)
		var motion: RefCounted = root_node.get_meta("airship_visual").paint_motion
		var hull := root_node.get_node("Model/airship/airship_mesh") as MeshInstance3D
		var glass := hull.get_active_material(9) as ShaderMaterial
		_check(tier + " retains the requested glass detail", glass.get_shader_parameter("fine_detail") == (tier != "low"))
		var expected: Vector4 = motion.sample_reference(1253, 1440)
		for driver: String in ["installed", "reference"]:
			if driver == "reference":
				if motion._native == null: break
				motion._native = null
			motion.seek(1253)
			var replacement := glass.duplicate() as ShaderMaterial
			replacement.set_shader_parameter("motion", Vector4.ZERO)
			hull.set_surface_override_material(9, replacement)
			_check(tier + " " + driver + " refreshes swapped glass once at a frozen tick",
				motion.seek(1253) and not motion.seek(1253)
				and replacement.get_shader_parameter("motion").is_equal_approx(expected)
				and wings.material_override.get_shader_parameter("motion").is_equal_approx(expected)
				and glow.material_override.get_shader_parameter("motion").is_equal_approx(expected))
		root_node.free()
	SkinQuality.mode = previous


func _test_builds_and_paint() -> void:
	for skin: String in Catalog.SKIN_IDS:
		var built := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "" if skin == Catalog.DEFAULT_SKIN else skin)
		_check("AirplaneBuilder builds skin " + skin, not built.is_empty() and built.get("root") is Node3D)
		if built.is_empty():
			continue
		var blimp: Node3D = built.root
		_check("builder dict carries the presentation identity (%s)" % skin, built.aircraft_id == Catalog.STOCK_ID
			and built.visual_family == Catalog.VISUAL_FAMILY and built.livery_id == skin
			and built.customization_slots_sha256 == built.customization_bindings.slots_sha256)
		_check("blimp publishes lighting metas (%s)" % skin, blimp.has_meta("lighting_layout") and blimp.has_meta("lighting_skin_bindings")
			and blimp.get_meta("aircraft_id") == Catalog.STOCK_ID and blimp.get_meta("airship_visual") != null)
		var envelope_mesh := blimp.get_node("Model/airship/airship_mesh") as MeshInstance3D
		var stock_target: Dictionary = built.customization_bindings.paint_slots.filter(func(slot: Dictionary) -> bool: return slot.id == "envelope")[0].targets[0]
		var stock_finish := envelope_mesh.get_active_material(int(stock_target.surface)) as StandardMaterial3D
		if skin == "lucid_leviathan":
			var maps := {9: "envelope", 2: "fin_port", 4: "fin_dorsal", 5: "fin_starboard"}
			for surface: int in maps:
				var finish := envelope_mesh.get_active_material(surface) as StandardMaterial3D
				var path := "res://assets/vehicle-paints/rc-blimp-5m/lucid_leviathan_%s.png" % maps[surface]
				_check("Leviathan artwork on " + maps[surface], finish != null and finish.albedo_texture != null
					and finish.albedo_texture.resource_path == path and finish.albedo_color == Color.WHITE)
		var checked := Presentation.validate(_painted_profile(built.customization_bindings), built.customization_bindings)
		var applied := Customization.apply(built, checked.get("profile", {}))
		_check("paint and markings apply (%s)" % skin, bool(applied.ok) and int(applied.get("marking_count", 0)) == 2, str(applied.get("errors")))
		var painted := true
		var index := 0
		for slot: Dictionary in built.customization_bindings.paint_slots:
			var expected := Color(["#FF0000FF", "#00FF00FF", "#0000FFFF", "#FFFF00FF", "#FF00FFFF", "#00FFFFFF"][index % 6])
			index += 1
			for target: Dictionary in slot.targets:
				var mesh := blimp.get_node(NodePath(str(target.node_path))) as MeshInstance3D
				var material := mesh.get_surface_override_material(int(target.surface))
				if target.kind == "shader_color":
					painted = painted and material is ShaderMaterial and material.get_shader_parameter(target.parameter).is_equal_approx(expected)
				else:
					painted = painted and material is StandardMaterial3D and material.albedo_color.is_equal_approx(expected)
		_check("every paint slot recolors its target surfaces (%s)" % skin, painted)
		var restored := Customization.apply(built, {})
		if Catalog.SKINS[skin].has("motion_ticks"):
			var motion: RefCounted = blimp.get_meta("airship_visual").paint_motion
			var silk := envelope_mesh.get_active_material(int(stock_target.surface)) as ShaderMaterial
			_check("%s restores untinted paint" % skin, restored.ok and silk.get_shader_parameter("tint") == Color.WHITE)
			_check("a paused tick only writes once", motion.seek(360) and not motion.seek(360))
			var quarter: Vector4 = silk.get_shader_parameter("motion")
			if skin == "critical_mass":
				var visual: RefCounted = blimp.get_meta("airship_visual")
				var hardware_ok := true
				for key: String in visual.ROTOR_KEYS:
					var rotor := visual._bindings[key].node.get_node(key + "_mesh") as MeshInstance3D
					hardware_ok = hardware_ok and rotor.get_active_material(0) is ShaderMaterial
				for disc: MeshInstance3D in visual._discs:
					hardware_ok = hardware_ok and disc.mesh is ArrayMesh and disc.material_override.vertex_color_use_as_albedo
				_check("Critical Mass uses illuminated blades and shaft blur on all four rotors", hardware_ok)
				for surface in [2,4,5,11,16]:
					var panel := envelope_mesh.get_active_material(surface) as StandardMaterial3D
					_check("reactor panel %d keeps its luminous inlay" % surface, panel.albedo_texture != null
						and panel.emission_enabled and panel.emission_texture == panel.albedo_texture)
				var coolant: ShaderMaterial = motion.interior._surface
				_check("reactor surface stays behind the tank wall and uses the same clock",
					coolant.render_priority < silk.render_priority and coolant.get_shader_parameter("reactor")
					and silk.get_shader_parameter("reactor") and coolant.get_shader_parameter("motion") == quarter)
				blimp.rotation.z = 0.32
				motion.seek(361)
				var level: Basis = coolant.get_shader_parameter("pond_basis")
				_check("coolant stays level during a bank", level == silk.get_shader_parameter("pond_basis")
					and (blimp.basis * level.y).is_equal_approx(Vector3.UP))
				blimp.rotation.z = 0.0
			if skin == "prism_flutter":
				var fins_lit := true
				for surface in [2,4,5]:
					var fin := envelope_mesh.get_active_material(surface) as StandardMaterial3D
					fins_lit = fins_lit and fin != null and fin.emission_enabled and fin.emission.get_luminance() > 0.0
				_check("Prism Flutter restores all three luminous fins after Workshop paint", fins_lit)
				var swarm := blimp.get_node("Model/Butterflies") as MultiMeshInstance3D
				var glow := blimp.get_node("Model/Aureoles") as MultiMeshInstance3D
				var wing_indices: int = swarm.multimesh.mesh.surface_get_array_index_len(0)
				var wing_budget: int = {"low": 9000, "medium": 17000, "high": 24000}[SkinQuality.level()]
				_check("instanced wings fit the skin quality triangle budget",
					wing_indices > 0 and wing_indices * swarm.multimesh.instance_count <= 3 * wing_budget)
				_check("butterflies and halos share the flight phase and population",
					swarm.multimesh.instance_count >= 44 and swarm.multimesh.instance_count == glow.multimesh.instance_count
					and swarm.material_override.get_shader_parameter("motion") == quarter
					and glow.material_override.get_shader_parameter("motion") == quarter)
			_check("quarter cycle rotates the motion vector", quarter.is_equal_approx(Vector4(0, 1, 0, 0.25)))
			for tick: int in [719, 1440, 1441, 11, 0, 360 + 1440]:
				motion.seek(tick)
				var channels: Vector4 = silk.get_shader_parameter("motion")
				_check("absolute paint phase at %d" % tick, channels.is_equal_approx(motion.sample_reference(tick, 1440)))
			_check("loop closes on the original phase", silk.get_shader_parameter("motion") == quarter)
			var previous := SkinQuality.mode
			var fine := SkinQuality.level() == "low"
			SkinQuality.mode = "high" if fine else "low"
			var other := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, skin)
			SkinQuality.mode = previous
			if skin == "prism_flutter":
				var butterflies := other.root.get_node("Model/Butterflies") as MultiMeshInstance3D
				_check("skin tier selects butterfly count", butterflies.multimesh.instance_count == (68 if fine else 44))
			elif skin in ["glasswater_garden", "critical_mass"]:
				var reactor := skin == "critical_mass"
				var surface := other.root.get_node("Model/Coolant" if reactor else "Model/Water") as MeshInstance3D
				var plane := surface.mesh as PlaneMesh
				_check(skin + " liquid and hull share the installed skin tier",
					plane.material.get_shader_parameter("fine_detail") == fine
					and plane.subdivide_width == ((9 if fine else 5) if reactor else (12 if fine else 6))
					and other.root.get_node("Model/airship/airship_mesh").get_active_material(9).get_shader_parameter("fine_detail") == fine)
			var second: RefCounted = other.root.get_meta("airship_visual").paint_motion
			if FileAccess.file_exists(motion.EXTENSION):
				_check("installed native motion is active", motion._native != null)
			second._native = null
			second.preview(0.5)
			var second_mesh := other.root.get_node("Model/airship/airship_mesh") as MeshInstance3D
			_check("isolated preview clock", second_mesh.get_active_material(9).get_shader_parameter("motion").is_equal_approx(
				motion.sample_reference(120, 1440)) and silk.get_shader_parameter("motion") == quarter)
			var fallback := second_mesh.get_active_material(9) as ShaderMaterial
			var matches := true
			for tick in range(1440):
				motion.seek(tick)
				second.seek(tick)
				matches = matches and silk.get_shader_parameter("motion").is_equal_approx(fallback.get_shader_parameter("motion"))
			_check("reference and active drivers agree through the whole cycle", matches)
			other.root.free()
		else:
			var stock := envelope_mesh.get_surface_override_material(int(stock_target.surface)) as StandardMaterial3D
			_check("empty profile restores the stock finish (%s)" % skin, bool(restored.ok)
				and stock.albedo_color.is_equal_approx(stock_finish.albedo_color)
				and stock.albedo_texture == stock_finish.albedo_texture and stock.metallic == stock_finish.metallic
				and stock.roughness == stock_finish.roughness)
		blimp.free()
	_check("custom paint kits are refused", AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "custom:abc").is_empty())


func _test_coolant() -> void:
	var built := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "critical_mass")
	if built.is_empty():
		_check("reactor builds", false)
		return
	var model: Node3D = built.root
	var visual: RefCounted = model.get_meta("airship_visual")
	var motion: RefCounted = visual.paint_motion
	var tank: RefCounted = motion.interior
	var glass := model.get_node("Model/airship/airship_mesh").get_active_material(9) as ShaderMaterial
	# Independent circular-segment integration at +/- 0.3 axial slope and rest.
	_check("asymmetric hull holds its fill during pitch",
		absf(tank._coolant_level(-0.3) - 0.33907) < 0.0006
		and absf(tank._coolant_level(0.3) - 0.16782) < 0.0006
		and is_equal_approx(tank._coolant_level(0.0), 0.145))
	if motion._native != null:
		_check("native coolant response is installed", motion._native.has_method("coolant"))
		tank._coolant_fallback(Vector3.BACK, 0)
	var parity := true
	var rebound := false
	var frame: Basis
	for step in range(1, 361):
		# Equal accelerations for half a second, then coast.
		tank.velocity = Vector3(1,0,-1) * minf(step/20.0,1.0)
		var tick := step*6
		motion.seek(tick)
		frame = glass.get_shader_parameter("pond_basis")
		var flow: Vector3 = glass.get_shader_parameter("coolant_flow")
		var rate := frame * Vector3(flow.x,0,flow.y)
		parity = parity and flow == tank._surface.get_shader_parameter("coolant_flow")
		if motion._native != null:
			var expected: Vector4 = tank._coolant_fallback(Vector3.BACK,tick)
			var up := Vector3(expected.x,1,expected.y).normalized()
			var projected := Vector3(expected.z,0,expected.w).slide(up)
			parity = parity and up.distance_to(frame.y) < 0.00001 and projected.distance_to(rate) < 0.00001
		if step == 10:
			_check("transverse wave responds faster than longitudinal surge", frame.y.x > -2.0*frame.y.z and frame.y.z < 0)
			_check("pausing freezes the current", not motion.seek(tick) and flow == glass.get_shader_parameter("coolant_flow"))
		if step > 20 and frame.y.z > 0.01:
			rebound = true
	_check("surface and wall follow the portable coolant response", parity)
	_check("surge rebounds and settles while coasting", rebound and frame.y.distance_to(Vector3.UP) < 0.001)
	# A replacement at the same tick must override the steady-state cache.
	var replacement := glass.duplicate() as ShaderMaterial
	replacement.set_shader_parameter("coolant_flow", Vector3.ZERO)
	replacement.set_shader_parameter("pond_basis", Basis(Vector3.RIGHT,0.5))
	tank.update(replacement, 2160, motion._native)
	_check("paused glass replacement receives the current level and frame",
		replacement.get_shader_parameter("coolant_flow") == tank._surface.get_shader_parameter("coolant_flow")
		and replacement.get_shader_parameter("pond_basis") == frame)
	model.rotation.x = 0.24
	motion.seek(2166)
	frame = glass.get_shader_parameter("pond_basis")
	_check("pitching briefly carries the coolant with the wall", absf((model.basis*frame.y).z) > 0.01)
	motion.seek(12)
	frame = glass.get_shader_parameter("pond_basis")
	_check("seeking clears liquid momentum", (model.basis*frame.y).is_equal_approx(Vector3.UP))
	model.free()


func _test_pond() -> void:
	var built := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "glasswater_garden")
	if built.is_empty():
		_check("glass pond builds", false)
		return
	var model: Node3D = built.root
	var visual: RefCounted = model.get_meta("airship_visual")
	var motion: RefCounted = visual.paint_motion
	var pond: RefCounted = motion.interior
	var mesh := model.get_node("Model/airship/airship_mesh") as MeshInstance3D
	var glass := mesh.get_active_material(9) as ShaderMaterial
	var indices := 0
	for part: MeshInstance3D in pond._pad.find_children("*", "MeshInstance3D", true, false):
		if part.name in ["Leaf", "Frog", "Throat", "Eyes", "Tongue"]:
			indices += part.mesh.surface_get_array_index_len(0)
	var budget := 10000 if SkinQuality.level() == "low" else 20000
	_check("frog and lotus fit the scene detail triangle budget", indices > 0 and indices <= 3 * budget)
	_check("glass and water draw separately behind solid fins", glass.render_priority > pond._surface.render_priority
		and mesh.get_active_material(2) is StandardMaterial3D)
	model.rotation = Vector3(0.21, -0.14, 0.38)
	motion.seek(10)
	var frame: Basis = glass.get_shader_parameter("pond_basis")
	_check("banking keeps the water level in world space", (model.basis * frame.y).is_equal_approx(Vector3.UP))
	var rest: Transform3D = pond._pad.transform
	_check("leaf and water share the same surface frame", frame == pond._surface.get_shader_parameter("pond_basis")
		and rest.basis.y.dot(frame.y) > 0.97)
	var controls := PackedFloat64Array()
	controls.resize(10)
	var body := PackedFloat64Array(REST)
	var parity := true
	if motion._native != null:
		_check("native driver includes slosh", motion._native.has_method("slosh"))
		pond._fallback(10)
	for step in range(1, 121):
		body[3] = minf(1.0, step * 0.12)
		visual.pose(body, controls, 0.0)
		var tick := 10 + step * 6
		motion.seek(tick)
		frame = glass.get_shader_parameter("pond_basis")
		if motion._native != null:
			parity = parity and frame.y.distance_to((Vector3.UP + pond._fallback(tick)).normalized()) < 0.00001
		if step == 10:
			_check("forward acceleration raises the stern waterline", frame.y.z < -0.04)
			var frozen: Transform3D = pond._pad.transform
			_check("paused water holds the leaf", not motion.seek(tick) and frozen == pond._pad.transform)
	_check("water settles at constant speed", frame.y.distance_to(Vector3.UP) < 0.001)
	_check("native and portable water agree", parity)
	_check("tongue extends during the strike", pond._tongue.visible and pond._tongue.scale.z > 0.95)
	var tip: Vector3 = pond._tongue.transform * Vector3(0, 0, -0.263)
	_check("fly meets the extended tongue", pond._fly.visible and tip.distance_to(pond._fly.position) < 0.04)
	var duck_start: Vector3 = pond._duck.position
	var fish_start: Vector3 = pond._fish[0].position
	var tail_start: Basis = pond._fans[0].basis
	motion.seek(900)
	_check("fly disappears after the catch", not pond._fly.visible and not pond._tongue.visible)
	motion.seek(1200)
	_check("duck drifts on the water independently of the leaf", pond._duck.position.distance_to(duck_start) > 0.1
		and pond._duck.position.distance_to(pond._pad.position) > 0.5 and absf(pond._duck.position.y + 0.068) < 0.03)
	_check("three koi share geometry but swim independently", pond._fish.size() == 3
		and pond._fish[0].mesh == pond._fish[1].mesh and pond._fish[0].position.distance_to(fish_start) > 0.1
		and pond._fish[0].position != pond._fish[1].position and pond._fans[0].basis != tail_start)
	var submerged := true
	var separated := true
	for tick in range(0, 1440, 12):
		motion.seek(tick)
		for fish: MeshInstance3D in pond._fish:
			submerged = submerged and fish.position.y < -0.18 and fish.position.y > -0.36
		for i in range(1, pond._fish.size()):
			separated = separated and pond._fish[i].position.z - pond._fish[i-1].position.z > 0.3
	_check("koi remain underwater through a level cycle", submerged)
	_check("swim paths leave room for the fins", separated)
	_check("the fly returns for the next loop", pond._fly.visible)
	motion.seek(360)
	_check("seeking resets inertia, retracts tongue and drifts the pad", not pond._tongue.visible
		and pond._pad.position.z > 0.2 and glass.get_shader_parameter("pond_basis").is_equal_approx(Basis.IDENTITY))
	model.free()


func _test_stock_covering() -> void:
	var original := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "historico")
	var painted := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "open_horizon")
	_check("Open Horizon builds beside its original", not original.is_empty() and not painted.is_empty())
	if original.is_empty() or painted.is_empty():
		if not original.is_empty():
			original.root.free()
		if not painted.is_empty():
			painted.root.free()
		return
	var original_mesh := original.root.get_node("Model/airship/airship_mesh") as MeshInstance3D
	var painted_mesh := painted.root.get_node("Model/airship/airship_mesh") as MeshInstance3D
	var source := original_mesh.get_active_material(9) as StandardMaterial3D
	var finish := painted_mesh.get_active_material(9) as StandardMaterial3D
	var atlas := load("res://assets/vehicle-paints/rc-blimp-5m/open_horizon_envelope.png") as Texture2D
	_check("stock covering reuses geometry and owns its finish", original_mesh.mesh == painted_mesh.mesh
		and source != finish and painted_mesh.mesh.surface_get_material(9) == source
		and finish.albedo_texture == atlas and source.albedo_texture != atlas)
	_check("coated envelope replaces the old metallic and roughness maps", finish.metallic == 0.0
		and finish.metallic_texture == null and finish.roughness_texture == null and not finish.emission_enabled)
	var detail_atlases := {2: "fin_port", 4: "fin_dorsal", 5: "fin_starboard", 11: "gondola", 16: "door"}
	for surface: int in detail_atlases:
		var material := painted_mesh.get_active_material(surface) as StandardMaterial3D
		var texture := load("res://assets/vehicle-paints/rc-blimp-5m/open_horizon_%s.png" % detail_atlases[surface]) as Texture2D
		_check("detail artwork binds without a multiplying tint: " + str(detail_atlases[surface]), material != null
			and texture != null and material.albedo_texture == texture and material.albedo_color == Color.WHITE
			and material.resource_name == painted_mesh.mesh.surface_get_material(surface).resource_name)
	var rotor := painted.root.get_node("Model/airship/vector_port_hinge/rotor_port/rotor_port_mesh") as MeshInstance3D
	var original_rotor := original.root.get_node("Model/airship/vector_port_hinge/rotor_port/rotor_port_mesh") as MeshInstance3D
	var blade := rotor.get_active_material(0) as StandardMaterial3D
	var fitting := painted_mesh.get_active_material(0) as StandardMaterial3D
	_check("rotor coating is isolated from shared structural aluminium", rotor.mesh == original_rotor.mesh
		and blade != fitting and blade.metallic == 0.0 and fitting.metallic > 0.0
		and rotor.mesh.surface_get_material(0) == original_rotor.get_active_material(0))
	var glazing := painted_mesh.get_active_material(7) as StandardMaterial3D
	_check("smoked glazing keeps its transparent source mode", glazing != null
		and glazing.transparency == (original_mesh.get_active_material(7) as StandardMaterial3D).transparency
		and glazing.albedo_color.a > 0.0 and glazing.albedo_color.a < 1.0)
	for repeat in 2:
		VehiclePaint.apply(painted.root, Catalog.STOCK_ID, "open_horizon")
	finish = painted_mesh.get_active_material(9) as StandardMaterial3D
	_check("repainting stays one copy deep", finish.get_meta(VehiclePaint.ORIGIN_META, null) == source
		and not source.has_meta(VehiclePaint.ORIGIN_META) and finish.albedo_texture == atlas)
	var preference := SkinQuality.mode
	SkinQuality.mode = "low"
	var low := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {}, "open_horizon")
	SkinQuality.mode = preference
	_check("Low builds the stock covering", not low.is_empty())
	if not low.is_empty():
		var low_mesh := low.root.get_node("Model/airship/airship_mesh") as MeshInstance3D
		var low_finish := low_mesh.get_active_material(9) as StandardMaterial3D
		_check("Low retains the atlas and dielectric finish", low_finish.albedo_texture == atlas
			and low_finish.metallic == 0.0 and low_finish.roughness == finish.roughness)
		_check("Low retains the gondola artwork", (low_mesh.get_active_material(11) as StandardMaterial3D).albedo_texture
			== (painted_mesh.get_active_material(11) as StandardMaterial3D).albedo_texture)
		low.root.free()
	original.root.free()
	painted.root.free()


func _test_expected_presentation() -> void:
	var described := AirshipPresentation.describe()
	var matching := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {"visual_family": Catalog.VISUAL_FAMILY,
		"model_manifest_sha256": described.model_manifest_sha256})
	_check("matching expected presentation builds", not matching.is_empty())
	if not matching.is_empty():
		matching.root.free()
	var stale := AirplaneBuilder.build(Catalog.STOCK_ID, NAN, {"visual_family": Catalog.VISUAL_FAMILY,
		"model_manifest_sha256": "0".repeat(64)})
	_check("stale expected presentation is refused", stale.is_empty())


func _test_lighting() -> void:
	var built := AirplaneBuilder.build(Catalog.STOCK_ID)
	var blimp: Node3D = built.root
	var stage := Node3D.new()
	get_root().add_child(stage)
	stage.add_child(blimp)
	await process_frame
	var visual: RefCounted = blimp.get_meta("airship_visual")
	var configured: Dictionary = visual.configure_lighting(Lighting.defaults(), {})
	visual.update_lighting(0.016, 1.0, DAY)
	_check("inherit lighting configures", bool(configured.ok), str(configured.get("errors")))
	_check("daylight inherit allocates no lights", blimp.get_node_or_null("NightKit") == null)
	visual.update_lighting(0.016, 2.0, NIGHT)
	var kit := blimp.get_node_or_null("NightKit") as Node3D
	_check("night fits the kit", kit != null and kit.visible and visual.light_state().active_mode == "all")
	if kit != null:
		var layout: Dictionary = blimp.get_meta("lighting_layout")
		var at_anchors := true
		for row: Dictionary in layout.anchors:
			var lamp_name := "landing_lamp" if row.id == "landing" else str(row.id)
			var lamp := kit.get_node_or_null(lamp_name) as Node3D
			var host := blimp.get_node(NodePath(str(row.node_path))) as Node3D
			var expected: Vector3 = (blimp.global_transform.affine_inverse() * host.global_transform) * Vector3(row.position_m[0], row.position_m[1], row.position_m[2])
			at_anchors = at_anchors and lamp != null and lamp.position.distance_to(expected) < 1e-4
		_check("every lamp sits at its authored anchor", at_anchors)
		_check("authored strips replace wing fitting", kit.get_node_or_null("strip_belly") != null and kit.get_node_or_null("strip_top_left") != null)
		var tail := kit.get_node("nav_tail") as Node3D
		var rest := tail.position
		var continuous := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.0, 0.0])
		visual.pose(PackedFloat64Array(REST), continuous, 0.016)
		var rudder := blimp.get_node("Model/airship/rudder_dorsal_hinge") as Node3D
		var followed: Vector3 = (blimp.global_transform.affine_inverse() * rudder.global_transform) * Vector3(0.0, 0.3345, -0.02)
		_check("tail light follows the deflected dorsal rudder", tail.position.distance_to(rest) > 0.002
			and tail.position.distance_to(followed) < 1e-4, "moved %.4f m" % tail.position.distance_to(rest))
		continuous[7] = -0.3
		visual.pose(PackedFloat64Array(REST), continuous, 0.016, true)
		_check("flight defers following until mode selection", tail.position.distance_to(followed) < 1e-4)
		visual.update_lighting(0.016, 2.1, NIGHT)
		var moved: Vector3 = rudder.global_transform * Vector3(0.0, 0.3345, -0.02)
		_check("the lighting pass follows the new rudder", tail.global_position.distance_to(moved) < 1e-4)
		visual.update_lighting(0.016, 2.2, DAY)
		continuous[7] = 0.3
		visual.pose(PackedFloat64Array(REST), continuous, 0.016, true)
		visual.update_lighting(0.016, 2.3, NIGHT)
		_check("the first lit frame uses the latest rudder", kit.visible and tail.position.distance_to(followed) < 1e-4)
		# Workshop virtual size: the activity scales visual.model; lamps and markings must follow it.
		visual.model.scale = Vector3.ONE * 1.5
		visual.pose(PackedFloat64Array(REST), continuous, 0.016)
		var nav := kit.get_node("nav_left") as Node3D
		_check("lamps follow the Workshop model scale", nav.position.distance_to(Vector3(-0.47757, 0.0, -1.2) * 1.5) < 1e-4, str(nav.position))
		var painted := Presentation.validate(_painted_profile(built.customization_bindings), built.customization_bindings)
		var marked: Dictionary = visual.apply_presentation(painted.get("profile", {}))
		var label := blimp.find_child("AircraftRegistration", true, false) as Label3D
		_check("visual.apply_presentation installs scaled markings", bool(marked.ok) and label != null
			and visual.model.is_ancestor_of(label), str(marked.get("errors")))
		visual.model.scale = Vector3.ONE
		_check("light selection OFF hides the kit", visual.set_light_mode("off") and not kit.visible)
		visual.pose(PackedFloat64Array(REST), continuous, 0.0)
		_check("showing navigation immediately restores the current scale and rudder",
			visual.set_light_mode("nav") and tail.position.distance_to(followed) < 1e-4)
	var rig_profile := Lighting.preset("classic_rc")
	configured = visual.configure_lighting(rig_profile, {"rig_parent": stage, "luminous_layers": 1 << 19})
	visual.update_lighting(0.016, 3.0, NIGHT)
	_check("preset lighting builds an RGB rig", bool(configured.ok) and stage.get_node_or_null("AirshipLightingRig") != null, str(configured.get("errors")))
	var rig := stage.get_node_or_null("AirshipLightingRig")
	if rig != null:
		var report: Dictionary = rig.capability_report()
		_check("rig reports live zones for the blimp", not (report.get("zones", []) as Array).is_empty(), str(report))
	visual.dispose_lighting()
	stage.queue_free()
	await process_frame
	# A preset on a fresh blimp reuses the authored compact kit (no whole-mesh fitting).
	var fresh := AirplaneBuilder.build(Catalog.STOCK_ID)
	var fresh_stage := Node3D.new()
	get_root().add_child(fresh_stage)
	fresh_stage.add_child(fresh.root)
	var fresh_visual: RefCounted = fresh.root.get_meta("airship_visual")
	var started := Time.get_ticks_usec()
	var fresh_result: Dictionary = fresh_visual.configure_lighting(Lighting.preset("classic_rc"), {"rig_parent": fresh_stage})
	var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
	fresh_visual.update_lighting(0.016, 1.0, NIGHT)
	var fresh_kit := fresh.root.get_node_or_null("NightKit") as Node3D
	_check("preset on a fresh blimp builds its kit at the anchors", bool(fresh_result.ok) and fresh_kit != null
		and fresh_kit.get_node("strobe_dorsal").position.distance_to(Vector3(0.0, 0.505, -0.31)) < 1e-4, str(fresh_result.get("errors")))
	print("preset lighting configure: %.1f ms" % elapsed_ms)
	fresh_visual.dispose_lighting()
	fresh_stage.queue_free()
	await process_frame
	# Disabled lighting on a fresh blimp never fits lights.
	var dark := AirplaneBuilder.build(Catalog.STOCK_ID)
	var dark_stage := Node3D.new()
	get_root().add_child(dark_stage)
	dark_stage.add_child(dark.root)
	var dark_visual: RefCounted = dark.root.get_meta("airship_visual")
	var disabled := Lighting.defaults()
	disabled.selection = "disabled"
	var dark_result: Dictionary = dark_visual.configure_lighting(disabled, {"rig_parent": dark_stage})
	dark_visual.update_lighting(0.016, 1.0, NIGHT)
	_check("disabled lighting allocates no lights", bool(dark_result.ok) and dark.root.get_node_or_null("NightKit") == null, str(dark_result.get("errors")))
	# BL-19g: hosts that light the root themselves (the Workshop preview) get the fit-free authored kit, dark and once.
	var hook: Variant = dark.root.get_meta("prepare_light_kit") if dark.root.has_meta("prepare_light_kit") else null
	var prepared: Node3D = (hook as Callable).call() if hook is Callable else null
	var fitted_layout: Dictionary = prepared.get_meta("geometry_layout", {}) if prepared != null else {}
	_check("prepare_light_kit attaches a dark fit-free kit", prepared != null and not prepared.visible
		and (fitted_layout.get("belly", PackedVector3Array([Vector3.ONE])) as PackedVector3Array).is_empty()
		and prepared.get_node_or_null("nav_left") != null)
	_check("prepare_light_kit is idempotent", hook is Callable and (hook as Callable).call() == prepared
		and dark.root.find_children("NightKit", "", false, false).size() == 1)
	dark_visual.dispose_lighting()
	dark_stage.queue_free()
	await process_frame


func _test_preview() -> void:
	get_root().size = Vector2i(1280, 720)
	var preview := PreviewScript.new() as Control
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_root().add_child(preview)
	for _index in 3:
		await process_frame
	preview.set_aircraft(Catalog.STOCK_ID, 1.0)
	for _index in 3:
		await process_frame
	var model_root := preview.get("_airplane_root") as Node3D
	var bounds: AABB = preview.get("_model_bounds")
	_check("Workshop preview displays the blimp", is_instance_valid(model_root) and bounds.size.z > 4.9 and bounds.size.z < 5.4,
		str(bounds))
	_check("daylight inherit preview allocates no blimp lights", model_root.get_node_or_null("NightKit") == null)
	var described := AirshipPresentation.describe()
	var profile := _painted_profile(described.bindings)
	profile.lighting = Lighting.preset("classic_rc")
	var checked := Presentation.validate(profile, described.bindings)
	preview.set_presentation(checked.get("profile", {}))
	preview.set_preview_night(true)
	for _index in 3:
		await process_frame
	var report: Dictionary = preview.get_lighting_capability_report()
	_check("preview lighting is available for the blimp", str(report.get("state", "")) != "unavailable", str(report))
	# BL-19g: the preview lights the prepared fit-free kit (no whole-hull fit) and switches it on despite its dark start.
	var kit := model_root.get_node_or_null("NightKit") as Node3D
	var layout: Dictionary = kit.get_meta("geometry_layout", {}) if kit != null else {}
	_check("preview preset reuses the fit-free blimp kit, lit", kit != null and kit.visible and str(kit.get_meta("mode", "")) != "off"
		and (layout.get("belly", PackedVector3Array([Vector3.ONE])) as PackedVector3Array).is_empty(), str(kit.get_meta("mode", "")) if kit else "no kit")
	preview.queue_free()
	for _index in 2:
		await process_frame
