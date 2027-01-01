## RCV-33. Observe a Bisonte entering the actual Club lake without drawing scenery.
extends SceneTree

const Ground := preload("res://vehicles/ground/ground_scene.gd")
const Field := preload("res://data/field_loader.gd")
const Lake := preload("res://data/lake_loader.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const Model := preload("res://vehicles/ground/mt8_model.gd")
const Interaction := preload("res://vehicles/ground/surface_interaction.gd")
const Transport := preload("res://vehicles/ground/surface_transport.gd")

var view := Interaction.new()
var peak := 0.0
var arch := 0.0
var water := 0.0
var thrown := 0.0
var ticks := 0


func _initialize() -> void:
	_drive.call_deferred()


func _watch(tick: int, _time: float, state: PackedFloat64Array, info: Dictionary) -> void:
	view.accept(tick, state, info)
	peak = maxf(peak, view.transport.stocks[Transport.TREAD])
	arch = maxf(arch, view.transport.stocks[Transport.POCKET])
	water = maxf(water, info.environment.wheel_submersion[0])
	thrown += view.transport.stocks[Transport.THROWN]
	ticks += 1


func _drive() -> void:
	var car := Session.new()
	root.add_child(car)
	root.add_child(view)
	car.set_physics_process(false)
	if not car.prepare_airfield(Field.load_from(), {}, Lake.load_from().lake, "mt8-bisonte") \
			or not car.reset("lake_shore"):
		printerr("Cannot start lake card ", car.load_error)
		quit(1)
		return
	var model := car.model_snapshot()
	var visual := Model.build()
	if not visual.ok:
		printerr(visual.error)
		quit(1)
		return
	root.add_child(visual.root)
	var road := Ground._make_render_road(car.course_snapshot(), OS.get_name() != "Windows")
	view.setup(visual, model, road, null, null, 2)
	car.tick_advanced.connect(_watch)
	var input := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}
	car.tick_once(input)
	car.resume()
	input.throttle = 0.50
	for i in 600:
		if not car.tick_once(input):
			quit(1)
			return
		if water > 0.7 and view.transport.stocks[Transport.TREAD] < peak * 0.20:
			break
	var remaining := view.transport.stocks[Transport.TREAD]
	var ok := peak > 0.015 and arch > 0.001 and water > 0.7 and remaining < peak * 0.30 and thrown > 0.0
	print("RCV shore ok=", ok, " ticks=", ticks, " peak=", peak, " arch=", arch,
		" water=", water, " remaining=", remaining, " thrown=", thrown,
		" native calls=", view.transport.native_steps)
	quit(0 if ok else 1)
