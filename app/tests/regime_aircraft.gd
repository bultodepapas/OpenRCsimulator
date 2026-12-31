## The conventional airplanes whose two aerodynamic laws must describe one machine: every flyable catalog airplane plus
## the sailplanes and the floatplanes, which live in their own activities. The regime tests share this list.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const OUTSIDE_CATALOG := {
	"glider-trainer": "res://data/aircraft/glider/glider_trainer.json",
	"minuet-e": "res://data/aircraft/glider/minuet_e.json",
	"heron-110-g30": "res://data/floatplanes/heron_110_g30.json",
	"heron-110-n120": "res://data/floatplanes/heron_110_n120.json",
	"heron-110-e6s": "res://data/floatplanes/heron_110_e6s.json",
}


static func entries() -> Array:
	var out := Catalog.airplane_flyable_entries()
	for id: String in OUTSIDE_CATALOG:
		out.append({id = id, data = OUTSIDE_CATALOG[id]})
	return out


## Steady state for the comparison: level flight, or the glide of an airplane without a motor.
static func trim_mode(model: Dictionary) -> String:
	return "glide" if Propulsion.is_absent(model.get("propulsion", {})) else "level"
