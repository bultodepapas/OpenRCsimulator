extends SceneTree
## D6-GP-08: which devices count as radios, and what survives a firmware update or a crash while saving.
const Service := preload("res://input/controller_service.gd")
const Profile := preload("res://input/controller_profile.gd")
const SimAdapter := preload("res://input/sim_adapter.gd")
const PATH := "user://controller_compatibility_test.cfg"
const GUID := "0300abcd09120000544f000011020000"
var checks := 0
var failures := 0


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func device(id: int, name: String, vendor: int, product: int, known := false, guid := "") -> Dictionary:
	var info := {"id": id, "guid": guid if guid else "guid-%d" % id, "name": name, "raw_name": name, "known": known,
		"vendor_id": vendor, "product_id": product, "connected": true, "platform": "Windows", "backend": "SDL3"}
	var kind := Service.identified_kind(info)
	if not kind.is_empty(): info["kind"] = kind
	return info


func service_for(observed: Array) -> Service:
	var service := Service.new()
	service.store = Service.Store.new(PATH, PATH + ".legacy")
	service.enumerate_devices = func() -> Array: return observed
	service.refresh()
	return service


func clean() -> void:
	var path := ProjectSettings.globalize_path(PATH)
	DirAccess.remove_absolute(path + Service.Store.LOCK_SUFFIX + "/" + Service.Store.LOCK_OWNER)
	for suffix in ["", ".tmp", ".rollback", Service.Store.LOCK_SUFFIX]:
		DirAccess.remove_absolute(path + suffix)


func _initialize() -> void: _run.call_deferred()


