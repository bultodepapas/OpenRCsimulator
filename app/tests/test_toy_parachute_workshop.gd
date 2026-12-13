## Exercise the real Workshop, preview and launch signal without starting a flight.
extends SceneTree

const Workshop := preload("res://ui/workshop.gd")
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
