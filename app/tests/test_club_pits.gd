extends SceneTree

const Pits := preload("res://scenery/club_pits.gd")
const Setup := preload("res://scenery/collision_setup.gd")
const Fields := preload("res://data/field_loader.gd")
const Loader := preload("res://scenery/scenery_loader.gd")
const Population := preload("res://scenery/population.gd")
const Scenery := preload("res://scenery/scenery.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const ProceduralSkin := preload("res://aircraft/procedural_skin.gd")
const SourceBudget := preload("res://tests/scene_source_budget.gd")
const Collision := preload("res://sim/scenery_collision.gd")
const RigidBody := preload("res://physics/rigid_body.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const LIMITS := {"lightweight": 40000, "standard": 300000, "detailed": 620000}

var failures := 0
var triangle_counts := {}
var inspected_tails := {}
## Flyable airplanes without a cooked parked exterior yet. The waiting bay must never draw them.
const NOT_PARKED: Array[String] = []
const PRINT_PANELS := {
	"extra-300-electric": 4, "big-gasser-123": 4, "sebart-avanti-s-a200-p100rx": 4,
	"f4u-corsair-250": 1, "moonrunner-x99": 1, "a10-thunderbolt": 1, "impulso-xl": 4,
}
## Airplanes whose parked wheels must match both the flight data and the tread of every tier.
const WHEEL_CHECKED: Array[String] = ["big-gasser-123", "a10-thunderbolt", "impulso-xl"]


func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		print("FAIL ", label)


func _initialize() -> void:
	var field: Dictionary = Fields.load_from().field
	var source: Dictionary = Loader.load_from(Loader.DEFAULT_PATH, field).scenery
	var catalog := _check_roster()
	if catalog.is_empty():
		quit(1)
		return
	check(Pits.selection(true).is_empty(), "no implicit randomized visit in standalone sessions")
	var layout := Pits.selection(true, "clearance")
	check(not layout.is_empty(), "explicit seed works without Home")
	Pits.next_visit()
	for option in ["native-qualification", "trace", "flight-log-cli"]:
		var launch := {}
		launch[option] = "on"
		check(Pits.selection(true, "", launch).is_empty(), "stock obstacles for " + option)
		check(Pits.selection(true, "clearance", launch) == layout, "explicit layout preserved for " + option)
		check(not Pits.selection(false, "", launch).enabled, "disabled layout preserved for " + option)
	var visit := Pits.selection(true)
	check(visit == Pits.selection(true), "one consistent inventory per visit")
	if OS.get_name() == "macOS" and Engine.get_architecture_name() == "arm64" \
			and not OS.has_feature("template_release") and FileAccess.file_exists(Pits.MacSource.RECEIPT):
		check(visit.is_empty(), "installed Mac source kernel keeps stock obstacles after Home starts a visit")
	elif not Pits._uses_pinned_mac_layout():
		check(visit.get("enabled", false), "Home starts a populated visit")
	_check_shelter_tiers(field, source, layout)
	_check_static_crew()
	var identities := {}
	for cargo: String in ["blimp", "fuselage"]:
		layout.cargo = cargo
		var physical := Setup.build(field, {}, layout)
		check(physical.ok and physical.world.get("club_pits") == layout, "recorded installation")
		if not physical.ok: continue
		identities[cargo] = physical.world.identity
		_check_contacts(physical.world, cargo)
		_check_geometry(Pits.apply(source, layout), catalog, cargo)

	var disabled := Pits.selection(false)
	var off := Setup.build(field, {}, disabled)
	check(off.ok and off.world.proxies.all(func(p: Dictionary) -> bool:
		return p.kind not in ["pit_equipment", "parked_aircraft"]), "Off clears matching contacts")
	check(Pits.apply(source, disabled).groups.all(func(g: Dictionary) -> bool:
		return g.type not in ["fleet", "pit_equipment"]), "Off skips both mesh owners")
	if off.ok and identities.size() == 2:
		var legacy: Dictionary = Setup.build(field, {}, {}).world
		check(not legacy.has("club_pits") and legacy.identity != off.world.identity, "legacy fleet still reconstructs")
		check(off.world.identity not in identities.values() and identities.blimp != identities.fuselage,
			"Off and both cart loads have distinct physical inventories")
		# Replay an installed layout after a different field was selected. Round-trip the same wire types as the log.
		var recorded: Dictionary = JSON.parse_string(JSON.stringify(layout))
		var restored := Setup.build(field, {}, recorded)
		check(restored.ok and restored.world.identity == identities[layout.cargo], "rebuild from recorded selection")
		var restored_off := Setup.build(field, {}, disabled)
		check(restored_off.ok and restored_off.world.identity == off.world.identity, "rebuild from recorded Off")
	for invalid: Variant in [[], {"version": 99}, {"version": 1, "enabled": "yes"},
			{"version": 1, "enabled": false, "cargo": "blimp"}, layout.merged({"paint": "bogus"}, true),
			layout.merged({"cargo": "bogus"}, true), layout.merged({"aircraft": "bogus"}, true),
			layout.merged({"extra": true})]:
		check(not Setup.build(field, {}, invalid).ok, "reject malformed layout " + str(invalid))
	print("Club pits: %d failures" % failures)
	quit(int(failures > 0))


func _check_shelter_tiers(field: Dictionary, source: Dictionary, layout: Dictionary) -> void:
	ShaderClock.register()
	var scenery := Pits.apply(source, layout)
	var previous := 0
	var medium_bias := 0.0
	for tier: String in LIMITS:
		var root := Scenery.build(field, scenery, {quality = "balanced", theme = "", parked_detail = tier})
		_check_loaded_tier(root, tier)
		var counts := SourceBudget.counts(root)
		var triangles: int = counts.pit_shelters
		check(counts.cells <= SourceBudget.ALLOWANCES.cells, "static cell budget " + tier)
		check(triangles > previous and triangles <= SourceBudget.ALLOWANCES.pit_shelters,
			"both furnished shelters grow within budget in " + tier)
		print("Both furnished shelters ", tier, " ", triangles, " triangles")
		previous = triangles
		var crew := root.get_node("Population")
		var keys := {}
		var workers := 0
		var bias := 0.0
		for batch: MultiMeshInstance3D in crew.get_children():
			var placements: Array = batch.get_meta("placements")
			if batch.get_meta("source_asset") == "working" and placements[0].zone == "pits":
				var key: String = batch.get_meta("asset_key")
				check(not keys.has(key), "unique working crew shadow key " + key)
				keys[key] = true
				workers += placements.size()
				bias = batch.lod_bias
		check(workers == (0 if tier == "lightweight" else 3), "tier selects shelter crew rendering " + tier)
		check(root.get_meta("stats").get("static_pit_crew", 0) == (5 if tier == "lightweight" else 0),
			"Low bakes the working and standing poses into the existing cells " + tier)
		if tier == "standard": medium_bias = bias
		if tier == "detailed": check(bias > medium_bias and medium_bias > 0, "High retains finer crew LOD")
		root.free()
		check(not ResourceLoader.has_cached(Scenery.PitCrew.PATH), "released static outfit arrays " + tier)
	var disabled := Pits.apply(source, Pits.selection(false))
	for tier: String in LIMITS:
		var empty := Scenery.build(field, disabled, {quality = "balanced", theme = "", parked_detail = tier})
		_check_loaded_tier(empty, "off")
		check(not empty.get_meta("stats").has("static_pit_crew"), "Off skips the additional crew mesh " + tier)
		empty.free()


func _check_static_crew() -> void:
	var crew := load(Scenery.PitCrew.PATH) as Scenery.PitCrew
	check(crew != null and crew.poses.size() == Population.human_assets().filter(func(key: String) -> bool: return not "@" in key).size(),
		"a baked Low mesh for every person")
	if not crew: return
	for key: String in crew.poses:
		var pose: Dictionary = crew.poses[key]
		var pos: PackedVector3Array = pose.pos
		var normals: PackedVector3Array = pose.nrm
		if pos.size() != normals.size() or pos.size() != pose.col.size() or pos.size() % 3 or pos.is_empty():
			check(false, "incomplete static cell arrays " + key)
			continue
		var bounds := AABB(pos[0], Vector3.ZERO)
		var reversed := 0
		for i in range(0, pos.size(), 3):
			var face := (pos[i + 2] - pos[i]).cross(pos[i + 1] - pos[i])
			for j in range(i, i + 3):
				bounds = bounds.expand(pos[j])
				if face.length_squared() >= 1e-12 and face.dot(normals[j]) <= 0.0: reversed += 1
		check(reversed == 0, "static crew face normals " + key)
		check(absf(bounds.position.y) < 0.003 and bounds.end.y > (1.2 if key.begins_with("sitting/") else 1.5), "grounded crew silhouette " + key)


func _check_loaded_tier(root: Node3D, tier: String) -> void:
	var helicopter := root.get_node_or_null("ClubPit_helicopter_bench") as MeshInstance3D
	check((helicopter == null) == (tier == "off"), "helicopter visibility " + tier)
	check((root.get_node("ParkedAircraft").get_child_count() == 0) == (tier == "off"), "fleet visibility " + tier)
	if helicopter:
		var path := Pits.Equipment.mesh_path("heli", tier)
		check(helicopter.mesh.resource_path.begins_with(path + "::"), "selected helicopter exterior " + tier)
		for surface in helicopter.mesh.get_surface_count():
			var source := helicopter.mesh.surface_get_material(surface) as BaseMaterial3D
			if not source or not source.albedo_texture: continue
			var paint := helicopter.get_active_material(surface) as BaseMaterial3D
			if tier == "lightweight":
				check(paint == source, "Low reuses the imported helicopter paint")
			else:
				check(paint != source and paint.albedo_texture == source.albedo_texture and
					paint.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
					"oblique bench print shares the source texture " + tier)
	# The service Stik is always present in an enabled shelter, regardless of the waiting draw.
	for candidate: String in LIMITS:
		var path := Pits.Models.mesh_path(Pits.Catalog.DEFAULT_ID, "service", candidate)
		check(ResourceLoader.has_cached(path) == (candidate == tier), "service Stik residency " + tier + " " + candidate)


func _check_roster() -> Array[String]:
	var seen := {}
	var cargoes := {}
	for seed_number in 256:
		var chosen := Pits.selection(true, str(seed_number))
		if not Pits.valid(chosen) or not chosen.get("enabled", false):
			check(false, "catalog and complete parked installation required")
			return []
		check(chosen == Pits.selection(true, str(seed_number)), "stable resolved draw")
		seen[chosen.aircraft] = true
		cargoes[chosen.cargo] = true
	var catalog: Array[String] = []
	for item: Dictionary in Pits.Catalog.player_entries():
		if Pits.Catalog.is_rotorcraft(item.id): continue
		if item.id in NOT_PARKED:
			check(not Pits.Models.supports(item.id) and not seen.has(item.id), "waiting bay omits " + str(item.id))
			continue
		catalog.append(item.id)
		check(seen.has(item.id), "waiting bay includes " + str(item.id))
		var info := Pits.Models.info(item.id)
		check(info.has("size") and not info.get("collision_parts", []).is_empty(), "contact metadata " + str(item.id))
		if item.id in WHEEL_CHECKED: _check_wheel_spacing(item.id, info)
		if not info.has("size"): continue
		var dimensions: Array = info.size
		# A circle of this radius clears both neighboring pilot stations, the barrier opening
		# and the occupied 6 x 6 m helicopter pad at every parked heading.
		check(0.5 * sqrt(float(dimensions[0]) ** 2 + float(dimensions[2]) ** 2) < 2.5,
			"admitted ready footprint " + str(item.id))
	check(cargoes.size() == 2, "both cargoes selected")
	return catalog


## A rigid pose and re-centring cannot change distances between the three tire contacts.
## Compare the baked geometry with the separately authored flight installation.
func _check_wheel_spacing(id: String, info: Dictionary) -> void:
	var parked: Array = info.get("ground_wheel_contacts", [])
	var loaded: Dictionary = AircraftData.load_file(str(Pits.Catalog.entry(id).data))
	check(bool(loaded.get("ok", false)) and parked.size() == 3, "parked and flight supports are available " + id)
	if not loaded.get("ok", false) or parked.size() != 3: return
	var flight: Array = loaded.model.landing_gear.contacts
	if flight.size() != 3:
		check(false, "flight data has three wheel contacts " + id)
		return
	for pair: Array in [[0, 1], [0, 2], [1, 2]]:
		var a: Array = parked[pair[0]]
		var b: Array = parked[pair[1]]
		var p: PackedFloat64Array = flight[pair[0]].position
		var q: PackedFloat64Array = flight[pair[1]].position
		var parked_distance := Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2]))
		var flight_distance := Vector3(p[0], p[1], p[2]).distance_to(Vector3(q[0], q[1], q[2]))
		check(absf(parked_distance - flight_distance) < 0.01, "wheel spacing matches flight data %s %s" % [id, pair])


