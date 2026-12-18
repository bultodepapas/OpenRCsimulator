## FWU-22/23 admissions (docs/research/fixed-wing-unification/FWU-22-23-hover-admissions.md): the propeller hub
## in-plane force on any rotor with shaft dynamics (glow installation, gas shaft, electric) and the propeller jet over
## the inboard wing with a tilted thrust axis on any tractor. Known answers come from the independent scripts in
## research/fixed-wing-unification/fwu22_23/ (no OpenRC code imported there).
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Prop := preload("res://physics/propulsion.gd")
const Wash := preload("res://physics/slipstream.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")

const EXTRA := "res://data/aircraft/gp_extra_300s_60.json"
const EP := "res://data/aircraft/extra_300_electric.json"
const GASSER := "res://data/aircraft/big_gasser_123.json"
const STIK := "res://data/aircraft/jensen_ugly_stik_60.json"
const P51 := "res://data/aircraft/p51d_mustang_120.json"
## wing_tube_check.py, composite Gauss with 4,000 panels per part: [Fx, Fy, Fz, Mx, My, Mz] about the CG.
const KNOWN := {
	"axial": [[0.0, 0.0, -0.3, 0.3, 0.0], [-4.566099380274302e-01, 0.0, -6.146842704217316e-01,
		-3.842537150344376e-01, 1.527904146476592e-02, 1.151850672848941e-02]],
	"extra_angles": [[0.5, 2.0, 0.0, 0.0, 0.0], [0.0, 0.0, -4.705698216928880e-01, 5.504105215868645e-03,
		4.705698216928893e-03, 0.0]],
	"tilted_swirl": [[-3.0, -4.0, 0.1, 0.2, 0.8], [5.093902092015579e-01, 0.0, 5.984235881751266e+00,
		1.376038090105091e+00, -7.003016300154374e-02, -7.726025024418606e-02]],
}

var _count := 0
var _failures := 0


func _initialize() -> void:
	_wing_known_answers()
	_hub_force_on_each_family()
	_admissions_and_refusals()
	if _failures > 0:
		printerr("FWU-22/23 hover admissions: %d/%d checks failed" % [_failures, _count])
		quit(1)
	else:
		print("FWU-22/23 hover admissions: %d checks passed" % _count)
		quit(0)


