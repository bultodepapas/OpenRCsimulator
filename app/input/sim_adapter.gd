extends RefCounted
## D6-GP-08: USB adapters and transmitters made for RC simulators, recognised by the identity they report.
## A match only says "this is a radio, not a gamepad", so Controls offers radio calibration directly. It never supplies
## a mapping: channel order differs between units that share one identity, and calibration stays required.
## Sources and evidence for every entry: docs/research/controller-support-2026-12-31/README.md#recognised-devices

const JetiRadio := preload("res://input/jeti_radio.gd")

## USB pairs whose product is established. Chip makers' example pairs stay out on purpose, because unrelated boards use
## them too: 0483:5750 (FrSky Ethos, BetaFPV), 0483:5710 (OpenTX 2.2) and 2e3c:5750 (RadioMaster AX12) go by name.
const USB_PAIRS := {
	"1781:0898": "PhoenixRC adapter and its clones",
	"1781:0e56": "KMODEL / FeiYing G4-G7 adapter",
	"0b9b:4012": "Reflex XTR adapter and its clones",
	"2ca3:1021": "DJI FPV remote controller",
}
## Product or manufacturer names, lower case, matched as substrings.
const NAMES: PackedStringArray = ["phoenixrc", "phoenix rc", "kmodel", "reflex rc", "aerosim", "aerofly", "ikarus",
	"realflight", "interlink", "spektrum", "rc simulator", "rc-simulator", "pengfei model", "gold warrior", "khobby",
	"elrs", "expresslrs", "flyshark", "saili", "dji virtual joystick", "futaba", "radiolink", "graupner", "literadio"]


## vJoy, the virtual joystick that SmartPropoPlus and similar bridges feed from an old audio or PPM cable. The engine's
## mapping database lists it as a gamepad on Windows, which would arm a Mode 2 pad with the channels misplaced.
const VJOY_VENDOR := 0x1234
const VJOY_PRODUCT := 0xBEAD


## True for a simulator device that needs calibration. A device SDL presents as a standard gamepad is left alone,
## because it can fly without calibration; vJoy is the exception.
static func matches(info: Dictionary) -> bool:
	if JetiRadio.has_jeti_identity_claim(info):
		return false
	if JetiRadio.normalize_usb_id(info.get("vendor_id", -1)) == VJOY_VENDOR \
			and JetiRadio.normalize_usb_id(info.get("product_id", -1)) == VJOY_PRODUCT:
		return true
	if bool(info.get("known", false)):
		return false
	var vendor: int = JetiRadio.normalize_usb_id(info.get("vendor_id", -1))
	var product: int = JetiRadio.normalize_usb_id(info.get("product_id", -1))
	if vendor > 0 and product > 0 and USB_PAIRS.has("%04x:%04x" % [vendor, product]):
		return true
	for field: String in ["name", "raw_name", "manufacturer"]:
		var text := str(info.get(field, "")).to_lower()
		for token: String in NAMES:
			if token in text:
				return true
	return false