func _check_contacts(world: Dictionary, cargo: String) -> void:
	var ids := {}
	for proxy: Dictionary in world.proxies: ids[proxy.id] = true
	for item: Dictionary in Pits.Equipment.placements(cargo):
		for part: Dictionary in Pits.Equipment.parts(item.kind):
			check(ids.has("pit:%s:%s" % [item.id, part.part]), "installed " + str(part.part))
	# Cross the load at its midpoint, then pass between the casters below the tray.
	var cart_hit := _sweep(world, -17.42, 42.8, 0.65)
	var part := "envelope_2" if cargo == "blimp" else "fuselage_2"
	check(cart_hit != null and cart_hit.obstacle_id == "pit:transport_cart:" + part
		and cart_hit.response_class == "light_airframe_impulse", "strike " + cargo)
	check(_sweep(world, -17.42, 42.8, 0.20) == null, "clear air below " + cargo + " trolley")
	# Cross a blade 62 cm from the rotor mast and then pass below it outside the canopy.
	var blade := _sweep(world, -19.90, 42.88, 1.333)
	check(blade != null and blade.obstacle_id == "pit:helicopter_bench:main_blades", "strike stopped rotor")
	check(_sweep(world, -19.90, 42.88, 1.25) == null, "clear air below exposed rotor")


