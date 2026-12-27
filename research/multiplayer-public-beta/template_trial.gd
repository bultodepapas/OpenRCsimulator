## MP-PUB-00b. Isolated release-template probe with a real Club worker.
extends Node

var client: RefCounted
var mode: String
var submitted := false
var deadline: int


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.has_feature("editor") or OS.is_debug_build() or args.size() != 4 \
			or ClassDB.class_exists("OpenRCClubClient"):
		get_tree().quit(1)
		return
	mode = args[0]
	var descriptor := OS.get_executable_path().get_base_dir().path_join("codec.gdextension")
	if mode == "offline":
		_finish(not FileAccess.file_exists(descriptor))
		return
	var started := Time.get_ticks_usec()
	if GDExtensionManager.load_extension(descriptor) != GDExtensionManager.LOAD_STATUS_OK:
		get_tree().quit(1)
		return
	client = ClassDB.instantiate("OpenRCClubClient")
	print("MP-PUB first load and client creation usec=", Time.get_ticks_usec() - started)
	if not client or not client.start(int(args[1]), args[2], args[3], "127.0.0.1"):
		_finish(false)
		return
	deadline = Time.get_ticks_msec() + 10000


func _process(_delta: float) -> void:
	if not client:
		return
	var state: Dictionary = client.poll()
	if not state.error.is_empty():
		_finish(mode != "valid" and not submitted and state.subject == 0 \
				and state.error == "Could not verify the relay or invitation.")
	elif mode != "valid" and (state.synced or state.subject != 0):
		_finish(false)
	elif state.admitted:
		_finish(mode == "valid" and submitted and state.confirmed_hold_tick == 0)
	elif state.synced and not submitted:
		submitted = client.submit({
			"status": "held", "generation": 1, "epoch": 1, "tick": 0,
			"capture_usec": client.elapsed_usec(),
			"position": PackedFloat64Array([60, -40, -30]),
			"attitude": PackedFloat64Array([1, 0, 0, 0]), "rpm": 0.0,
			"surfaces": {"aileron_right": 0.0, "aileron_left": 0.0, "elevator": 0.0, "rudder": 0.0}
		})
		if not submitted:
			_finish(false)
	elif Time.get_ticks_msec() >= deadline:
		_finish(false)


func _finish(ok: bool) -> void:
	if client:
		client.stop()
		client = null
	print("MP-PUB release template ", mode, " ok=", ok)
	get_tree().quit(0 if ok else 1)