func _check(label: String, ok: bool, detail: String = "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _raw(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _q(value: Variant, unit: String) -> Dictionary:
	return {value = value, unit = unit, kind = "estimated", source = "FWU-22/23 test"}


## The synthetic geometry of wing_tube_check.py, holding exactly the fields the wing law reads.
func _synthetic(down_deg: float, right_deg: float) -> Dictionary:
	var down := deg_to_rad(down_deg)
	var right := deg_to_rad(right_deg)
	return {
		propulsion = {diameter = 0.3, axis = PackedFloat64Array([M.cos_(down)*M.cos_(right), M.cos_(down)*M.sin_(right), M.sin_(down)]),
			slipstream = {hub = PackedFloat64Array([-0.25, 0.01, 0.02]),
				wing_stations = PackedFloat64Array([0.04, 0.10, 0.70, 0.18, 0.30, 0.20])}},
		reference = {arp_le = PackedFloat64Array([0.08, 0.0, 0.01]), b = 1.6},
		cg_le = PackedFloat64Array([0.09, 0.005, -0.01]),
		envelope = {strip_slope = 5.0, CD90 = 1.2}, aero = {CLa = 5.0},
		surfaces = {wing_aileron_effectiveness = 0.5},
	}


func _static_increment(model: Dictionary, left: float, right: float, gamma: float, subdivisions: int) -> PackedFloat64Array:
	var out := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var state := PackedFloat64Array()
	state.resize(13)
	var zero := PackedFloat64Array([0.0, 0.0, 0.0])
	Wash._wing_increment(out, state, zero, {aileron_left = left, aileron_right = right}, model,
		{w = 12.0, u = 0.0, swirl = gamma, core = 0.045}, zero, 1.2, Callable(), subdivisions)
	return out


## FWU-23 known answers: tube centreline along the shaft, perpendicular occupancy, jet along the shaft, swirl about it.
func _wing_known_answers() -> void:
	for name: String in KNOWN:
		var args: Array = KNOWN[name][0]
		var expected: Array = KNOWN[name][1]
		var got := _static_increment(_synthetic(args[0], args[1]), args[2], args[3], args[4], 256)
		var scale := 0.0
		for value: float in expected: scale = maxf(scale, absf(value))
		var worst := 0.0
		for i in 6: worst = maxf(worst, absf(got[i] - float(expected[i])))
		_check("wing jet known answer " + name, worst <= 2e-6 * scale and got[1] == 0.0, "%s worst %s of %s" % [got, worst, scale])
		print("FWU23_KNOWN ", name, " ", got, " worst ", worst)
	# The tilted branch is continuous with the axial one: the change is first order in the tilt (no jump at the branch).
	var axial := _static_increment(_synthetic(0.0, 0.0), -0.3, 0.3, 0.4, 16)
	var gaps := []
	for tilt: float in [1e-7, 1e-9]:
		var almost := _static_increment(_synthetic(tilt, tilt), -0.3, 0.3, 0.4, 16)
		var gap := 0.0
		for i in 6: gap = maxf(gap, absf(axial[i] - almost[i]))
		gaps.append(gap)
	_check("tilted law continuous with the axial law", gaps[0] <= 1e-6 * absf(axial[2]) and gaps[1] <= gaps[0] / 20.0, str(gaps))
	# Right thrust carries the jet to the left: more lift on the left wing rolls right (Mx > 0) at zero control.
	var right := _static_increment(_synthetic(0.0, 3.0), 0.0, 0.0, 0.0, 16)
	var left := _static_increment(_synthetic(0.0, -3.0), 0.0, 0.0, 0.0, 16)
	_check("mirror thrust angles mirror the roll moment", absf(right[3] + left[3]) <= 1e-12 + 1e-9 * absf(right[3]) or right[3] == 0.0,
		"%s %s" % [right, left])


## FWU-22: the hub force per unit transverse speed is K = 1/2 rho A (Omega R) k4 at zero axial flow (Gill and D'Andrea;
## hub_force_check.py reproduces the Big Gasser's 0.507 N s/m) on a glow installation and an electric motor, and it opposes
## the motion (F . V < 0). Dynamics.evaluate applies it through each family's stage inflow.
func _hub_force_on_each_family() -> void:
	for path: String in [EXTRA, EP]:
		var raw := _raw(path)
		raw.propulsion.propeller.hover_h_force = _q(0.021, "1")
		var loaded := AD.validate_and_derive(raw)
		_check("hub force admitted: " + path, loaded.ok, str(loaded.get("errors", [])))
		if not loaded.ok: continue
		var model: Dictionary = loaded.model
		var prop: Dictionary = model.propulsion
		var rpm := 9000.0
		var rho := 1.225
		var tip: float = TAU*rpm/60.0*prop.diameter/2.0
		var expected: float = 0.5*rho*PI*prop.diameter*prop.diameter/4.0*tip*0.021
		# The force follows the crossflow in the disc plane, v - a (a . v), on a tilted shaft as well.
		var lateral := M.v3(0.0, 0.001, 0.0)
		var ax: PackedFloat64Array = Prop.axis(prop)
		var cross := M.sub(lateral, M.scale(ax, M.dot(lateral, ax)))
		var force := Prop.normal_force(lateral, rpm, prop, rho)
		var miss := M.norm(M.add(force, M.scale(cross, expected)))
		_check("Gill slope " + path, miss <= 1e-8*expected*M.norm(cross), "%s against %s" % [force, M.scale(cross, -expected)])
		_check("hub force dissipates: " + path, M.dot(force, lateral) < 0.0)
		var bare := _raw(path)
		bare.propulsion.propeller.erase("hover_h_force") # the Extra authors it since its FWU-22 adoption
		var stock: Dictionary = AD.validate_and_derive(bare).model
		var zero := M.v3(0.0, 0.0, 0.0)
		var d := {aileron_left = 0.0, aileron_right = 0.0, elevator = 0.0, rudder = 0.0}
		var state := RB.make_state(M.v3(0.0, 0.0, -50.0), M.v3(0.0, 0.5, 0.0), M.q_identity(), zero)
		var with: Dictionary = Dynamics.evaluate(state, model, d, rpm, rho, zero, 9.80665)
		var without: Dictionary = Dynamics.evaluate(state, stock, d, rpm, rho, zero, 9.80665)
		var added: float = with.propulsion_loads[1] - without.propulsion_loads[1]
		# Within 1 %: the blend keeps (t^2)(3 - 2t) of the table, and a tilted shaft sees a small axial flow.
		_check("stage hub force opposes a sideways drift: " + path, added < 0.0 and absf(added + 0.5*expected) <= 0.01*0.5*expected,
			"%s against %s" % [added, -0.5*expected])
		print("FWU22_HUB ", path.get_file(), " K_N_s_per_m ", expected, " stage_Fy_at_0.5 ", added)


func _refused(raw: Dictionary, label: String, needle: String) -> void:
	var result := AD.validate_and_derive(raw)
	var hit := false
	for error: String in result.get("errors", []):
		hit = hit or needle in error
	_check("refuses " + label, not result.ok and hit, str(result.get("errors", [])))


func _admissions_and_refusals() -> void:
	var stations := _q([0.0758, 0.262, 0.8042, 0.2886], "m")
	var extra := _raw(EXTRA)
	extra.propulsion.propeller.hover_h_force = _q(0.021, "1")
	extra.propulsion.propeller.slipstream.wing_stations = stations
	var loaded := AD.validate_and_derive(extra)
	_check("glow installation with hub force and tilted wing wake", loaded.ok and loaded.model.propulsion.slipstream.wing_stations.size() == 6,
		str(loaded.get("errors", [])))
	var ep := _raw(EP)
	ep.propulsion.propeller.thrust_angles = _q([1.0, 2.5], "deg")
	ep.propulsion.propeller.hover_h_force = _q(0.021, "1")
	ep.propulsion.propeller.slipstream.wing_stations = _q([0.0384, 0.1155, 0.5135, 0.18237], "m")
	loaded = AD.validate_and_derive(ep)
	_check("electric tractor with hub force and tilted wing wake", loaded.ok, str(loaded.get("errors", [])))
	var gasser := _raw(GASSER)
	gasser.propulsion.propeller.thrust_angles = _q([0.0, 2.5], "deg")
	loaded = AD.validate_and_derive(gasser)
	_check("Big Gasser may author right thrust", loaded.ok, str(loaded.get("errors", [])))
	# Kept refusals.
	var bare := _raw(EXTRA)
	bare.propulsion.propeller.erase("normal_force")
	bare.propulsion.propeller.hover_h_force = _q(0.021, "1")
	_refused(bare, "hub force without the normal-force table", "hover_h_force")
	var stik := _raw(STIK)
	stik.propulsion.propeller.hover_h_force = _q(0.021, "1")
	_refused(stik, "hub force on the prescribed-RPM route", "requires shaft dynamics")
	var transported := _raw(GASSER)
	transported.propulsion.propeller.slipstream.erase("propeller_sidewash")
	transported.propulsion.propeller.slipstream.erase("wing_stations")
	transported.propulsion.propeller.slipstream.transport_speed_floor = _q(0.5, "m/s")
	_refused(transported, "hub force with the transported wake", "transported slipstream does not support local shaft inflow")
	var aft := _raw(EXTRA)
	aft.propulsion.propeller.slipstream.wing_stations = stations
	aft.propulsion.propeller.slipstream.hub.value[0] = 0.1
	_refused(aft, "wing wake from a hub behind the reference point", "wing_stations: requires a propeller tractor hub")
	var plain := _raw(EXTRA)
	plain.propulsion.propeller.slipstream.erase("propeller_sidewash")
	plain.propulsion.propeller.slipstream.wing_stations = stations
	_refused(plain, "wing wake without the segmented wake", "wing_stations: requires propeller_sidewash")
	var twisted := _raw(P51)
	twisted.propulsion.propeller.slipstream.wing_stations = _q([0.12, 0.5, 1.0, 0.3], "m")
	_refused(twisted, "wing wake on a wing with strip incidence", "wing_stations: requires a propeller tractor hub")
	var flapped := twisted.duplicate(true)
	flapped.aero.surfaces.erase("wing_station_incidence")
	_refused(flapped, "wing wake on a flapped wing", "wing_stations: flaps inside the propeller jet are not supported")