func _sweep(world: Dictionary, north: float, east: float, height: float) -> Collision.Event:
	var previous := RigidBody.make_state(PackedFloat64Array([north + 0.35, east, -height]),
		PackedFloat64Array([-4.0, 0.0, 0.0]), PackedFloat64Array([1.0, 0.0, 0.0, 0.0]),
		PackedFloat64Array([0.0, 0.0, 0.0]))
	var current := previous.duplicate()
	current[RigidBody.POS] -= 0.70
	return Collision.first_hit(previous, current, PackedFloat64Array([0.0, 0.0, 0.0]), world,
		1, 2.0, PackedFloat64Array([1.0, 1.2, 1.4, 0.0, 0.0, 0.0]))


func _check_geometry(scenario: Dictionary, catalog: Array[String], cargo: String) -> void:
	var previous_worst := 0
	for tier: String in LIMITS:
		var fixed := 0
		var bays := 0
		for group: Dictionary in scenario.groups:
			if group.id == "pilot-wait":
				bays += group.placements.size()
			elif group.type == "fleet":
				for pl: Dictionary in group.placements:
					fixed += _aircraft_triangles(pl.aircraft, pl.configuration, tier, pl.get("paint", ""))
			elif group.type == "pit_equipment":
				for item: Dictionary in group.placements:
					var mesh := Pits.Equipment.mesh(item.kind, tier)
					check(mesh != null, "equipment mesh " + str(item.kind))
					if mesh != null:
						fixed += Population.triangles(mesh)
						if item.kind == "heli":
							_check_rotor(mesh, tier)
		check(bays == 1, "one waiting bay")
		var worst := 0
		var most_expensive := ""
		for id in catalog:
			for paint: String in Pits.Models.paints(id):
				var total := fixed + _aircraft_triangles(id, "assembled", tier, paint)
				check(total <= int(LIMITS[tier]), "%s %s / %s / %s exceeds near budget" % [cargo, id, paint, tier])
				if total > worst:
					worst = total
					most_expensive = id + " " + paint
		check(worst > previous_worst, "richer exterior inventory " + tier)
		previous_worst = worst
		print("Fleet ", cargo, " ", tier, " max near triangles ", worst, " (", most_expensive.strip_edges(), ")")


