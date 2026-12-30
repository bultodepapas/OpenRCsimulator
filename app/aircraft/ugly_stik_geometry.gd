# Generated from assets/aircraft/ugly-stik-60/geometry.json; edit that source.
# Visual geometry only. Every group has provenance in DATA.evidence.
extends RefCounted

const DATA := {
	"id": "jensen-60-nitro-61-v3",
	"units": "m",
	"axes": {
		"nose": "-Z",
		"right": "+X",
		"up": "+Y"
	},
	"datum": "Visual assembly origin near wing quarter chord; NOT a measured CG",
	"engine_class": ".61 nitro",
	"deferred_variants": [
		"mini",
		"giant"
	],
	"wing": {
		"span": 1.524,
		"chord": 0.3048,
		"root_y": 0.051,
		"leading_z": -0.115,
		"dihedral_deg": 2.86,
		"hinge_fraction": 0.88807069,
		"aileron_inner": 0.136515,
		"aileron_outer": 0.762,
		"tip_start": 0.688779,
		"section": [
			[
				0.0,
				0.0
			],
			[
				0.000782401,
				0.004173432
			],
			[
				0.003129603,
				0.008534666
			],
			[
				0.007041606,
				0.013083702
			],
			[
				0.01251841,
				0.01782054
			],
			[
				0.03092784,
				0.0320286
			],
			[
				0.04933726,
				0.04476391
			],
			[
				0.08615611,
				0.06139801
			],
			[
				0.15979381,
				0.07257489
			],
			[
				0.23343152,
				0.076388
			],
			[
				0.30706922,
				0.07578285
			],
			[
				0.41752577,
				0.07119323
			],
			[
				0.52798233,
				0.05923985
			],
			[
				0.63843888,
				0.04728647
			],
			[
				0.74889543,
				0.02944207
			],
			[
				0.82253314,
				0.02073677
			],
			[
				0.87407953,
				0.0147167
			],
			[
				0.88807069,
				0.00825415
			],
			[
				1.0,
				0.0
			],
			[
				0.88807069,
				-0.00794615
			],
			[
				0.82253314,
				-0.01387295
			],
			[
				0.74889543,
				-0.02210432
			],
			[
				0.63843888,
				-0.03297863
			],
			[
				0.52798233,
				-0.04458931
			],
			[
				0.41752577,
				-0.05546361
			],
			[
				0.30706922,
				-0.06412879
			],
			[
				0.23343152,
				-0.06646914
			],
			[
				0.15979381,
				-0.06439124
			],
			[
				0.08615611,
				-0.04979492
			],
			[
				0.04933726,
				-0.03771031
			],
			[
				0.03092784,
				-0.02761793
			],
			[
				0.01251841,
				-0.01678918
			],
			[
				0.007041606,
				-0.012978526
			],
			[
				0.003129603,
				-0.008910111
			],
			[
				0.000782401,
				-0.004583936
			]
		],
		"tip_le_span": 0.699948,
		"hinge_gap": 0.0016,
		"inboard_gap": 0.0015
	},
	"fuselage_stations": [
		[
			-0.291276,
			0.039116,
			0.037926,
			-0.049958
		],
		[
			-0.153862,
			0.048514,
			0.0458,
			-0.051482
		],
		[
			-0.096712,
			0.050292,
			0.038942,
			-0.05199
		],
		[
			0.016318,
			0.05207,
			0.03183,
			-0.052752
		],
		[
			0.192848,
			0.051689,
			0.043514,
			-0.052752
		],
		[
			0.317308,
			0.047752,
			0.035132,
			-0.052498
		],
		[
			0.477328,
			0.0381,
			0.013542,
			-0.05199
		],
		[
			0.600518,
			0.02633,
			-0.002206,
			-0.051482
		],
		[
			0.791018,
			0.008128,
			-0.031162,
			-0.051228
		]
	],
	"tail": {
		"y": -0.04564,
		"hinge_z": 0.801178,
		"span": 0.5588,
		"stab_outline": [
			[
				-0.27305,
				0.0
			],
			[
				-0.2667,
				-0.029972
			],
			[
				-0.254,
				-0.085852
			],
			[
				-0.2413,
				-0.141986
			],
			[
				-0.2159,
				-0.146558
			],
			[
				0.2159,
				-0.146558
			],
			[
				0.2413,
				-0.141986
			],
			[
				0.254,
				-0.085852
			],
			[
				0.2667,
				-0.029972
			],
			[
				0.27305,
				0.0
			]
		],
		"elevator_outline": [
			[
				-0.27305,
				0
			],
			[
				-0.2794,
				0.025908
			],
			[
				-0.2794,
				0.03048
			],
			[
				-0.2775,
				0.035
			],
			[
				-0.27305,
				0.03683
			],
			[
				-0.19939,
				0.03556
			],
			[
				0.19939,
				0.03556
			],
			[
				0.27305,
				0.03683
			],
			[
				0.2775,
				0.035
			],
			[
				0.2794,
				0.03048
			],
			[
				0.2794,
				0.025908
			],
			[
				0.27305,
				0
			]
		],
		"elevator_scallops": {
			"count_per_side": 4,
			"pitch_m": 0.04572,
			"depth_m": 0.0045
		},
		"fin_outline": [
			[
				0.028956,
				-0.19177
			],
			[
				0.050292,
				-0.19685
			],
			[
				0.065532,
				-0.19812
			],
			[
				0.080772,
				-0.19558
			],
			[
				0.096012,
				-0.1905
			],
			[
				0.111252,
				-0.18288
			],
			[
				0.126492,
				-0.17272
			],
			[
				0.141732,
				-0.16002
			],
			[
				0.156972,
				-0.14478
			],
			[
				0.170942,
				-0.127
			],
			[
				0.182372,
				-0.10922
			],
			[
				0.193802,
				-0.08382
			],
			[
				0.200914,
				-0.05842
			],
			[
				0.206248,
				-0.03302
			],
			[
				0.209296,
				-0.0127
			],
			[
				0.208788,
				0.0
			],
			[
				0.0,
				0.0
			]
		],
		"rudder_outline": [
			[
				0.208788,
				0.0
			],
			[
				0.20574,
				0.02032
			],
			[
				0.198882,
				0.04064
			],
			[
				0.187452,
				0.06096
			],
			[
				0.168402,
				0.0762
			],
			[
				0.146812,
				0.0889
			],
			[
				0.121412,
				0.09906
			],
			[
				0.092202,
				0.10414
			],
			[
				0.083312,
				0.10541
			],
			[
				0.071882,
				0.10414
			],
			[
				0.057912,
				0.10033
			],
			[
				0.040132,
				0.09144
			],
			[
				0.026162,
				0.0762
			],
			[
				0.014732,
				0.05588
			],
			[
				0.005842,
				0.03048
			],
			[
				-0.000508,
				0.0
			]
		],
		"thickness": 0.007,
		"hinge_gap": 0.004,
		"elevator_cutout_half_width": 0.03,
		"fin_thickness": 0.00635,
		"fin_y": -0.031162,
		"rudder_hinge_z": 0.792288,
		"ventral_outline": [
			[
				-0.020828,
				-0.23622
			],
			[
				-0.020066,
				-0.00254
			],
			[
				-0.057658,
				-0.00254
			]
		],
		"ventral_thickness": 0.0047625,
		"elevator_cutout_start": 0.024
	},
	"equipment": {
		"firewall_z": -0.291276,
		"shaft_y": -0.005,
		"prop_z": -0.408276,
		"prop_diameter": 0.3048,
		"main_wheel_diameter": 0.0762,
		"nose_wheel_diameter": 0.06985,
		"wheel_y": -0.22,
		"main_axle_z": 0.1,
		"main_track": 0.36,
		"nose_axle_z": -0.251276,
		"main_strap": {
			"thickness": 0.002286,
			"root_half_span": 0.025,
			"root_front_z": 0.021906,
			"root_rear_z": 0.080834,
			"axle_width": 0.0188
		},
		"servo_tray": {
			"case_z": 0.0887,
			"rail": [
				0.0095,
				0.0127
			],
			"servo_x": {
				"elevator": -0.025,
				"throttle": 0.0,
				"rudder": 0.025
			},
			"throttle_f1": [
				0.0285,
				0.026
			]
		},
		"installation": {
			"tank": {
				"size": [
					0.056,
					0.052,
					0.135
				],
				"centre": [
					0.0,
					0.0055,
					-0.1795
				],
				"corner": 0.007,
				"wall": 0.0015
			},
			"battery": {
				"cells": 4,
				"cell_radius": 0.00725,
				"cell_length": 0.0505,
				"centre_xz": [
					0.0,
					-0.2195
				],
				"foam": 0.003
			},
			"receiver": {
				"size": [
					0.03,
					0.018,
					0.047
				],
				"centre_xz": [
					-0.01,
					-0.06
				],
				"foam": [
					0.005,
					0.004
				]
			},
			"switch_zy": [
				-0.04,
				-0.026
			]
		}
	},
	"evidence": {
		"wing.span": {
			"kind": "manual",
			"source": "signed Jensen oz1253 title block, 60 in",
			"uncertainty_m": null
		},
		"wing.chord": {
			"kind": "estimated",
			"source": "720 in² / 60 in = 12 in representative chord; rectangular visual simplification"
		},
		"wing.section": {
			"kind": "estimated",
			"source": "research/ugly-stik/model-v3/wing-trace.json",
			"method": "Manually traced normalized rib contour of Jensen sheet2; page chord differs from sheet1 so keep installed nominal chord; LE/TE line removed before ordinate normalization. No polar inferred."
		},
		"wing.dihedral_deg": {
			"kind": "estimated",
			"source": "visual angle initially atan(1.5/30); plan tip-rise callout is not a published angle; installed angle awaits calibration"
		},
		"wing.other": {
			"kind": "estimated",
			"source": "research/ugly-stik/model-v3/wing-trace.json",
			"method": "Hinge fraction from section trace; aileron inner and swept tip span fractions from plan-view pixels normalized to 60 in. Scallops separately traced in appearance.json. Leading edge rounded through the first samples. Incidence remains a visual estimate."
		},
		"fuselage_stations": {
			"kind": "estimated",
			"source": "research/ugly-stik/model-v3/us02-jensen-sheet1-metrology.json; fuselage-adoption.json",
			"method": "F4/F5/F6 measured in source pixels, local scale .254mm/px; front/hidden roof and terminal widths remain estimated. Parent uses y_proxy2595 (1px different from US02 candidate2596); common datum not measured thrustline. Fin-root roof point from parent assembled side trace. No longitudinal fit to old mesh. See per-station adoption record."
		},
		"tail": {
			"kind": "estimated",
			"source": "research/ugly-stik/model-v3/tail-adoption.json; US02 report",
			"method": "Separate assembled-side elevator/rudder hinge stations. Horizontal planform uses current US02 LE3838/TE4560/span1100px per side with swept outer-edge picks and sanded corners. US-V20 sheet 1 (100 dpi): four arcs per side at y765..1485 every 180 px, trailing x4560..4578, flaring to x4609 near y455. Keep tip flare inside the adopted 36.83 mm contact envelope, with approximate relief around the centre notch. Fin/rudder parent trace from continuous assembled side view, not upper decorative detail. Page scale locally supported; vertical registration uses estimated F1 center. 7mm horizontal thickness is an estimated side-envelope. No aerodynamic area/inertia changed."
		},
		"equipment.wheels": {
			"kind": "manual",
			"source": "Jensen plan 2.75 in nose, selected 3 in main from 3 or 3.25 in callout"
		},
		"equipment.servo_tray": {
			"kind": "measured",
			"source": "US-V18b: Jensen oz1253 sheet 1, local 100 dpi raster. Side view: the three fuselage servos stand between F3 and F4 on '3/8 x 1/2 hardwood servo rails' at x 1445-1496 and 1725-1774 px (centres z 0.0533 and 0.1241), outputs on y 2595 (the thrust line), plywood bottom at y 2774 (-0.0502). Top view: three servos side by side; 'brass brake cable tubing' to the throttle on the centre line; 'nylon tubing to throttle' in the side view.",
			"method": "z = -0.115 + (x - 808) * 0.000254, y = -0.005 + (2596 - y) * 0.000254. case_z is the tray centre; modern standard servos mount by their tabs, so the rails move under the tabs (case_z +/- 23.75 mm). servo_x and the order (elevator left, throttle centre, rudder right, next to their horns and the plan's centre-line cable) are estimates. throttle_f1 is where the cable tube crosses F1, from an engine-BVH scan of clear cable lines to the lever (US-V18c): in the free strip above the radial mount, inside the 1/4 in sides, clear of the pressure grommet; the US-V13 rod crossing (32, 22) mm would put a tube 1.2 mm into the side."
		},
		"equipment.installation": {
			"kind": "estimated",
			"source": "US-V18c: Jensen oz1253 sheet 1 top view: 'fuel tank & battery compartment' F1-F2, 'receiver compartment' F2-F3; flight inventory (app/data/aircraft/jensen_ugly_stik_60.json): fuel tank x_aft -0.10, receiver battery 4.8 V 600 mAh -0.12 (z_up -0.03), receiver 0.04; fuel_system capacity 0.35 l (O.S. manual 'approx 350cc').",
			"method": "Model frame (z = -0.115 + x_aft, y = -0.005 + z_up). A 12 oz-class tank (56 x 52 x 135 mm outside, 1.5 mm wall: about 0.35 l inside) sits behind the nose-gear wire, which stands 34 mm behind F1 at the physics contact and slides up as the gear compresses; so the tank centre is 35 mm aft of the inventory point. A flat 4-cell AA pack lies on foam under it, behind the wire; the receiver rests on foam on the floor of its compartment, left of the throttle tube. The switch sits on the side opposite the muffler, under the wing. Sizes are typical commercial parts, not measured."
		},
		"equipment.main_strap": {
			"kind": "measured",
			"source": "US-V14: Jensen oz1253 sheet 1 side view, local 100 dpi raster: '0.090 2024-T3 main gear' plate, vertical leading edge at x 1347 px and trailing edge 1579 px at the fuselage bottom (y 2782), 1470 px at the wheel top (y 3130)",
			"method": "z = -0.115 + (x - 808) * 0.000254; axle width extrapolates the trailing edge to the drawn axle line (y 3296); thickness from the 0.090 in callout. The drawn axle position is not adopted: main_axle_z and wheel_y stay the physics contacts, so the legs rake aft from the drawn root. Root half span estimated."
		},
		"equipment.engine": {
			"kind": "estimated",
			"source": "Owner O.S. MAX 61 SF Special Edition and O.S. 905 mount. See engine/source-manifest.json. The 14.25 mm propeller seat comes from engine/engine-build.json."
		},
		"equipment.other": {
			"kind": "estimated",
			"source": "12in prop visual fit from APC 12x6 Sport PE0 with estimated wooden root and section (engine/build_propeller.py). Gear placement remains estimated. V2 moves prop and nose axle with F1 by +0.148724m, preserving installation offsets; shaft height and main gear unchanged."
		},
		"decoration": {
			"kind": "estimated",
			"source": "red/cream top and charcoal underside selected for readability; not claimed as a canonical livery"
		},
		"equipment.firewall_z": {
			"kind": "measured",
			"source": "research/d1/jensen_plan_cg.py; signed Jensen oz1253 page1; F1frontx114, LEx808 at100dpi",
			"method": "wing.leading_z - (808-114)/100*0.0254",
			"value_m_from_le": -0.17627600000000002,
			"uncertainty_m": 0.002,
			"scope": "Local scan reading; page scale supported by 12.07in chord vs 12in nominal, not a globally calibrated built-aircraft dimension"
		},
		"wing.hinge_gap": {
			"kind": "estimated",
			"source": "Visual hinge relief sized for traced section half-thickness and existing +/-20 degree control travel; must pass mesh clearance checks. Inboard span relief is 1.5 mm for separate fixed and moving trailing edges."
		},
		"tail.relief": {
			"kind": "estimated",
			"source": "Visual kinematic relief: 4mm hinge separation, central elevator U-notch half-width30mm starting24mm aft of hinge (front bridge retained), fin sheet 1/4in from signed plan; clearance tested at simulator throws (not claimed as Jensen published throws). Horizontal envelope7mm; ventral sheet3/16in from plan, silhouette simplified; rudder hinge differs from elevator by8.89mm."
		},
		"details": {
			"kind": "estimated",
			"source": "Two stylized visible crossing wing retainers and dowels inspired by Jensen mounting instructions (not reproduction of full 12–14 band count); carburetor/exhaust outlet and steerable nose fork simplified. Visual angles supplied externally; no physics from mesh."
		},
		"wing.root_y": {
			"kind": "estimated",
			"source": "US02 side-view LE y~2375 vs estimated thrust proxy2595; .051m adopted and seat checked on actual mesh."
		}
	}
}
