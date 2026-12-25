# Generated from assets/aircraft/p51d-mustang-120/appearance.json; edit that source.
# Finish parameters only (artistic estimate); p51d_finish.gd hands them to the skin shaders.
extends RefCounted

const DATA := {
	"id": "p51d-mustang-120-natural-metal-v3",
	"kind": "estimated",
	"source": "V08 2026-10-06, V16 2026-12-25. Natural-metal P-51D finish. Cowl joints, Dzus fasteners and the perforated filter plate traced on North American drawing S100 (cowl side view) and checked against walkaround photos. Other skin joints read from the side and plan views of the public line drawing (references/p51-mustang/drawings/p51d_line_drawing_commons.png), scaled on overall length and checked against the fuselage stations of AN 01-60JE-4 page 14 (tail joint: station 248 = 1.112 m); access covers from AN 01-60JE-2 figure 50. Frames are the printed stations. The wing is smoother and duller than the fuselage because the real wing skin was filled, sanded and sprayed silver; colours, tones and roughness are read from ground photos. Artistic estimate: no photo pixels are copied.",
	"purpose": "The skin should read as riveted aluminium panels, not grey plastic, in the inspector and in flight, with no textures and no TIME in the shader. Joints are drawn as lines and separate the panel tones; frames and ribs only show as rivet rows.",
	"colors": {
		"aluminium": "#c9ccd1",
		"aluminium_dark": "#9b9fa4",
		"wing_aluminium": "#b9bdc2",
		"panel_line": "#5a5f66",
		"rivet": "#7a7f86",
		"olive": "#3f4a2a",
		"yellow": "#e8b900",
		"red": "#b0121a",
		"glass": "#1c2733"
	},
	"metal": {
		"metallic": 0.62,
		"roughness_range": [
			0.26,
			0.42
		],
		"tone_variation": 0.9,
		"mottle": 0.025,
		"wing_metallic": 0.45,
		"wing_roughness_range": [
			0.4,
			0.46
		]
	},
	"panel_lines": {
		"width_m": 0.0014,
		"darkening": 0.8,
		"rivet_pitch_m": 0.0125,
		"rivet_radius_m": 0.0008,
		"rivet_darkening": 0.45
	},
	"fuselage": {
		"major_z_m": [
			0.1079,
			0.2539,
			0.3142,
			0.3824,
			0.4486,
			0.5379
		],
		"pitch_m": 0.10155,
		"pitch_from_z_m": 0.6045,
		"dividers_zy_m": {
			"firewall": [
				0.0061,
				-0.1834,
				0.0814,
				0.1412
			],
			"cabin": [
				0.308,
				-0.063,
				0.308,
				0.081
			],
			"tail": [
				1.112,
				-0.2,
				1.112,
				0.2
			],
			"cowl_upper": [
				-0.4402,
				0.0219,
				0.0558,
				0.0371
			],
			"cowl_lower": [
				-0.4373,
				-0.0712,
				0.031,
				-0.059
			],
			"longeron_upper": [
				0.308,
				0.054,
				1.112,
				0.069
			],
			"longeron_lower": [
				0.308,
				-0.063,
				1.112,
				-0.049
			]
		},
		"joints_zy_m": [
			[
				-0.441,
				0.0475,
				0.0619,
				0.0629
			],
			[
				-0.1533,
				0.0307,
				-0.1541,
				0.0563
			],
			[
				-0.439,
				-0.018,
				0.0474,
				-0.0031
			],
			[
				-0.2526,
				-0.1193,
				-0.2127,
				-0.0649
			],
			[
				-0.2858,
				-0.1656,
				-0.2526,
				-0.1193
			],
			[
				-0.2746,
				-0.1504,
				0.0067,
				-0.186
			],
			[
				-0.1249,
				-0.1682,
				-0.1249,
				-0.0638
			],
			[
				0.571,
				-0.137,
				0.571,
				-0.26
			],
			[
				0.745,
				-0.143,
				0.745,
				-0.26
			],
			[
				0.848,
				-0.057,
				0.848,
				-0.26
			],
			[
				1.027,
				-0.052,
				1.027,
				-0.26
			],
			[
				1.112,
				0.142,
				1.64,
				0.074
			]
		],
		"filter_plate_zy_m": [
			-0.3113,
			-0.1169,
			0.045,
			0.0202
		],
		"filter_holes": [
			8,
			4,
			0.003
		],
		"covers_zy_m": [
			[
				0.93,
				-0.022,
				0.016,
				0.013
			],
			[
				1.283,
				0.006,
				0.013,
				0.013
			],
			[
				1.47,
				-0.02,
				0.013,
				0.012
			],
			[
				0.7,
				-0.078,
				0.018,
				0.013
			]
		],
		"filter_tilt_deg": 11.25,
		"fasteners": {
			"radius_m": 0.0023,
			"row_offset_m": 0.0056,
			"divider_spacing_m": {
				"firewall": -0.037,
				"cabin": 0,
				"tail": 0,
				"cowl_upper": 0.044,
				"cowl_lower": 0.03,
				"longeron_upper": 0,
				"longeron_lower": 0
			},
			"joint_spacing_m": [
				0,
				-0.022,
				0,
				0.024,
				0.024,
				0.03,
				0.04,
				0,
				0,
				0,
				0,
				0
			]
		}
	},
	"wing": {
		"rib_pitch_m": 0.095,
		"spar_chord_fractions": [
			0.25,
			0.63
		],
		"rib_from_span_m": 0.26,
		"joint_spans_m": [
			0.152,
			0.469,
			1.199
		],
		"joint_chord_fraction": 0.31,
		"gun_bay_span_chord": [
			0.469,
			0.896,
			0.31,
			0.55
		],
		"tank_door_span_chord": [
			0.11,
			0.57,
			0.33,
			0.62
		],
		"servo_covers_span_z_m": [
			0.995,
			0.2723,
			0.6092,
			0.3064
		],
		"servo_cover_half_m": [
			0.0255,
			0.04
		]
	},
	"tail": {
		"pitch_m": 0.08,
		"spar_fraction": 0.3,
		"stab_joint_span_m": 0.443,
		"stab_joint_chord_fraction": 0.13,
		"fin_joint_zy_m": [
			-0.181,
			0.098,
			-0.02,
			0.419
		],
		"stab_cover_span_z_m": [
			0.104,
			-0.063
		],
		"servo_cover_half_m": [
			0.0255,
			0.032
		]
	}
}