func _aircraft_triangles(id: String, configuration: String, tier: String, paint: String) -> int:
	var key := "%s/%s/%s/%s" % [id, configuration, tier, paint]
	if not triangle_counts.has(key):
		var mesh := Pits.Models.mesh(id, configuration, tier, paint)
		check(mesh != null and mesh.get_surface_count() >= 1, "loaded exterior " + key)
		var stik := id in [Pits.Catalog.DEFAULT_ID, "stik-electric-6s"]
		var pbr := stik or (tier != "lightweight" and id == "p51d-mustang-120" and paint.is_empty())
		if tier != "detailed" and not pbr and mesh != null:
			check(mesh.get_surface_count() == 1, "single-surface exterior " + key)
		triangle_counts[key] = Population.triangles(mesh) if mesh != null else 0
		if mesh and paint.is_empty():
			if PRINT_PANELS.has(id): _check_print(mesh, id, tier)
			if id in WHEEL_CHECKED:
				var contacts: Array = Pits.Models.info(id).get("ground_wheel_contacts", [])
				check(contacts.size() == 3, "three posed wheel contacts " + key)
				if contacts.size() == 3: _check_wheels(mesh, contacts)
			if id == "p51d-mustang-120" and tier != "lightweight":
				# Ten painted parts of the skin (p51d_finish.gd), the canopy glass and one batch of fittings.
				check(mesh.get_surface_count() == 12, "Mustang painted parts, canopy and batched fittings " + tier)
		if stik and mesh != null and not inspected_tails.has(mesh.resource_path):
			inspected_tails[mesh.resource_path] = true
			_check_tail(mesh, key, false)
			_check_tail(mesh, key, true)
			var draw_limit: int = {"lightweight": 4, "standard": 12, "detailed": 15}[tier]
			check(mesh.get_surface_count() <= draw_limit, "batched metal, wood and rubber " + key)
			if paint == "":
				var covering_size := 0
				for surface in mesh.get_surface_count():
					var film := mesh.surface_get_material(surface) as ShaderMaterial
					if film and film.shader and film.shader.resource_path == "res://scenery/club_stik_covering.gdshader":
						var print_texture := film.get_shader_parameter("covering") as Texture2D
						if print_texture: covering_size = print_texture.get_width()
				var film_width: int = {"lightweight": 256, "standard": 512, "detailed": 1024}[tier]
				check(covering_size >= film_width, "factory film atlas " + key)
			if configuration == "assembled" and tier == "lightweight":
				_check_nose_wire(mesh, key)
			if configuration == "assembled" and id == Pits.Catalog.DEFAULT_ID:
				_check_wheels(mesh, Pits.Models.info(id).ground_wheel_contacts)
			if id == Pits.Catalog.DEFAULT_ID and tier != "lightweight":
				_check_engine_lods(mesh, key, configuration == "assembled")
		if id == "gp-extra-300s-60" and paint.is_empty() and mesh != null:
			# The source skin is a procedural shader. A failed bake previously made its
			# wings white while the conventional wheel and cockpit materials survived.
			var red := 0
			var blue := 0
			for color: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				if color.r > 0.7 and color.b < 0.3 and color.g < 0.3: red += 1
				if color.b > 0.5 and color.r < 0.25 and color.g < 0.4: blue += 1
			check(red > 100 and blue > 5, "source paint on both faces of the Extra wing " + tier)
		if id == "sebart-avanti-s-a200-p100rx" and mesh != null:
			check(absf(mesh.get_aabb().position.y) <= 0.01, "Avanti wheel contact " + tier)
	return triangle_counts[key]