func _run() -> void:
	clean()
	_recognition()
	_selection()
	_firmware_update()
	_two_profiles()
	_abandoned_lock()
	clean()
	print("Controller compatibility: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _recognition() -> void:
	for radio in [["PxRC PhoenixRC USB Interface", 0x1781, 0x0898], ["GOLD WARRIOR SIM", 0x1781, 0x0898],
			["KMODEL Simulator - G4-G7 and Above Controller", 0x1781, 0x0e56], ["Reflex RC-controller Interface", 0x0b9b, 0x4012],
			["PengFei Model RC Simulator - G4.5+G5+G5.5+G6 Controller", 1, 2], ["SPEKTRUM RECEIVER", 1, 2],
			["InterLink Elite", 1, 2], ["AeroSIM RC v2", 1, 2], ["ELRS Joystick", 0xe502, 0xbbab], ["FrSky Taranis Joystick", 0x0483, 0x5710],
			["FLYSHARK AX12 Joystick", 0x2e3c, 0x5750],
			["DJI Virtual Joystick", 0x2ca3, 0x1021]]:
		check("recognised as a radio: " + radio[0], Service.identified_kind(device(0, radio[0], radio[1], radio[2])) == "radio")
	check("the USB pair alone is enough", SimAdapter.matches({"vendor_id": "0x1781", "product_id": "0x0898"}))
	for other in [["Logitech Extreme 3D", 0x046d, 0xc215], ["USB Joystick", 0x0079, 0x0006],
			["STM32 Custom HID", 0x0483, 0x5750], ["STM32 Joystick", 0x0483, 0x5710], ["T.16000M", 0x044f, 0xb10a], ["", 0, 0]]:
		check("left alone: " + other[0], Service.identified_kind(device(0, other[0], other[1], other[2])).is_empty())
	check("vJoy never flies as a ready gamepad", SimAdapter.matches(device(0, "vJoy", 0x1234, 0xbead, true)))
	check("a device SDL knows as a gamepad stays a gamepad", not SimAdapter.matches(device(0, "Reflex RC-controller Interface", 0x0b9b, 0x4012, true)))
	check("a JETI claim stays under the JETI rule", not SimAdapter.matches(device(0, "JETI Spektrum", 0x1781, 0x0898)))


func _selection() -> void:
	var adapter := device(3, "KMODEL Simulator", 0x1781, 0x0e56)
	var service := service_for([adapter])
	check("an adapter alone is selected", service.registry.selected_device_id("flight") == 3)
	service.free()
	service = service_for([adapter, device(5, "Xbox Controller", 0x045e, 0x0b12, true)])
	check("an uncalibrated adapter does not displace a ready gamepad", service.registry.selected_device_id("flight") == 5)
	service.free()


func _firmware_update() -> void:
	_shared_serial()
	clean()
	var before := device(0, "OpenTX RM Boxer Joystick", 0x1209, 0x4f54, false, GUID)
	var updated := device(0, "OpenTX RM Boxer Joystick", 0x1209, 0x4f54, false, GUID.left(24) + "1202" + GUID.right(4))
	var store := Service.Store.new(PATH, PATH + ".legacy")
	var saved := Profile.defaults("radio", "radio_custom")
	saved.name = "Boxer"
	saved.association = {"guid": GUID, "vendor_id": 0x1209, "product_id": 0x4f54}
	check("radio profile saves", store.save_profile(saved).ok)
	check("the same radio matches", store.match_profile(before, [before]).get("name", "") == "Boxer")
	check("a firmware update keeps the profile", store.match_profile(updated, [updated]).get("name", "") == "Boxer")
	var twin := updated.merged({"id": 1}, true)
	check("two updated twins stay ambiguous", store.match_profile(updated, [updated, twin]).is_empty())
	check("an old and an updated twin: the exact one keeps it", store.match_profile(before, [before, updated]).get("name", "") == "Boxer")
	check("and the updated one does not take it", store.match_profile(updated, [before, updated]).is_empty())
	var driver := device(0, "Boxer", 0x1209, 0x4f54, false, GUID.left(24) + "1202" + "7801")
	check("another driver is another axis order", store.match_profile(driver, [driver]).is_empty())
	var bluetooth := device(0, "Boxer", 0x1209, 0x4f54, false, "0500" + GUID.substr(4, 20) + "1202" + GUID.right(4))
	check("another bus is another axis order", store.match_profile(bluetooth, [bluetooth]).is_empty())
	var second := saved.duplicate(true)
	second.profile_id = "22222222-2222-4222-8222-222222222222"
	second.association.guid = GUID.left(24) + "1302" + GUID.right(4)
	check("second version profile saves", store.save_profile(second).ok)


## Duplicating a profile, or creating a second one, must not leave the controller without any at the next launch.
func _two_profiles() -> void:
	clean()
	var info := device(0, "Fixture radio", 0x1209, 0x4f54, false, GUID)
	var store := Service.Store.new(PATH, PATH + ".legacy")
	var first := Profile.defaults("radio", "radio_custom")
	first.name = "First"
	first.association = {"guid": GUID, "vendor_id": 0x1209, "product_id": 0x4f54}
	var second := first.duplicate(true)
	second.profile_id = "22222222-2222-4222-8222-222222222222"
	second.name = "Second"
	var other := first.duplicate(true)
	other.profile_id = "33333333-3333-4333-8333-333333333333"
	other.name = "Other radio"
	other.association = {"guid": GUID.left(8) + "0a00000001000000" + GUID.right(8), "vendor_id": 10, "product_id": 1}
	for profile in [first, second, other]: check("saves " + profile.name, store.save_profile(profile).ok)
	check("the last saved profile loads", store.match_profile(info, [info]).get("name", "") == "Second")
	check("saving the first again makes it the active one", store.save_profile(first).ok
		and store.match_profile(info, [info]).get("name", "") == "First")
	check("every profile is kept", store.profiles_for_device(info).size() == 2 and store.load_all().profiles.size() == 3)
	var service := service_for([info])
	check("a relaunch flies with it", service.registry.selected_device_id("flight") == 0 and service.profile_for_device(0).get("name", "") == "First")
	service.free()
	# Two radios of one model, of which only one reports its own serial number. The other one's profile was saved last.
	clean()
	var numbered := info.merged({"serial_number": "A-1"})
	first.association["serial_number"] = "A-1"
	check("both sibling profiles save", store.save_profile(first).ok and store.save_profile(second).ok)
	check("a radio with a serial number loads its own profile", store.match_profile(numbered, [numbered]).get("name", "") == "First")
	check("its sibling loads the other", store.match_profile(info, [info]).get("name", "") == "Second")


## On Linux most EdgeTX radios report one serial number, so it must not link a profile to another model.
func _shared_serial() -> void:
	var boxer := device(0, "OpenTX RM Boxer Joystick", 0x1209, 0x4f54, false, GUID).merged({"serial_number": "00000000001B"})
	var tx16s := device(0, "OpenTX RM TX16S Joystick", 0x1209, 0x4f54, false, "03001234" + GUID.substr(8)).merged({"serial_number": "00000000001B"})
	var store := Service.Store.new(PATH, PATH + ".legacy")
	var saved := Profile.defaults("radio", "radio_custom")
	saved.name = "Boxer"
	saved.association = {"guid": GUID, "vendor_id": 0x1209, "product_id": 0x4f54, "serial_number": "00000000001B"}
	check("a profile saved with the shared serial still matches", store.save_profile(saved).ok
		and store.match_profile(boxer, [boxer]).get("name", "") == "Boxer")
	check("another EdgeTX model does not take its calibration", store.match_profile(tx16s, [tx16s]).is_empty())
	var service := service_for([boxer])
	check("the registry drops the shared serial", service.registry.device_for_id(0).serial_number.is_empty()
		and service.profile_for_device(0).get("name", "") == "Boxer")
	service.free()


## A crash while saving leaves the lock directory. Reading goes on once it is old; saving still needs the player.
func _abandoned_lock() -> void:
	clean()
	var radio := device(0, "OpenTX RM Boxer Joystick", 0x1209, 0x4f54, false, GUID)
	var store := Service.Store.new(PATH, PATH + ".legacy")
	var saved := Profile.defaults("radio", "radio_custom")
	saved.name = "Boxer"
	saved.association = {"guid": GUID, "vendor_id": 0x1209, "product_id": 0x4f54}
	check("profile saves", store.save_profile(saved).ok)
	check("a second instance takes the lock", store.acquire_write().ok)
	var service := service_for([radio])
	check("a fresh lock blocks reading", service.registry.selected_device_id("flight") == -1 and service.profile_for_device(0).is_empty())
	service.store.unix_now = func() -> float: return Time.get_unix_time_from_system() + Service.Store.ABANDONED_LOCK_SECONDS + 5.0
	service.refresh()
	check("an abandoned lock does not take the radio away", service.registry.selected_device_id("flight") == 0
		and service.profile_for_device(0).get("name", "") == "Boxer")
	check("saving stays refused", not service.store.save_profile(saved).ok)
	check("the lock itself is untouched", DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(PATH) + Service.Store.LOCK_SUFFIX))
	check("no read permission is left behind", service.store._read_depth == 0)
	store.release_write()
	check("saving works again after release", service.store.save_profile(saved).ok)
	service.free()
