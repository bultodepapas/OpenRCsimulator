## Scripts that the first Home does not need. The shell reaches them through `fetch`, which loads a script once and keeps
## it, so a menu opened early still works. late_script_loader.gd fetches the rest on its own thread once Home is on screen, so a menu
## opened later does not wait. Preloading them instead compiled about 65,000 lines before the first picture.
extends RefCounted

## In the order a new player is likely to need them.
const BACKGROUND: PackedStringArray = ["res://ui/pause_menu.gd", "res://ui/settings_screen.gd", "res://render/flight_draw_warmup.gd",
	"res://ui/first_flight_hint.gd", "res://ui/controller_setup.gd", "res://ui/weather_dialog.gd", "res://ui/time_of_day_dialog.gd",
	"res://ui/help_screen.gd", "res://ui/overlays_dialog.gd", "res://ui/active_alerts.gd", "res://ui/calibration_card.gd",
	"res://ui/radio_calibration_setup.gd", "res://ui/failures_menu.gd", "res://ui/natural_random_screen.gd",
	"res://scenarios/natural_random.gd", "res://statistics/record_view.gd", "res://explore/explorer_screen.gd"]

static var _held := {}


static func fetch(path: String) -> GDScript:
	if not _held.has(path):
		_held[path] = load(path)
	return _held[path]


static func held(path: String) -> bool:
	return _held.has(path)


static func keep(path: String, script: GDScript) -> void:
	if script != null and not _held.has(path):
		_held[path] = script
