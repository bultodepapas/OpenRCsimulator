extends SceneTree
## AS-VF-OPT-02: the batched far view never changes the aircraft's own nodes, follows
## every moving part, yields to close views and retires when its sources change.

const Builder := preload("res://render/airplane.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Shell := preload("res://render/aircraft_flight_shell.gd")
const Importer := preload("res://aircraft/imported_model.gd")
const Linkage := preload("res://aircraft/extra_300_electric_linkage.gd")
const WreckType := preload("res://render/crash/wreck.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")
var failures := 0
var checks := 0
var camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _snapshot(plane: Node3D) -> Array:
	var result := []
	for mi: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false):
		var materials := []
		for surface in mi.mesh.get_surface_count(): materials.append(mi.get_active_material(surface))
		result.append([plane.get_path_to(mi), mi.visible, mi.layers, mi.cast_shadow, mi.lod_bias,
			mi.visibility_range_end, mi.transform, mi.mesh, materials])
	return result


## Put the camera where one LOD pixel spans `error` mesh metres at the aircraft.
func _view(shell: Node, error: float) -> void:
	var low := 0.06
	var high := 4000.0
	for i in 60:
		var distance := (low + high) * 0.5
		camera.position = Vector3(0.0, 0.0, distance)
		if shell.view_error(camera, root) < error: low = distance
		else: high = distance
	camera.position = Vector3(0.0, 0.0, high)


