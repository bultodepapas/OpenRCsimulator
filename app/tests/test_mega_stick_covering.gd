## MGS-04/08/16. Test the assembled presentation, including the swept axes
## and upper plane that a check of the source GLB alone cannot exercise.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Builder := preload("res://render/airplane.gd")
const Imported := preload("res://aircraft/imported_model.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const CasterColor := preload("res://render/ray_tracing/caster_color.gd")
const Shadow := preload("res://render/projected_shadow.gd")
const HomeScene := preload("res://ui/home_scene.gd")
const Costs := preload("res://ui/home_preview_costs.gd")
const Wreck := preload("res://render/crash/wreck.gd")
const ORIGINALS := {"prisma": 2, "clear_film": 3, "classic_red": 6, "ruby_chrome": 44, "ruby_crystal": 45}
# Delivery selector, film program, frame visibility, hardware palette.
const COLLECTION := {
	"acuario_cristal": [0, "glass", true, 9],
	"verde_clasico": [1, "panels", true, 0],
	"curare_jade": [4, "panels", false, 0],
	"plata_estelar": [5, "panels", false, 0],
	"invierno_bordado": [13, "panels", false, 8],
	"cromo_espejo": [14, "panels", false, 1],
	"cromo_bronce": [15, "panels", false, 2],
	"cromo_placa": [16, "panels", false, 2],
	"chapa_remachada": [17, "panels", false, 2],
	"carbono_hierro": [18, "panels", false, 3],
	"carbono_negro": [19, "panels", false, 4],
	"derrame": [20, "glass", true, 0],
	"derrame_carbono": [21, "glass", true, 0],
	"derrame_plata": [22, "glass", true, 0],
	"derrame_policromo": [23, "glass", true, 0],
	"derrame_cobalto": [24, "glass", true, 5],
	"cristal_interior": [25, "glass", true, 5],
	"cristal_rines": [26, "glass", true, 6],
	"cristal_acrilico": [27, "glass", true, 7],
	"cristal_goma": [28, "glass", true, 7],
	"acuario_coral": [29, "glass", true, 9],
	"anax": [30, "glass", true, 0],
	"dona_expres": [31, "display", false, 0],
	"correo_estelar": [32, "display", false, 0],
	"orbital_courier": [33, "display", false, 0],
	"hangar_gris": [34, "display", false, 0],
	"cruz_alpina": [35, "display", false, 0],
	"azul_oro": [36, "display", false, 0],
	"aire_37": [37, "display", false, 0],
	"tigres": [38, "display", false, 0],
	"tigres_taller": [39, "display", false, 0],
	"tigres_humo": [40, "display", true, 0],
	"tigres_humo_r2": [41, "display", true, 0],
	"tigres_digital": [42, "display", true, 0],
	"tigres_marino": [43, "display", true, 0],
	"plumas": [46, "plumes", false, 0],
	"plumas_exhibicion": [47, "plumes", false, 0],
	"perfil_aguila": [48, "plumes", false, 0],
	"aguila_luz": [49, "plumes", false, 0],
	"aguila_abanico": [50, "plumes", false, 0],
	"aguila_espectro": [51, "plumes", false, 0],
	"aguila_perfil": [52, "plumes", false, 0],
	"aguila_carriles": [53, "plumes", false, 0],
	"aguila_pico": [54, "plumes", false, 0],
	"aguila_film": [55, "plumes", true, 0],
	"orbital_blanco": [56, "plumes", false, 0],
	"orbital_teselas": [57, "plumes", false, 0],
	"orbital_reentrada": [58, "plumes", false, 0],
}
const MAPPED := {
	"abisal": 7, "abisal_organico": 8, "lazos_de_palacio": 9,
	"vuelo_rosa": 10, "armadura_carmesi": 11, "ojo_del_tiempo": 12,
}
const FILM_PROGRAMS := {"armadura_carmesi": "armadura_windows", "ojo_del_tiempo": "ojo"}
const HARDWARE := {
	"lazos_de_palacio": {spinner = 6, hub = 7, fork = 8, gear = 9, blade = 2,
		wheel_color = Color("#a17784"), tail_color = Color("#ac8590"), tip = Color("#fff1e9"),
		cone_color = Color("#ed9fbc"), gear_color = Color("#ed9fbc")},
	"vuelo_rosa": {spinner = 10, hub = 11, fork = 12, gear = 13, blade = 3,
		wheel_color = Color("#a07d89"), tail_color = Color("#a88691"), tip = Color("#fff6f4"),
		cone_color = Color("#fff6f4"), gear_color = Color("#f3b8cd")},
	"armadura_carmesi": {spinner = 14, hub = 15, fork = 16, gear = 17, blade = 4,
		wheel_color = Color("#826345"), tail_color = Color("#7a5a42"), tip = Color("#e8bf83"),
		cone_color = Color("#75152c"), gear_color = Color("#75152c")},
	"ojo_del_tiempo": {spinner = 18, hub = 19, fork = 20, gear = 21, blade = 5,
		wheel_color = Color("#73543b"), tail_color = Color("#6b4c3c"), tip = Color("#e4ba85"),
		cone_color = Color("#553646"), gear_color = Color("#5c2949")},
}
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var variants := Catalog.variants("mega-stick")
	_expect(variants.size() == 6, "six airframes")
	await _parked_shadow()
	for id: String in variants:
		_variant(id)
	print("Mega Stick covering: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _parked_shadow() -> void:
	var id := "mega-stick-biplane"
	Detail.apply(self, {aircraft_detail = "low"})
	var scene := HomeScene.new(id)
	root.add_child(scene)
	var glider := "mega-stick-glider"
	_expect(scene._stage_detached(glider, "azure_circuit", Time.get_ticks_usec() + 4000000),
		"predict a different airframe without its frame library")
	root.remove_child(scene)
	Detail.apply(self, {aircraft_detail = "balanced"})
	root.add_child(scene)
	_expect(scene.airplane.root.has_meta("frame_library")
		and not scene.airplane.root.has_meta("covering_shadow_dirty"),
		"retained Low Home catches up on a cold return to Balanced")
	_expect(not scene.warm_detached_preview() and not scene.preview_cached(glider, "azure_circuit"),
		"cold frame goes back through resource admission instead of loading on idle attach")
	Detail.apply(self, {aircraft_detail = "low"})
	_expect(scene.show_aircraft(id, "clear_film"), "parked transparent biplane")
	var low: Dictionary = scene._preview_geometry[scene._shown_key].shape
	var balanced_triangles := 0
	for level in ["full", "balanced", "low"]:
		Detail.apply(self, {aircraft_detail = level})
		var shape: Dictionary = scene._preview_geometry[scene._shown_key].shape
		if level == "balanced": balanced_triangles = shape.triangles
		var cue: Dictionary = scene._shadow.get_meta("projected_shadow_geometry")
		var count: int = cue.get("pending_triangles", cue.triangles)
		_expect(count == shape.triangles and (count == low.triangles) == (level == "low"),
			"parked silhouette tracks the active covering on " + level)
	_expect(scene._stage_detached(id, "azure_circuit", Time.get_ticks_usec() + 4000000),
		"stage a second finish off-tree at Low")
	Detail.apply(self, {aircraft_detail = "balanced"})
	_expect(scene.warm_detached_preview() and scene.show_aircraft(id, "azure_circuit"),
		"attach and select the staged finish at Balanced")
	var wing := scene.airplane.root.find_child("film_wing_left", true, false) as MeshInstance3D
	var frame := scene.airplane.root.find_child("frame_wing_left", true, false) as MeshInstance3D
	_expect(frame != null and frame.visible and frame.visibility_range_end == 18.0
		and not Shadow.surface_casts(wing, 0), "staged film and frame catch up before display")
	_expect(scene._preview_geometry[scene._shown_key].shape.triangles == balanced_triangles,
		"staged shadow agrees with live Balanced covering")
	root.remove_child(scene)
	Detail.apply(self, {aircraft_detail = "low"})
	root.add_child(scene)
	_expect(Shadow.surface_casts(wing, 0) and scene._preview_geometry[scene._shown_key].shape.triangles == low.triangles,
		"retained Home restores opaque film and its shadow after an off-tree change")
	var geometry := HomeScene.PreviewGeometry.new()
	root.add_child(geometry)
	scene.preview_geometry = geometry
	scene.preview_stage.connect(func(_generation: int, stage: String) -> void:
		if stage == "after_build_wait":
			Detail.apply(self, {aircraft_detail = "balanced"}))
	scene.request_aircraft(id, "solar_racer")
	for i in 30:
		if not scene.preview_pending: break
		await process_frame
	_expect(Detail.level() == "balanced" and scene.preview_state() == "ready"
		and scene.airplane.root.get_meta("vehicle_paint", "") == "solar_racer"
		and scene._preview_geometry[scene._shown_key].shape.triangles == balanced_triangles,
		"detail changes between build and commit update the candidate and shadow together")
	scene.free()
	geometry.free()


func _variant(id: String) -> void:
	var choices := Builder.stock_livery_choices(id)
	var labels := {}
	for choice: Dictionary in choices:
		_expect(not labels.has(choice.label), id + " unique stock label " + choice.label)
		labels[choice.label] = choice.id
	_expect(labels.get("Ojo del Tiempo") == "ojo_del_tiempo", id + " V75 picker label")
	_expect(choices.size() == 3 + ORIGINALS.size() + MAPPED.size() + COLLECTION.size() and Builder.resolve_livery(id, "azure_circuit") == "azure_circuit"
		and Builder.resolve_livery(id, "solar_racer") == "solar_racer", id + " stock picker")
	Detail.apply(self, {aircraft_detail = "low"})
	var model := Builder.build(id, NAN, {}, "azure_circuit")
	_expect(not model.is_empty(), id + " builds")
	if model.is_empty(): return
	var plane: Node3D = model.root
	root.add_child(plane)
	var wing := plane.find_child("film_wing_left", true, false) as MeshInstance3D
	var atlas := plane.find_child("mesh_wing_left", true, false) as MeshInstance3D
	# Home passes the visual variant ID when deciding whether a parked model
	# can change paint in place. Rest-space shaders require a fresh build.
	_expect(not Paint.can_repaint(plane, id, ""), id + " switch from shader to Ruby")
	_expect(not Paint.repaint_parked(plane, id, "solar_racer")
		and plane.get_meta("vehicle_paint") == "azure_circuit", id + " keep current preview until rebuild")
	_expect(wing.visible and not atlas.visible and not plane.has_meta("frame_library")
		and Shadow.surface_casts(wing, 0), id + " low uses only opaque film")
	_expect(Paint.resource_paths(id, "azure_circuit").size() == 4, id + " low preloads no wood")
	var paint_transform: Transform3D = wing.get_active_material(0).get_shader_parameter("paint_to_model")
	_expect(absf(paint_transform.origin.y + model.model_manifest.datum.model_y_thrust) < 0.0001, id + " stripe datum")
	var low_identity: String = plane.get_meta("covering_sha256")
	var low_parts := {}
	_expect(not plane.has_meta("hardware_library"), id + " cold Low skips detailed mechanical meshes")
	for key: String in ["engine", "gear", "wheel_left", "wheel_right"]:
		var part := plane.find_child("mesh_" + key, true, false) as MeshInstance3D
		low_parts[key] = part.mesh
	Detail.apply(self, {aircraft_detail = "balanced"})
	_expect(plane.has_meta("hardware_library"), id + " Balanced loads the mechanical assembly")
	for key: String in low_parts:
		var part := plane.find_child("mesh_" + key, true, false) as MeshInstance3D
		_expect(part.mesh != low_parts[key] and part.get_active_material(0) != null, id + " installed " + key)
		if key.begins_with("wheel_"):
			var centre := part.transform * part.get_aabb().get_center()
			_expect(str(part.get_parent().name) == key + "_axle" and Vector2(centre.y, centre.z).length() < 0.0005,
				id + " detailed wheel centred on " + key + " axle " + str(centre))
	for path in Paint.resource_paths(id, "solar_racer"):
		_expect(Costs.estimate_source(path, {}) > 0, id + " Home charge " + path)
	var frame := plane.find_child("frame_wing_left", true, false) as MeshInstance3D
	_expect(frame != null and frame.visible and frame.visibility_range_end == 18.0
		and frame.get_meta("extras") == atlas.get_meta("extras") and Shadow.surface_casts(frame, 0)
		and not Shadow.surface_casts(wing, 0), id + " clear film keeps structural shadows")
	_expect(wing.get_active_material(0).get_shader_parameter("fine_detail") == (SkinQuality.level() != "low"), id + " keeps scene trim")
	_expect(low_identity != plane.get_meta("covering_sha256"), id + " cache knows assembly")
	var count := 16 if id == "mega-stick-biplane" else 11
	_expect(plane.find_children("film_*", "MeshInstance3D", true, false).size() == count
		and plane.find_children("frame_*", "MeshInstance3D", true, false).size() == count, id + " batches")
	Detail.apply(self, {aircraft_detail = "full"})
	_expect(frame.visibility_range_end == 0.0, id + " full retains detail")
	_paint_tiers(plane, wing, frame, id)
	var ruby := Builder.build(id)
	var second := ruby.root.find_child("film_wing_left", true, false) as MeshInstance3D
	_expect(not Paint.can_repaint(ruby.root, id, "azure_circuit"), id + " switch from Ruby to shader")
	_expect(second.mesh == wing.mesh and second.get_active_material(0) is StandardMaterial3D
		and not Shadow.surface_casts(second, 0), id + " immutable geometry, independent paint")
	_expect(Paint.apply(plane, id, "solar_racer").ok and wing.get_active_material(0).get_shader_parameter("part") == 1
		and not Shadow.surface_casts(wing, 0), id + " solar")
	_original_paints(plane, wing, id)
	for skin: String in MAPPED:
		_mapped(plane, wing, frame, id, skin)
	_expect(Paint.apply(plane, id).ok and wing.get_active_material(0) is StandardMaterial3D
		and wing.get_active_material(0) != second.get_active_material(0)
		and not Shadow.surface_casts(wing, 0), id + " factory restore after detail change")
	_blur(ruby, id + " factory", 0)
	ruby.root.free()
	_geometry(model, id)
	if id == "mega-stick-biplane":
		var wreck := Wreck.new()
		root.add_child(wreck)
		_expect(wreck.prepare(plane), id + " crash sections")
		wreck.free()
	Detail.apply(self, {aircraft_detail = "low"})
	_expect(not frame.visible and Shadow.surface_casts(wing, 0), id + " live return to opaque")
	for key: String in low_parts:
		var part := plane.find_child("mesh_" + key, true, false) as MeshInstance3D
		_expect(part.mesh == low_parts[key], id + " restored compact " + key)
	plane.free()


func _paint_tiers(plane: Node3D, wing: MeshInstance3D, frame: MeshInstance3D, id: String) -> void:
	var previous := SkinQuality.mode
	var prop := plane.find_child("mesh_propeller", true, false) as MeshInstance3D
	var wheel := plane.find_child("mesh_wheel_left", true, false) as MeshInstance3D
	var tail := plane.find_child("mesh_tailwheel", true, false) as MeshInstance3D
	var spinner := plane.find_child("mesh_spinner", true, false) as MeshInstance3D
	var gear := plane.find_child("mesh_gear", true, false) as MeshInstance3D
	var engine := plane.find_child("mesh_engine", true, false) as MeshInstance3D
	var flap := plane.find_child("film_aileron_left", true, false) as MeshInstance3D
	for choice: Dictionary in Paint.choices(id):
		var skin: String = choice.id
		var mapped := MAPPED.has(skin)
		var hardware_parts: Dictionary = HARDWARE.get(skin, {})
		var design: Array = COLLECTION.get(skin, [])
		var styled := not design.is_empty()
		var style := int(design[3]) if styled else -1
		if styled:
			var colored_hubs := style in [1, 2, 3, 4, 6, 7]
			hardware_parts = {
				spinner = 30 + style, gear = 50 + style,
				hub = 78 if skin == "cristal_goma" else (70 + style if colored_hubs else 3),
				fork = 90 + style if colored_hubs else 4,
				blade = {3: 6, 4: 6, 7: 7, 8: 8}.get(style, 0),
			}
		var windows := skin == "armadura_carmesi"
		var opaque: bool = (mapped and not windows) or skin == "classic_red" or (styled and not design[2])
		for mode: String in ["scene", "high", "low", "medium"]:
			SkinQuality.mode = mode
			var tier := SkinQuality.level()
			var label := "%s %s %s" % [id, choice.label, mode]
			var applied := Paint.apply(plane, id, skin)
			_expect(applied.ok and applied.fallbacks.is_empty() and applied.skin == skin, label + " install")
			var blade := prop.get_active_material(0) as ShaderMaterial
			var hub := wheel.get_active_material(0) as ShaderMaterial
			_expect(blade.has_meta("rotor_fade") and Shadow.material_casts(blade)
				and blade.get_shader_parameter("part") == hardware_parts.get("blade", 1 if mapped else 0)
				and hub.get_shader_parameter("part") == hardware_parts.get("hub", 2 if mapped else 3)
				and hub.get_shader_parameter("diameter") == wheel.get_aabb().size.y, label + " blade and hub")
			var fork := tail.get_active_material(0) as ShaderMaterial
			var wire := plane.find_child("mesh_tailwheel_fork", true, false) as MeshInstance3D
			var wire_paint := wire.get_active_material(0) as ShaderMaterial
			_expect(wire_paint != null and wire_paint.shader == fork.shader
				and wire_paint.get_shader_parameter("part") == fork.get_shader_parameter("part")
				and wire_paint.get_shader_parameter("paint_to_pivot") == fork.get_shader_parameter("paint_to_pivot"),
				label + " tail fork wears the wheel's finish")
			_expect(fork.get_shader_parameter("part") == hardware_parts.get("fork", 5 if mapped else 4)
				and fork.get_shader_parameter("paint_to_pivot") == Projection(tail.transform), label + " tailwheel")
			if mapped or styled:
				var cone := spinner.get_active_material(0) as ShaderMaterial
				_expect(cone != null and cone.get_shader_parameter("part") == hardware_parts.get("spinner", 0),
					label + " spinner finish")
			var leg := gear.get_active_material(0) as ShaderMaterial
			if style in [6, 7]:
				var resin := "res://assets/vehicle-paints/mega-stick/acrylic.gdshader"
				_expect(hub.shader.resource_path == resin and fork.shader.resource_path == resin
					and (leg.shader.resource_path == resin) == (style == 7), label + " acrylic parts")
			if HARDWARE.has(skin):
				_expect(CasterColor.resolve(prop).color.is_equal_approx(hardware_parts.tip)
					and CasterColor.resolve(spinner).color.is_equal_approx(hardware_parts.cone_color)
					and CasterColor.resolve(gear).color.is_equal_approx(hardware_parts.gear_color),
					label + " blade tips, spinner and gear palette")
				_expect(CasterColor.resolve(tail).color.is_equal_approx(hardware_parts.tail_color)
					and CasterColor.resolve(wheel).color.is_equal_approx(hardware_parts.wheel_color),
					label + " wheel reflections include painted hubs")
			if not hardware_parts.is_empty():
				_expect(leg != null and leg.get_shader_parameter("part") == hardware_parts.gear
					and is_equal_approx(leg.get_shader_parameter("mesh_y_min"), gear.get_aabb().position.y)
					and is_equal_approx(leg.get_shader_parameter("diameter"), gear.get_aabb().size.y)
					and leg.get_shader_parameter("high_detail") == (tier == "high")
					and leg.get_shader_parameter("fine_detail") == (tier != "low"), label + " gear gradient")
			else:
				_expect(leg == null, label + " gear restored")
			for mesh in [prop, wheel, tail, spinner, gear]:
				_expect(not CasterColor.resolve(mesh).fallback, label + " reflection color " + mesh.name)
			for hardware in [blade, hub, fork]:
				_expect(hardware.get_shader_parameter("high_detail") == (tier == "high")
					and hardware.get_shader_parameter("fine_detail") == (tier != "low"), label + " hardware detail")
			_expect((spinner.get_active_material(0) is ShaderMaterial) == (mapped or styled)
				and engine.get_active_material(0) is StandardMaterial3D
				and is_equal_approx(engine.get_active_material(0).roughness, 0.37), label + " isolated spinner")
			# Changing preferences must not re-tier an installed aircraft on a live carrier swap.
			SkinQuality.mode = "low" if tier == "high" else "high"
			for aircraft: String in ["low", "balanced", "full"]:
				Detail.apply(self, {aircraft_detail = aircraft})
				_expect(hub.get_shader_parameter("diameter") == wheel.get_aabb().size.y
					and (leg == null or (leg.get_shader_parameter("diameter") == gear.get_aabb().size.y
						and leg.get_shader_parameter("mesh_y_min") == gear.get_aabb().position.y)), label + " hardware bounds " + aircraft)
				var clear := not opaque and aircraft != "low"
				var film := wing.get_active_material(0)
				_expect(frame.visible == clear and Shadow.surface_casts(wing, 0) == (windows or not clear), label + " shadow " + aircraft)
				if not clear and not mapped:
					_expect(not CasterColor.resolve(wing).fallback, label + " opaque film color")
				if clear:
					var tinted := skin in ["derrame_carbono", "derrame_plata", "derrame_policromo", "derrame_cobalto",
						"cristal_interior", "cristal_rines", "cristal_acrilico", "cristal_goma"]
					_expect((frame.get_active_material(0) != plane.get_meta("frame_wood")) == tinted, label + " installed frame tint")
				if styled:
					var suffix := "" if clear else "_solid"
					var program := "res://assets/vehicle-paints/mega-stick/%s%s.gdshader" % [design[1], suffix]
					_expect(film is ShaderMaterial and film.shader.resource_path == program
						and film.get_shader_parameter("part") == design[0], label + " collection program")
				if skin.is_empty():
					_expect(film is StandardMaterial3D and film.clearcoat_enabled == (tier == "high")
						and is_equal_approx(film.albedo_color.a, 0.46 if clear else 1.0), label + " Ruby " + aircraft)
				else:
					_expect(film is ShaderMaterial and film.get_shader_parameter("high_detail") == (tier == "high")
						and film.get_shader_parameter("fine_detail") == (tier != "low")
						and film.get_shader_parameter("cut") == flap.get_active_material(0).get_shader_parameter("cut")
						and film.get_shader_parameter("cut").x == 1.0, label + " trim " + aircraft)
	SkinQuality.mode = previous


func _original_paints(plane: Node3D, wing: MeshInstance3D, id: String) -> void:
	var template := load("res://assets/vehicle-paints/mega-stick/original.tres") as ShaderMaterial
	var aileron := plane.find_child("film_aileron_left", true, false) as MeshInstance3D
	var rudder := plane.find_child("film_rudder", true, false) as MeshInstance3D
	var frame := plane.find_child("frame_wing_left", true, false) as MeshInstance3D
	var solid := Builder.build(id, NAN, {}, "classic_red")
	_expect(not solid.root.has_meta("frame_library") and Paint.resource_paths(id, "classic_red").size() == 5,
		id + " opaque finish skips timber even on Full")
	_expect(Paint.apply(solid.root, id, "clear_film").ok and solid.root.has_meta("frame_library"),
		id + " repaint loads timber on demand")
	solid.root.free()
	for skin: String in ORIGINALS:
		var label := id + " " + skin
		_expect(Builder.resolve_livery(id, skin) == skin and Paint.apply(plane, id, skin).ok, label)
		_expect(frame.visible == (skin != "classic_red"), label + " repaint updates timber visibility")
		var film := wing.get_active_material(0) as ShaderMaterial
		var cut: Vector4 = film.get_shader_parameter("cut")
		_expect(cut.x == 1 and cut == aileron.get_active_material(0).get_shader_parameter("cut")
			and rudder.get_active_material(0).get_shader_parameter("cut").x == 3, label + " shared wing coordinates")
		_expect((cut.w > 1.0) == (id == "mega-stick-glider") and signf(cut.z) == float(
			{"mega-stick-forward-sweep": -1, "mega-stick-aft-sweep": 1}.get(id, 0)), label + " span and sweep")
		if id == "mega-stick-biplane":
			var upper := plane.find_child("film_wing_upper", true, false) as MeshInstance3D
			var upper_cut: Vector4 = upper.get_active_material(0).get_shader_parameter("cut")
			_expect(absf((upper_cut.y - cut.y) * 0.206 - 0.1147) < 0.0001, label + " stagger")
			_expect(upper.mesh.get_surface_count() == 2 and upper.get_active_material(1).resource_name == "MS_struts"
				and Shadow.surface_casts(upper, 1) and not Shadow.casting_faces(upper).is_empty(),
				label + " solid upper wing supports cast a shadow")
		Detail.apply(self, {aircraft_detail = "low"})
		_expect(film.shader == template.get_meta("low_shader") and Shadow.surface_casts(wing, 0), label + " opaque Low")
		Detail.apply(self, {aircraft_detail = "full"})
		var opaque := skin == "classic_red"
		_expect(film.shader == (template.get_meta("low_shader") if opaque else template.shader)
			and Shadow.surface_casts(wing, 0) == opaque and film.get_shader_parameter("cut") == cut
			and film.get_shader_parameter("part") == ORIGINALS[skin], label + " restore finish")


func _blur(fresh: Dictionary, id: String, part: int) -> void:
	root.add_child(fresh.root)
	var rotor := preload("res://render/propeller_blur.gd").attach(fresh, null, fresh.root)
	_expect(rotor != null, id + " three-blade blur")
	if rotor != null:
		var original := rotor._originals[0].get_active_material(0) as ShaderMaterial
		rotor.update(600.0)
		var blade := rotor._fade_materials[0] as ShaderMaterial
		var disc := rotor._disc_materials[0] as ShaderMaterial
		_expect(blade != null and disc != null and blade.shader == disc.shader
			and blade.shader != original.shader and Shadow.material_casts(original)
			and blade.get_shader_parameter("paint_to_pivot") == Projection(rotor._originals[0].transform)
			and original.get_shader_parameter("paint_to_pivot") == Projection(rotor._originals[0].transform)
			and disc.get_shader_parameter("part") == part and blade.get_shader_parameter("part") == part
			and disc.get_shader_parameter("base_color") == original.get_shader_parameter("base_color")
			and blade.get_shader_parameter("fine_detail") == original.get_shader_parameter("fine_detail")
			and disc.get_shader_parameter("high_detail") == original.get_shader_parameter("high_detail")
			and disc.get_shader_parameter("swept_disc") and is_equal_approx(blade.get_shader_parameter("rotor_opacity"), 0.5),
			id + " radial tip gradient survives partial blur")
		rotor.update(4400.0)
		_expect(rotor._disc.visible and not rotor._blade_copies[0].visible, id + " full sweep")
		rotor.update(0.0)
		_expect(not rotor._disc.visible and rotor._originals[0].visible, id + " stopped propeller")


func _mapped(plane: Node3D, wing: MeshInstance3D, frame: MeshInstance3D, id: String, skin: String) -> void:
	var previous := SkinQuality.mode
	var fresh := Builder.build(id, NAN, {}, skin)
	var windows := skin == "armadura_carmesi"
	_expect(fresh.root.get_meta("vehicle_paint") == skin and fresh.root.has_meta("frame_library") == windows,
		id + " " + skin + " fresh frame dependencies")
	_blur(fresh, id + " " + skin, HARDWARE.get(skin, {}).get("blade", 1))
	fresh.root.free()
	var aileron := plane.find_child("film_aileron_left", true, false) as MeshInstance3D
	var prop := plane.find_child("mesh_propeller", true, false) as MeshInstance3D
	for tier: String in ["high", "low", "medium", "high"]:
		SkinQuality.mode = tier
		var label := "%s %s %s" % [id, skin, tier]
		var paths := Paint.resource_paths(id, skin)
		var base := "res://assets/vehicle-paints/mega-stick/" + skin + "_"
		var pigment := base + ("high.png" if tier == "high" else "color.png")
		_expect(paths.size() == (6 if tier == "low" else 7) + int(windows) and pigment in paths
			and (("res://assets/aircraft/mega-stick/" + id + "-frame.res") in paths) == windows
			and ((base + "signals.png") in paths) == (tier != "low"), label + " exact preload")
		_expect(Paint.apply(plane, id, skin).ok and frame.visible == windows, label + " install")
		var film := wing.get_active_material(0) as ShaderMaterial
		var suffix := "_low.gdshader" if tier == "low" else ".gdshader"
		var shader_name := str(FILM_PROGRAMS.get(skin, "mapped")) + suffix
		_expect(film.shader.resource_path.get_file() == shader_name
			and film.get_shader_parameter("part") == MAPPED[skin], label + " surface program")
		var color := film.get_shader_parameter("albedo_texture") as Texture2D
		var signals := film.get_shader_parameter("detail_texture") as Texture2D
		_expect(color != null and color.resource_path == pigment and color.get_size() == (Vector2(4096, 3072) if tier == "high" else Vector2(2048, 1536))
			and (signals != null) == (tier != "low") and film.get_shader_parameter("fine_detail") == (signals != null)
			and (signals == null or (signals.resource_path == base + "signals.png" and signals.get_size() == Vector2(2048, 1536))),
			label + " maps")
		var flap := aileron.get_active_material(0) as ShaderMaterial
		_expect(flap.get_shader_parameter("cut") == film.get_shader_parameter("cut")
			and flap.get_shader_parameter("albedo_texture") == color, label + " shared chart")
		_expect(prop.get_active_material(0).has_meta("rotor_fade"), label + " two-tone blur")
		for level: String in ["low", "balanced", "full"]:
			Detail.apply(self, {aircraft_detail = level})
			var open := windows and level != "low"
			_expect(frame.visible == open and Shadow.surface_casts(wing, 0)
				and film.get_shader_parameter("fine_detail") == (tier != "low"), label + " structure " + level)
			if windows:
				_expect(film.shader.resource_path.get_file() == ("armadura_windows" if open else "armadura") + suffix
					and film.get_shader_parameter("fixed_wing") and film.get_shader_parameter("albedo_texture") == color
					and (not open or film.get_shader_parameter("range_limited") == (level == "balanced"))
					and film.get_shader_parameter("detail_texture") == signals, label + " wing swap " + level)
				_expect(flap.shader.resource_path.get_file() == "armadura" + suffix and not flap.get_shader_parameter("fixed_wing")
					and Shadow.surface_casts(aileron, 0), label + " solid control")
				for timber in plane.find_children("frame_*", "MeshInstance3D", true, false):
					_expect(timber.visible == (open and timber.name.begins_with("frame_wing_")), label + " " + timber.name)
				if id == "mega-stick-biplane":
					var upper := plane.find_child("film_wing_upper", true, false) as MeshInstance3D
					_expect(upper.get_active_material(0).shader == film.shader
						and upper.get_active_material(1).resource_name == "MS_struts" and Shadow.surface_casts(upper, 1),
						label + " upper windows and opaque supports")
	SkinQuality.mode = previous
	_expect(Paint.apply(plane, id, "clear_film").ok and frame.visible and not Shadow.surface_casts(wing, 0)
		and prop.get_active_material(0).get_shader_parameter("part") == 0, id + " restore transparent film and prop")


func _geometry(model: Dictionary, id: String) -> void:
	var angle := float({"mega-stick-forward-sweep": -5.0, "mega-stick-aft-sweep": 7.5}.get(id, 0.0))
	var slope := tan(deg_to_rad(angle))
	var plane: Node3D = model.root
	var core := plane.find_child("film_core", true, false) as MeshInstance3D
	var high := id in ["mega-stick", "mega-stick-glider"]
	var tank := Vector3(0, -0.074 if high else 0.042, -0.15 if high else -0.18)
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD]:
		_expect(_hits(core.mesh, tank, direction), id + " covered tank bay " + str(direction))
	var rudder := plane.find_child("film_rudder", true, false) as MeshInstance3D
	var horn := Vector3(0, -0.027 if high else 0.089, 1.19 if high else 1.163)
	_expect(_hits(rudder.mesh, horn, Vector3.RIGHT) and _hits(rudder.mesh, horn, Vector3.LEFT),
		id + " rudder horn plates close both sides")
	if high:
		# Just aft of the high wing, the keel reaches 143 mm below the datum.
		_expect(_hits(core.mesh, Vector3(0, -0.143, 0.43), Vector3.DOWN), id + " film encloses keel")
	var aft := Vector3(0, -0.064 if high else 0.052, 1.08)
	_expect(_hits(core.mesh, aft, Vector3.BACK), id + " film closes tail post")
	for z: float in [0.48, 0.57, 0.72, 0.85, 0.96]:
		var center := Vector3(0, -0.070 if high else 0.046, z)
		for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
			_expect(_hits(core.mesh, center, direction), "%s fuselage at %.2f toward %s" % [id, z, direction])
	var tail := plane.find_child("film_horizontal_tail", true, false) as MeshInstance3D
	for side: String in ["left", "right"]:
		var direction := -1.0 if side == "left" else 1.0
		var fixed := plane.find_child("film_wing_" + side, true, false) as MeshInstance3D
		var reach := 1.53 if id == "mega-stick-glider" else 1.03
		_expect(absf(fixed.get_aabb().size.x - reach) < 0.001, id + " source span " + side)
		for x: float in [0.19, 0.47, reach - 0.26, reach - 0.05]:
			for z: float in [0.06, 0.17, 0.28]:
				_expect(_covered(fixed.mesh, direction * x, z + slope * x), id + " wing " + side)
		for x: float in [0.11, 0.23, 0.30]:
			_expect(_covered(tail.mesh, direction * x, 0.99), id + " stabilizer " + side)
	Imported.apply_surfaces(model, {aileron_left = 15.0, aileron_right = 15.0})
	Imported.set_visual_surfaces(model, {flap_left = 15.0, flap_right = 15.0})
	Imported.set_flaps(model, 15.0)
	for key: String in model.hinges:
		if not (key.begins_with("aileron") or key.begins_with("flap")): continue
		var sheet := plane.find_child("film_" + key, true, false) as MeshInstance3D
		var hinge: Dictionary = model.hinges[key]
		var axis: Vector3 = hinge.axis
		var motion: Transform3D = hinge.node.transform * sheet.transform
		var leading := INF
		var trailing := -INF
		for point: Vector3 in sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var chord := point.z - absf(point.x) * slope
			leading = minf(leading, chord)
			trailing = maxf(trailing, chord)
		_expect(absf(trailing - leading - 0.10218) < 0.002, id + " Blender chord " + key)
		var box := sheet.get_aabb()
		for x: float in [box.position.x, box.end.x]:
			var nose := Vector3(x, hinge.pivot.y, leading + absf(x) * slope)
			var edge := nose + Vector3.BACK * 0.10218
			var rise := ((motion * edge).y - edge.y) * (1.0 if key.begins_with("aileron") else -1.0)
			_expect(nose.distance_to(motion * nose) < 0.001 and rise > 0.023 and absf(axis.y) < 0.001,
				id + " leading edge holds through travel " + key)


func _covered(mesh: Mesh, x: float, z: float) -> bool:
	return _hits(mesh, Vector3(x, 1, z), Vector3.DOWN)


func _hits(mesh: Mesh, origin: Vector3, direction: Vector3) -> bool:
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(origin, direction, faces[i], faces[i+1], faces[i+2]) != null:
			return true
	return false
