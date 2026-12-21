## UI-39-S3: Home build costs measured on this device.
## Startup staging and idle preparation need the time a detached build blocks the main thread. The cooked
## table covers only the device it was cooked on, so other devices staged nothing at startup
## (docs/research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md). Home records the
## synchronous build, pose and geometry time of each appearance it builds, keyed by build, renderer,
## adapter, scene, aircraft detail and skin tier for later sessions.
## The estimate is conservative: a slower sample replaces it at once; a faster one lowers it gradually.
extends RefCounted

const Descriptor := preload("res://ui/home_preview_descriptor.gd")
const GeometryCache := preload("res://ui/home_preview_geometry_cache.gd")
const Detail := preload("res://render/scene_detail.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const PATH := "user://home_preview_costs.cfg"
const FORMAT := 3
const MAX_USEC := 10_000_000
const ENTRY_LIMIT := 256
## A faster sample moves the estimate this far toward itself.
const DECAY := 0.25

## Headless runs (tests and tools) never read or write the player profile.
static var enabled := DisplayServer.get_name() != "headless"
static var path := PATH
static var _loaded := false
static var _identity := ""
static var _rows: Dictionary = {}
static var _dirty := false


static func identity() -> String:
	# Checkout derivation code alone cannot identify all source assets.
	# Retain those measurements in memory for this session only.
	if not GeometryCache.packaged(): return ""
	var build := GeometryCache.identity()
	return "" if build.is_empty() else "%d|%s|%s" % [FORMAT, build, Descriptor.platform_key()]


## Each setting can change independently after the profile was loaded.
static func profile() -> String:
	return Detail.level() + "/" + AircraftDetail.level() + "/" + SkinQuality.signature()


static func _key(id: String, paint: String) -> String:
	return profile() + "/" + id + "#" + paint


## Measured microseconds for one appearance, or -1.
static func usec(id: String, paint: String) -> int:
	if not enabled:
		return -1
	_load()
	return int(_rows.get(_key(id, paint), -1))


static func record(id: String, paint: String, measured_usec: int) -> void:
	if not enabled or measured_usec <= 0 or measured_usec > MAX_USEC:
		return
	_load()
	var key := _key(id, paint)
	var previous := int(_rows.get(key, -1))
	var estimate := measured_usec if previous <= 0 or measured_usec >= previous \
		else int(round(previous + (measured_usec - previous) * DECAY))
	if estimate == previous:
		return
	if not _rows.has(key) and _rows.size() >= ENTRY_LIMIT:
		_rows.clear()
	_rows[key] = estimate
	_dirty = true


## Writes only after a change. A failed write keeps the measurements for this session.
static func save() -> void:
	if not enabled or not _dirty or _identity.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("costs", "identity", _identity)
	cfg.set_value("costs", "usec", _rows)
	if cfg.save(path) == OK:
		_dirty = false


static func clear() -> void:
	_loaded = false
	_rows = {}
	_dirty = false


static func _load() -> void:
	if _loaded:
		return
	_load_profile(identity())


static func _load_profile(build: String) -> void:
	_loaded = true
	_identity = build
	_rows = {}
	if _identity.is_empty(): return
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK or cfg.get_value("costs", "identity", "") != _identity:
		return
	var stored: Variant = cfg.get_value("costs", "usec", {})
	if not stored is Dictionary or (stored as Dictionary).size() > ENTRY_LIMIT:
		return
	for key: Variant in stored:
		var value: Variant = stored[key]
		if key is String and typeof(value) == TYPE_INT and int(value) > 0 and int(value) <= MAX_USEC:
			_rows[key] = int(value)
