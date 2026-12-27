## LU-05: one scenery/lighting visibility policy for the flight collision inventory.
## Builds before the session enters the tree. No scene traversal occurs in the physics tick.
extends RefCounted
const Scenery := preload("res://scenery/scenery.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
const Property := preload("res://scenery/club_property.gd")

## `rc_track`: the validated RC-TRACK circuit of this airplane flight, or {} (scenery/rc_track_option.gd).
static func build(field: Dictionary, rc_track: Dictionary = {}, recorded_pits: Variant = null) -> Dictionary:
	var scenery := {groups = []}
	var opts := Scenery.options()
	if recorded_pits != null:
		if not Scenery.ClubPits.valid(recorded_pits):
			return {ok = false, world = {}, errors = ["Invalid recorded Club pit layout"]}
		opts.club_pits = recorded_pits
	if opts.enabled and Scenery.layout_file_applies(field, opts):
		var loaded := Scenery.load_layout(field, opts, rc_track)
		if not loaded.ok:
			return {ok = false, world = {}, errors = loaded.errors}
		scenery = Scenery.resolved_scenery(loaded.scenery, opts)
	var lights := {}
	# Fixture structures remain visible and physical even when their emitters are off.
	if field.get("id", "") == "default":
		var loaded := FieldLights.load_from()
		if not loaded.ok:
			return {ok = false, world = {}, errors = loaded.errors}
		lights = loaded.lights
	if not scenery.has("property"):
		return CollisionWorld.build(field, scenery, lights, rc_track)
	# SC-26: hedges, fences and gates are solids here; the property view draws them.
	scenery = scenery.duplicate()
	scenery.groups = scenery.groups + Property.contact_groups(scenery.property)
	var built := CollisionWorld.build(field, scenery, lights, rc_track)
	if built.ok:
		var installed: Dictionary = built.world.get("club_pits", {})
		installed.property = scenery.property.duplicate()
		built.world.club_pits = installed
	return built
