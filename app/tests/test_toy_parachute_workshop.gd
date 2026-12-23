## TPD-14c. The Workshop's toy parachutes: the panel, the preview, and the load that follows undo, copies, deletion,
## recovery and trials without entering a saved build.
extends SceneTree

const Workshop := preload("res://ui/workshop.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Store := preload("res://app_state/toy_load_store.gd")
const Variants := preload("res://workshop/store.gd")
const Choices := preload("res://ui/toy_load_choices.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")

var _checks := 0
var _failures := 0
var _folder := "user://test_toy_parachute_workshop_%d" % Time.get_ticks_usec()
var _trials: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _bright(count: int, batch := false) -> Dictionary:
	return Choices.with_option(Choices.with_count(Choices.default_load(), count), "batch", batch)


func _pod(editor: Workshop) -> Node3D:
	var model: Node3D = editor._preview._airplane_root
	return model.get_node_or_null("ToyPod") as Node3D if is_instance_valid(model) else null


func _packed(editor: Workshop) -> int:
	var pod := _pod(editor)
	var loaded: Vector4 = pod.get_node("Rolls").material_override.get_shader_parameter(&"loaded") if pod != null else Vector4()
	return int(loaded.x + loaded.y + loaded.z + loaded.w)


func _door(editor: Workshop) -> float:
	var pod := _pod(editor)
	var value: Variant = pod.get_node("Shell").material_override.get_shader_parameter(&"door") if pod != null else null
	return value if value is float else 0.0


func _choose(menu: OptionButton, index: int) -> void:
	menu.select(index)
	menu.item_selected.emit(index)


func _edit_load(editor: Workshop, ui: UiDriver, count: OptionButton, hatch: CheckButton, fly: Button) -> void:
	var panel := editor._parachutes
	var first := panel.find_child("ToyParachuteSlot1", true, false) as Button
	var second := panel.find_child("ToyParachuteSlot2", true, false) as Button
	var sizes := panel.find_child("ToyParachuteSize", true, false) as OptionButton
	var primary := panel.find_child("ToyParachutePrimary", true, false) as ColorPickerButton
	var alternate := panel.find_child("ToyParachuteSecondary", true, false) as ColorPickerButton
	var solid := panel.find_child("ToyParachuteSolid", true, false) as CheckButton
	var lights := panel.find_child("ToyParachuteLights", true, false) as OptionButton
	var canopy := panel.find_child("ToyParachuteCanopy", true, false) as CheckButton
	var reset := panel.find_child("ToyParachuteReset", true, false) as Button
	var stage := editor._preview._stage
	var draft := editor._draft_payload()
	_choose(count, 1)
	second.grab_focus()
	await ui.tap(KEY_SPACE)
	_check("keyboard selects a pack without changing its recipe", second.button_pressed and not first.button_pressed
		and sizes.selected == Choices.SIZES.find("medium") and panel.trial_config() == _bright(2))
	_choose(sizes, Choices.SIZES.find("large"))
	var colors := primary.get_picker().get_presets()
	_check("opaque picker offers the standard fabrics", not primary.edit_alpha and not alternate.edit_alpha
		and colors.has(Color(Loadout.COLORS[0])) and colors.has(Color(Loadout.CREAM)))
	primary.color = Color("095f70")
	primary.popup_closed.emit()
	alternate.color = Color("f8ac23")
	alternate.popup_closed.emit()
	_choose(lights, 1)
	var expected: Array = _bright(2).slots
	expected[1] = {"size": "large", "primary": "095f70", "secondary": "f8ac23"}
	var custom := {"count": 2, "batch": false, "lights": "on", "slots": expected}
	_check("independent colors and size, shared lights", panel.trial_config() == custom and Loadout.valid(custom))
	var beacon := panel.find_child("ToyParachuteBeacon", true, false) as OptionButton
	var blink := panel.find_child("ToyParachuteBlink", true, false) as OptionButton
	_choose(beacon, 2)
	_choose(blink, 1)
	_check("beacon and blinking are chosen for all toys", panel.trial_config() == custom.merged({"beacon": "red", "blink": "fast"}))
	_choose(beacon, beacon.item_count - 1)
	_check("no blinking without a beacon", blink.disabled and panel.trial_config().beacon == "off")
	_choose(beacon, 0)
	_choose(blink, 0)
	hatch.button_pressed = true
	canopy.button_pressed = true
	var cloth := stage.get_node_or_null("ToyCanopyPreview/Toy0/Canopy") as MeshInstance3D
	var material := cloth.material_override as ShaderMaterial if cloth != null else null
	_check("sample closes the hatch and wears the chosen fabrics", not hatch.button_pressed and material != null
		and material.get_shader_parameter(&"primary") == Color("095f70")
		and material.get_shader_parameter(&"secondary") == Color("f8ac23"))
	var preview := editor._preview
	var previous_time := preview._playhead_tick
	preview.reset_playback()
	_check("canopy preview starts packed and hides the airplane", not preview._rig.visible \
		and not preview._preview_ground.visible and not preview._playing)
	var folded: Vector3 = material.get_shader_parameter(&"cloth_rows")
	preview.toggle_playback()
	preview._process(0.1)
	preview._process(0.1)
	var partial: Vector3 = material.get_shader_parameter(&"cloth_rows")
	preview.toggle_playback()
	preview._process(0.1)
	_check("pause holds the partially inflated fabric", partial != folded \
		and material.get_shader_parameter(&"cloth_rows") == partial)
	preview.toggle_playback()
	for step in 7:
		preview._process(0.1)
	_check("canopy fills then idles without advancing smoke", not preview._playing and not preview.is_processing() \
		and material.get_shader_parameter(&"cloth_rows") != partial and preview._playhead_tick == previous_time)
	var filled: Vector3 = material.get_shader_parameter(&"cloth_rows")
	_choose(lights, 0)
	_check("automatic lamps start dark in daylight", material.get_shader_parameter(&"lamp_light") == Vector3.ZERO)
	preview.set_preview_night(true)
	_check("night shows the selected lantern at the current pose", material.get_shader_parameter(&"lamp_light") != Vector3.ZERO \
		and material.get_shader_parameter(&"cloth_rows") == filled)
	preview.set_preview_night(false)
	preview.set_aircraft("jensen-das-ugly-stik-60", 1.25)
	_check("compatible scale changes preserve the full-size sample", canopy.button_pressed \
		and stage.get_node_or_null("ToyCanopyPreview/Toy0/Canopy") == cloth and cloth.global_basis.is_equal_approx(Basis.IDENTITY) \
		and material.get_shader_parameter(&"cloth_rows") == filled and not preview._playing)
	preview.set_aircraft("jensen-das-ugly-stik-60")
	var old_model: Node3D = preview._airplane_root
	preview._skin_signature = "another quality"
	preview.refresh_skin_quality()
	_check("a skin-quality rebuild hangs the pod on the new model and keeps the sample", preview._airplane_root != old_model \
		and _pod(editor) != null and _packed(editor) == 2 and canopy.button_pressed and stage.has_node("ToyCanopyPreview"))
	preview.set_view_mode("compare")
	preview.set_comparison_original(true)
	_check("original comparison closes the preview and shows only the aircraft", not canopy.button_pressed \
		and preview._rig.visible and not stage.has_node("ToyCanopyPreview") and _pod(editor) == null)
	preview.set_comparison_original(false)
	preview.set_view_mode("inspect")
	canopy.button_pressed = true
	_choose(lights, 2)
	solid.button_pressed = true
	var plain := panel.trial_config()
	_check("solid uses the primary on all panels and lights can be omitted", plain.get("lights") == "off"
		and plain.has("slots") and plain.slots[1].secondary == "095f70" and not alternate.is_visible_in_tree()
		and stage.get_node("ToyCanopyPreview/Toy0/Canopy").material_override.get_shader_parameter(&"lamps") == Vector3.ZERO)
	_choose(count, 0)
	_check("shrinking selects a remaining pack without exporting hidden edits", first.button_pressed
		and not second.visible and sizes.selected == Choices.SIZES.find("medium") and not solid.button_pressed
		and panel.trial_config() == Choices.with_option(_bright(1), "lights", "off"))
	_choose(count, 1)
	second.button_pressed = true
	second.pressed.emit()
	_check("reselecting the hidden pack restores its choices", panel.trial_config() == plain and solid.button_pressed)
	solid.button_pressed = false
	_choose(lights, 1)
	_check("alternating retains the earlier second color", panel.trial_config() == custom)
	hatch.button_pressed = true
	_check("hatch closes the sample", not canopy.button_pressed and not stage.has_node("ToyCanopyPreview"))
	canopy.button_pressed = true
	panel.close_preview()
	_check("closing the preview removes the isolated sample", not canopy.button_pressed
		and not stage.has_node("ToyCanopyPreview") and not hatch.button_pressed)
	_check("custom fabrics stay outside the build", editor._draft_payload() == draft and not editor.has_unsaved_changes())
	fly.pressed.emit()
	editor.set_note("")
	_choose(sizes, Choices.SIZES.find("small"))
	reset.pressed.emit()
	_choose(lights, 0)
	_check("restoring defaults leaves the launched load intact", panel.trial_config() == _bright(2)
		and _trials.size() == 4 and _trials[3].get("toy_parachutes") == custom)
	_choose(count, 0)


func _run() -> void:
	TranslationServer.set_locale("en")
	root.size = Vector2i(1920, 1080)
	var ui := UiDriver.new(self)
	var editor := Workshop.new()
	editor.variants_root = _folder + "/library"
	editor.trial_requested.connect(func(payload: Dictionary) -> void: _trials.append(payload))
	root.add_child(editor)
	await ui.settle()
	var enabled := editor.find_child("ToyParachutesEnabled", true, false) as CheckButton
	var count := editor.find_child("ToyParachuteCount", true, false) as OptionButton
	var batch := editor.find_child("ToyParachuteBatch", true, false) as CheckButton
	var hatch := editor.find_child("ToyParachuteHatch", true, false) as CheckButton
	var fly := editor.find_child("TestFly", true, false) as Button
	_check("default build has no bay", enabled.is_visible_in_tree() and not enabled.button_pressed
		and not count.is_visible_in_tree() and _pod(editor) == null)
	fly.pressed.emit()
	_check("ordinary trial payload stays unchanged", _trials.size() == 1 and not _trials[0].has("toy_parachutes"))
	editor.set_note("")
	var draft := editor._draft_payload()
	enabled.grab_focus()
	await ui.tap(KEY_SPACE)
	var pod := _pod(editor)
	_check("keyboard installs three packs", count.is_visible_in_tree() and count.get_selected_id() == 3
		and not batch.button_pressed and _packed(editor) == 3)
	_check("preview never spawns a drop", editor.find_child("ToyDrops", true, false) == null)
	var original_camera := editor._preview._camera.transform
	hatch.button_pressed = true
	pod = _pod(editor)
	_check("hatch opens in the isolated preview", _door(editor) == 1.0)
	_check("open bay is framed from below without a ground plane", pod != null
		and editor._preview._camera.position.y < pod.global_position.y and not editor._preview._preview_ground.visible
		and editor._preview._camera.is_position_in_frustum(pod.global_position))
	hatch.button_pressed = false
	_check("closing the bay restores the inspection camera", editor._preview._camera.transform.is_equal_approx(original_camera)
		and editor._preview._preview_ground.visible)
	editor._preview.set_view_mode("compare")
	editor._preview.set_comparison_original(true)
	_check("original comparison member stays clean", _pod(editor) == null)
	editor._preview.set_comparison_original(false)
	_check("draft comparison restores the pod", _pod(editor) != null)
	editor._preview.set_view_mode("inspect")
	_check("every load choice is available", count.item_count == 12)
	for number in [12, 5, 1, 2, 3, 4]:
		count.select(number - 1)
		count.item_selected.emit(number - 1)
		_check("preview shows %d packed" % number, _packed(editor) == mini(number, 4) and batch.disabled == (number == 1))
	batch.button_pressed = true
	_check("trial choices do not alter the saved draft", editor._draft_payload() == draft and not editor.has_unsaved_changes())
	fly.pressed.emit()
	_check("trial gets only the load and release mode", _trials.size() == 2
		and _trials[1].get("toy_parachutes") == _bright(4, true))
	root.remove_child(editor)
	root.add_child(editor)
	await ui.settle()
	_check("return from a trial keeps the current load", enabled.button_pressed and batch.button_pressed
		and count.get_selected_id() == 4 and _pod(editor) != null)
	count.select(0)
	count.item_selected.emit(0)
	fly.pressed.emit()
	_check("one toy cancels batch without changing the last launch", _trials.size() == 3
		and _trials[2].get("toy_parachutes") == _bright(1)
		and _trials[1].get("toy_parachutes") == _bright(4, true))
	editor.set_note("")
	await _edit_load(editor, ui, count, hatch, fly)
	editor.set_recipe({"scale": 1.5})
	_check("compatible scale edits retain the pod", _pod(editor) != null and count.get_selected_id() == 1)
	editor.set_recipe({"scale": 0.5})
	_check("an undersized aircraft flies without the bay", _pod(editor) == null and enabled.disabled
		and editor._parachutes.trial_config().is_empty())
	editor._undo()
	_check("a compatible size carries the kept load again", enabled.is_visible_in_tree()
		and enabled.button_pressed and count.get_selected_id() == 1 and _pod(editor) != null)
	enabled.button_pressed = false
	_check("switching off removes preview geometry", _pod(editor) == null and not count.is_visible_in_tree()
		and editor.toy_loads.toys(Store.aircraft_key("jensen-das-ugly-stik-60")).is_empty())
	enabled.button_pressed = true
	editor.set_aircraft("f4u-corsair-250", true)
	_check("another airplane has its own load", enabled.is_visible_in_tree() and not enabled.button_pressed
		and count.get_selected_id() == 3 and not hatch.button_pressed and _pod(editor) == null)
	enabled.button_pressed = true
	_check("the Corsair gets its own bay", _pod(editor) != null)
	editor.set_aircraft(AirshipCatalog.STOCK_ID, true)
	_check("unsupported aircraft cannot inherit the pod", enabled.disabled and not enabled.is_visible_in_tree()
		and not count.is_visible_in_tree() and _pod(editor) == null and editor._parachutes.trial_config().is_empty())
	editor.free()
	await ui.settle()
	await _follow_build(ui)
	await _recover(ui)
	_erase(_folder)
	print("Toy parachute Workshop: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _erase(folder: String) -> void:
	for child: String in DirAccess.get_directories_at(folder):
		_erase(folder.path_join(child))
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


## Every file under a folder, by path and bytes.
func _files(folder: String) -> Dictionary:
	var result := {}
	for file: String in DirAccess.get_files_at(folder):
		result[folder.path_join(file)] = FileAccess.get_file_as_bytes(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder):
		result.merge(_files(folder.path_join(child)))
	return result


func _editor(recovery := false) -> Workshop:
	var editor := Workshop.new()
	editor.variants_root = _folder + "/library"
	editor.recovery_root = _folder + "/recovery"
	editor.recovery_enabled = recovery
	editor.toy_loads = Store.new(_folder + "/toys.json")
	root.add_child(editor)
	return editor


func _stored(key: String) -> Dictionary:
	return Store.new(_folder + "/toys.json").toys(key)


func _follow_build(ui: UiDriver) -> void:
	DirAccess.make_dir_recursive_absolute(_folder)
	var stock := Store.aircraft_key("jensen-das-ugly-stik-60")
	Store.new(_folder + "/toys.json").put(stock, _bright(2))
	var editor := _editor()
	await ui.settle()
	var panel := editor._parachutes
	var enabled := panel.find_child("ToyParachutesEnabled", true, false) as CheckButton
	var count := panel.find_child("ToyParachuteCount", true, false) as OptionButton
	_check("the panel opens with Home's load", enabled.button_pressed and panel.packed_load() == _bright(2) and not editor.has_unsaved_changes())
	_choose(count, 3)
	_check("an edit is Home's load at once", _stored(stock) == _bright(4))
	editor._undo()
	_check("undo brings the load back, also on disk", panel.packed_load() == _bright(2) and _stored(stock) == _bright(2))
	editor._redo()
	_check("redo", panel.packed_load() == _bright(4) and _stored(stock) == _bright(4))
	(panel.find_child("ToyParachuteRealism", true, false) as CheckButton).button_pressed = true
	var real := Choices.with_option(_bright(4), "realism", true)
	_check("Realism reaches the trial", panel.trial_config() == real and _stored(stock) == real)
	editor.set_variant_name("Toy carrier")
	_check("the build saves", editor._save_variant())
	var first := Store.build_key(editor._saved_variant_id)
	_check("a new build takes the load along", _stored(first) == real and _stored(stock) == real)
	var saved := _files(_folder + "/library")
	_choose(count, 0)
	enabled.button_pressed = false
	enabled.button_pressed = true
	_check("later edits belong to the build", _stored(first).count == 1 and _stored(stock) == real)
	_check("saved builds keep every byte", not saved.is_empty() and _files(_folder + "/library") == saved
		and not editor.has_unsaved_changes())
	var record := FileAccess.get_file_as_string(saved.keys()[0])
	_check("and never mention toys", not record.to_lower().contains("parachute") and not record.contains("toy"))
	var original := editor._saved_variant_id
	editor._select_variant(original)
	editor._sync_variant_actions()
	editor._confirm_delete_selected()
	editor._delete_selected_variant()
	_check("deleting a build removes its load", Variants.list_variants(editor.variants_root).is_empty() and _stored(first).is_empty())
	editor._restore_last_deleted()
	_check("restoring it brings the load back", _stored(first).get("count") == 1)
	editor.free()
	await ui.settle()


func _recover(ui: UiDriver) -> void:
	var editor := _editor(true)
	await ui.settle()
	var panel := editor._parachutes
	editor.set_recipe({"control_multiplier": 1.04})
	_choose(panel.find_child("ToyParachuteCount", true, false) as OptionButton, 1)
	var wanted: Dictionary = panel.packed_load()
	_check("the draft is saved", editor._autosave_draft())
	var draft := FileAccess.get_file_as_string(_files(_folder + "/recovery").keys()[0])
	_check("the draft file never mentions toys", not draft.is_empty() and not draft.contains("arachute"))
	editor.free()
	Store.new(_folder + "/toys.json").put(Store.aircraft_key("jensen-das-ugly-stik-60"), {})
	await ui.settle()
	editor = _editor(true)
	await ui.settle()
	_check("recovery is offered", editor._recovery_pending)
	editor._apply_recovered_draft()
	_check("the recovered draft has its load", editor._parachutes.packed_load() == wanted, editor._parachutes.packed_load())
	_check("and Home keeps its own", _stored(Store.aircraft_key("jensen-das-ugly-stik-60")).is_empty())
	_check("discarding the draft forgets its load", editor._discard_current_recovery()
		and not FileAccess.get_file_as_string(_folder + "/toys.json").contains("digest"))
	editor.free()
	await ui.settle()
