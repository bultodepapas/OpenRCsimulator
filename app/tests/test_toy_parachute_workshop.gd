## Exercise the real Workshop, preview and launch signal without starting a flight.
extends SceneTree

const Workshop := preload("res://ui/workshop.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")

var _failures := 0
var _trials: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", label)
	else:
		print("ok   ", label)


func _pod(editor: Workshop) -> Node3D:
	var model: Node3D = editor._preview._airplane_root
	return model.get_node_or_null("ToyPod") as Node3D if is_instance_valid(model) else null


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
		and sizes.selected == 1 and panel.trial_config() == {"count": 2, "batch": false})
	_choose(sizes, 2)
	var colors := primary.get_picker().get_presets()
	_check("opaque picker offers the standard fabrics", not primary.edit_alpha and not alternate.edit_alpha
		and colors.has(Color(Loadout.COLORS[0])) and colors.has(Color(Loadout.CREAM)))
	primary.color = Color("095f70")
	primary.popup_closed.emit()
	alternate.color = Color("f8ac23")
	alternate.popup_closed.emit()
	_choose(lights, 1)
	var expected := Loadout.default_slots(2)
	expected[1] = {"size": "large", "primary": "095f70", "secondary": "f8ac23"}
	var custom := {"count": 2, "batch": false, "lights": "on", "slots": expected}
	_check("independent colors and size, shared lights", panel.trial_config() == custom and Loadout.valid(custom))
	hatch.button_pressed = true
	canopy.button_pressed = true
	var cloth := stage.get_node_or_null("ToyCanopyPreview/Toy0/Canopy") as MeshInstance3D
	var material := cloth.material_override as ShaderMaterial if cloth != null else null
	_check("sample closes the hatch and wears the chosen fabrics", not hatch.button_pressed and material != null
		and material.get_shader_parameter(&"primary") == Color("095f70")
		and material.get_shader_parameter(&"secondary") == Color("f8ac23")
		and stage.has_node("ToyCanopyPreview/Toy0/Lens"))
	var preview := editor._preview
	var previous_time := preview._playhead_tick
	preview.reset_playback()
	_check("canopy preview starts packed and hides the airplane", not preview._rig.visible \
		and not preview._preview_ground.visible and not preview._playing and cloth.get_blend_shape_value(1) == 0.0)
	preview.toggle_playback()
	preview._process(0.1)
	preview._process(0.1)
	var partial := cloth.get_blend_shape_value(1)
	preview.toggle_playback()
	preview._process(0.1)
	_check("pause holds the partially inflated fabric", partial > 0.0 and partial < 1.0 \
		and cloth.get_blend_shape_value(1) == partial)
	preview.toggle_playback()
	for step in 7:
		preview._process(0.1)
	_check("canopy fills then idles without advancing smoke", not preview._playing and not preview.is_processing() \
		and cloth.get_blend_shape_value(1) == 1.0 and preview._playhead_tick == previous_time)
	_choose(lights, 0)
	var lens: StandardMaterial3D = stage.get_node("ToyCanopyPreview/Toy0/Lens").material_override
	_check("automatic lamps start dark in daylight", not lens.emission_enabled)
	preview.set_preview_night(true)
	_check("night shows the selected lantern at the current pose", lens.emission_enabled \
		and cloth.get_blend_shape_value(1) == 1.0 and material.get_shader_parameter(&"lantern") > 0.0)
	preview.set_preview_night(false)
	preview.set_aircraft("jensen-das-ugly-stik-60", 1.25)
	_check("compatible scale changes preserve the full-size sample", canopy.button_pressed \
		and stage.get_node_or_null("ToyCanopyPreview/Toy0/Canopy") == cloth and cloth.global_basis.is_equal_approx(Basis.IDENTITY) \
		and cloth.get_blend_shape_value(1) == 1.0 and not preview._playing)
	preview.set_aircraft("jensen-das-ugly-stik-60")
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
		and stage.has_node("ToyCanopyPreview/Toy0/Canopy") and not stage.has_node("ToyCanopyPreview/Toy0/Lens"))
	_choose(count, 0)
	_check("shrinking selects a remaining pack without exporting hidden edits", first.button_pressed
		and not second.visible and sizes.selected == 0 and not solid.button_pressed
		and panel.trial_config() == {"count": 1, "batch": false, "lights": "off"})
	_choose(count, 1)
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
	_check("custom fabrics stay outside build history", editor._draft_payload() == draft and not editor.has_unsaved_changes())
	fly.pressed.emit()
	editor.set_note("")
	_choose(sizes, 0)
	reset.pressed.emit()
	_choose(lights, 0)
	_check("restoring defaults leaves the launched load intact", panel.trial_config() == {"count": 2, "batch": false}
		and _trials.size() == 4 and _trials[3].get("toy_parachutes") == custom)
	_choose(count, 0)


