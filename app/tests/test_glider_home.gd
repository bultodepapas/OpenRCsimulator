## SG-03/05/06. Enter through Home and exercise real keyboard edges and the shared departure transaction.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const Glider := preload("res://vehicles/glider/glider_scene.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const PREFS := "user://test_glider_home.cfg"

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		printerr("FAIL ", description)
		failures += 1


func _run() -> void:
	var ui := Driver.new(self)
	var app := AppRoot.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	root.add_child(app)
	await ui.settle()
	var saved: String = app.home.aircraft_id
	var original: String = app.home.start_choice
	app.home._page_buttons[1].pressed.emit()
	app.home.set_hangar_filter("airplane")
	var index: int = app.home._catalog_ids.find(Glider.Visual.ID)
	check(index >= 0 and app.home._catalog_buttons[index].visible, "trainer appears under airplanes")
	if index >= 0:
		app.home._catalog_buttons[index].pressed.emit()
		await ui.settle()
		check(app.home.selected_id() == Glider.Visual.ID and app.home.aircraft_id == saved
			and not app.home.fly_button.disabled and app.home.start_button.disabled
			and not app.home._field_rows.visible and not app.home._field_card.visible, "independent launch controls")
		for staged in [false, true]:
			app.flight_loading_enabled = staged
			app.home.fly_button.pressed.emit()
			for frame in 240:
				await process_frame
				if is_instance_valid(app.ground_vehicle): break
			var scene := app.ground_vehicle as Glider
			check(scene != null and app.flight == null, "exclusive lesson scene")
			if scene == null: break
			check(scene.flight.sim.paused and scene.flight.stage_backend_status().requested == "native"
				and scene.bindings.size() == 4 and scene.lesson == Glider.Lesson.GLIDE, "paused native request")
			print("Home glider stage ", scene.flight.stage_backend_status())
			await ui.tap(KEY_5 if staged else KEY_4)
			check(scene.tow != null and scene.tow.pair.breeze == staged and scene.tow.pair.sim.paused, "paused airborne tow")
			if scene.tow != null:
				await ui.tap(KEY_SPACE)
				await physics_frame
				await ui.tap(KEY_J)
				await physics_frame
				await physics_frame
				check(not scene.tow.pair.attached() and scene.flight.sim.tick == 0, "release keeps solo frozen")
				root.focus_exited.emit()
				check(scene.tow.pair.sim.paused, "focus pauses both actors")
				await ui.tap(KEY_4)
				check(scene.tow == null and scene.flight.sim.paused, "return to the paused solo lesson")
			await ui.tap(KEY_2)
			await ui.tap(KEY_SPACE)
			check(scene.release_state == Glider.Release.COUNTDOWN, "held throw countdown")
			root.focus_exited.emit()
			check(scene.held and scene.countdown.is_stopped(), "focus cancels release")
			await ui.tap(KEY_3)
			check(scene.flight.start.V == 8.5 and not scene.flight.engine_running, "thermal entry trim")
			await ui.tap(KEY_L)
			await ui.tap(KEY_SPACE)
			await physics_frame
			await physics_frame
			check(scene.lesson == Glider.Lesson.LIFT and scene.flight.sim.tick > 0, "thermal flight advances")
			var path := scene.recorder.path
			await ui.tap(KEY_ESCAPE)
			for frame in 240:
				await process_frame
				if app.home != null and app.ground_vehicle == null and not app.home_build_pending: break
			check(not is_instance_valid(scene) and app.home != null and app.home.selected_id() == Glider.Visual.ID,
				"Escape returns to the trainer and releases the old scene")
			if FileAccess.file_exists(path):
				var tape := Reader.inspect(path)
				check(tape.ok and tape.complete and tape.rows > 1, "departure finalized the flight recording")
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			else:
				check(false, "lesson log created")
			if app.home == null: break
		if app.home != null:
			check(app.set_aircraft(saved) and app.home.start_choice == original, "powered aircraft retained its start")
	await ui.close_app(app)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	print("Glider Home failures=", failures)
	quit(1 if failures else 0)
