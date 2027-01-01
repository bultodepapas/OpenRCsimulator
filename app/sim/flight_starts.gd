## Where a flight can start: the names, the throttle that Home trims its launches for, and which starts an aircraft's
## data allows. Home, the preferences and the catalog ask before anyone flies, and loading FlightSession for the answer
## compiled the whole physics before the first screen.
extends RefCounted

const AircraftData := preload("res://physics/aircraft_data.gd")
const Propulsion := preload("res://physics/propulsion.gd")

const AIRBORNE := "airborne"
const RUNWAY := "runway"
const HALF_POWER := "airborne_half_power"
const HAND_LAUNCH := "hand_launch"
const CRUISE_TRIM_THROTTLE := 0.5


## Menu hints from one load of the accepted data: {runway, hand_launch}. The selected field, equilibrium and clearance
## are checked on each launch. AircraftCatalog caches the answer per stock ID.
static func ground_support(aircraft_id: String) -> Dictionary:
	var catalog: Script = load("res://app_state/aircraft_catalog.gd")
	var entry: Dictionary = catalog.entry(aircraft_id)
	if entry.is_empty() or catalog.is_rotorcraft(aircraft_id) or str(entry.get("data", "")).is_empty():
		return {runway = false, hand_launch = false}
	var data := AircraftData.load_file(str(entry.data))
	if not data.get("ok", false):
		return {runway = false, hand_launch = false}
	var model: Dictionary = data.get("model", {})
	return {runway = runway_model(model), hand_launch = hand_launch_model(model)}


static func runway_model(model: Dictionary) -> bool:
	var gear: Dictionary = model.get("landing_gear", {})
	return not gear.is_empty() and gear.has("breakaway_factor") and not gear.get("contacts", []).is_empty()


## X8-07: a fixed-wing airplane without landing gear starts by hand instead of on the runway.
static func hand_launch_model(model: Dictionary) -> bool:
	return not model.is_empty() and model.get("landing_gear", {}).is_empty() \
		and not Propulsion.is_absent(model.get("propulsion", {}))


## D6e-R1: explicitly selected operating point, not an aircraft cruise-speed claim. D6e-R3 offers it to every
## fixed-wing airplane: the bounded six-axis solve (cruise_trim.gd) still refuses a launch whose 50 % equilibrium it
## cannot bracket, so support here means "this launch may be asked for", never "it exists".
static func half_power_supported(aircraft_id: String) -> bool:
	return not aircraft_id.is_empty() and not load("res://app_state/aircraft_catalog.gd").is_rotorcraft(aircraft_id)