func _frames(count: int) -> void:
	for i in count: await process_frame


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	Detail.apply(self, {"aircraft_detail": "balanced"})
	var model := Builder.build("extra-300-electric")
	if model.is_empty():
		push_error("Extra aircraft could not be built")
		quit(1)
		return
	var plane: Node3D = model.root
	var shell := Shell.of(plane)
	_expect(shell != null and shell.stats.is_empty() and not shell.is_processing(), "the Extra binds an unbuilt flight shell")
	if shell == null or not Shell.prepare(plane):
		push_error("The Extra's flight shell could not be prepared")
		quit(1)
		return
	var stats: Dictionary = shell.stats
	_expect(stats.covered_meshes > 200 and stats.shell_surfaces < stats.sources / 2 and stats.flat_surfaces < stats.shell_surfaces,
		"batches replace most separate draws: " + str(stats))
	_expect(stats.triangles > 0 and stats.shadow_triangles > 0 and stats.shadow_triangles <= stats.triangles,
		"one casting silhouette comes from the batched casters")
	var before := _snapshot(plane)
	var mesh_count := before.size()
	var covered := {}
	var rest := {}
	for batch: Dictionary in shell._batches:
		for mi: MeshInstance3D in batch.members:
			covered[mi] = batch.carrier
			rest[mi] = Shell._relative(batch.carrier, mi)
	var propeller: Node3D = model.propeller
	var free_parts := true
	for mi: MeshInstance3D in covered:
		free_parts = free_parts and not propeller.is_ancestor_of(mi) and mi.mesh.get_blend_shape_count() == 0
		for surface in mi.mesh.get_surface_count():
			var material := mi.get_active_material(surface) as BaseMaterial3D
			free_parts = free_parts and material != null and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	_expect(free_parts, "rotor, morphing covering and glass keep their own meshes")
	_expect(not covered.has(plane.find_child("Film_Ala_L", true, false)) and covered.has(plane.find_child("Film_Fuselaje", true, false)),
		"the fuselage covering is batched; the morphing wing covering is not")

	# Every node the presentation moves must carry its own batch.
	Importer.apply_surfaces(model, {aileron_left = 30.0, aileron_right = -30.0, elevator = 35.0, rudder = -35.0})
	Linkage.apply(model)
	Builder.apply_gear(model, {left = 1.1, right = -0.7, tail = 2.3}, 0.3)
	propeller.rotate_z(1.0)
	var rigid := true
	for mi: MeshInstance3D in covered:
		rigid = rigid and Shell._relative(covered[mi], mi) == rest[mi]
	_expect(rigid, "no batched mesh moves against its carrier under full controls, gear and rotor")
	Importer.apply_surfaces(model, {})
	Linkage.apply(model)
	Builder.apply_gear(model, {}, 0.0)
	propeller.rotate_z(-1.0)

	root.add_child(plane)
	var view := SubViewport.new()
	root.add_child(view)
	view.size_2d_override = Vector2i(1920, 1080)
	view.size_2d_override_stretch = true
	var ortho := Camera3D.new()
	view.add_child(ortho)
	ortho.set_orthogonal(2.0, 0.1, 100.0)
	var model_scale := plane.global_basis.get_scale().x
	for height: int in [1080, 1440, 2160]:
		view.size = Vector2i(height * 16 / 9, height)
		for render_scale: float in [1.0, 0.75]:
			view.scaling_3d_scale = render_scale
			var expected := 2.0 * view.mesh_lod_threshold / (height * render_scale * model_scale)
			_expect(is_equal_approx(shell.view_error(ortho, view), expected), "orthographic LOD follows render pixels at %d × %s" % [height, render_scale])
	view.free()
	_view(shell, Shell.BASE_ERROR_M * 0.4)
	await _frames(2)
	_expect(not shell.active, "a close view draws the separate meshes")
	_view(shell, Shell.BASE_ERROR_M * 1.05)
	await _frames(2)
	_expect(shell.active and not shell.flat, "the shell takes over once the view tolerates its imported LOD")
	_view(shell, Shell.BASE_ERROR_M * 0.9)
	await _frames(2)
	_expect(shell.active, "a small retreat does not flicker back")
	_view(shell, Shell.BASE_ERROR_M * 0.7)
	await _frames(2)
	_expect(not shell.active, "a nearer view returns to the separate meshes")
	for level: String in ["low", "balanced", "full"]:
		Detail.apply(self, {"aircraft_detail": level})
		var factor := Detail.lod_factor()
		_view(shell, Shell.BASE_ERROR_M * factor * 0.7)
		await _frames(2)
		_expect(not shell.active, level + " keeps its finer separate LODs up close")
		_view(shell, Shell.BASE_ERROR_M * factor * 1.05)
		await _frames(2)
		_expect(shell.active, level + " switches where its own LOD bias allows the batched LOD")
		_view(shell, 0.05)
		await _frames(2)
		_expect(shell.active and shell.flat == (level != "full"), level + " far view uses its material form")
		if Shell.FLAT_ERROR_M.has(level):
			_view(shell, maxf(Shell.BASE_ERROR_M * factor * 1.05, float(Shell.FLAT_ERROR_M[level]) * 0.7))
			await _frames(2)
			_expect(shell.active and not shell.flat, level + " mid view keeps every material")
	Detail.apply(self, {"aircraft_detail": "balanced"})
	await _frames(2)
	_expect(_snapshot(plane) == before and plane.find_children("*", "MeshInstance3D", true, false).size() == mesh_count,
		"switching never changes a node's visibility, layers, shadows, materials or the mesh list")
	var rib := plane.find_child("W1_L", true, false) as MeshInstance3D
	var interior_batches := 0
	for batch: Dictionary in shell._batches:
		if batch.interior:
			interior_batches += 1
			_expect(batch.range_end == rib.visibility_range_end, "enclosed batches follow the tier's interior distance")
	_expect(interior_batches > 0, "enclosed structure is batched apart from the exterior")

	# A second viewport's camera (the magnifier inset) may frame the aircraft far larger.
	var inset := SubViewport.new()
	inset.size = Vector2i(256, 256)
	root.add_child(inset)
	var close := Camera3D.new()
	close.cull_mask = Magnifier.LAYER
	close.add_to_group(Shell.VIEWER_GROUP)
	inset.add_child(close)
	close.make_current()
	close.position = Vector3(0.0, 0.0, 1.2)
	await _frames(2)
	_expect(shell.active, "an inset that does not draw the aircraft's layers is ignored")
	Magnifier.tag(plane)
	await _frames(2)
	_expect(not shell.active, "a close inset view gets the separate meshes in every view")
	close.position = Vector3(0.0, 0.0, 400.0)
	await _frames(2)
	var batch_layers := true
	for batch: Dictionary in shell._batches:
		batch_layers = batch_layers and (batch.members[0] as MeshInstance3D).layers & Magnifier.LAYER != 0
	_expect(shell.active and shell._applied_layers & Magnifier.LAYER != 0 and batch_layers,
		"a distant inset view draws the same batches on the inset layer")
	Magnifier.untag(plane)
	await _frames(2)
	_expect(_snapshot(plane) == before, "inset tagging round-trips with the shell active")
	inset.free()

	# Wreck preparation duplicates the aircraft; the copy must be the plain model.
	var wreck := WreckType.new()
	root.add_child(wreck)
	_expect(wreck.prepare(plane), "wreck prepared while the shell is active")
	await _frames(2)
	_expect(Shell.of(wreck._twin) == null, "the wreck copy carries no shell")
	_expect(wreck._twin.find_children("*", "MeshInstance3D", true, false).size() == mesh_count, "the wreck copy keeps every mesh")
	var visible_copies := true
	for copy: MeshInstance3D in wreck._twin.find_children("*", "MeshInstance3D", true, false):
		visible_copies = visible_copies and copy.visible
	_expect(visible_copies and shell.active, "preparation neither hides copied parts nor disturbs the live shell")
	wreck.free()

	plane.visible = false
	_expect(not shell.active and shell._valid, "a hidden aircraft stops its batches at once and keeps its shell")
	await _frames(2)
	_expect(not shell.active, "a hidden aircraft stays unbatched")
	plane.visible = true
	await _frames(2)
	_expect(shell.active, "showing the aircraft resumes the shell")
	root.remove_child(plane)
	_expect(not shell.active, "leaving the tree returns to the separate meshes")
	root.add_child(plane)
	await _frames(2)
	_expect(shell.active and shell._valid, "re-entering the tree resumes the shell")

	shell.forced = "separate"
	await _frames(2)
	_expect(not shell.active, "the comparison switch can hold the separate meshes")
	shell.forced = ""

	# Load-time repainting is rebatched by refresh(); in flight it retires the shell.
	var skin := plane.find_child("Film_Fuselaje", true, false) as MeshInstance3D
	var repaint := skin.get_active_material(0).duplicate() as Material
	skin.set_surface_override_material(0, repaint)
	_expect(Shell.prepare(plane), "prepare accepts replaced materials")
	await _frames(2)
	_expect(shell._valid and shell.active and shell._materials_current(), "prepare rebatches replaced materials")
	_view(shell, Shell.BASE_ERROR_M * 0.4)
	await _frames(2)
	skin.set_surface_override_material(0, null)
	_view(shell, 0.05)
	await _frames(2)
	_expect(not shell._valid and not shell.active, "an unannounced material change retires the shell")
	_expect(_snapshot(plane) == before, "retiring leaves the aircraft's nodes as built")
	plane.free()

	# A part hidden by other code (damage, inspection) must not keep drawing from a batch.
	var second := Builder.build("extra-300-electric")
	var second_plane: Node3D = second.root
	var second_shell := Shell.of(second_plane)
	root.add_child(second_plane)
	await _frames(2)
	_expect(not second_shell.active and second_shell._batches.is_empty(), "an unprepared aircraft stays on its separate meshes")
	_expect((second_plane.find_child("W1_L", true, false) as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"an unprepared aircraft keeps its enclosed shadows")
	Builder.prepare_flight_view(second)
	_expect(second.get("folds", {}).is_empty() and second.get("mechanisms", {}).is_empty() and second.get("gear_retraction", {}).is_empty(),
		"the batched rig has no fold, mechanism or retract nodes outside its carrier list")
	await _frames(2)
	_expect(second_shell.active, "a second aircraft owns an independent shell")
	(second_plane.find_child("Film_Fuselaje", true, false) as MeshInstance3D).visible = false
	await _frames(2)
	_expect(not second_shell._valid and not second_shell.active, "hiding a batched part retires the shell")
	_expect(not Shell.prepare(second_plane) and second_shell._batches.is_empty(), "a retired shell stays retired")
	second_plane.free()

	# A fresh activation validates everything. A repaint on the next call
	# must retire at its slice, including the last mesh on call 120.
	for fraction: float in [0.0, 0.5, 1.0]:
		var rig := Builder.build("extra-300-electric")
		var aircraft: Node3D = rig.root
		root.add_child(aircraft)
		Builder.prepare_flight_view(rig)
		var live := Shell.of(aircraft)
		live.forced = "flat"
		live._process(0.0)
		var count: int = live._covered.size()
		var index := int((count - 1) * fraction)
		var source: MeshInstance3D = live._covered[index]
		source.set_surface_override_material(0, StandardMaterial3D.new())
		var due := ceili(float((index + 1) * Shell.MATERIAL_CHECK_FRAMES) / count)
		for frame in due - 1:
			live._process(0.0)
		_expect(live.active, "later slices wait for their turn at mesh %d" % index)
		live._process(0.0)
		_expect(not live._valid and not live.active, "rolling validation retires repaint at mesh %d" % index)
		aircraft.free()

	var jet := Builder.build("sebart-avanti-s-a200-p100rx")
	var jet_root := jet.get("root") as Node3D
	_expect(jet_root != null and Shell.of(jet_root) == null, "only the reviewed Extra rig is batched")
	if jet_root != null: jet_root.free()
	camera.free()
	print("AIRCRAFT_FLIGHT_SHELL %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
