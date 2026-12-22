## VQ-04b-S09. Exercise the opt-in film through a paused Club flight and sky restore.
extends SceneTree

const Main := preload("res://main.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Shadows := preload("res://render/shadow_settings.gd")
const Projected := preload("res://render/projected_shadow.gd")
const Finish := preload("res://aircraft/ugly_stik_finish.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Conditions.session_preset = "day"
	OS.set_environment("OPENRC_STIK_CLOUD_FILM", "1")
	Shadows.apply({shadow_cloud = "on", shadow_softness = "hard"})
	var flight := Main.new()
	flight.user_args = PackedStringArray(["--soundscape=off", "--rt=off"])
	flight.interactive_start = true
	flight.aircraft_id = "jensen-das-ugly-stik-60"
	flight.sky_config = SkyConfig.for_preset("fair_cumulus")
	root.add_child(flight)
	flight.set_process(false)
	if not flight.startup_error.is_empty() or flight.session == null or flight._stik_cloud_film == null:
		printerr("Film flight unavailable ", flight.startup_error, " ", RenderingServer.get_current_rendering_method())
		flight.free()
		quit(1)
		return
	flight.session.physics_enabled = false
	flight.session.input_enabled = false
	flight.recorder.detach()
	flight.session.sim.set_paused(true)
	var saved: Dictionary = flight.checkpoint()
	var physics := var_to_bytes(flight.session.checkpoint())
	var aircraft: Node3D = flight._airplane.root
	var stock := Finish.covering()
	var film: ShaderMaterial = flight._stik_cloud_film.material
	_check(film != null and film.get_shader_parameter("film") == stock.albedo_texture, "Missing stock texture")
	for side in ["left", "right"]:
		var frame := aircraft.get_node("wing_frame_" + side)
		var fixed := frame.get_node("wing_%s_0" % side) as MeshInstance3D
		var moving := frame.get_node("aileron_%s_hinge/aileron_%s" % [side, side]) as MeshInstance3D
		for part: MeshInstance3D in [fixed, moving]:
			_check(part.get_active_material(0) == film and Projected.surface_casts(part, 0), "Opaque shared film")
			_check(part.mesh.surface_get_material(0) == stock and part.get_surface_override_material(1) == null,
				"Original film and gap surfaces")
	var panel := aircraft.get_node("wing_frame_right/wing_right_0") as MeshInstance3D
	flight._sun.light_angular_distance = 0.53
	flight._stik_cloud_film.apply_shadow_policy()
	_check(panel.get_active_material(0) == stock, "Extended sun restores stock")
	flight._sun.light_angular_distance = 0.0
	flight._stik_cloud_film.apply_shadow_policy()
	_check(panel.get_active_material(0) is ShaderMaterial, "Point sun restores film")
	Shadows.apply({shadow_cloud = "off", shadow_softness = "hard"})
	_check(panel.get_active_material(0) == stock and flight._stik_cloud_film.material == null, "Cloud shadows off")
	Shadows.apply({shadow_cloud = "on", shadow_softness = "hard"})
	_check(panel.get_active_material(0) is ShaderMaterial, "Cloud shadows on")
	_check(flight.apply_sky_config(SkyConfig.for_preset("clear")).ok and panel.get_active_material(0) == stock,
		"Clear sky restores stock")
	_check(flight.restore_checkpoint(saved).ok and panel.get_active_material(0) is ShaderMaterial, "Restore film")
	flight.restore_sky_presentation(saved.transport)
	_check(panel.get_active_material(0) == flight._stik_cloud_film.material, "Rebind after Workshop")
	_check(physics == var_to_bytes(flight.session.checkpoint()), "Unchanged physical session")
	var paint := StandardMaterial3D.new()
	panel.set_surface_override_material(0, paint)
	Shadows.apply({shadow_cloud = "off"})
	Shadows.apply({shadow_cloud = "on", shadow_softness = "hard"})
	_check(panel.get_active_material(0) == paint, "Preserve later paint")
	flight.free()
	print("Stik cloud film failures=", failures)
	quit(1 if failures else 0)


func _check(valid: bool, label: String) -> void:
	if not valid:
		failures += 1
		printerr("FAIL ", label)