## A flat finish ID is only safe when all corners agree, including after
## ImporterMesh builds the more distant LODs from the reduced C++ surface.
func _check_print(mesh: ArrayMesh, id: String, tier: String) -> void:
	var key := id + "/" + tier
	var material := mesh.surface_get_material(0) as ShaderMaterial
	check(mesh.get_surface_count() == 1 and material != null, "one print surface " + key)
	if not material: return
	var texture := material.get_shader_parameter("artwork") as Texture2D
	var width: int = {"lightweight": 512, "standard": 1024, "detailed": 1536}[tier]
	check(texture != null and texture.get_width() == width and texture.get_height() == width, "print size " + key)
	check(material.get_shader_parameter("blue_film") == (id not in ["extra-300-electric", "big-gasser-123", "impulso-xl"]), "club dye " + key)
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	check(uv.size() == points.size(), "source UVs " + key)
	var finishes := PackedByteArray()
	var panels := {}
	var leg := false
	for i in points.size():
		var color: Color = arrays[Mesh.ARRAY_COLOR][i]
		var finish := roundi(color.a * 8.0)
		finishes.append(finish)
		if finish in [1, 2, 3, 4]: panels[finish] = true
		var p := points[i]
		if absf(p.x) < 0.015 and absf(p.z + 0.73) < 0.02 and p.y > 0.075 and p.y < 0.11:
			leg = true
	check(panels.size() == PRINT_PANELS[id], "all panels " + key)
	check(5 in finishes, "smoked glazing " + key)
	if id == "sebart-avanti-s-a200-p100rx": check(leg, "nose strut above the tyre " + key)
	var imported := ImporterMesh.from_mesh(mesh)
	for level in range(-1, imported.get_surface_lod_count(0)):
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if level < 0 else imported.get_surface_lod_indices(0, level)
		var open_jet := id == "sebart-avanti-s-a200-p100rx" and level == -1
		for i in range(0, idx.size(), 3):
			if open_jet:
				# A rear view used to see grass through the hollow, simplified pipe.
				var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(0.007, 0.328, 1.2),
					Vector3.FORWARD, points[idx[i]], points[idx[i+1]], points[idx[i+2]])
				if hit != null and hit.z > 1.07: open_jet = false
			var tag := finishes[idx[i]]
			if tag != finishes[idx[i+1]] or tag != finishes[idx[i+2]]:
				check(false, "mixed panel triangle %s LOD %d" % [key, level])
				return
		check(not open_jet, "opaque jet exhaust " + key)


