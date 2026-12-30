# The aircraft catalog (EX-03, AV-03, P51-03, MENU-PLAN UI-05): the one place where an aircraft ID resolves to its physics
# data file, its visual builder and its anchors, so a flight never mixes one airplane's model with another's physics.
# Presentation and paths only: no physical parameter is copied here (they live in the data files).
# Paths are strings, not preloads: the simulation side reads `data` without loading render code.
extends RefCounted

## What the menu may offer: FLYABLE (the reference flight model: trimmed, regression-tested with golden flights and compared
## with independent data; pilot validation at Gate 2 still pending), EXPERIMENTAL (flies on a first, unvalidated physics
## estimate), PREVIEW (a visual model only: no flight data, Fly is refused).
const FLYABLE := "flyable"
const EXPERIMENTAL := "experimental"
const PREVIEW := "preview"

const DEFAULT_ID := "jensen-das-ugly-stik-60"
## Per-ID answers read from stock data files, which never change while the application runs.
static var _finite_fuel_cache := {}
static var _ground_start_cache := {}

## In menu order. `short_name` (UI-34b) is the one-line label for the Home card and catalog list; `name` stays complete in
## details and tooltips. `name` is a proper name and is not translated; `summary` and `status_note` are English source strings
## (tr() at the call site). `data` is "" for a preview. render/airplane.gd builds each ID with the model team's builder
## and knows its datum; tests/test_aircraft_catalog.gd checks that every ID builds and every flyable one trims.
const ENTRIES := [
	{
		id = "jensen-das-ugly-stik-60",
		visual_family = "jensen-das-ugly-stik-60",
		name = "Ugly Stick",
		short_name = "Ugly Stick",
		summary = "High-wing sport trainer · 1.52 m · .61 glow",
		status = FLYABLE,
		status_note = "Full-rudder sideslip and R02 yaw damping acceptance remain pending.",
		data = "res://data/aircraft/jensen_ugly_stik_60.json",
	},
	{
		# NITRO-61FX: the default Stik's own O.S. MAX-61FX on its APC 12x6, flown by the glow engine model.
		id = "stik-glow-61fx-2t",
		player_selectable = false,
		visual_family = "jensen-das-ugly-stik-60",
		name = "Ugly Stick · MAX-61FX",
		short_name = "Ugly Stick · 61FX",
		summary = "High-wing sport trainer · 1.52 m · .61 2-stroke glow",
		status = EXPERIMENTAL,
		status_note = "Experimental: the Stik's own O.S. MAX-61FX on the glow engine model; profile scaled from the MAX-55AX, not flight-validated.",
		data = "res://data/aircraft/stik_glow_61fx_2t.json",
	},
	{
		id = "stik-glow-55ax-2t",
		player_selectable = false,
		visual_family = "jensen-das-ugly-stik-60",
		name = "Ugly Stick · MAX-55AX",
		short_name = "Ugly Stick · 55AX",
		summary = "High-wing sport trainer · 1.52 m · .55 2-stroke glow",
		status = EXPERIMENTAL,
		status_note = "Experimental: inferred O.S. MAX-55AX 2-stroke installation and engine profile; not flight-validated.",
		data = "res://data/aircraft/stik_glow_55ax_2t.json",
	},
	{
		id = "stik-glow-fs64v-4t",
		player_selectable = false,
		visual_family = "jensen-das-ugly-stik-60",
		name = "Ugly Stick · FS-64V",
		short_name = "Ugly Stick · FS-64V",
		summary = "High-wing sport trainer · 1.52 m · .64 4-stroke glow",
		status = EXPERIMENTAL,
		status_note = "Experimental: inferred O.S. FS-64V 4-stroke installation and engine profile; not flight-validated.",
		data = "res://data/aircraft/stik_glow_fs64v_4t.json",
	},
	{
		id = "stik-electric-6s",
		visual_family = "stik-electric-6s",
		name = "Ugly Stick · Electric 6S",
		short_name = "Ugly Stick · 6S",
		summary = "High-wing sport trainer · 1.52 m · 6S electric",
		status = EXPERIMENTAL,
		status_note = "Experimental: estimated 6S electric conversion, not flight-validated. Battery and motor behavior require physical qualification.",
		data = "res://data/aircraft/stik_electric_6s.json",
		battery_data = "res://data/aircraft/battery/stik_electric_6s_pack.json",
		player_selectable = true,
	},
	{
		id = "gp-extra-300s-60",
		visual_family = "gp-extra-300s-60",
		name = "Great Planes Extra 300S .60",
		short_name = "Extra 300S",
		summary = "Low-wing aerobat · 1.63 m · .61 glow",
		status = EXPERIMENTAL,
		status_note = "Experimental finite MAX-61FX glow installation from the NITRO candidate profile; Extra-specific fuel-feed calibration is unavailable, and physical validation is pending.",
		data = "res://data/aircraft/gp_extra_300s_60.json",
	},
	{
		id = "extra-300-electric",
		visual_family = "extra-300-electric",
		name = "Extra 300 EP",
		short_name = "Extra 300 EP",
		summary = "Balsa aerobat · 1.03 m · 3S electric",
		status = EXPERIMENTAL,
		status_note = "Experimental Roger Hardie design. Mass, balance and aerodynamic response are estimates pending flight validation.",
		data = "res://data/aircraft/extra_300_electric.json",
		battery_data = "res://data/aircraft/battery/extra_300_electric_pack.json",
	},
	{
		id = "impulso-xl",
		visual_family = "impulso-xl",
		name = "Impulso XL",
		short_name = "Impulso XL",
		summary = "Lightweight 3D aerobat · 1.50 m · 6S electric",
		status = EXPERIMENTAL,
		status_note = "Experimental 3D aerobat. Mass distribution, aerodynamic response and battery losses are estimates pending flight tests.",
		data = "res://data/aircraft/impulso_xl.json",
		battery_data = "res://data/aircraft/battery/impulso_xl_pack.json",
	},
	{
		id = "big-gasser-123",
		visual_family = "big-gasser-123",
		name = "Big Gasser 123",
		short_name = "Big Gasser 123",
		summary = "Giant-scale aerobat · 2.64 m · 123 cc gasoline",
		status = EXPERIMENTAL,
		status_note = "Experimental: estimated gasoline aerobat with a 28×10 propeller; mass, handling and propulsion are not flight-validated.",
		data = "res://data/aircraft/big_gasser_123.json",
	},
	{
		# MGS-05: experimental Ultra Stick airframe with the owner's GP123 (MGS-D3).
		id = "mega-stick",
		visual_family = "mega-stick",
		name = "Mega Stick",
		short_name = "Mega Stick",
		summary = "Ultra Stick airframe · 2.06 m · 123 cc gasoline twin",
		status = EXPERIMENTAL,
		status_note = "Experimental: Ultra Stick 30cc-class airframe with a GP123 twin and 26×12 three-blade; mass, handling and propulsion are estimates, not flight-validated.",
		data = "res://data/aircraft/mega_stick.json",
		variant_label = "High wing",
		variant_thumbnail = "res://assets/aircraft/mega-stick/thumbnails/mega-stick.png",
		# XPL-03: what "Explore This Model" opens on Home, in tab order.
		exploration = [
			{label = "Airframe", path = "res://data/exploration/mega-stick.json"},
			{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
		],
	},
	{
		# MGS-16: shape variant of the Mega Stick; reached from Home through Variants, not the aircraft list.
		id = "mega-stick-low-wing",
		visual_family = "mega-stick-low-wing",
		name = "Mega Stick · low wing",
		short_name = "Mega Stick LW",
		summary = "Ultra Stick airframe, low wing · 2.07 m · 123 cc gasoline twin",
		status = EXPERIMENTAL,
		status_note = "Experimental shape variant: low wing on wing-mounted electric retracts; mass, handling and propulsion are estimates from the Mega Stick's, not flight-validated.",
		data = "res://data/aircraft/mega_stick_low_wing.json",
		variant_of = "mega-stick",
		variant_label = "Low wing",
		variant_thumbnail = "res://assets/aircraft/mega-stick/thumbnails/mega-stick-low-wing.png",
		exploration = [
			{label = "Airframe", path = "res://data/exploration/mega-stick-low-wing.json"},
			{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
		],
	},
	{
		# MGS-16: shape variant of the Mega Stick; reached from Home through Variants, not the aircraft list.
		id = "mega-stick-forward-sweep",
		visual_family = "mega-stick-forward-sweep",
		name = "Mega Stick · 5° forward sweep",
		short_name = "Mega Stick FS",
		summary = "Ultra Stick airframe, 5° forward-swept low wing · 2.07 m · 123 cc twin",
		status = EXPERIMENTAL,
		status_note = "Experimental shape variant: 5° forward-swept low wing on retracts; mass, handling and propulsion are estimates from the Mega Stick's, not flight-validated.",
		data = "res://data/aircraft/mega_stick_forward_sweep.json",
		variant_of = "mega-stick",
		variant_label = "5° forward sweep",
		variant_thumbnail = "res://assets/aircraft/mega-stick/thumbnails/mega-stick-forward-sweep.png",
		exploration = [
			{label = "Airframe", path = "res://data/exploration/mega-stick-forward-sweep.json"},
			{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
		],
	},
	{
		# MGS-16: shape variant of the Mega Stick; reached from Home through Variants, not the aircraft list.
		id = "mega-stick-aft-sweep",
		visual_family = "mega-stick-aft-sweep",
		name = "Mega Stick · 7.5° aft sweep",
		short_name = "Mega Stick AS",
		summary = "Ultra Stick airframe, 7.5° aft-swept low wing · 2.07 m · 123 cc twin",
		status = EXPERIMENTAL,
		status_note = "Experimental shape variant: 7.5° aft-swept low wing on retracts; mass, handling and propulsion are estimates from the Mega Stick's, not flight-validated.",
		data = "res://data/aircraft/mega_stick_aft_sweep.json",
		variant_of = "mega-stick",
		variant_label = "7.5° aft sweep",
		variant_thumbnail = "res://assets/aircraft/mega-stick/thumbnails/mega-stick-aft-sweep.png",
		exploration = [
			{label = "Airframe", path = "res://data/exploration/mega-stick-aft-sweep.json"},
			{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
		],
	},
	{
		# MGS-16: shape variant of the Mega Stick; reached from Home through Variants, not the aircraft list.
		id = "mega-stick-glider",
		visual_family = "mega-stick-glider",
		name = "Mega Stick · extended wing",
		short_name = "Mega Stick XW",
		summary = "Ultra Stick airframe, extended high wing · 3.07 m · 123 cc twin",
		status = EXPERIMENTAL,
		status_note = "Experimental shape variant: extended 3.07 m high wing; mass, handling and propulsion are estimates from the Mega Stick's, not flight-validated.",
		data = "res://data/aircraft/mega_stick_glider.json",
		variant_of = "mega-stick",
		variant_label = "Extended wing",
		variant_thumbnail = "res://assets/aircraft/mega-stick/thumbnails/mega-stick-glider.png",
		exploration = [
			{label = "Airframe", path = "res://data/exploration/mega-stick-glider.json"},
			{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
		],
	},
	{
		# MGS-16: shape variant of the Mega Stick; reached from Home through Variants, not the aircraft list.
		id = "mega-stick-biplane",
		visual_family = "mega-stick-biplane",
		name = "Mega Stick · biplane",
		short_name = "Mega Stick BP",
		summary = "Ultra Stick airframe, biplane · 2.07 m · 123 cc gasoline twin",
		status = EXPERIMENTAL,
		status_note = "Experimental shape variant: biplane (one equivalent wing in the flight model); mass, handling and propulsion are estimates from the Mega Stick's, not flight-validated.",
		data = "res://data/aircraft/mega_stick_biplane.json",
		variant_of = "mega-stick",
		variant_label = "Biplane",
		variant_thumbnail = "res://assets/aircraft/mega-stick/thumbnails/mega-stick-biplane.png",
		exploration = [
			{label = "Airframe", path = "res://data/exploration/mega-stick-biplane.json"},
			{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
		],
	},
	{
		id = "guaro3d-twin-porter",
		visual_family = "guaro3d-twin-porter",
		name = "Guaro3d Twin Porter RC",
		short_name = "Twin Porter RC",
		summary = "High-wing experimental twin · 1.60 m · 4S electric",
		status = EXPERIMENTAL,
		status_note = "Experimental RC estimate with combined-power propulsion; no individual engine failures or separate propeller contacts. 3D model by Luis Fernando Corado Granadillo (guaro3d).",
		data = "res://data/aircraft/guaro3d_twin_porter.json",
		battery_data = "res://data/aircraft/battery/guaro3d_twin_porter_pack.json",
	},
	{
		id = "p51d-mustang-120",
		visual_family = "p51d-mustang-120",
		name = "P-51D Mustang 1/4",
		short_name = "P-51D Mustang",
		summary = "Giant-scale warbird · 2.82 m · 120 cc gasoline",
		status = EXPERIMENTAL,
		status_note = "Experimental: estimated quarter-scale physics, not yet flight-tested.",
		data = "res://data/aircraft/p51d_mustang_120.json",
	},
	{
		# F4U-09: the author's g1.3 model (1:4.5, CARF-Models class) with a Moki S250 radial; historical name as the P-51
		# (owner decision F4U-13: no licence required).
		id = "f4u-corsair-250",
		visual_family = "f4u-corsair-250",
		name = "F4U-1D Corsair 1/4.5",
		short_name = "F4U Corsair",
		summary = "Giant-scale warbird · 2.78 m · Moki 250 radial",
		status = EXPERIMENTAL,
		status_note = "Experimental: estimated 1/4.5 physics (CARF-class kit, Moki S250 radial), not yet flight-tested. Runway or airborne start.",
		data = "res://data/aircraft/f4u_corsair_250.json",
	},
	{
		id = "sebart-avanti-s-a200-p100rx",
		visual_family = "sebart-avanti-s-a200-p100rx",
		name = "Vantage Jet",
		short_name = "Vantage Jet",
		summary = "Sport jet · 2.00 m · JetCat P100-RX turbine",
		status = EXPERIMENTAL,
		status_note = "Experimental: first physics estimate (turbine, kit and owner data), not yet flight-tested. Runway or airborne start.",
		data = "res://data/aircraft/sebart_avanti_s_a200.json",
	},
	{
		id = "a10-thunderbolt",
		visual_family = "a10-thunderbolt",
		name = "A-10 Thunderbolt II",
		short_name = "A-10 Thunderbolt II",
		summary = "Scale jet · 2.78 m · Twin JetCat P100-RX turbines",
		status = EXPERIMENTAL,
		status_note = "Experimental. The simulator combines thrust from both turbines. Mass distribution and handling are estimates pending flight tests.",
		data = "res://data/aircraft/a10_thunderbolt.json",
	},
	{
		# TT-06: the author's r1 glTF model (assets/aircraft/turbo-lumber-evolution), inspired by the E-flite Turbo Timber
		# Evolution. TT-07/08 estimated electric configuration.
		id = "turbo-lumber-evolution",
		visual_family = "turbo-lumber-evolution",
		name = "Turbo Lumber Evolution",
		short_name = "Turbo Lumber",
		summary = "High-wing STOL · 1.55 m · 4S electric",
		status = EXPERIMENTAL,
		status_note = "Experimental: estimated electric motor and borrowed propeller data. Fixed wheels, flaps up, assists off.",
		data = "res://data/aircraft/turbo_lumber_evolution.json",
		# BAT-13: the same airframe with a finite 4S LiPo class pack, ESC low-voltage cutoff and battery telemetry.
		battery_data = "res://data/aircraft/battery/turbo_lumber_evolution_4s_pack.json",
	},
	{
		# X8-09: the author's r4 model (assets/aircraft/skywalker-x8); NTNU Skywalker X8 flight-identified
		# aerodynamics on the tailless strip law (X8-04), elevon mixing (X8-03), pusher (X8-05), no landing gear, EPO
		# tolerant hull (X8-08). Display name selected by the owner (docs/X8-PLAN.md D1).
		id = "moonrunner-x99",
		visual_family = "moonrunner-x99",
		name = "MoonRunner X99",
		short_name = "MoonRunner X99",
		summary = "EPO flying wing · 2.12 m · 6S electric pusher",
		status = EXPERIMENTAL,
		status_note = "Experimental: NTNU flight-identified aerodynamics with an estimated electric drive; elevons, no landing gear (airborne start), tougher foam airframe. Not flight-validated.",
		data = "res://data/aircraft/moonrunner_x99.json",
		# The finite 6S 5000 mAh class pack is the default battery mode, as on the Turbo Lumber.
		battery_data = "res://data/aircraft/battery/moonrunner_x99_6s_pack.json",
	},
	{
		id = "xcell-60-research",
		vehicle = "rotorcraft",
		visual_family = "hx-700",
		name = "RC Helicopter Research Trainer",
		short_name = "X-Cell .60 Trainer",
		summary = "X-Cell reference physics · HX-700 visual",
		status = EXPERIMENTAL,
		status_note = "Experimental: X-Cell .60 reference physics with an HX-700 visual surrogate; ground pad or practice hover; not flight-validated.",
		data = "res://data/aircraft/xcell_60_research.json",
	},
]


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e in ENTRIES:
		out.append(e.id)
	return out


## Historical stock identity remains resolvable for frozen Workshop records.
static func canonical_id(id: String) -> String:
	return "moonrunner-x99" if id == "skywalker-x8" else id


static func has(id: String) -> bool:
	return ids().has(canonical_id(id))


## Stock player selection is separate from the complete technical/compatibility registry.
## Omitted metadata preserves existing entries, including previews and rotorcraft.
static func is_player_selectable(id: String) -> bool:
	var e := entry(canonical_id(id))
	return not e.is_empty() and bool(e.get("player_selectable", true))


static func player_entries() -> Array:
	return ENTRIES.filter(func(e: Dictionary) -> bool: return is_player_selectable(str(e.id)) and not e.has("variant_of"))


static func player_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e in player_entries():
		out.append(e.id)
	return out


## XPL-03: the exploration packs "Explore This Model" offers for `id`, as [{label, path}] ([] when it has none).
static func exploration_sources(id: String) -> Array:
	return entry(id).get("exploration", [])


## MGS-16: an entry with `variant_of` is a shape variant of another entry's airframe. Variants are selectable but
## stay out of the Home list (player_entries); Home reaches them through its Variants button.
static func variant_base(id: String) -> String:
	var base := str(entry(id).get("variant_of", ""))
	return base if not base.is_empty() else canonical_id(id)


## The airframe family of `id`, base first, then its variants in catalog order; [] for an airframe without variants.
static func variants(id: String) -> PackedStringArray:
	var base := variant_base(id)
	var out := PackedStringArray()
	for e in ENTRIES:
		if e.id == base or str(e.get("variant_of", "")) == base:
			out.append(e.id)
	return out if out.size() > 1 else PackedStringArray()


## Hidden/unknown origins must be resolved explicitly before navigation.
static func player_step(id: String, delta: int) -> String:
	var list := player_ids()
	var i := list.find(variant_base(id))
	return "" if i < 0 or list.is_empty() else list[posmod(i + delta, list.size())]


## Vehicle ownership is explicit where the catalog crosses into aircraft-only systems.
## Entries predating this field are airplanes.
static func is_rotorcraft(id: String) -> bool:
	return str(entry(id).get("vehicle", "airplane")) == "rotorcraft"


## Entries that carry flight data (never a PREVIEW): what physics, trace and session tests may load.
static func flyable_entries() -> Array:
	return ENTRIES.filter(func(e: Dictionary) -> bool: return e.status != PREVIEW and e.data != "")


## Flyable airplane configurations for airplane-only solvers and evidence loops.
static func airplane_flyable_entries() -> Array:
	return flyable_entries().filter(func(e: Dictionary) -> bool: return not is_rotorcraft(str(e.get("id", ""))))


## IDs of flyable_entries(), in menu order. Previews are skipped explicitly, never silently substituted.
static func flyable_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e in flyable_entries():
		out.append(e.id)
	return out


## IDs of airplane_flyable_entries(), in catalog order.
static func airplane_flyable_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e in airplane_flyable_entries():
		out.append(e.id)
	return out


## Unique visual families owned by the airplane model contract, including airplane previews.
static func airplane_visual_families() -> PackedStringArray:
	var out := PackedStringArray()
	for id in ids():
		if is_rotorcraft(id):
			continue
		var family := visual_family(id)
		if not out.has(family):
			out.append(family)
	return out


## The entry for `id`, or {} when unknown (callers must refuse it, never substitute another airplane).
static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == canonical_id(id):
			if id == "skywalker-x8":
				var historical: Dictionary = e.duplicate(true)
				historical.id = id
				historical.visual_family = id
				return historical
			return e
	return {}


## BAT-13 battery modes: "ideal" flies the aircraft's main data; "pack" flies its optional finite-pack data
## (same airframe and aircraft id, pack_ecm energy). Aircraft without battery data only offer "ideal".
## Owner decision 2026-10-19: the finite pack is the default wherever an aircraft provides it.
const BATTERY_MODES := ["ideal", "pack"]


static func battery_data(id: String) -> String:
	return str(entry(id).get("battery_data", ""))


## Whether the aircraft declares a finite fuel consumer, so a finite-store start fill applies.
## Stock data never changes while the application runs, so each answer is read once (UI-34c, UI-30 AS-8).
static func has_finite_fuel(id: String) -> bool:
	if not _finite_fuel_cache.has(id):
		_finite_fuel_cache[id] = _read_finite_fuel(id)
	return _finite_fuel_cache[id]


## Whether a runway start is supported (FlightSession validates the aircraft data's gear), cached per stock ID.
static func runway_supported(id: String) -> bool:
	return bool(_ground_starts(id).runway)


## X8-07: an airplane without landing gear starts by hand from the field instead of on the runway.
static func hand_launch_supported(id: String) -> bool:
	return bool(_ground_starts(id).hand_launch)


## Both ground-start answers come from one load of the data file.
static func _ground_starts(id: String) -> Dictionary:
	if not _ground_start_cache.has(id):
		_ground_start_cache[id] = load("res://sim/flight_session.gd").ground_start_support(id)
	return _ground_start_cache[id]


## The one-line label for the Home card and catalog list; falls back to the full name.
static func short_name(id: String) -> String:
	var e := entry(id)
	return str(e.get("short_name", e.get("name", "")))


static func _read_finite_fuel(id: String) -> bool:
	if not can_fly(id) or is_rotorcraft(id):
		return false
	var path: String = str(entry(id).get("data", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (raw is Dictionary and raw.get("capabilities") is Dictionary):
		return false
	return str(raw.capabilities.get("energy", "")) in ["finite_glow_fuel", "finite_liquid_fuel"]


static func default_battery_mode(id: String) -> String:
	return "pack" if has_battery_mode(id, "pack") else "ideal"


static func has_battery_mode(id: String, mode: String) -> bool:
	return mode == "ideal" and has(id) or mode == "pack" and can_fly(id) and not battery_data(id).is_empty()


## Physics data path for a flight. Callers must check has_battery_mode() first; unknown modes return "".
static func data_for(id: String, mode: String = "ideal") -> String:
	if not has_battery_mode(id, mode):
		return ""
	return battery_data(id) if mode == "pack" else str(entry(id).get("data", ""))


static func can_fly(id: String) -> bool:
	var e := entry(id)
	return not e.is_empty() and e.status != PREVIEW and e.data != ""


## Physical configurations may share an authored visual family. Unknown IDs never borrow a default model.
static func visual_family(id: String) -> String:
	return str(entry(id).get("visual_family", ""))


## The next (step +1) or previous (step -1) ID in menu order, wrapping around.
static func step(id: String, delta: int) -> String:
	var list := ids()
	var i := list.find(canonical_id(id))
	return list[posmod((i if i >= 0 else 0) + delta, list.size())]
