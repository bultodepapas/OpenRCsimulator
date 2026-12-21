## FWU-36. Observe the selected default in an installed session, including
## non-catalog donors and packs. Split by itself does not mean sampled torque.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Prop := preload("res://physics/propulsion.gd")
const Session := preload("res://sim/flight_session.gd")
const ROOT := "res://data/aircraft/"


func _route(flight: Node) -> String:
	var prop: Dictionary = flight.aircraft.model.propulsion
	if Prop.source_kind(prop) == "turbine":
		return "continuous turbine" if flight.turbine_is_continuous() else "sampled turbine"
	if flight.shaft_is_coupled():
		if Prop.is_electric(prop):
			return "electric"
		if Prop.is_glow(prop):
			return "finite glow"
		return "finite shaft" if flight.liquid_fuel_is_active() else "fixed fuel shaft"
	return "sampled shaft" if Prop.has_rotor_dynamics(prop) else "prescribed rpm"


func _initialize() -> void:
	var counts := {}
	var failures := 0
	for folder: String in [ROOT, ROOT + "battery/"]:
		for file: String in DirAccess.get_files_at(folder):
			if not file.ends_with(".json"):
				continue
			var path := folder + file
			var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			if raw.get("format") != "openrc-aircraft v2" or raw.get("vehicle") == "rotorcraft":
				continue
			var flight := Session.new()
			flight.input_enabled = false
			flight.setup(path, raw.id)
			if not flight.is_flyable():
				printerr(file, " setup failed ", flight.pause_reason)
				failures += 1
				flight.free()
				continue
			var route := _route(flight)
			flight.free()
			counts[route] = counts.get(route, 0) + 1
			var times := []
			for repeat in 5:
				var start := Time.get_ticks_usec()
				var loaded := AD.load_file(path)
				times.append(Time.get_ticks_usec() - start)
				if not loaded.ok:
					failures += 1
			times.sort()
			print(file, " ", route, " median_load_us=", times[2])
	print("Routes ", counts)
	quit(int(failures > 0 or counts.is_empty() or counts.has("sampled shaft")))