func _indexed_box(points: PackedVector3Array, indices: PackedInt32Array) -> AABB:
	var box := AABB(points[indices[0]], Vector3.ZERO)
	for i in indices: box = box.expand(points[i])
	return box


func _check_engine_lods(mesh: ArrayMesh, key: String, assembled: bool) -> void:
	var surfaces: Array = mesh.get("_surfaces")
	var expected := ["M_RT_Body", "M_RT_Head", "M_RT_Carb", "M_RT_Muffler"]
	if assembled: expected.append("M_RT_Drive")
	var total := 0
	for s in mesh.get_surface_count():
		var part := mesh.surface_get_material(s).resource_name
		if part not in expected: continue
		expected.erase(part)
		var arrays := mesh.surface_get_arrays(s)
		var decoded := ProceduralSkin._lods(surfaces[s])
		check(decoded.ok and not decoded.lods.is_empty(), "engine distance levels " + key + part)
		if not decoded.ok or decoded.lods.is_empty(): continue
		var far: PackedInt32Array = decoded.lods[decoded.lods.keys().max()]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var valid := not far.is_empty() and far.size() % 3 == 0
		for index in far:
			if index < 0 or index >= points.size(): valid = false
		if not valid:
			check(false, "invalid engine triangles " + key + part)
			continue
		total += far.size() / 3
		check(_indexed_box(points, far).is_equal_approx(_indexed_box(points, arrays[Mesh.ARRAY_INDEX])),
			"engine part extent at distance " + key + part)
	check(expected.is_empty() and total <= 2500, "complete engine within distant budget " + key)


