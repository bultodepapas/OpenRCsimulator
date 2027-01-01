extends SceneTree

const Detail := preload("res://render/aircraft_detail.gd")
const Builder := preload("res://render/airplane.gd")
const WreckType := preload("res://render/crash/wreck.gd")
const Scuffs := preload("res://render/crash/airframe_scuffs.gd")
const Effects := preload("res://render/crash/effects.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _run() -> void:
	var model := Builder.build("extra-300-electric")
	if model.is_empty():
		push_error("Extra aircraft could not be built")
		quit(1)
		return
	var plane: Node3D = model.root
	Detail.apply(self, {aircraft_detail = "low"})
	root.add_child(plane)
	var rib := plane.find_child("W1_L", true, false) as MeshInstance3D
	var wing := plane.find_child("Film_Ala_L", true, false) as MeshInstance3D
	var pilot := plane.find_child("Piloto", true, false) as MeshInstance3D
	var source_mesh := wing.mesh
	var original: Vector2 = wing.get_meta(Detail.ORIGINAL)
	_expect(rib.visibility_range_end == 4.0 and is_equal_approx(wing.lod_bias, original.x * Detail.lod_factor()),
		"detached Extra catches up on enclosed geometry and exterior LOD")
	Detail.apply(self, {aircraft_detail = "balanced"})
	var enclosed_count := 0
	for node: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false):
		if node.has_meta(Detail.INTERIOR): enclosed_count += 1
	_expect(enclosed_count > 50 and rib.has_meta(Detail.INTERIOR), "authored enclosed components bound")
	_expect(not wing.has_meta(Detail.INTERIOR) and not pilot.has_meta(Detail.INTERIOR), "skin and pilot keep their silhouette")
	_expect(pilot.get_meta(Scuffs.SKIP_META, false) and rib.get_meta(Scuffs.SKIP_META, false), "interior does not enter scuff meshes")
	_expect(not wing.get_meta(Scuffs.SKIP_META, false), "wing skin accepts scuffs")
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_expect(rib.cast_shadow != off, "inspection and Workshop views keep every shadow")
	Builder.prepare_flight_view(model)
	var wreck := WreckType.new()
	root.add_child(wreck)
	_expect(wreck.prepare(plane), "wreck prepared from this flight")
	var wreck_wing := wreck._twin.find_child("Film_Ala_L", true, false) as MeshInstance3D
	var wreck_rib := wreck._twin.find_child("W1_L", true, false) as MeshInstance3D
	_expect(rib.cast_shadow == off and wing.cast_shadow != off and pilot.cast_shadow != off,
		"in a prepared flight only enclosed parts leave the shadow passes to their covering")
	_expect(wreck_rib.cast_shadow != off and wreck_rib.cast_shadow == rib.get_meta(Detail.INTERIOR_SHADOW),
		"exposed ribs cast their own shadow again")
	wreck.start(Transform3D(Basis.IDENTITY, Vector3.UP), Vector3.DOWN, Vector3.ZERO, {"class": 4})
	wreck._process(0.5)
	for level: String in ["low", "full", "balanced", "invalid"]:
		Detail.apply(self, {"aircraft_detail": level})
		_expect(wing.mesh == source_mesh and wreck_wing.mesh == source_mesh, level + " shares the source mesh")
		_expect(is_equal_approx(wreck_wing.lod_bias, wing.lod_bias), level + " also reaches wreck copy")
		_expect(wreck_rib.visibility_range_end == 0.0 and wreck_rib.is_visible_in_tree(), level + " still draws exposed ribs after separation")
		_expect(wing.visibility_range_end == 0.0 and pilot.visibility_range_end == 0.0, level + " preserves visible assemblies")
		if level == "low":
			_expect(wing.lod_bias < original.x and rib.visibility_range_end == 4.0, "reduced native LOD and interior distance")
		elif level == "full":
			_expect(wing.lod_bias > original.x and rib.visibility_range_end == 0.0, "full detail at all distances")
		else:
			_expect(wing.lod_bias == original.x and rib.visibility_range_end == 18.0, "balanced restores authored LOD")
	var effects := Effects.new()
	root.add_child(effects)
	effects.prepare(false)
	effects.start(Vector3.ZERO, Vector3.DOWN, {"class": 4}, 0.0, false, Vector3.ZERO)
	_expect(effects.fragments == null and effects._positions.is_empty() and effects.stats().splinters == 0,
		"authored debris leaves the generic splinter pool unallocated")
	effects.reset()
	effects.free()
	wreck.free()
	plane.free()
	var jet := Builder.build("sebart-avanti-s-a200-p100rx")
	var jet_root := jet.get("root") as Node3D
	_expect(jet_root != null, "another imported aircraft builds")
	if jet_root != null:
		var jet_meshes := jet_root.find_children("*", "MeshInstance3D", true, false)
		_expect(jet_meshes.any(func(n: Node) -> bool: return n.is_in_group(Detail.GROUP)),
			"other imported airframes use the shared detail choice")
		_expect(not jet_meshes.any(func(n: Node) -> bool: return n.has_meta(Detail.INTERIOR)),
			"Extra-specific interior rules only apply to its reviewed assemblies")
		jet_root.free()
	_flush_shadows()
	print("AIRCRAFT_DETAIL %d checks, %d failed; %d enclosed meshes" % [checks, failures, enclosed_count])
	quit(1 if failures else 0)


# The P-51's fittings leave the shadow passes in flight only, and nothing that shapes the silhouette goes with them.
func _flush_shadows() -> void:
	const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for id: String in Detail.FLUSH:
		var model := Builder.build(id)
		var plane: Node3D = model.root
		var parts := {}
		for mi: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false): parts[String(mi.name)] = mi
		_expect(parts.values().all(func(mi: MeshInstance3D) -> bool: return mi.cast_shadow != OFF), id + " keeps every shadow in Home")
		for pattern: String in Detail.FLUSH[id]:
			_expect(parts.keys().any(func(part: String) -> bool: return part.match(pattern)), "%s has a part named %s" % [id, pattern])
		Builder.prepare_flight_view(model)
		var quiet := parts.values().filter(func(mi: MeshInstance3D) -> bool: return mi.cast_shadow == OFF)
		_expect(quiet.size() > 40, "%s drops the shadow of its flush parts in flight: %d" % [id, quiet.size()])
		for part: String in ["fuselage", "cowl_band", "anti_glare", "spinner", "wing_left_root", "wing_right_tip", "stab",
				"aileron_left", "canopy_frame", "pilot_torso", "pilot_helmet", "scoop"]:
			_expect(parts.has(part) and parts[part].cast_shadow != OFF, "%s still casts its %s" % [id, part])
		_expect(parts.has("cowl_screws") and parts.cowl_screws.cast_shadow == OFF, id + " skips flush cowl screws")
		_expect(quiet.all(func(mi: MeshInstance3D) -> bool: return mi.visible), id + " still draws them")
		plane.free()
