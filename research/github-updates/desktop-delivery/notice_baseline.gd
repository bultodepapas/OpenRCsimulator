# DT-UPD-04a diagnostic for the unmodified 3c42d699 behavior.
# Observations include defects. Replace those expectations when the UI is fixed.
extends SceneTree

const Shell := preload("res://app_root.gd")
const Checker := preload("res://app_state/update_checker.gd")
const Policy := preload("res://app_state/update_check.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Lock := preload("res://app_state/preferences_file.gd")
const FakeReleases := preload("res://tests/fake_releases.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Card := preload("res://ui/update_notice.gd")
const A := "v0.5.4"
const B := "v0.5.5"
const ZIP := "openrc-simulator-v0.5.4-linux-x86_64.zip"

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _observe(label: String, matched: bool) -> void:
	if matched:
		print("OBSERVED ", label)
	else:
		failures += 1
		printerr("BASELINE CHANGED ", label)


func _answer(node: Node, tag: String, assets: Array) -> void:
	var page := Policy.RELEASES_PAGE + "/tag/" + tag
	var response := JSON.stringify([{tag_name = tag, html_url = page, assets = assets}])
	node._on_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), response.to_utf8_buffer())


func _run() -> void:
	var cache := "user://dt-notice-probe-%s-%s.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(cache):
		quit(2)
		return
	var shell := Shell.new() # Outside tree. No application startup or real browser.
	var checker := Checker.new()
	checker.state_path = cache
	checker.running_version = "0.5.3"
	checker.automatic = false
	checker.platform = "linux"
	checker.now_unix = 100000
	checker.update_available.connect(shell._on_update_available)
	checker.update_withdrawn.connect(shell._on_update_withdrawn)
	root.add_child(checker)
	var card := Card.new()
	var links: Array[String] = []
	shell.open_url = func(url: String) -> int:
		links.append(url)
		return OK
	card.download_requested.connect(shell._on_update_download)
	var asset := {name = ZIP, size = 12345}
	_answer(checker, A, [])
	card.show_release(shell._update_info)
	card.download_button.pressed.emit()
	_observe("no_package still offers Download and requests the release page",
			checker.status().kind == Policy.STATUS_NO_PACKAGE and card.download_button.text == "Download"
			and not card.download_button.disabled and links == [Policy.RELEASES_PAGE + "/tag/" + A])
	_answer(checker, A, [asset])
	_observe("same tag gains ZIP, status updates but Home model retains no package",
			checker.status().kind == Policy.STATUS_AVAILABLE and checker.status().size == 12345
			and shell._update_info.package == "" and shell._update_info.size == 0)
	var other := Checker.new()
	other.state_path = cache
	other.running_version = checker.running_version
	other.platform = "windows"
	other.url = "http://127.0.0.1/unused"
	other.automatic = false
	root.add_child(other)
	_observe("same build and channel reuse the Linux hint for a different platform and source",
			other.status().kind == Policy.STATUS_AVAILABLE and other.state.latest_package == ZIP)
	other.free()
	shell._on_update_later(A)
	_answer(checker, B, [])
	_answer(checker, A, [asset])
	_observe("Later A, then B, then only A retains withdrawn B in the Home model",
			checker.status().version == "0.5.4" and shell._update_info.get("tag", "") == B)
	_answer(checker, A, [asset, asset])
	_observe("duplicate packages drop the offer for this platform",
			checker.status().kind == Policy.STATUS_NO_PACKAGE)
	_answer(checker, A, [asset])
	checker._on_completed(HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray(), PackedByteArray())
	_observe("cached available status coexists with a subsequent HTTP 403",
			checker.status().kind == Policy.STATUS_AVAILABLE and checker.status().last_status == "http 403")
	checker.set_channel("preview")
	checker._on_completed(HTTPRequest.RESULT_SUCCESS, 304, PackedStringArray(), PackedByteArray())
	_observe("unconditional 304 after channel reset can report Current without a cached response",
			checker.state.etag == "" and checker.status().kind == Policy.STATUS_CURRENT)
	card.free()
	checker.free()
	shell.free()
	var removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(cache))
	if removed != OK:
		failures += 1
	await _locked_preferences(cache)
	quit(0 if failures == 0 else 1)


# Use an isolated data root. Start the real Home route with a loopback server only.
func _locked_preferences(cache: String) -> void:
	var profile := cache + ".preferences"
	if FileAccess.file_exists(profile) or FileAccess.file_exists(cache):
		failures += 1
		return
	var prefs := Preferences.load_from(profile)
	prefs.check_updates = false
	if Preferences.save_to(profile, prefs) != OK or Preferences.load_from(profile).check_updates:
		failures += 1
		return
	var server := FakeReleases.new()
	if not server.start("[]") or Lock._acquire(profile) != OK:
		server.stop()
		failures += 1
		return
	var ui := UiDriver.new(self)
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = profile
	app.update_state_path = cache
	app.update_check_url = server.url()
	app.update_running_version = "0.5.3"
	root.add_child(app)
	await ui.settle()
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 15000:
		server.poll()
		await process_frame
		if not server.requests.is_empty() and app.update_checker != null and not app.update_checker.is_checking():
			break
	var fallback := not bool(app.preferences.writable) and bool(app.preferences.check_updates)
	await ui.close_app(app)
	Lock._release(profile)
	server.stop()
	_observe("locked opted-out preferences with a due cache trigger one automatic loopback request",
			fallback and server.requests.size() == 1 and not Preferences.load_from(profile).check_updates)
	for path in [profile, cache]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			failures += 1
