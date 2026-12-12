## L11a-R3 / R2. Run one headless pair per process with an absolute path to
## the previous runway_meadow.gd after --. Alternate the optional --first-candidate.
extends SceneTree

const MEADOW_PATH := "res://scenery/runway_meadow.gd"
const Meadow := preload(MEADOW_PATH)
const Field := preload("res://data/field_loader.gd")
const Scenery := preload("res://scenery/scenery_loader.gd")
const Lake := preload("res://data/lake_loader.gd")
const FieldBuilder := preload("res://render/field.gd")
const ImportedGrass := preload("res://scenery/imported_near_grass.gd")
const Mask := preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const TrackField := preload("res://render/rc_track_field.gd")
const Clock := preload("res://render/shader_clock.gd")
const QUALITIES := ["low", "balanced", "high"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_absolute_path() \
			or (args.size() == 2 and args[1] != "--first-candidate"):
		printerr("Expected /absolute/baseline.gd [--first-candidate]")
		quit(2)
		return
	var before: Script = load(args[0])
	var field_result := Field.load_from()
	var lake := Lake.load_from()
	var track := Track.load_default()
	if before == null or before == Meadow or not field_result.ok or not lake.ok or not track.ok:
		printerr("Could not load distinct baseline and stock field, lake and track")
		quit(2)
		return
	var field: Dictionary = field_result.field
	var scenery := Scenery.load_from(Scenery.DEFAULT_PATH, field)
	if not scenery.ok:
		printerr(scenery.errors)
		quit(2)
		return
	Clock.register()
	# Match the exclusion order in FieldBuilder's near-grass phase.
	var base := ImportedGrass.exclusions_for(scenery.scenery, lake.lake)
	var lights := FieldBuilder._default_field_light_exclusions()
	var circuit := TrackField.grass_exclusions(track.track)
	var stock := base + lights
	var offset := Vector2(129.375, -77.625)
	var moved := _translated(field, offset)
	var mask := Mask._record("probe", "building", Mask._rectangle(
		offset.x + 29.0, offset.y, 0.0, 0.0, 0.0, 20.0, 10.0))
	if base.is_empty() or lights.is_empty() or circuit.is_empty() \
			or Meadow.layout(moved, "high", [mask]).size() >= Meadow.layout(moved, "high").size():
		printerr("Missing stock exclusions or ineffective translated mask")
		quit(1)
		return
	var fixtures := [
		{id = "unmasked", field = field, masks = []},
		{id = "stock", field = field, masks = stock},
		{id = "track", field = field, masks = base + circuit + lights},
		{id = "translated", field = moved, masks = [mask]},
	]
	var arms: Array[Script] = [before, Meadow]
	if args.size() == 2:
		arms.reverse()
	print("MEADOW inputs ", JSON.stringify({baseline = FileAccess.get_sha256(args[0]),
		candidate = FileAccess.get_sha256(MEADOW_PATH), engine = Engine.get_version_info().string,
		first_candidate = arms[0] == Meadow, stock_masks = stock.size(), circuit_masks = circuit.size()}))
	for fixture: Dictionary in fixtures:
		for quality: String in QUALITIES:
			if not _parity(arms, fixture, quality):
				printerr("Layout or plan mismatch: ", fixture.id, " ", quality)
				quit(1)
				return
	# Prime the shared plant and material caches before either timed arm.
	for impl: Script in arms:
		impl.build(field, "high", stock).free()
	for quality: String in QUALITIES:
		var left := _measure(arms[0], field, stock, quality)
		var right := _measure(arms[1], field, stock, quality)
		if left.is_empty() or left != right:
			printerr("Bad cache state, empty build or differing metadata: ", quality)
			quit(1)
			return
	print("MEADOW paired comparison passed")
	quit(0)


func _parity(arms: Array[Script], fixture: Dictionary, quality: String) -> bool:
	var outputs: Array[PackedByteArray] = []
	for impl: Script in arms:
		impl.clear_layout_cache()
		var plan: Dictionary = impl._plan(fixture.field, quality, fixture.masks)
		var layout: Array = impl.layout(fixture.field, quality, fixture.masks)
		if plan.layout_reused or layout.is_empty():
			return false
		outputs.append(var_to_bytes([layout, plan]))
	return outputs[0] == outputs[1]


func _measure(impl: Script, field: Dictionary, masks: Array, quality: String) -> Dictionary:
	impl.clear_layout_cache()
	var timings := {}
	var metadata := {}
	for cache: String in ["cold", "warm"]:
		var started := Time.get_ticks_usec()
		var built: Node3D = impl.build(field, quality, masks)
		timings[cache] = Time.get_ticks_usec() - started
		var valid: bool = built.get_meta("layout_reused") == (cache == "warm") and built.get_child_count() > 0
		var current := {}
		for key: String in ["plants", "source_triangles", "batches", "groups", "colonies"]:
			current[key] = built.get_meta(key)
		built.free()
		if not valid or (cache == "warm" and current != metadata):
			return {}
		metadata = current
	print("MEADOW build ", JSON.stringify({quality = quality, arm = "candidate" if impl == Meadow else "baseline",
		usec = timings, plants = metadata.plants, triangles = metadata.source_triangles, batches = metadata.batches}))
	return metadata


func _translated(field: Dictionary, offset: Vector2) -> Dictionary:
	var result := field.duplicate(true)
	result.pilot.north += offset.x
	result.pilot.east += offset.y
	for surface: Dictionary in result.surfaces:
		surface.center_north += offset.x
		surface.center_east += offset.y
	for cue: Dictionary in result.get("flight_cues", []):
		if cue.has("north") and cue.has("east"):
			cue.north += offset.x
			cue.east += offset.y
	return result
