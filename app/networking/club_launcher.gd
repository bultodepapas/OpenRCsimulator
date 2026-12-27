## MP-PUB-02b. Keep the invitation and controller selection in this launcher
## only. Each Join gets a new transport, scene, session and readiness check.
extends Node

signal finished(reason: String)

const ClubFlight := preload("res://networking/club_flight.gd")
const Lobby := preload("res://ui/multiplayer/club_lobby.gd")

var lobby := Lobby.new()
var flight: ClubFlight
var _work := ""
var _directory := ""
var _device := -1
var _runway := false
var _quitting := false
var _from_home := false


func _init(home_work := "") -> void:
	_work = home_work


func open_from_home() -> void:
	_from_home = true
	launch(_work, OS.get_environment("OPENRC_MP_INVITATION"))
	lobby.exit_button.text = tr("Back to Home")


func closing_application() -> bool:
	return _quitting


func launch(work: String, directory := "", runway := false, device := -1) -> void:
	_work = work
	_directory = directory
	_runway = runway
	_device = device
	add_child(lobby)
	lobby.join_requested.connect(_join)
	lobby.exit_requested.connect(_back)
	_open("")


func _back() -> void:
	if not flight and not _quitting:
		finished.emit("")


func _open(reason: String, return_home := false) -> void:
	flight = null
	if _quitting or return_home:
		finished.emit(reason)
		return
	get_window().title = "OpenRC   ·   Club field"
	lobby.open(_directory, _runway, _device, reason)


func _join(directory: String, runway: bool, device: int) -> void:
	if flight or _quitting:
		return
	_directory = directory
	_runway = runway
	_device = device
	if not ClassDB.class_exists("OpenRCClubClient"):
		_open("The optional Club client is unavailable.")
		return
	var client: RefCounted = ClassDB.instantiate("OpenRCClubClient")
	var reason: String = client.join(directory, _work, ClubFlight.MANIFEST)
	if not reason.is_empty():
		_open(reason)
		return
	flight = ClubFlight.new()
	flight.finished.connect(_release, CONNECT_ONE_SHOT)
	flight.end_cancelled.connect(func() -> void: _quitting = false)
	add_child(flight)
	flight.start(client, runway, device)


func _release(reason: String) -> void:
	# The old scene must restore the local track preference and release
	# controller subscriptions before another Join becomes available.
	var return_home := _from_home and reason.is_empty() and flight._started_at >= 0
	flight.tree_exited.connect(_open.bind(reason, return_home), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	flight.queue_free()


func request_end() -> void:
	if _quitting:
		return
	_quitting = true
	if flight:
		flight.request_end()
	else:
		finished.emit("")
