## SG-03/05/06. Enter through Home and exercise real keyboard edges and the shared departure transaction.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const CacheGate := preload("res://render/pipeline_cache_gate.gd")
const HomeTow := preload("res://ui/home_aerotow.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Glider := preload("res://vehicles/glider/glider_scene.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const DebugBridge := preload("res://debug/debug_bridge.gd")
const PREFS := "user://test_glider_home.cfg"

var failures := 0


class TelemetryOn extends Node:
	var state := "on"


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		printerr("FAIL ", description)
		failures += 1


## What AppRoot would measure for a player who shares telemetry. The stub leaves before the next frame.
func _telemetry_context(app: AppRoot) -> Dictionary:
	var stub := TelemetryOn.new()
	app.telemetry = stub
	var context: Dictionary = app._telemetry_context()
	app.telemetry = null
	stub.free()
	return context


func _run() -> void:
	var ui := Driver.new(self)
	var bridge: Node = DebugBridge.new()
	var app := AppRoot.new()
	app.name = "AppRoot" # Match the production root used by PipelineCacheGate.
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	root.add_child(app)
	await ui.settle()
	var saved: String = app.home.aircraft_id
	var original: String = app.home.start_choice
	check(not app.home.aerotow.visible, "no tow on the default airplane")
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
			app.home._page_buttons[0].pressed.emit()
			await ui.settle()
			var card := app.home.aerotow as HomeTow
			check(card.row.is_visible_in_tree() and not app.home.fireworks.visible and not app.home.smoke.visible, "only the tow card appears")
			if card.in_place:
				check(app.home.showcase_area().end.x * app.home.size.x < card.position.x, "glider preview clears the tow card")
			check(card.launch_choice() == ("calm" if staged else ""), "tow selection survives Home rebuild")
			card.row.grab_focus()
			await ui.tap(KEY_ENTER)
			check(card.is_open() and card.launch_choice() == "calm", "add calm tow or reopen the saved choice")
			if staged: card.weather.pressed.emit()
			var chosen := "breeze" if staged else "calm"
			check(card.launch_choice() == chosen and app.home.start_button.text == card.summary()
				and Preferences.load_from(PREFS).glider_tow == chosen, "tow weather saved separately")
			card.close_options()
			await ui.settle()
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
			check(scene.tow != null and scene.tow.pair.breeze == staged and scene.tow.pair.sim.paused, "paused airborne tow")
			check(not CacheGate.flight_running(self), "waiting for tow allows cache writes")
			if scene.tow != null:
				await ui.tap(KEY_SPACE)
				await physics_frame
				var towed: Dictionary = _telemetry_context(app)
				check(towed.activity and towed.vehicle == Glider.Visual.ID and towed.simulated_seconds > 0.0
					and towed.activity_id == scene.tow.pair.get_instance_id(), "telemetry follows the tow: " + str(towed))
				await ui.tap(KEY_J)
				await physics_frame
				await physics_frame
				check(not scene.tow.pair.attached() and scene.flight.sim.tick == 0, "release keeps solo frozen")
				check(CacheGate.flight_running(self), "tow defers writes while solo is paused")
				root.focus_exited.emit()
				check(scene.tow.pair.sim.paused, "focus pauses both actors")
				check(not CacheGate.flight_running(self), "paused tow allows writes")
				await ui.tap(KEY_4)
				check(scene.tow == null and scene.flight.sim.paused, "return to the paused solo lesson")
				await ui.tap(KEY_5 if staged else KEY_4)
				check(scene.tow != null and scene.tow.pair.breeze == staged, "keyboard shortcuts retained")
				await ui.tap(KEY_4)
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
			check(CacheGate.flight_running(self), "solo flight defers writes")
			var context: Dictionary = _telemetry_context(app)
			check(context.activity and context.mode == "flight" and context.vehicle == Glider.Visual.ID
				and context.simulated_seconds > 0.0 and context.physics_backend not in ["", "not_applicable", "unknown"],
				"telemetry sees the glider flight: " + str(context))
			bridge.app = app
			check(bridge._session() == scene.flight and int(bridge._flight_state(scene.flight).tick) > 0,
				"debug tools find the glider flight")
			bridge.app = null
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
			app.home._page_buttons[0].pressed.emit()
			# The release notice moves extras into the compact Flight layout.
			app.home.show_update({"version": "1.0", "tag": "v1.0"})
			await ui.settle()
			var compact := app.home.aerotow as HomeTow
			compact.row.pressed.emit()
			await ui.settle()
			check(not compact.in_place and compact.weather.is_visible_in_tree()
				and compact.weather.has_focus() and compact.launch_choice() == "breeze", "compact weather dialog")
			compact.remove_button.pressed.emit()
			await ui.settle()
			check(not compact.is_open() and compact.row.is_visible_in_tree(), "remove closes compact options")
			app.home.hide_update()
			check(app.home.aerotow.launch_choice().is_empty() and Preferences.load_from(PREFS).glider_tow.is_empty(), "remove saved tow")
			check(app.set_aircraft(saved) and app.home.start_choice == original, "powered aircraft retained its start")
	bridge.free()
	await ui.close_app(app)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	print("Glider Home failures=", failures)
	quit(1 if failures else 0)
