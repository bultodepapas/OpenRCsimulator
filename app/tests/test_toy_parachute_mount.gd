## TPD-02b. Check the aircraft datum and nominal three-wheel stance without building a scene.
extends SceneTree

const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const StikGeometry := preload("res://aircraft/ugly_stik_geometry.gd")
const MustangGeometry := preload("res://aircraft/p51d_geometry.gd")
const CORSAIR := "f4u-corsair-250"
const MINIMUM := {
	"jensen-das-ugly-stik-60": 0.8, "stik-electric-6s": 0.8,
	"stik-glow-61fx-2t": 0.8, "stik-glow-55ax-2t": 0.8, "stik-glow-fs64v-4t": 0.8,
	"gp-extra-300s-60": 0.95, "turbo-lumber-evolution": 0.95,
	"p51d-mustang-120": 0.9, "sebart-avanti-s-a200-p100rx": 0.8, "f4u-corsair-250": 0.6,
	"mega-stick": 0.7, "mega-stick-glider": 0.7, "mega-stick-low-wing": 0.6, "mega-stick-forward-sweep": 0.6,
	"mega-stick-aft-sweep": 0.6, "mega-stick-biplane": 0.6, "big-gasser-123": 0.75,
	"impulso-xl": 0.9, "a10-thunderbolt": 0.8,
}

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var recipes := {}
	for id: String in MINIMUM:
		var stock := Mount.resolve(id)
		_check(id + " distinct checkpoint", not stock.is_empty() and not recipes.has(stock.recipe))
		if stock.is_empty():
			continue
		recipes[stock.recipe] = true
		_aircraft(id, stock)
	for id: String in ["extra-300-electric", "guaro3d-twin-porter", "moonrunner-x99", "unknown", ""]:
		_check(id + " no fallback", Mount.resolve(id).is_empty())
	for invalid: float in [NAN, INF, -INF, -1.0, 0.0, 5.01]:
		_check("invalid build", Mount.resolve(CORSAIR, invalid).is_empty())
	_check("sub-millimetre scale difference pins a distinct recipe",
		Mount.resolve(CORSAIR, 1.0000000001).recipe != Mount.resolve(CORSAIR, 1.0000000002).recipe)
	var stik := Mount.resolve(Mount.STIK)
	_check("original Stik seat and sill", stik.mount_aft == 0.226 and stik.mount_up == -0.087752 \
		and stik.exit_up == Mount.EXIT_UP and stik.pod_scale == 1.0)
	var corsair := Mount.resolve(CORSAIR)
	_check("F4U fuselage station", corsair.mount_aft == 0.155 and corsair.pod_scale == 1.4 \
		and absf(corsair.mount_up + 0.21204) < 1e-12)
	for count in range(1, 5):
		for i in count:
			var z := Mount.station(i, count)
			_check("centred roll inside sill", absf(z) + 0.022 <= 0.092 and z == -Mount.station(count - 1 - i, count))
			if i:
				_check("separate rolls", absf(z - Mount.station(i - 1, count) - 0.046) < 1e-12)
	for i in 12:
		_check("a full pod shares four places", Mount.station(i, 12) == Mount.station(i % 4, 4))
	print("Toy parachute mounts: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _aircraft(id: String, stock: Dictionary) -> void:
	var family := Catalog.visual_family(id)
	var folder := "aircraft_model_overlays" if family == "stik-electric-6s" else "aircraft_models"
	var visual: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s/%s.json" % [folder, family]))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.entry(id).data))
	var wheels: Array = data.landing_gear.contacts
	var main: Array = wheels[0].position.value
	var third: Array = wheels[2].position.value
	var slope: float = (third[2] - main[2]) / (third[0] - main[0])
	_check(id + " too small", Mount.resolve(id, MINIMUM[id] - 0.001).is_empty())
	for scale: float in [MINIMUM[id], 1.0, 1.2, 1.7, 5.0]:
		var fit := Mount.resolve(id, scale)
		_check(id + " admitted", not fit.is_empty())
		if fit.is_empty():
			continue
		_check(id + " datum", absf(fit.le - visual.datum.model_z_le * scale) < 1e-12 \
			and absf(fit.thrust - visual.datum.model_y_thrust * scale) < 1e-12)
		_check(id + " scale once", fit.mount_aft == stock.mount_aft * scale \
			and fit.pod_scale == clampf(stock.pod_scale * scale, 1.0, 1.4))
		_check(id + " fixed toy radius", absf(fit.mount_up - fit.exit_up - 0.035 * fit.pod_scale - 0.035) < 1e-12)
		# Both ends of the closed shell above a plane through the unloaded contacts.
		# This is a geometry fixture, not a suspension or terrain qualification.
		for end: float in [-0.1075, 0.1075]:
			var aft: float = fit.mount_aft + end * fit.pod_scale
			var ground: float = fit.thrust + main[2] * scale + slope * (aft - fit.le - main[0] * scale)
			_check(id + " ground gap", fit.mount_up - 0.035 * fit.pod_scale - ground > 0.030)
		var front: float = fit.mount_aft - 0.1075 * fit.pod_scale
		if family in [Mount.STIK, "stik-electric-6s"]:
			_check("behind gear strap", front > StikGeometry.DATA.equipment.main_strap.root_rear_z * scale)
		elif id == "p51d-mustang-120":
			var back: float = fit.mount_aft + 0.1075 * fit.pod_scale
			_check("ahead of well doors", back < MustangGeometry.DATA.gear.well_doors.z0 * scale)
		elif id == "turbo-lumber-evolution":
			_check("behind crossed cables and legs", front > 0.066 * scale)
		# Every retracting wheel stays 10 cm (at stock size) away from the pod, gear up, down and moving.
		for wheel: Dictionary in wheels.filter(func(w: Dictionary) -> bool: return w.has("retraction_path")):
			var path: Array = wheel.retraction_path.value
			var clear := true
			for i in range(0, path.size(), 3):
				clear = clear and (absf(path[i + 1]) * scale > 0.054 * fit.pod_scale + 0.10 * scale \
					or absf(path[i] * scale + fit.le - fit.mount_aft) > 0.1075 * fit.pod_scale + 0.10 * scale)
			_check("%s pod clear of the moving %s wheel" % [id, wheel.name], clear)
