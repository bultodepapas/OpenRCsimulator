## Command-line launcher for the same scene Home uses.
extends SceneTree

const Scene := preload("scene_checks.gd")
var scene: Scene


func _initialize() -> void:
	TranslationServer.set_locale("en") # Technical checks assert the English HUD text.
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	if "--hand" in args and "--thermal" in args:
		printerr("Select a single lesson.")
		quit(1)
		return
	scene = _create_scene()
	scene.prefer_native = "--native" in args
	if "--hand" in args: scene.lesson = Scene.Lesson.THROW
	if "--thermal" in args: scene.lesson = Scene.Lesson.LIFT
	scene.home_requested.connect(quit)
	root.add_child(scene)
	if not scene.startup_error.is_empty():
		printerr(scene.startup_error)
		quit(1)
		return
	_run(args)


func _create_scene() -> Scene:
	return Scene.new()


func _run(args: PackedStringArray) -> void:
	if "--smoke-lessons" in args or ("--smoke" in args and scene.lesson != Scene.Lesson.GLIDE):
		scene._lesson_test()
	elif "--smoke-landing" in args:
		scene._landing_test()
	elif "--smoke" in args:
		scene._smoke_test()