func _run() -> void:
	TranslationServer.set_locale("en")
	root.size = Vector2i(1920, 1080)
	var ui := UiDriver.new(self)
	var editor := Workshop.new()
	editor.variants_root = "user://test_toy_parachute_workshop_%d" % Time.get_ticks_usec()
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
		and not batch.button_pressed and pod != null and pod.has_node("Pack2/Roll") and not pod.has_node("Pack3"))
	_check("preview never spawns a drop", editor.find_child("ToyDrops", true, false) == null)
	var leaf := pod.get_node_or_null("Right/Leaf0") as Node3D if pod != null else null
	var closed_x := leaf.position.x if leaf != null else INF
	var original_camera := editor._preview._camera.transform
	hatch.button_pressed = true
	pod = _pod(editor)
	leaf = pod.get_node_or_null("Right/Leaf0") as Node3D if pod != null else null
	_check("hatch opens in the isolated preview", leaf != null and leaf.position.x > closed_x)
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
	_check("all four load choices are available", count.item_count == 4)
	for number in range(1, 5):
		count.select(number - 1)
		count.item_selected.emit(number - 1)
		pod = _pod(editor)
		_check("preview shows %d packed" % number, pod != null and pod.has_node("Pack%d" % (number - 1))
			and not pod.has_node("Pack%d" % number) and batch.disabled == (number == 1))
	batch.button_pressed = true
	_check("trial choices do not alter the saved draft", editor._draft_payload() == draft and not editor.has_unsaved_changes())
	fly.pressed.emit()
	_check("trial gets only the load and release mode", _trials.size() == 2
		and _trials[1].get("toy_parachutes") == {"count": 4, "batch": true})
	root.remove_child(editor)
	root.add_child(editor)
	await ui.settle()
	_check("return from a trial keeps the current load", enabled.button_pressed and batch.button_pressed
		and count.get_selected_id() == 4 and _pod(editor) != null)
	count.select(0)
	count.item_selected.emit(0)
	fly.pressed.emit()
	_check("one toy cancels batch without changing the last launch", _trials.size() == 3
		and _trials[2].get("toy_parachutes") == {"count": 1, "batch": false}
		and _trials[1].get("toy_parachutes") == {"count": 4, "batch": true})
	editor.set_note("")
	await _edit_load(editor, ui, count, hatch, fly)
	editor.set_recipe({"scale": 1.5})
	_check("compatible scale edits retain the pod", _pod(editor) != null and count.get_selected_id() == 1)
	editor.set_recipe({"scale": 0.5})
	_check("undersized aircraft lose the bay and load", _pod(editor) == null and enabled.disabled
		and editor._parachutes.trial_config().is_empty())
	editor._undo()
	_check("returning to a compatible size requires a fresh opt-in", enabled.is_visible_in_tree()
		and not enabled.button_pressed and _pod(editor) == null)
	enabled.button_pressed = true
	enabled.button_pressed = false
	_check("switching off removes preview geometry", _pod(editor) == null and not count.is_visible_in_tree())
	enabled.button_pressed = true
	editor.set_aircraft("f4u-corsair-250", true)
	_check("a new supported build starts unequipped", enabled.is_visible_in_tree() and not enabled.button_pressed
		and count.get_selected_id() == 3 and not hatch.button_pressed and _pod(editor) == null)
	enabled.button_pressed = true
	_check("the Corsair gets its own bay", _pod(editor) != null)
	editor.set_aircraft(AirshipCatalog.STOCK_ID, true)
	_check("unsupported aircraft cannot inherit the pod", enabled.disabled and not enabled.is_visible_in_tree()
		and not count.is_visible_in_tree() and _pod(editor) == null and editor._parachutes.trial_config().is_empty())
	editor.free()
	await ui.settle()
	print("Toy parachute Workshop: %d failures" % _failures)
	quit(1 if _failures else 0)
