# UI-05-R2: bounded Home-only visual reuse, eviction, hidden models and ownership.
extends SceneTree
var _checks := 0
var _failures := 0
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var script: Script = load("res://ui/home_scene.gd")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--home="): script = load(arg.trim_prefix("--home="))
	var home: Node3D = script.new()
	root.add_child(home)
	await process_frame
	var stik: Node3D = home.airplane.root
	var stik_ref: WeakRef = weakref(stik)
	home.show_aircraft("gp-extra-300s-60")
	var extra: Node3D = home.airplane.root
	home.show_aircraft("sebart-avanti-s-a200-p100rx")
	var jet: Node3D = home.airplane.root
	_check("only the current aircraft is visible", not stik.visible and not extra.visible and jet.visible)
	_check("retained aircraft cannot process", stik.process_mode == Node.PROCESS_MODE_DISABLED and extra.process_mode == Node.PROCESS_MODE_DISABLED)
	_check("at most three models are retained", home._preview_models.size() == 3)
	var pose := extra.transform
	home.show_aircraft("gp-extra-300s-60")
	_check("returning to Extra reuses its root", home.airplane.root == extra)
	_check("returning preserves pose and resumes visibility", extra.transform == pose and extra.visible and extra.process_mode == Node.PROCESS_MODE_INHERIT)
	_check("the old selected model is hidden", not jet.visible)
	for repeat in range(4): home.show_aircraft("gp-extra-300s-60")
	_check("same selection reuses its model", home.airplane.root == extra)
	await process_frame
	await process_frame
	_check("only one projected shadow is attached", home._shadow.get_child_count() == 1)
	var geometry: Dictionary = home._preview_geometry["gp-extra-300s-60"]
	var projected: Node = home._shadow.get_child(0)
	_check("projection uses the retained neutral shape", projected.bounds == geometry.shape.bounds and projected.triangle_count == geometry.shape.triangles)
	var fresh: Dictionary = load("res://render/airplane.gd").build("gp-extra-300s-60")
	var fresh_shape: Dictionary = load("res://render/projected_shadow.gd").collect(fresh.root)
	_check("retained shadow vertices equal a fresh model", geometry.shape.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == fresh_shape.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	_check("retained shadow bounds equal a fresh model", geometry.shape.bounds == fresh_shape.bounds)
	fresh.root.free()
	fresh.clear()
	fresh_shape.clear()
	geometry = {} # Do not let the measurement retain a GPU mesh through renderer shutdown.
	home.show_aircraft("turbo-lumber-evolution")
	await process_frame
	await process_frame
	_check("least recently used Stik is freed", stik_ref.get_ref() == null)
	_check("recent Extra remains retained", is_instance_valid(extra) and home._preview_models.size() == 3)
	home.show_aircraft("xcell-60-research")
	_check("helicopter selection preserves its visual identity", home.airplane.visual_family == "hx-700" and home.airplane.root.visible)
	home.show_aircraft("gp-extra-300s-60")
	_check("airplane returns after helicopter without reconstruction", home.airplane.root == extra)
	var shown: Node3D = home.airplane.root
	var refs: Array[WeakRef] = []
	for model: Dictionary in home._preview_models.values():
		if model.root != shown: refs.append(weakref(model.root))
	home.free()
	await process_frame
	await process_frame
	for ref in refs: _check("Home frees the retained models it does not show", ref.get_ref() == null)
	# UI-T2: the model on show is parked, out of sight, for the next Home.
	var shelf: Node = shown.get_parent() if is_instance_valid(shown) else null
	_check("the model on show is parked on the hidden shelf", shelf != null and shelf.name == script.PREVIEW_SHELF
		and not (shelf as Node3D).visible and shelf.process_mode == Node.PROCESS_MODE_DISABLED)
	var next: Node3D = script.new("gp-extra-300s-60")
	root.add_child(next)
	await process_frame
	_check("the next Home adopts the parked model instead of rebuilding it", next.airplane.root == shown and shown.get_parent() == next)
	_check("an adopted model is retained once and no longer parked", next._preview_models.size() == 1 and script._parked.is_empty())
	next.free()
	var parked_ref: WeakRef = weakref(shown)
	script.discard_parked_preview()
	await process_frame
	_check("discarding the parked preview frees it", parked_ref.get_ref() == null)
	await _startup_cache(script)
	await _corsair_light_layouts(script)
	print("Home preview cache: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _startup_cache(script: Script) -> void:
	var home: Node3D = script.new()
	root.add_child(home)
	await process_frame
	var original: Node = home.airplane.root
	var before: int = home._preview_generation
	var deadline := Time.get_ticks_usec() + 30000000
	var prepared: bool = home._stage_detached("gp-extra-300s-60", "", deadline)
	_check("startup candidate fits a vacant slot", prepared)
	if prepared:
		var extra: Node3D = home._preview_models["gp-extra-300s-60"].root
		_check("startup leaves selection and tree intact", extra.get_parent() == null and original == home.airplane.root and before == home._preview_generation)
		home.request_aircraft("gp-extra-300s-60")
		_check("demand adopts the prepared object", home.airplane.root == extra and extra.is_visible_in_tree() and not home.preview_pending)
		_check("an existing entry cannot be staged twice", not home._stage_detached("gp-extra-300s-60", "", deadline))
		if home._stage_detached("stik-electric-6s", "", deadline):
			var unseen := weakref(home._preview_models["stik-electric-6s"].root) as WeakRef
			home.suspend_preview()
			_check("launch releases unseen candidates", unseen.get_ref() == null and home.airplane.root == extra)
	home.free()
	script.discard_parked_preview()
	await process_frame


func _corsair_light_layouts(script: Script) -> void:
	var lights := load("res://render/world/aircraft_lights.gd")
	var lighting: Dictionary = load("res://environment/time_of_day_config.gd").defaults()
	lighting.mode = "astronomical"
	lighting.local_seconds = 20 * 3600
	var field_path: String = load("res://data/field_loader.gd").DEFAULT_PATH
	var home: Node3D = script.new("f4u-corsair-250", field_path, lighting)
	root.add_child(home)
	await process_frame
	var first_kit: Node3D = home.airplane.root.get_node("NightKit")
	var port := first_kit.get_node_or_null("nav_left/nav_spill") as SpotLight3D
	var starboard := first_kit.get_node_or_null("nav_right/nav_spill") as SpotLight3D
	_check("parked stock wings project separate red and green at the Home clock",
		port != null and starboard != null and port.is_visible_in_tree() and starboard.is_visible_in_tree()
		and port.light_color.r > port.light_color.g and starboard.light_color.g > starboard.light_color.r)
	var initial_spot: WeakRef = weakref(port) if port != null else null
	var shared: Dictionary = first_kit.get_meta("geometry_layout")
	_check("cached layout contains compact measurements only", var_to_bytes(shared).size() < 16384)
	var original_key: String = script._light_layout_key(home.airplane)
	var prop: Node3D = home.airplane.propeller
	var original_pose := prop.transform
	prop.rotation.z += 0.1
	_check("different propeller pose cannot share measurements", script._light_layout_key(home.airplane) != original_key)
	prop.transform = original_pose
	prop.scale *= 1.1
	_check("different propeller scale cannot share measurements", script._light_layout_key(home.airplane) != original_key)
	prop.transform = original_pose
	var old_identity: String = home.airplane.model_manifest_sha256
	home.airplane.model_manifest_sha256 = "different-revision"
	_check("different manifest cannot share measurements", script._light_layout_key(home.airplane) != original_key)
	home.airplane.model_manifest_sha256 = old_identity
	home.airplane.root.set_meta("light_anchors", {landing = {position = Vector3(0.1, 0.2, 0.3)}})
	_check("authored landing seat invalidates the fallback layout", script._light_layout_key(home.airplane) != original_key)
	home.airplane.root.remove_meta("light_anchors")
	_check("restoring anchor policy restores layout identity", script._light_layout_key(home.airplane) == original_key)
	var original_world: Transform3D = home.airplane.root.transform
	home.airplane.root.position += Vector3(1, 2, 3)
	_check("world position does not invalidate model-local measurements", script._light_layout_key(home.airplane) == original_key)
	home.airplane.root.transform = original_world
	var previous: WeakRef = weakref(first_kit)
	for record: Dictionary in home.airplane.model_manifest.liveries:
		var start := Time.get_ticks_usec()
		home.show_aircraft("f4u-corsair-250", record.id)
		var show_us := Time.get_ticks_usec() - start
		var model_root: Node3D = home.airplane.root
		var kit: Node3D = model_root.get_node("NightKit")
		_check(record.id + " owns a distinct kit", previous.get_ref() != kit)
		_check(record.id + " releases the prior selection's navigation grants", initial_spot == null or initial_spot.get_ref() == null)
		_check(record.id + " shares compact measurements", is_same(kit.get_meta("geometry_layout"), shared))
		model_root.remove_child(kit)
		start = Time.get_ticks_usec()
		var fresh: Dictionary = lights.prepare_layout(model_root)
		var fresh_us := Time.get_ticks_usec() - start
		_check(record.id + " fresh measurements match cached values exactly", var_to_bytes(fresh) == var_to_bytes(shared))
		# Flight's ordinary attach path owns its measurements and resolves crash
		# hosts against this model, never against another retained preview.
		var independent: Node3D = lights.attach(model_root)
		_check(record.id + " default attach owns its measurements", not is_same(independent.get_meta("geometry_layout"), shared))
		var identical := kit.get_child_count() == independent.get_child_count()
		for light: Node3D in kit.get_children():
			var other := independent.get_node_or_null(NodePath(str(light.name))) as Node3D
			identical = identical and other != null
			if other == null: continue
			identical = identical and light.transform == other.transform and light.get_meta("crash_follow", NodePath()) == other.get_meta("crash_follow", NodePath())
			if light is MeshInstance3D:
				identical = identical and light.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == other.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_check(record.id + " reused kit matches fresh light geometry and crash hosts", identical)
		independent.free()
		model_root.add_child(kit)
		lights.set_mode(kit, "nav")
		_check(record.id + " mode remains local to each kit", previous.get_ref() == null or previous.get_ref().get_meta("mode") == "all")
		lights.set_mode(kit, "all")
		_check(record.id + " cache remains bounded", home._preview_models.size() <= 3 and home._preview_geometry.size() <= 3)
		print("Corsair layout %s: show %.2f ms, uncached tracing %.2f ms" % [record.id, show_us / 1000.0, fresh_us / 1000.0])
		previous = weakref(kit)
		await process_frame
	# Authored seats remain specific to the receiving model even when fallback
	# geometry measurements came from a different paint's root.
	var model_root: Node3D = home.airplane.root
	var old_kit: Node3D = model_root.get_node("NightKit")
	model_root.remove_child(old_kit)
	var seat := Vector3(0.1, 0.2, 0.3)
	model_root.set_meta("light_anchors", {landing = {position = seat}, nav_left = {position = -seat}})
	var anchored: Node3D = lights.attach(model_root, shared)
	_check("reused geometry applies the receiving model's authored seats", anchored.get_node("landing_light").position == seat and anchored.get_node("nav_left").position == -seat)
	anchored.free()
	model_root.remove_meta("light_anchors")
	model_root.add_child(old_kit)
	home.show_aircraft("f4u-corsair-250") # the default paint, as the daylight Home below requests
	var night_root: Node3D = home.airplane.root
	_check("the night Home's model wears its kit", night_root.get_node_or_null("NightKit") != null)
	_check("parked on the table it shows position lights and no landing beam", night_root.get_node("NightKit/nav_left").visible
		and not night_root.get_node("NightKit/landing_light").visible)
	home.free()
	# UI-T2: a daylight Home that adopts the parked night model shows it without a kit, keeping its measurements.
	lighting.local_seconds = 12 * 3600
	home = script.new("f4u-corsair-250", field_path, lighting)
	root.add_child(home)
	_check("daylight Home adopts the parked night model", home.airplane.root == night_root)
	_check("the adopted model wears no kit by day", home.airplane.root.get_node_or_null("NightKit") == null)
	_check("the adopted model keeps its compact light measurements", home._preview_geometry.values()[0].has("light_layout"))
	home.free()
	script.discard_parked_preview()
	# A fresh daylight Home must not pay for a layout it will not display.
	home = script.new("f4u-corsair-250", field_path, lighting)
	root.add_child(home)
	_check("daylight does not prepare a night layout", home.airplane.root.get_node_or_null("NightKit") == null and not home._preview_geometry.values()[0].has("light_layout"))
	home.free()
	script.discard_parked_preview()
	await process_frame
func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)
