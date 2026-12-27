## The lessons share the fixed-wing impact grades, wreck, scuffs, sounds and turf marks.
extends "res://render/crash/director.gd"

const Session := preload("res://sim/flight_session.gd")
const Trainer := preload("res://vehicles/glider/glider_visual.gd")
const MINUET := "minuet_e"


func prepare_lesson(session: Session, plane: Node3D, cg: Vector3, sun_node: DirectionalLight3D) -> bool:
	var binding := PresentationContext.new()
	binding.session = session
	binding.aircraft_id = session.aircraft.model.id
	binding.aircraft_data_path = session.aircraft_path
	match binding.aircraft_id:
		Trainer.ID:
			for side: String in ["left", "right"]:
				var light := plane.find_child("nav_" + side, true, false)
				if light != null: light.set_meta("crash_section", "wing_" + side)
		MINUET:
			_bind_minuet(plane)
		_: return false
	binding.model_bindings = PresentationContext.ModelBindings.new()
	binding.model_bindings.root = plane
	binding.model_bindings.empty = false
	binding.model_bindings.propeller = plane.find_child("propeller", true, false) as Node3D
	binding.sun = sun_node
	binding.cg_model = cg
	binding.pose_provider = _impact_pose
	binding.wind_provider = _wind
	if not configure(binding): return false
	# The external Minuet GLB uses the spinner datum, outside the Home model registry.
	var offset := cg - Frames.cg_in_model_frame(session.aircraft.model.cg_le, 0.0, 0.0)
	for box: Dictionary in inventory_boxes:
		box.center += offset
	return true


## Lesson changes replace the flight, while the painted model and its prepared pools survive.
func switch_lesson(session: Session) -> void:
	if session == context.session: return
	_disconnect_reset_signal()
	reset()
	context.session = session
	_connect_reset_signal()


func present(delta: float, paused: bool) -> void:
	if not paused or context.session.crash.is_empty():
		update(delta)
		return
	if not active: update(0.0)
	wreck.set_paused(true)
	effects.update(0.0, true)
	audio.update(0.0, true, 0.0)


func _impact_pose() -> Dictionary:
	var impact: RefCounted = context.session.crash.impact
	if impact.crossing != null and impact.crossing.available:
		return {pos = Frames.ned_to_render(impact.crossing.position_ned), basis = Frames.quat_to_render(impact.crossing.attitude)}
	var body: PackedFloat64Array = impact.detected_state
	return {pos = Frames.ned_to_render(body.slice(0, 3)), basis = Frames.quat_to_render(body.slice(6, 10))}


func _wind(time_s: float) -> Vector3:
	return Frames.ned_to_render(context.session.wind_at(time_s))


## assets/aircraft/minuet-e/build.py exports section_id per Blender collection.
## Keep ribs, fittings and hinges with their panel. The sign belongs to model X.
static func _bind_minuet(plane: Node3D) -> void:
	var root := plane.find_child("airplane", true, false) as Node3D
	if root == null: return
	for node: Node in root.get_children():
		if not node is Node3D: continue
		var extras: Dictionary = node.get_meta("extras", {})
		var section := ""
		match str(extras.get("section_id", "")):
			"10", "11", "14":
				var center: Vector3 = node.transform.origin
				if node is MeshInstance3D: center = node.transform * node.get_aabb().get_center()
				section = "wing_left" if center.x < 0.0 else "wing_right"
			"20":
				var vertical := node.name in ["Keel", "Fin crown", "rudder_hinge"] or node.name.begins_with("Rudder knuckle")
				section = "vertical_tail" if vertical else "horizontal_tail"
			"32": section = "gear"
			"40":
				if node.name == "canopy_hinge": section = "canopy"
			"60": section = "engine"
			"61", "62", "63": section = "propeller"
		if not section.is_empty(): node.set_meta("crash_section", section)
