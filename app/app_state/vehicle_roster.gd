# Home vehicle roster: what Home's catalog offers, in menu order. The stock aircraft come first (the aircraft catalog,
# app_state/aircraft_catalog.gd, stays airplanes and helicopters only: physics, trim, Workshop and flight preparation
# read it), then vehicles with dedicated activities, including the unpowered trainer. AppRoot starts their sessions.
# Roster ids are the vehicles' native ids; test_home_vehicle_roster.gd checks they never collide with aircraft ids.
# `name` is a proper name (not translated); `short_name`, `summary` and `status_note` are English source strings.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const GroundCatalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")
const MultirotorCatalog := preload("res://vehicles/multirotor/multirotor_catalog.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const Manta := preload("res://data/boats/manta_720.gd")
const Glider := preload("res://vehicles/glider/glider_visual.gd")

const GLIDER := "glider"
const AIRCRAFT := "aircraft"
const GROUND := "ground"
const MULTIROTOR := "multirotor"
const AIRSHIP := "airship"
const BOAT := "boat"
const BOAT_ID := Manta.SPRINT
const BOAT_IDS := [BOAT_ID, Manta.ELECTRIC, Manta.NITRO]
const BOAT_SCENE := "res://vehicles/boat/boat_scene.gd"
const FLOATPLANE := "floatplane"
const HERON_SCENE := "res://vehicles/floatplane/heron.gd"
const HERON_NOTE := "Experimental floatplane with estimated handling. Single-player only on calm Club lake water."

## Dedicated activities follow the stock aircraft. Every activity is experimental.
const ACTIVITIES := [
	{
		id = Glider.ID, family = GLIDER,
		name = "OpenRC Soaring Trainer", short_name = "Soaring Trainer",
		summary = "Unpowered glider · 1.8 m span · keyboard · flat training field",
		status_note = "Experimental glider with estimated mass distribution and aerodynamics. Practice a glide, hand launch or thermal flight on a dedicated field.",
	},
	{
		id = "openrc-fpv5-x1", family = MULTIROTOR,
		name = MultirotorCatalog.DISPLAY_NAME, short_name = MultirotorCatalog.DISPLAY_NAME,
		summary = "FPV racing quad · 5 in propellers · 6S electric",
		status_note = "Experimental: estimated FPV quad physics from component data; not flight-validated.",
	},
	{
		id = "rc-blimp-5m", family = AIRSHIP,
		name = "RC blimp (experimental)", short_name = "RC blimp",
		summary = "RC blimp · 5 m envelope · electric vectored rotors",
		status_note = "Experimental: estimated buoyancy and hull aerodynamics; not flight-validated. Wind and start are chosen in the blimp menu.",
	},
	{
		id = "mt8-bisonte", family = GROUND,
		name = "Bisonte MT8", short_name = "Bisonte MT8",
		summary = "RC monster truck · electric 4WD",
		status_note = "Experimental: estimated electric 4WD model; mass, suspension and tires are estimates, not measured. The car setup opens before you drive.",
	},
	{
		id = "monster-car-2", family = GROUND,
		name = "MONSTER CAR 2", short_name = "MONSTER CAR 2",
		summary = "RC monster truck · nitro 4WD",
		status_note = "Experimental: supplied nitro 4WD estimate; engine, clutch, fuel and tires are simulated estimates, not measured. The car setup opens before you drive.",
	},
	{
		id = "sendero-318", family = GROUND,
		name = "Sendero 318", short_name = "Sendero 318",
		summary = "1:10 RC crawler · electric 4WD · optional pickup body",
		status_note = "Experimental crawler with estimated tires and gearing. The displayed solid axles follow four independent wheel contacts.",
	},
	{
		id = "neve-360", family = GROUND,
		name = "Névé 360 Trail", short_name = "Névé 360 Trail",
		summary = "Tracked RC vehicle · twin brushless motors · 2S electric",
		status_note = "Experimental tracked vehicle with estimated traction and suspension. Steer at a standstill to pivot in place.",
	},
	{
		id = BOAT_ID, family = BOAT,
		name = "OpenRC Sprint 460", short_name = "Sprint 460",
		summary = "RC speedboat · 460 mm deep-V · 3S electric",
		status_note = "Experimental boat with estimated handling. Single-player only on the Club lake.",
	},
	{
		id = Manta.ELECTRIC, family = BOAT,
		name = "OpenRC Manta 720 Electric", short_name = "Manta 720 Electric",
		summary = "RC tunnel racer · 720 mm · 4S electric",
		status_note = "Experimental boat with estimated handling. Single-player only on the Club lake.",
	},
	{
		id = Manta.NITRO, family = BOAT,
		name = "OpenRC Manta 720 Nitro", short_name = "Manta 720 Nitro",
		summary = "RC tunnel racer · 720 mm · two-stroke nitro",
		status_note = "Experimental boat with estimated handling. Single-player only on the Club lake.",
	},
	{
		id = "heron-110-g30", family = FLOATPLANE, name = "Heron 110 Gasoline", short_name = "Heron 110 G30",
		summary = "Twin floats · 2.79 m span · 30 cc gasoline", status_note = HERON_NOTE,
	},
	{
		id = "heron-110-n120", family = FLOATPLANE, name = "Heron 110 Nitro", short_name = "Heron 110 N120",
		summary = "Twin floats · 2.79 m span · 1.20 glow", status_note = HERON_NOTE,
	},
	{
		id = "heron-110-e6s", family = FLOATPLANE, name = "Heron 110 Electric", short_name = "Heron 110 E6S",
		summary = "Twin floats · 2.79 m span · 6S electric", status_note = HERON_NOTE,
	},
]


## Every Home-selectable id: the stock aircraft, then the activities.
static func ids() -> PackedStringArray:
	var out := Catalog.player_ids()
	for entry: Dictionary in ACTIVITIES:
		out.append(entry.id)
	return out


## The ids `--vehicle=<id>` accepts. The blimp and the FPV quad have routes of their own.
static func launch_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for entry: Dictionary in ACTIVITIES:
		if entry.family in [GROUND, BOAT, FLOATPLANE]:
			out.append(entry.id)
	return out


static func has(id: String) -> bool:
	return Catalog.is_player_selectable(id) or is_activity(id)


## True for a vehicle that Home starts as an activity.
static func is_activity(id: String) -> bool:
	return not activity(id).is_empty()


## The activity entry for `id`, or {} (an aircraft or an unknown id).
static func activity(id: String) -> Dictionary:
	for entry: Dictionary in ACTIVITIES:
		if entry.id == id:
			return entry
	return {}


static func family(id: String) -> String:
	return str(activity(id).get("family", AIRCRAFT if Catalog.has(id) else ""))


## The Home entry for any roster id, shaped like an aircraft catalog entry ({} when unknown).
static func entry(id: String) -> Dictionary:
	var found := activity(id)
	if not found.is_empty():
		var shaped: Dictionary = found.duplicate()
		shaped.status = Catalog.EXPERIMENTAL
		return shaped
	return Catalog.entry(id) if Catalog.is_player_selectable(id) else {}


static func short_name(id: String) -> String:
	var found := entry(id)
	return str(found.get("short_name", found.get("name", "")))


## The next (+1) or previous (-1) roster id, wrapping; "" for an id outside the roster.
static func step(id: String, delta: int) -> String:
	var list := ids()
	var index := list.find(Catalog.variant_base(id)) # MGS-16: a variant steps from its base airframe's place
	return "" if index < 0 or list.is_empty() else list[posmod(index + delta, list.size())]


static func uses_stock_paints(id: String) -> bool:
	return family(id) in [GROUND, MULTIROTOR, GLIDER, BOAT, FLOATPLANE]


## Skins of a vehicle that has paint choices, as livery-picker choices [{id, label}]; [] for the others.
## Stock paint families list the delivered paint first as id "".
static func skin_choices(id: String) -> Array:
	if uses_stock_paints(id):
		return VehiclePaint.choices(id)
	if family(id) != AIRSHIP:
		return []
	var out: Array = []
	for skin: Dictionary in AirshipCatalog.skins():
		out.append({id = str(skin.id), label = str(skin.name)})
	return out


## The skin id that is actually flown for `wanted` (the default skin for an unknown one).
static func resolve_skin(id: String, wanted: String) -> String:
	if uses_stock_paints(id):
		return VehiclePaint.resolve(id, wanted)
	if family(id) != AIRSHIP:
		return ""
	return wanted if AirshipCatalog.contains(wanted) else AirshipCatalog.DEFAULT_SKIN


## The roster's activity ids must stay distinct from every aircraft id (stock and technical) and must name an
## installed vehicle; returns the problems found.
static func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	for entry: Dictionary in ACTIVITIES:
		var id: String = entry.id
		if Catalog.has(id):
			errors.append("activity id collides with an aircraft id: " + id)
		var installed := false
		match str(entry.family):
			GLIDER: installed = id == Glider.ID and FileAccess.file_exists(Glider.DATA_PATH)
			GROUND: installed = GroundCatalog.contains(id)
			MULTIROTOR: installed = MultirotorCatalog.contains(id)
			BOAT: installed = id in BOAT_IDS and ResourceLoader.exists(BOAT_SCENE)
			FLOATPLANE: installed = ResourceLoader.exists(HERON_SCENE) and FileAccess.file_exists(
				"res://data/floatplanes/" + id.replace("-", "_") + ".json")
			AIRSHIP: installed = AirshipCatalog.is_stock_id(id)
		if not installed:
			errors.append("activity id names no installed vehicle: " + id)
	for id: String in GroundCatalog.IDS:
		if not is_activity(id):
			errors.append("RC car missing from the Home roster: " + id)
	return errors