## A rod or a couple of stray vertices at the tail must not qualify as a stabilizer.
func _check_tail(mesh: ArrayMesh, key: String, coarsest: bool) -> void:
	var imported := ImporterMesh.from_mesh(mesh)
	var horizontal := Vector2.ZERO
	var vertical := 0.0
	var top := mesh.get_aabb().end.y
	var rear := mesh.get_aabb().end.z
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		if coarsest:
			for lod in imported.get_surface_lod_count(s):
				var candidate := imported.get_surface_lod_indices(s, lod)
				if candidate.size() < idx.size(): idx = candidate
		for i in range(0, idx.size(), 3):
			var p := v[idx[i]]
			var q := v[idx[i+1]]
			var r := v[idx[i+2]]
			var center := (p+q+r)/3.0
			if center.z < rear - 0.33: continue
			var area := (q-p).cross(r-p) * 0.5
			if center.x > 0.09: horizontal.x += absf(area.y)
			if center.x < -0.09: horizontal.y += absf(area.y)
			if center.y > top - 0.13: vertical += absf(area.x)
	check(minf(horizontal.x, horizontal.y) > 0.012 and vertical > 0.025,
		"visible port and starboard tailplane and vertical fin %s far=%s" % [key, coarsest])


func _check_rotor(mesh: ArrayMesh, tier: String) -> void:
	var blade_bounds := {}
	var painted := 0
	check(mesh.get_surface_count() <= (6 if tier == "lightweight" else 15), "HX-700 material budget " + tier)
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		if not mat: continue
		if mat.albedo_texture: painted += 1
		var part: String = {"Pala_Carbono": "main_blades", "Tail blades": "tail_blades"}.get(mat.resource_name, "")
		if part.is_empty(): continue
		var points: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var box := AABB(points[0], Vector3.ZERO)
		for p in points: box = box.expand(p)
		blade_bounds[part] = box
	check(blade_bounds.size() == 2 and painted >= 3, "HX-700 rotors and factory paint " + tier)
	for contact: Dictionary in Pits.Equipment.parts("heli"):
		if not blade_bounds.has(contact.part): continue
		var c: Array = contact.center
		var size: Array = contact.size
		var extent := Vector3(size[0], size[1], size[2])
		var physical := AABB(Vector3(c[0], c[1], c[2]) - extent * 0.5, extent)
		var visual: AABB = blade_bounds[contact.part]
		var span := 0 if contact.part == "main_blades" else 1
		check(physical.grow(0.001).encloses(visual) and absf(visual.size[span] - extent[span]) < 0.004,
			"stopped rotor fits its contact, including blade tips " + contact.part + " " + tier)


## Both Stiks use the same steering wire. The lower leg can survive while the
## short section above the coil disappears, leaving the whole wheel detached.
func _check_nose_wire(mesh: ArrayMesh, key: String) -> void:
	var front := INF
	for surface in mesh.get_surface_count():
		for v: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if v.y < 0.012: front = minf(front, v.z)
	var crossed := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			var bounds := AABB(vertices[idx[i]], Vector3.ZERO).expand(vertices[idx[i+1]]).expand(vertices[idx[i+2]])
			var center := bounds.get_center()
			if absf(center.x) > 0.03 or absf(center.z - front) > 0.04: continue
			if bounds.position.y < 0.15 and bounds.end.y > 0.15: crossed += 1
	check(crossed >= 4, "upper steering wire " + key)


func _check_wheels(mesh: ArrayMesh, contacts: Array) -> void:
	var distance := PackedFloat32Array([INF, INF, INF])
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var p := vertices[indices[i]]
			var q := vertices[indices[i+1]]
			var r := vertices[indices[i+2]]
			if minf(p.y, minf(q.y, r.y)) > 0.015: continue
			for wheel in contacts.size():
				var c: Array = contacts[wheel]
				var contact := Vector3(c[0], c[1], c[2])
				# A decimated tire can carry its whole footprint on a single flat tread face.
				var hit: Variant = Geometry3D.ray_intersects_triangle(contact - Vector3.UP*0.02, Vector3.UP, p, q, r)
				if hit is Vector3: distance[wheel] = minf(distance[wheel], contact.distance_to(hit))
				for edge: Array in [[p,q], [q,r], [r,p]]:
					var closest := Geometry3D.get_closest_point_to_segment(contact, edge[0], edge[1])
					distance[wheel] = minf(distance[wheel], contact.distance_to(closest))
	for d in distance: check(d < 0.009, "parked aircraft rests on its installed wheel contact")
