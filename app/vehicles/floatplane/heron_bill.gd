extends Node
## The airplane accident report on the Heron. Same ledger, prices, card and saved report as every other airplane;
## this node only connects them to the floatplane session. It reads accepted contacts and never writes to the flight.

signal restart_requested
signal home_requested

const Incident := preload("res://economy/incident.gd")
const Catalog := preload("res://economy/catalog.gd")
const Routes := preload("res://economy/routes.gd")
const Settlement := preload("res://economy/settlement.gd")
const Report := preload("res://ui/accident_report.gd")
const Session := preload("res://sim/floatplane_session.gd")
const RB := preload("res://physics/rigid_body.gd")
## The activity keeps its key line at the bottom of the screen.
const HINT_HEIGHT := 80.0

var incident := Incident.new()
var card := Report.new()
var _session: Session
var _aircraft_id := ""
var _contract := {}
var _rest_since := -1.0
var _presenting_live := false
var _settled := false


## Null when the player or a caller turned accident reports off.
static func create(host: Node, session: Session, aircraft_id: String, enabled := true, archive_path := "") -> Node:
	if not enabled or "--accident-report=off" in OS.get_cmdline_user_args():
		return null
	var bill: Node = load("res://vehicles/floatplane/heron_bill.gd").new()
	bill.name = "HeronBill"
	bill._session = session
	bill._aircraft_id = aircraft_id
	bill.card.exit_text = bill.tr("Quit") if host.vehicle_id.is_empty() or not host.has_home else bill.tr("Return to Home")
	if not archive_path.is_empty():
		bill.incident.archive_path = archive_path
	host.add_child(bill)
	return bill


func _ready() -> void:
	incident.async_archive = true
	incident.async_valuation = true
	_begin()
	card.name = "AccidentReport"
	card.bottom_inset = HINT_HEIGHT
	add_child(card)
	incident.assessment_changed.connect(func(report: Dictionary, terminal: bool) -> void:
		card.show_assessment(report, terminal, _presenting_live))
	card.restart_requested.connect(restart_requested.emit)
	card.options_requested.connect(home_requested.emit)
	card.archive_retry_requested.connect(func() -> void:
		if incident.retry_last_archive() == OK:
			card.mark_archive_saved())
	card.costing_mode_requested.connect(func(mode: String) -> void: incident.set_costing_mode(mode))
	card.purchase_package_requested.connect(func(id: String) -> void: incident.set_purchase_package(id))
	_session.contact_events_changed.connect(_on_contacts)
	var archived := incident.load_archive()
	if not archived.is_empty():
		card.show_archived(archived)
	elif not incident.archive_load_error.is_empty():
		card.show_archive_unavailable()


func _exit_tree() -> void:
	if is_instance_valid(_session) and _session.contact_events_changed.is_connected(_on_contacts):
		_session.contact_events_changed.disconnect(_on_contacts)
	incident.archive_with_status()


func _begin() -> void:
	_session.cost_observations_enabled = true
	# The keel points are added to the running session, after the contract of the bare airplane.
	_contract = _session.contact_contract()
	_contract.hull_probes = _session._contact_bindings.hull_probes.duplicate(true)
	var source_hash := str(_session.aircraft.get("input_identity", {}).get("sha256", ""))
	incident.begin_with_catalog(Routes.with_float_points(Catalog.load_for(_aircraft_id, source_hash), _contract),
		_aircraft_id, source_hash)
	_rest_since = -1.0
	_settled = false


func _on_contacts() -> void:
	incident.observe(_session.contact_events(), _contract, not _session.crash.is_empty())


## Call after the session went back to its start. The finished bill stays readable behind a small button.
func restarted() -> void:
	var previous := incident.archive_with_status()
	_begin()
	card.clear_report()
	if not previous.report.is_empty():
		card.show_archived(previous.report, previous.error == OK)


## Once per frame. Prices are worked out on a worker thread.
func update(on_water: bool) -> void:
	_presenting_live = true
	incident.evaluate_in_background()
	_presenting_live = false
	incident.flush()
	if incident.terminal or not incident.has_damage():
		return
	var state: PackedFloat64Array = _session.sim.state
	var speed := sqrt(state[RB.VEL] ** 2 + state[RB.VEL + 1] ** 2 + state[RB.VEL + 2] ** 2)
	var rate := sqrt(state[RB.RATE] ** 2 + state[RB.RATE + 1] ** 2 + state[RB.RATE + 2] ** 2)
	if not Settlement.is_stable(on_water, speed, rate):
		_rest_since = -1.0
		_settled = false
		card.dismiss_settled()
		return
	var now: float = _session.sim.time()
	if _rest_since < 0.0 or now < _rest_since:
		_rest_since = now
	if not _settled and now - _rest_since >= Settlement.REQUIRED_STABLE_S and not incident.valuation_in_flight():
		_settled = true
		card.show_settled(incident.report)
