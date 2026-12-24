## SM-27. Home's smoke choice (app_state/smoke_choice.gd) as a profile for the renderer that Workshop builds use.
## The engine's own exhaust stays as stock_profile.gd draws it. Only the show smoke is replaced.
extends RefCounted

const Choice := preload("res://app_state/smoke_choice.gd")
const Presentation := preload("res://workshop/presentation.gd")
const StockSmoke := preload("res://render/smoke/stock_profile.gd")

const WIDTH_M := {"small": 1.0, "medium": 1.4, "large": 2.0}
const DISPERSION_M2_S := {"small": 0.06, "medium": 0.12, "large": 0.24}
## A stream with fewer puffs a second needs fuller ones to read as one line.
const DENSITY := 1.8
const PUFF_PERIOD_S := 0.7
const PUFF_DUTY := 0.45
const COLOR_STEP_S := 0.6
const MAX_RATE_HZ := 112.0
## Of the renderer's 768 puffs for one airplane. The rest is for the engine's exhaust.
const SHOW_PUFFS := 690.0


## {} when the airplane has no such outlet. The caller then keeps the stock smoke.
static func for_aircraft(bindings: Dictionary, propulsion: Dictionary, choice: Dictionary) -> Dictionary:
	if not Choice.valid(choice):
		return {}
	var slots: Array = bindings.get("smoke_slots", []).filter(func(slot: Dictionary) -> bool: return Choice.covers(choice.outlet, slot))
	if slots.size() < Choice.streams(choice.outlet):
		return {}
	slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _across(a) < _across(b))
	var result := Presentation.defaults(bindings)
	result.visual_seed = 6103
	var sources := {}
	for slot: Dictionary in bindings.smoke_slots:
		sources[slot.id] = slot.kind == "source"
	result.smoke = StockSmoke.for_aircraft(bindings, propulsion).get("smoke", []).filter(
		func(entry: Dictionary) -> bool: return sources.get(entry.slot, false))
	for i in slots.size():
		result.smoke.append(_entry(slots[i].id, choice, Choice.stream_colors(choice.colors, i, slots.size()), slots.size()))
	var checked := Presentation.validate(result, bindings)
	if not checked.get("ok", false):
		push_warning("Home smoke is unavailable: " + str(checked.get("errors", [])))
		return {}
	return checked.profile


static func _across(slot: Dictionary) -> int:
	return {"wing_tip_left": -1, "wing_tip_right": 1}.get(slot.role, 0)


static func _entry(slot: String, choice: Dictionary, colors: Array, count: int) -> Dictionary:
	var palette := colors.map(func(color: String) -> String: return "#%sFF" % color)
	var puffs: bool = choice.style == "puffs"
	var lifetime: float = Choice.DURATIONS[choice.duration]
	var entry := Presentation.smoke_v2_defaults()
	entry.merge({"slot": slot, "enabled": true, "color": palette[0], "amount": 1.0, "width_m": WIDTH_M[choice.size],
		"lifetime_s": lifetime, "shape": "ribbon", "mode": "pulse" if puffs else "hold", "burst_s": 0.0,
		"pulse_period_s": PUFF_PERIOD_S if puffs else 0.0, "pulse_duty": PUFF_DUTY if puffs else 0.0,
		"palette": palette if palette.size() > 1 else [], "step_s": COLOR_STEP_S if palette.size() > 1 else 0.0,
		"palette_mode": "smooth" if choice.colors == "rainbow" else "step",
		"emission_rate_hz": minf(MAX_RATE_HZ, floorf(SHOW_PUFFS / count / lifetime)),
		"density": DENSITY, "dispersion_m2_s": DISPERSION_M2_S[choice.size]}, true)
	return entry
