## The fitted load and its paint are independent choices for each vehicle.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const LOADS := {"both": "2 bombs + 4 rockets", "bombs": "2 bombs", "rockets": "4 rockets"}
const DEFAULT_SKIN := "show"
const SKINS := {
	"show": "Original",
	"field": "Tactical",
	"classic": "Classic racing",
	"sunset": "Cinema sunset",
	"cat": "Black cat",
	"fallout": "Radioactive",
	"nova": "Supernova",
}

# Visual fits measured on the stock models. Positive-X shoe origins in model mm,
# mirrored at assembly. Bomb, inner rocket, outer rocket. Each sits under a fixed
# panel, away from the propeller arcs, retracts, struts and control hinges.
const STIK := {scale = 0.60, seats = [Vector3(350, 7.3, -42), Vector3(496, 26, -42), Vector3(626, 32.5, -42)]}
const BLIMP := preload("res://vehicles/airship/airship_catalog.gd").STOCK_ID
const FITS := {
	# Rigid carriers without wings use a removable crossbar. Its underside
	# sets the shoe height. Leave room for the skids and vectoring propellers.
	"hx-700": {scale = 0.52, rack = Vector3(0, 105, -44), spans = [142, 210, 270]},
	BLIMP: {scale = 1.0, rack = Vector3(0, -545, -1140), spans = [165, 305, 430]},
	"jensen-das-ugly-stik-60": STIK,
	"stik-electric-6s": STIK,
	"gp-extra-300s-60": {scale = 0.62, seats = [
		Vector3(380, -114.4, -6), Vector3(500, -100.7, -4), Vector3(620, -99, -9)]},
	"extra-300-electric": {scale = 0.40, seats = [
		Vector3(245, -39.6, 66), Vector3(320, -30.8, 61), Vector3(395, -29.5, 58)]},
	"impulso-xl": {scale = 0.56, seats = [
		Vector3(324, -62.2, 379), Vector3(479, -50.2, 379), Vector3(610, -48.5, 379)]},
	"big-gasser-123": {scale = 0.98, seats = [
		Vector3(650, -97.7, 166), Vector3(845, -75.9, 154), Vector3(1040, -73.3, 148)]},
	"mega-stick": {scale = 0.78, seats = [
		Vector3(452, -86.4, 130), Vector3(605, -71.6, 130), Vector3(811, -71.6, 130)]},
	"mega-stick-low-wing": {scale = 0.78, seats = [
		Vector3(460, -86.2, 136), Vector3(602, -71.4, 136), Vector3(755, -71.4, 136)]},
	"mega-stick-forward-sweep": {scale = 0.78, seats = [
		Vector3(460, -86.5, 95), Vector3(602, -71.7, 83), Vector3(755, -71.7, 70)]},
	"mega-stick-aft-sweep": {scale = 0.78, seats = [
		Vector3(460, -86.2, 187), Vector3(602, -71.4, 205), Vector3(755, -71.3, 226)]},
	"mega-stick-glider": {scale = 0.95, seats = [
		Vector3(690, -98.1, 127), Vector3(880, -80, 127), Vector3(1080, -80, 127)]},
	"mega-stick-biplane": {scale = 0.78, seats = [
		Vector3(460, -86.5, 125), Vector3(602, -71.7, 125), Vector3(755, -71.7, 125)]},
	"guaro3d-twin-porter": {scale = 0.52, seats = [
		Vector3(452, -45.7, 82), Vector3(553, -35.3, 80), Vector3(654, -34.9, 79)]},
	"p51d-mustang-120": {scale = 1.0, seats = [
		Vector3(692, -208.3, 227), Vector3(917, -164.5, 221), Vector3(1110, -143.4, 215)]},
	"f4u-corsair-250": {scale = 1.0, seats = [
		Vector3(720, -246.7, 200), Vector3(900, -192.9, 200), Vector3(1080, -156.9, 200)]},
	"sebart-avanti-s-a200-p100rx": {scale = 0.74, seats = [
		Vector3(520, -60.5, 279), Vector3(649, -40.4, 292), Vector3(778, -32.5, 355)]},
	# Three outboard pylons per side. The shoe corners meet the lip and the centre meets the projecting pad.
	"a10-thunderbolt": {scale = 0.90, seats = [
		Vector3(572.9, -140.4, 146.3), Vector3(759.9, -102.5, 164.6), Vector3(935.1, -83.1, 173.8)]},
	"turbo-lumber-evolution": {scale = 0.53, seats = [
		Vector3(342, 66.2, 70), Vector3(493, 80.9, 70), Vector3(650, 87, 70)]},
	"moonrunner-x99": {scale = 0.72, seats = [
		Vector3(460, -49.3, 228), Vector3(600, -29.3, 274), Vector3(740, -24.2, 287)]},
}


static func fit(id: String) -> Dictionary:
	return FITS.get(BLIMP if id == BLIMP else Catalog.visual_family(Catalog.canonical_id(id)), {})


static func offered(id: String) -> bool:
	return not fit(id).is_empty()


static func valid(id: Variant, choice: Variant) -> bool:
	return id is String and choice is String and LOADS.has(choice) and offered(id)


static func valid_skin(id: Variant, skin: Variant) -> bool:
	return id is String and skin is String and SKINS.has(skin) and offered(id)
