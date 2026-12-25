## NK-3 fleet qualification through the production FlightSession backend selection.
## A passing row requires completed, healthy reference and native runs with identical typed
## initial, warm-up and sample state fingerprints. Every native tick must retain the same
## installed stage and invoke both native context and stage. Matching reference fallbacks fail.
## Rotorcraft use the production HelicopterFlightSession, with checkpoint replay.
## Known source startup refusals are checked against both requests, recorded separately,
## and cannot qualify a flight.
## Run via run.py --script fleet.gd --app-library; optional --option aircraft=<id>,
## --option weather=<preset>, --option soft-hull=on|off limit the declared matrix and label it scoped.
extends "trajectory.gd"

const NativeStage := preload("res://sim/native_stage.gd")
const MacosDomain := preload("res://sim/native_macos_domain.gd")
const WindConfig := preload("res://physics/wind_config.gd")
const HelicopterSession := preload("res://sim/helicopter_flight_session.gd")
const RuntimeSimulation := preload("res://sim/simulation.gd")
const GlowFlight := preload("res://physics/glow/flight.gd")
const FlightPropulsion := preload("res://physics/propulsion.gd")
const FlightCallbacks := preload("res://sim/aircraft_propulsion_runtime.gd")
const HELICOPTER_TRIM_REFUSAL := "hover trim line search could not reduce the full-force residual"
const STIK_RUNWAY_REFUSAL := "reset failed: runway start: idle support pose unresolved: bounded line search found no feasible descent step"
# Weather -> aircraft -> batteries, from paired Linux beta2 reference/native observations on the installed library.
# MGS-16 renewal (2026-12-18, after the runway friction-sharing fallback 24d3eb632; docs/research/mega-stick/
# 2026-12-18-variants.md): every Stik-family crosswind and spatial-crosswind row now starts on both backends. The
# Mega Stick forward sweep, the lightest of its family, refuses in the two densest-air presets: its 26x12's idle
# pull exceeds 0.9 of what its wheels hold.
const STIK_RUNWAY_REFUSAL_CASES := {
	"turbulent": {"mega-stick-forward-sweep": ["ideal"]},
	"cool-dense": {"mega-stick-forward-sweep": ["ideal"]},
}
# Actual paired reset observations on the named stock runway and trim setups.
# These are pre-native refusals, not native-flight or physical-limit evidence.
# Historical Avanti v4 observation before AV-17-R4; not accepted for current data.
const AVANTI_RUNWAY_V4_HISTORICAL := {
	"aircraft_sha256": "048305d4000829fbcf4b1854bd0a89e506b7b01a6ed4a64f1c758519716dbbbd",
	"config_sha256": {"on": "41f3139037fdd2fd220bc67643467e31d2c75e9482d3aa18869573deeb783e5d",
		"off": "0f8bd1e3d440b1bb57cb084205d059093cc6ef53594c932f9a752cf6cea1428d"},
	"live_config_sha256": {"on": "9b6bf87499957e5b3cab7b5f43ef04c660b324341c91ee3a15108a4234e61b03",
		"off": "f3aa4fbbf22f522341b09c77534f206bfc46ee32e8d354ac34a0edafb83a7632"},
}
const RUNWAY_START_BOUNDARIES := {
	# Paired beta2 reset observations. The retained pose and diagnostics depend on platform and trim.
	# The Big Gasser and Turbo Lumber crosswind runway boundaries were removed on 2026-12-17: after the capacity-cap
	# retry both backends start (docs/research/fixed-wing-unification/2026-12-17-native-renewal.md).
	# The Avanti crosswind runway boundary was removed on 2026-12-16: with the FWU body side-force terms both backends
	# start (docs/research/fixed-wing-unification/2026-12-16-native-renewal.md).
	# The P-51 crosswind runway boundary was removed on 2026-12-18: after the friction-sharing fallback (24d3eb632) both
	# backends start (MGS-16 renewal). Its last pins: aircraft d82294697c76, frame f1d2292bc0dc, outcome aedaaa8bc4d2,
	# config 8158f077994c/a2754b6f062d, V9 live config 25505b6e26dc/532ddf6616b0.
}
# Linux beta2 observations after the v3 aero and propeller coefficient identity
# changes. Original live-config pins above remain the pre-change observations;
# the other frame, setup and refusal pins are unchanged.
const RUNWAY_LIVE_CONFIG_V3 := {
	"p51d-mustang-120": {"ideal": {
		"on": "a120b9be96178870e380e01486860116f5a15b41a4b0f33f5d807e409586a739",
		"off": "e7ad152326dfc35d2680b5e87bca9815252954ea116f92945773ff1507377f31"}},
	"sebart-avanti-s-a200-p100rx": {"ideal": {
		"on": "71eacab24f437a64e8b5e99760cd2cee13d80c58973b06a42d0eddc4f36a11c9",
		"off": "51ade6c80792878318294d849ad95ea92195b92d4abddf2f2a7034317bcf4fbc"}},
	"turbo-lumber-evolution": {
		"pack": {"on": "6bfcd1af73adf7c4c9da08c86ab354244b68a4e7a6378ff0873dd6186651dd47",
			"off": "f9bed09ec32208ca4462f27a0d86a6e6219811888e280535040718dd5e99569e"},
		"ideal": {"on": "eba55a47f7129469446a2f123e89c769d707b21919b0eb337df7bb85050e1d47",
			"off": "1cd1f331c71a27b5ead12a4f84220351b9cdf1bed9cf36a2a70303c1f5e341da"}},
}
# Linux beta2 reference observations after A35 adds the swept-lake law to checkpoint
# configuration. The 452-check comparison retains exact frame, setup, outcome and
# ownership fields; only the embedded checkpoint identity changes. Earlier v4 values
# remain in the retained baseline capture and comparison receipt.
const RUNWAY_LIVE_CONFIG_V5 := {
	"p51d-mustang-120": {"ideal": {
		"on": "a1d4248ffbd9a9f617e741d90cf3c28626777461d09f94606cdd35e2e485ff9b",
		"off": "ce933bc6c4f293b9b8d7d3c7c3c210c78fbd01e13906b48c962970a466eb2fc0"}},
	"sebart-avanti-s-a200-p100rx": {"ideal": {
		"on": "6178d22dba58b33113e8b219c71870032d7e84c88d0e1d944d947f70dfd0aeff",
		"off": "efde27dc48477d96a7449274cf41b69a732f67901f7770b7399fe365c3972e8e"}},
	"turbo-lumber-evolution": {
		"pack": {"on": "845076db346bba7440fc2802c9d673778fb45c0a5bfdb5e880d843c265520fe5",
			"off": "096457f94ae817a86ca24be13b1b97e1114f0dd7d644d7454cfcabbe722ff860"},
		"ideal": {"on": "98716ffa02b686af9995a357d67ef3c267de6d51e030456637ca68b35ca4fa91",
			"off": "cf278c88606b2dd7ebba1923a896d18ec525fc6e8fa6d467099c0ff3324798bc"}},
}
# Linux beta2 reference observations after DR-19e (3c91936ab) adds the round-bale core boxes and the stepped
# pit-shelter roof to the collision world. The 460-check typed comparison retains exact row, refusal, frame, setup,
# outcome and ownership fields; only live indices 2 (checkpoint configuration) and 7 (collision-world digest)
# change. V5 values remain in the retained baseline capture
# (docs/research/native-kernel/NK-3/fleet-collision-world-2026-11-18).
const RUNWAY_LIVE_CONFIG_V6 := {
	"p51d-mustang-120": {"ideal": {
		"on": "d108d4faeb85ffb8dbb934e3ab0378ff9508cad5bca1e719ab8afe1e8ff63e49",
		"off": "0f71be7c6a712582a53b6ce11d23d0835a376ca886857218477c8680a78218db"}},
	"sebart-avanti-s-a200-p100rx": {"ideal": {
		"on": "23865f3cbb09ccbcafe23bb27f283f6bc87fcf7f0570fe0e00ed3b9084d1c557",
		"off": "407eb70d51d1328d1bdc4fe5a3c2dc38d4e1ebe6d34a4c1f9db9405478b28ca7"}},
	"turbo-lumber-evolution": {
		"pack": {"on": "f545be87dd002775b8847acdbeac9f834dd81b7492755dab51c011de2bf63ce2",
			"off": "96c35659a8b837f54f9f90d9aaa120498ec5f120359b6b6c4e2f33f58e3df446"},
		"ideal": {"on": "9c6e96d55c289ac8c6d9d6e34c200da033cc3fd1820831ee61f63318afc2d47f",
			"off": "c999b8a213e7187ebdc9566b9b233d494805a1f70424ae3c48a676ec826d9a12"}},
}
# Club pilot-bay placement changes the stock world and its checkpoint identity (live indices 7 and 2).
# The eight reset proofs retain exact physical frames, outcomes and ownership. See NK-3/fleet-collision-world-2026-12-12-hedge.
const RUNWAY_LIVE_CONFIG_V9 := {
	# Empty since the P-51 boundary's removal (2026-12-18); Big Gasser and Turbo Lumber rows went with theirs.
}
const TRIM_START_REFUSAL := "reset failed: trim: reference-speed trim already requires more than the requested throttle"
# FWU-01: Linux beta2 paired reset observations. The Twin Porter reaches the
# attached-angle limit before the throttle comparison. Retain the X8 separately.
const TRIM_START_BOUNDARIES := {
	"moonrunner-x99": {
		"weather": "hot-high", "reason": TRIM_START_REFUSAL,
		"batteries": {
			"ideal": {
				"default_battery": false,
				"aircraft_sha256": "c38835b243aa802951023b79c6e67bd51413dcd6808b5055e06c3bca568f98a9",
				"frame_sha256": "2142a653f12ad897fd9e4f9b7d9784cf18d3a5932dba994b67380a9f540be39d",
				"outcome_sha256": "4d159113222bfeb85fbe717cc2393ee8a6a85b7ce5ac1791c4eade5e3dd6de41",
				"live_config_sha256": {
					"on": "c697e6adbad739e7a0cff0a71dbc880073c025354dbc0067e174cdea0bced7fa",
					"off": "b3060af46fbfdc47d2284d278f0bf532903e01a733d24f941b3cfc078e749757",
				},
				"config_sha256": {
					"on": "aa58416413f8a81161b25b56b2db1d2ec333f05e4a6256489b75706c7569e8ba",
					"off": "b8239245cd03d5fc39bde3f97fb653fa2372902a1b1621d870ee4a835fa8fd9b",
				},
			},
		},
	},
	"guaro3d-twin-porter": {
		"weather": "hot-high", "reason": "reset failed: trim: level trim exceeds the attached-flow angle limit at 13.00 m/s",
		"batteries": {
			"ideal": {
				"default_battery": false,
				"aircraft_sha256": "8802f0af68add0f8c93a3a6e697fe911f451f02c0a1c89ddddcc763c37f73ac0",
				"frame_sha256": "3fd6e0537bdf4ab211550f7c9e3b607600cb2bafccc9a80e515e6bdc1b02966f",
				"outcome_sha256": "4d159113222bfeb85fbe717cc2393ee8a6a85b7ce5ac1791c4eade5e3dd6de41",
				"live_config_sha256": {
					"on": "e693baad48516d6106b70366206832f91d1e3a4617bef22912a408f0284d8c22",
					"off": "ad58c7919287639b2846d3d0ee6953eaa26b9092604c47eef8eef3f25cba5f9f",
				},
				"config_sha256": {
					"on": "a6fff2a8a4c55d5fe6c40633887b25abb80b87e529ecd005806d81860ec645f6",
					"off": "f20e821652c82559a7abed533ff7244af3c190a8d364acc2711325bfde895ebc",
				},
			},
			"pack": {
				"default_battery": true,
				"aircraft_sha256": "fb4b768bc937e172c15c2fe861898fae42e21a77a4d95d65878007cbeeadbae1",
				"frame_sha256": "de27a77f913e83a547b2e3b36ce797893571fbefbbf6d590692880f91caac746",
				"outcome_sha256": "4d159113222bfeb85fbe717cc2393ee8a6a85b7ce5ac1791c4eade5e3dd6de41",
				"live_config_sha256": {
					"on": "818289e6e438e16512846c7c64fee48ced8ed4d7c4bc68eebd7660c380acd7fc",
					"off": "07e11c2ff26f58d8fb75697c1a42e7cb409967f19d3a82f0d83d53c4c226024a",
				},
				"config_sha256": {
					"on": "7f91c1b933b5f062c9d978ac52a9bfb7991ed37bf686a4632bf94ca21d340029",
					"off": "2ac38508447168f0d6bb41002cf49f42b04c89bf2d457e9cee4e685d94c50653",
				},
			},
		},
	},
	"skywalker-x8": {weather = "hot-high", reason = TRIM_START_REFUSAL, batteries = {"ideal": {default_battery = false,
		aircraft_sha256 = "9aa8e517d49779314ef48940a7695296d8018c6e474748616e43dfa5e41ab830",
		frame_sha256 = "399481be84b4a9bafea653c486b13ab2437073dbb75248fa5f49d8623ed99d01",
		outcome_sha256 = "4d159113222bfeb85fbe717cc2393ee8a6a85b7ce5ac1791c4eade5e3dd6de41",
		live_config_sha256 = {"on": "4a7fb3ea46ad3a01017b3c79b859bdc93e60968ab8a1f3abae59d8b367b84330",
			"off": "7ccb66b2850f8181fcab6a7f22da55c85f5cc518bf26b5cf19e1def685d46337"},
		config_sha256 = {"on": "c80654d5981a9482218352d937839aceaccf32ae14f1e160817c46f20b624edb",
			"off": "b69b5948fbb8c78e32350796dd734b67cb6cdfe54af512b01790f2950a5bdcb5"}}}},
}
# These are source-observed boundaries, not evidence supplied by a report. With the Stik round-2 data
# (renewal 2, 2026-12-17) the FS64V and the 61FX reject at the RK midpoint; the 55AX rejects at the end.
# The FS64V hashes are from both real backends on the round-2 stock ideal,
# gusty runway tape at tick 805 (first proof 2026-10-29), with both hull settings and typed Variant bytes.
# The 55AX moved 801 (end) -> 802 (midpoint) -> 801 (end) and the 61FX from the end to the midpoint of tick 873;
# paired runs in docs/research/fixed-wing-unification/2026-12-17-native-renewal{,-2}.md.
# A different aircraft, trial, or context needs a new proof, not this fixture.
const GLOW_REVERSE_CASES := {
	"stik-glow-61fx-2t": {tick = 873, stage_fraction = 0.5, rejected_stage_calls = 2},
	"stik-glow-55ax-2t": {tick = 801, stage_fraction = 1.0, rejected_stage_calls = 4},
	"stik-glow-fs64v-4t": {tick = 805, stage_fraction = 0.5, rejected_stage_calls = 2, feed_factor = 0.0,
		historical_aircraft_sha256 = "c42f72ac9f714e67801466fdd652f7bd214f59cc6577340ace348752f2f9a91a",
		aircraft_sha256 = "62472a3cc6daff8b4d79ecd104011eae8ac0578041955c65595fbac88ac3b929",
		trial_sha256 = "d1384a493fc108a408ff1e86edc7f8122d541f5e27988d615327754c04ecd830",
		context_sha256 = "4383d90b7569f3d8da4c0a7f16d58bb2ced5aa8a5260a5be0e181990d2de5b38",
		cause_bytes_hex = "00000000000000000000000000000000a59355eb600e90bf442c89836c0a903f" \
			+ "7568783d530e903fc33e12cb9613343f85580189a0cd453f"},
}
const GLOW_REVERSE_CODE := "glow_stopped_reverse_drive"
const GLOW_REVERSE_FAULT := "step rejected: RK joint stage evaluation is nonfinite or malformed"
const GLOW_FEED_ENDPOINT_ERROR := "Glow feed factor endpoint evaluation failed"
const HELICOPTER_REPLAY_TICKS := 8
# Source-observed collision on the stock X8 pack hand-launch tape.  This is a
# committed physical terminal, never a healthy flight or a rejected RK step.
const X8_TERMINAL_TICK := 1640
const TERMINAL_CODE := "scenery_terminal_impact"
const X8_TERMINAL_AIRCRAFT := "7e3bfa65db9c259133345469c8d4846c1716421b4e8d8b30ad66860549f74b82"
const X8_TERMINAL_WORLD := "ba184dbc8864dae651ca914ae14b0b1fd36f65d1cf5c52f80a08d0c188c84a6d"
const X8_TERMINAL_NATIVE_IDENTITY := {backend = "native", abi_version = 2,
	backend_version = "openrc-native-kernel-stage-v2",
	binary_sha256 = "d023a8758404ad2b95949214af92e6f888f91fb32977b61e0db5ad4220178fc1",
	source_sha256 = "14c124bba22f72760de4deb3c69be5d21b64590c83b2adb4231a7608b4572f03",
	lock_sha256 = "850f6cf3ffb8cdad0312ddc4db12804c7b753a353132056c86934016e244fa34"}
const X8_TERMINAL_PREFIX := "faeccb6864cda465389cdedc6de5301588b5fd61bebd7fc48a258d8378a0881e"
const X8_TERMINAL_VIEW_PREFIX := "133d124064efe08f10bc0ed6a9664a7541ba1c22a137ca673357a7a147365365"
const X8_TERMINAL_IDENTITIES := {
	"initial_frame": "1be46da07149a21cecff884cdc0947b35f2db51fc952a5287b63df24317a8eb3",
	"preceding_frame": "8cff80befa31c0859e2f5e15921a5b066fbe4c8505a5fda89416e86c7e6e8e05",
	"terminal_frame": "8b2147bde207f4dc6614c8ee3e2642bcd6319d9cb9a9287da74689427ee3143f",
	"terminal_view": "8ea0476661dd1495bea9ab2de21d1677683d8f31644c7af79ac0849397e27d15",
	"impact": "664217d2be2b738472a430551fe6029b5b657ae1a8039f5d77f9ed889ddc00a9",
	"contact_state": "783b983537310e450a3a6a5306af8d1884aeea6604bd437b5eaa4888e5dfb472",
	"contact_event": "d5d5a83aa26c443750850f444486a58f9db4bacf237ed9f5de920ac5d99d0360",
}
const X8_TERMINAL_CONFIGS := {
	"on": {physical = "03d4d8e07c7143efdea227bf6ff52da300b75f3f9351d279870e4bdccc31beb4",
		reference = "75cb2961cc260ebad73d99eed3addfa92e5affa5306a0b073db60c1724c947c3",
		native = "1e0a64f3594d50f7a002efd857da0ae6df374098c1dd2faea2b6d46d4327f6ce"},
	"off": {physical = "bfd3a1ad0ab3bbe40fbe89cedf826e610158b3e0d87b157f5a3ec92befabf18e",
		reference = "9acfe61176ca2bd2fb80fb941a564ad69a2c03150494e333e561d299c89690fa",
		native = "04e7db73eac1164432118795ccd6cc75c7eaaade443a33f76c682317f68d61aa"},
}
# The two MoonRunner batteries hit different trees on the same spatial hand-launch tape. Hull selection
# changes the configuration bytes. FWU-01 made the first observation; these are the paired runs after the
# X8-13 roll and X8-14 lift changes (docs/research/fixed-wing-unification/2026-12-24-native-renewal.md).
# FWU-44a (stopped-propeller drag, 2026-12-25) changed only the configuration and library identities:
# every flown frame, contact and stop is the same, because the propeller turns throughout.
const MOONRUNNER_NATIVE_IDENTITY := {
	"abi_version": 2,
	"backend": "native",
	"backend_version": "openrc-native-kernel-stage-v2",
	"binary_sha256": "2b59f9f3eee0e0fd69964861f108c2daf6cde39dd7b9dd6bb3b14d4dc63ec56d",
	"lock_sha256": "f84581d9b037165b91794f87b7a663094469607e198fe843c88fdd4635ebef45",
	"source_sha256": "27bf973d1abfdd329c3f94a897f93cdcb78ccb6c276e135595dc9871cef8c12d",
}
const TERMINAL_CASES := {
	"skywalker-x8": {"pack": {
		"default_battery": true, "tick": X8_TERMINAL_TICK,
		"aircraft_sha256": X8_TERMINAL_AIRCRAFT, "world": X8_TERMINAL_WORLD,
		"native": X8_TERMINAL_NATIVE_IDENTITY,
		"prefix": X8_TERMINAL_PREFIX, "view_prefix": X8_TERMINAL_VIEW_PREFIX,
		"identities": X8_TERMINAL_IDENTITIES, "configs": X8_TERMINAL_CONFIGS,
		"obstacle": "tree:shade-tree:shade-trees:06:crown", "point_index": 3, "probe": "probe_nose_left_low",
	}},
	"moonrunner-x99": {
		"pack": {
			"default_battery": true, "tick": 1585,
			"obstacle": "tree:shade-tree:shade-trees:06:crown",
			"point_index": 21, "probe": "probe_wing_right_tip_le",
			"native": MOONRUNNER_NATIVE_IDENTITY,
			"world": "f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664",
			"aircraft_sha256": "826d8b9773ce2d5f20eaa4a120f630abc02f61103a9e77d4bc0da048a0d6f189",
			"prefix": "7dedc24520de84d1b4efe8a03ae1cecb83a7140f9c60a8d485657a8ff6e37334",
			"view_prefix": "0c74bd73c495dc301936afb3607c02f04c39b1aa80ad5546bf9004d4083f2ba7",
			"identities": {
				"initial_frame": "96837b4daea8f9ea7122e81053fb164b3b36b92b73e2d26e91d0c9fd9f7d4c29",
				"preceding_frame": "203d5d1e05eb543d3a20424250372a07bf0680020f806c5c21b14ab43d7d457d",
				"terminal_frame": "73da7f2c1ac3a8283c598d85e356bdcb325c11f49cb37155e0fe9a051d392e28",
				"terminal_view": "f1a7d0ef248fd7adf7fb344a20c3dd90e5393c74752c7aa96e2a3516f32091ac",
				"impact": "c2baba9d03d9259cf98848b4f10a037f7f86a0d578b8b7cca6a2b9968c9e00cb",
				"contact_state": "d4830b5624d45e9dab693e8aa0be535f4804cce0735919cca09990828fbf1834",
				"contact_event": "71796cc1b49f5c6eb8cf05dfb8eb88af3eeb4f1797f57c2fb38dc2a8900d2ad5",
			},
			"configs": {
				"on": {
					"physical": "64c07a5cd48199e1e10f42b32a4af7fe510d785130f5e1f8ccdc955e40dfd52e",
					"reference": "4f11ee8d833ac48dc5e715cd67807ceb6c476de28b058d46c8ee2a0e18dbc022",
					"native": "a72c417b69ef1d005e9f4990e86ab4e06b17b6f6055b6567983cc961a919b9be",
				},
				"off": {
					"physical": "b9461ca402738f03e57692b15b390a21ae3a9d978b9d8be9eee2d43d3129aa09",
					"reference": "d85d16ae9976773020c054d98d7a401601c072fa22e2e16276c2b32e9d12b55b",
					"native": "8cfe5e75619498f2ed4c728b5ef6b761c447c1ec7c982d1386b8f6cb14078a16",
				},
			},
		},
		"ideal": {
			"default_battery": false, "tick": 2014,
			"obstacle": "tree:shade-tree:shade-trees:08:crown",
			"point_index": 20, "probe": "probe_wing_left_tip_le",
			"native": MOONRUNNER_NATIVE_IDENTITY,
			"world": "f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664",
			"aircraft_sha256": "c38835b243aa802951023b79c6e67bd51413dcd6808b5055e06c3bca568f98a9",
			"prefix": "6d86e24124271ede8d430df70c970e6e18b26da75c38c842a4f6065227fecacf",
			"view_prefix": "b34d93648499ffbf72e496c3017d136e6fe2bf92ee705d2128f2f0e3e3af18d2",
			"identities": {
				"initial_frame": "42d7b96278b8396e3f333a753e81319cf8a8d55ca3aee4be8c625aa023ad792d",
				"preceding_frame": "52f2a7050510bf742a435c31d84f240f4670ca949be3d08ca25c4726ec1eabc9",
				"terminal_frame": "1c5281d7fe353257824479b1296b3794f874f621f85ba7421447358f1755eca0",
				"terminal_view": "fa0d79230123a2c61497ef77718141446d874e535e1677419106a1e0dc01e6e6",
				"impact": "571171b0f1b5ba23ca01b3ac45df358300509c0f72f9e9bcbb11a809f742bbbc",
				"contact_state": "8387073f059570839a578af4839df4b324b0499ce1e743f0e4ba393a661abe27",
				"contact_event": "affdb98034c210a326bcf7aa7b2a5864f51e46adf98c74158c30ac7a221d4ae3",
			},
			"configs": {
				"on": {
					"physical": "4ae0ad4312cf783deb517c2d6a5c114ab5f79eeb3a65d2d2fdc70d3626134009",
					"reference": "4ed9cb5424becffd5a52a333a831d8cd9987c8e5df1bb7f8e54e95fe560fd568",
					"native": "bbc044dd07ea53bc1074c61c83ede9cd1e5f92113514bc8902cba6b665a98acc",
				},
				"off": {
					"physical": "01867ffd2c6a6f7e6fca4279bb5d867c889275b2bf02cd88b6f2ee1061ae7d75",
					"reference": "86b5a2476171c06cadabeaf33ceb489093e974ce26addf5f5641b7ced0c1bd02",
					"native": "1bb498163287de1a34f73973f7ba6a956eb60ac5e9848e48c41a21dc3e9bb9ff",
				},
			},
		},
	},
}

# Linux beta2 ordinary crosswind. The two pack contacts stop at different boundaries.
const MOONRUNNER_CROSSWIND := {
	"pack": {
		"on": {
			"default_battery": true,
			"tick": 1768,
			"before_step": true,
			"code": "hull_terminal_impact",
			"point_index": 8,
			"probe": "probe_belly",
			"event_index": 5,
			"event_count": 9,
			"native": MOONRUNNER_NATIVE_IDENTITY,
			"world": "f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664",
			"aircraft_sha256": "826d8b9773ce2d5f20eaa4a120f630abc02f61103a9e77d4bc0da048a0d6f189",
			"prefix": "d47de301f6ab40651a5891f99f09da072935c3f6f4809d4c751152c4487dbf07",
			"view_prefix": "7c481022cd02d0e2d8a775da4199011994884ba595820ada7cdf1052be8fa9ec",
			"identities": {
				"initial_frame": "411d4464ab1e181af948ad992aa84f2c2736bdb46763f4fdfead9fd1a85604d6",
				"preceding_frame": "6b01bd72c96f54ec8e435210723a1b357005fa900b1d9894ca944d1c95920bc0",
				"terminal_frame": "6b01bd72c96f54ec8e435210723a1b357005fa900b1d9894ca944d1c95920bc0",
				"terminal_view": "2d871ac223acec5188d4f1da72e53533f5634da48d4f430619592fc130fe54ce",
				"impact": "98ef08b942811963c655b726d56912bfa58b069c28ea50679ff2f8c6d4bbd6c4",
				"contact_state": "3b6e66909306daf71e035d29e26e9d297787ace5f801c4064720ef5bf250a316",
				"contact_event": "05c19ab681039031288df65931554d844cb879294c212970abb3ecdd00c2b972"
			},
			"configs": {
				"on": {
					"physical": "64c07a5cd48199e1e10f42b32a4af7fe510d785130f5e1f8ccdc955e40dfd52e",
					"reference": "a451f6369f3f7bc6c17df1e651e1df0258f2f799947e5f603bf357df5b672587",
					"native": "aa7f659941f275ca7e636ef6e26bd1589f16c13ad788db1e4dfcd94a97035267"
				}
			}
		},
		"off": {
			"default_battery": true,
			"tick": 1760,
			"code": "hull_terminal_impact",
			"point_index": 23,
			"probe": "probe_wing_right_tip_te",
			"native": MOONRUNNER_NATIVE_IDENTITY,
			"world": "f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664",
			"aircraft_sha256": "826d8b9773ce2d5f20eaa4a120f630abc02f61103a9e77d4bc0da048a0d6f189",
			"prefix": "7fe947fd19361efaa478dbd4696b078b6230c941a63ae20d1f5728761c965389",
			"view_prefix": "693e5502e3a09e8d1587b9f7aa1158ec3415276bd76e6be987597911d559d213",
			"identities": {
				"initial_frame": "411d4464ab1e181af948ad992aa84f2c2736bdb46763f4fdfead9fd1a85604d6",
				"preceding_frame": "abe09c9f10be85928d3c4bf69a3f1be132567b88717a1f299c869fc1dd81e3a5",
				"terminal_frame": "c8cab86da862f14651a4f4c561a54314406c571b3d067b8f57385c16e2fbb1ec",
				"terminal_view": "b71625b8e2ed6b626b10685cd1f584b47320ca8f46c12c52c9fdabbb3d86c37c",
				"impact": "caff3ee1be952fe624a9a883ca6d692ba1c8a7d02949c0cc82e4245df2f0e1be",
				"contact_state": "95101ea940fadf5a1610a2c097ac98bde19ecd01518c51253eb2b20cef3f8fd8",
				"contact_event": "4b68e3407afeda592d86590ec1aacbc4071b1a41b6eb136e6a24bd4fc401ce74"
			},
			"configs": {
				"off": {
					"physical": "b9461ca402738f03e57692b15b390a21ae3a9d978b9d8be9eee2d43d3129aa09",
					"reference": "8c0fb94441ebe3e9195a6cbb2dfad0accdb24ed86379a74b04509b2d73d7df10",
					"native": "c8355e5ba1ca4e5df5e7b6bb0c88a8068b93e3ad271c8cf19fa8f18355cad08c"
				}
			}
		}
	},
	"ideal": {
		"default_battery": false,
		"tick": 2047,
		"obstacle": "tree:shade-tree:shade-trees:08:crown",
		"point_index": 22,
		"probe": "probe_wing_left_tip_te",
		"native": MOONRUNNER_NATIVE_IDENTITY,
		"world": "f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664",
		"aircraft_sha256": "c38835b243aa802951023b79c6e67bd51413dcd6808b5055e06c3bca568f98a9",
		"prefix": "5e17f6c5ed07d87a68c9ae31e647ecf85b30cc6b57cfff6e20a215c568954f6c",
		"view_prefix": "e5096d149dacb1cbe98b720233ceb79516471dc255ceac0775ec91e845ac0b68",
		"identities": {
			"initial_frame": "9b0c6f733603c02d7d0e0b71b76b7035e78e225fe4f302cb9d840121d1c0e618",
			"preceding_frame": "f01a20c8ec4266916890a6ea715f24eecefcd67b97f2293002b09721bb1b0793",
			"terminal_frame": "02a27f8bd4c464c6bfc38512790d7975cfd4c63bb02f2dfeb407fd9b8b1a72b5",
			"terminal_view": "ea91449ca5b6d6a82ca2c975448783dee68c9a2b566e809a52a9fdd140e6ef91",
			"impact": "684113d9b7ba6f60c3478b44f4235c59a0ac681a3d414d5e7b99a2f81f1ba8ed",
			"contact_state": "40596279c503fb82a018b70185102acc391d2f3b0a7254070a8233257c045202",
			"contact_event": "3e1e9e3effbbad00aaeff35d0ceb9a010b1f7dc7d5e2eab52e66f5bb76d2d794"
		},
		"configs": {
			"on": {
				"physical": "4ae0ad4312cf783deb517c2d6a5c114ab5f79eeb3a65d2d2fdc70d3626134009",
				"reference": "56ecc2f4ed330051ee30953266608ff8f7086abcf81ca825e62a6a27d45f5d80",
				"native": "d2e49737169a50adf756e7131c712790d6ac61a0ea1270a7d2cf9de013b97423"
			},
			"off": {
				"physical": "01867ffd2c6a6f7e6fca4279bb5d867c889275b2bf02cd88b6f2ee1061ae7d75",
				"reference": "a4ad19305e096ba7afd66f144f682d0aa030b41ec4fdbde861bda05a92bf2bc3",
				"native": "33e01cc548b5985d1cfe791b1e66e66f80a85b8c3d82c2232907e942fabf74e6"
			}
		}
	}
}

const TERMINAL_SNAPSHOT_FIELDS := ["trigger", "tick", "point_index", "component_name", "body_point",
	"has_kinematics", "point_ned", "velocity_ned", "normal_ned", "speed_mps", "down_speed_mps",
	"has_compression", "compression_m", "travel_limit_m", "soft_rule", "obstacle_id", "damage_id",
	"damage_profile", "obstacle_kind", "obstacle_part", "response_class", "response_status", "restitution",
	"dissipated_energy_j", "time_fraction", "normal_speed_mps", "effective_mass_kg", "impact_energy_j",
	"terminal", "_state_at_contact", "contact_mass_properties"]


## The production loader must verify the receipt before the class is initialized.
## The generic oracle loader deliberately cannot be used for this check.
func _load_native_extension() -> bool:
	var descriptor: String = NativeStage.MACOS_EXTENSION_PATH if OS.get_name() == "macOS" else NativeStage.EXTENSION_PATH
	if _extension != descriptor:
		printerr("NK3_FLEET requires --app-library and the canonical production descriptor")
		return false
	var status: Dictionary = NativeStage.library_status(_experimental_native_macos)
	if not status.get("ok", false):
		printerr("NK3_FLEET production library refused: " + str(status.get("reason", "unknown")))
		return false
	_native = ClassDB.instantiate(NativeStage.NATIVE_CLASS)
	if _native == null:
		printerr("NK3_FLEET production native class unavailable after receipt verification")
		return false
	return true


func _extra_option_names() -> PackedStringArray:
	return PackedStringArray(["warmup", "samples", "aircraft", "weather", "soft-hull", "vehicle", "trim-profile"])


## Declare the complete stock catalog/preset matrix before applying any scope filters.
## Custom authored weather and arbitrary input histories require additional evidence.
static func _fleet_declared_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var presets: Array[Dictionary] = WindConfig.presets()
	for entry: Dictionary in Catalog.flyable_entries():
		var id := str(entry.id)
		if Catalog.is_rotorcraft(id):
			# HelicopterFlightSession refuses spatial, column and session-OU weather.
			for preset: Dictionary in presets:
				var config: Dictionary = preset.config
				if config.get("format") == WindConfig.SPATIAL_FORMAT \
						or WindConfig.has_vertical_atmosphere(config) or WindConfig.has_turbulence(config):
					continue
				for start: String in ["airborne", "ground"]:
					rows.append({aircraft = id, vehicle = "rotorcraft", case = start, battery = "ideal",
						default_battery = true, weather = str(preset.id), soft_hull = null,
						expected = "reference-refusal" if str(preset.id) == "hot-high" else "flight"})
			continue
		var default_battery: String = Catalog.default_battery_mode(id)
		var batteries: Array[String] = [default_battery]
		if default_battery != "ideal" and Catalog.has_battery_mode(id, "ideal"):
			batteries.append("ideal")
		elif default_battery != "pack" and Catalog.has_battery_mode(id, "pack"):
			batteries.append("pack")
		var starts: Array[String] = ["trim"]
		if Session.half_power_start_supported(id):
			starts.append("airborne_half_power")
		if Catalog.runway_supported(id):
			starts.append("runway")
		if Catalog.hand_launch_supported(id):
			starts.append("hand_launch")
		for battery: String in batteries:
			for preset: Dictionary in presets:
				for start: String in starts:
					for soft: bool in [true, false]:
						var row := {aircraft = id, vehicle = "fixed-wing", case = start, battery = battery,
							default_battery = battery == default_battery, weather = str(preset.id), soft_hull = soft}
						var terminal := _fleet_terminal_spec(row)
						if _fleet_is_stik_runway_refusal(row) or not _fleet_start_spec(row).is_empty():
							row.expected = "reference-refusal"
						elif id in GLOW_REVERSE_CASES and battery == "ideal" and start == "runway" \
								and str(preset.id) == "gusty":
							row.expected = "runtime-domain-refusal"
							row.expected_runtime_tick = GLOW_REVERSE_CASES[id].tick
						elif not terminal.is_empty():
							row.expected = "physical-terminal"
							row.expected_terminal_tick = terminal.tick
						rows.append(row)
	return rows


static func _fleet_selected_rows(rows: Array[Dictionary], aircraft: String, weather: String,
		soft_hull: String) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	for row: Dictionary in rows:
		if not aircraft.is_empty() and row.aircraft != aircraft:
			continue
		if not weather.is_empty() and row.weather != weather:
			continue
		if not soft_hull.is_empty() and (row.vehicle != "fixed-wing" or bool(row.soft_hull) != (soft_hull == "on")):
			continue
		selected.append(row)
	return selected


func _checks() -> void:
	_report.format = "openrc-nk3-fleet v2"
	_report.fleet = []
	_report.library = NativeStage.library_status(_experimental_native_macos)
	var warmup: int = int(_options.get("warmup", "600"))
	var samples: int = int(_options.get("samples", "2400"))
	var aircraft := str(_options.get("aircraft", ""))
	var weather := str(_options.get("weather", ""))
	var soft_hull := str(_options.get("soft-hull", ""))
	var vehicle := str(_options.get("vehicle", ""))
	var trim_profile := str(_options.get("trim-profile", "reference"))
	var declared := _fleet_declared_rows()
	var selected := _fleet_selected_rows(declared, aircraft, weather, soft_hull)
	if not vehicle.is_empty():
		selected = selected.filter(func(row: Dictionary) -> bool: return row.vehicle == vehicle)
	var scoped := not aircraft.is_empty() or not weather.is_empty() or not soft_hull.is_empty() or not vehicle.is_empty()
	_report.fleet_scope = {scope = "scoped" if scoped else "full-declared-matrix",
		filters = {aircraft = aircraft, weather = weather, soft_hull = soft_hull, vehicle = vehicle},
		declared_rows = declared.size(), selected_rows = selected.size(),
		declared_aircraft = Catalog.flyable_ids(), warmup_requested = warmup, samples_requested = samples,
		matrix_complete = false, flight_passed = 0, reference_refused = 0, runtime_refused = 0, physical_terminal = 0, failed = 0,
		conditions = "Stock catalog battery/start/contact options and named compatible weather presets; startup refusals, runtime-domain refusals and observed physical terminals are counted separately from healthy flights. Custom configurations and arbitrary input histories require separate evidence."}
	if trim_profile == "production":
		_report.fleet_scope.trim_profile = trim_profile
	elif trim_profile != "reference":
		_failures.append("unknown fleet trim profile")
		return
	if warmup <= 0 or samples <= 0:
		_failures.append("fleet warmup and samples must be positive")
		return
	if OS.get_name() == "macOS" and vehicle != "fixed-wing":
		_failures.append("experimental Mac fleet requires an explicit fixed-wing scope; rotorcraft are unqualified")
		return
	if (not aircraft.is_empty() and not Catalog.flyable_ids().has(aircraft)) \
			or (not weather.is_empty() and WindConfig.preset(weather).is_empty()) \
			or soft_hull not in ["", "on", "off"] or vehicle not in ["", "fixed-wing", "rotorcraft"] or selected.is_empty():
		_failures.append("fleet filters select no supported rows or contain an unknown aircraft, weather or soft-hull option")
		return
	if not _report.library.ok:
		_failures.append("app native library unavailable: " + str(_report.library.reason))
		for row: Dictionary in selected:
			var unavailable: Dictionary = row.duplicate(true)
			unavailable.status = "not-run"
			unavailable.reason = "app native library unavailable: " + str(_report.library.reason)
			_report.fleet.append(unavailable)
		return
	for row: Dictionary in selected:
		_fleet_case(row, warmup, samples)
	_report.fleet_scope.world_identity = _world_cache.get("world", {}).get("identity", "")
	for result: Dictionary in _report.fleet:
		match str(result.status):
			"pass": _report.fleet_scope.flight_passed += 1
			"reference-refused": _report.fleet_scope.reference_refused += 1
			"runtime-domain-refused": _report.fleet_scope.runtime_refused += 1
			"physical-terminal": _report.fleet_scope.physical_terminal += 1
			_: _report.fleet_scope.failed += 1
	_report.fleet_scope.matrix_complete = not scoped and _failures.is_empty() \
		and _report.fleet.size() == declared.size()


## Build independent sessions with the actual production backend request, data path,
## field and collision-world lifecycle. No research adapter installs the stage here.
func _build_fleet_session(row: Dictionary, requested_backend: String) -> Dictionary:
	var rotorcraft: bool = row.vehicle == "rotorcraft"
	var session: Node = HelicopterSession.new() if rotorcraft else Session.new()
	if not rotorcraft:
		session.experimental_native_macos = _experimental_native_macos
		if str(_options.get("trim-profile", "reference")) == "production":
			session.trim_throttle = Session.CRUISE_TRIM_THROTTLE
	if not session.setup_stage_backend(requested_backend):
		var reason := str(session.stage_backend_error)
		session.free()
		return {ok = false, reason = "backend selection failed: " + reason}
	session.input_enabled = true
	session.physics_enabled = true
	if not rotorcraft:
		session.crash_auto_restart = false
		session.soft_hull_contacts = bool(row.soft_hull)
	var path: String = Catalog.data_for(str(row.aircraft), str(row.battery))
	if path.is_empty():
		session.free()
		return {ok = false, reason = "catalog battery mode has no data path"}
	var setup_ok := true
	if rotorcraft:
		setup_ok = session.setup(path, str(row.aircraft))
	else:
		session.setup(path, str(row.aircraft))
	if (rotorcraft and not setup_ok) or (not rotorcraft and not session.is_flyable()):
		var reason := str(session.start_error) if rotorcraft else str(session.pause_reason)
		session.free()
		return {ok = false, reason = "aircraft setup failed: " + reason}
	var weather: Dictionary = WindConfig.preset(str(row.weather))
	if weather.is_empty() or not session.setup_weather(weather):
		var reason := str(session.weather_error)
		session.free()
		return {ok = false, reason = "weather setup failed: " + reason}
	var field: Dictionary = FieldLoader.load_from()
	if not field.ok or not session.set_field(field.field):
		session.free()
		return {ok = false, reason = "field load failed"}
	if _world_cache.is_empty():
		_world_cache = CollisionSetup.build(field.field)
	if not _world_cache.get("ok", false) or not session.set_collision_world(_world_cache.world):
		session.free()
		return {ok = false, reason = "collision world installation failed"}
	if rotorcraft:
		if not session.set_start_choice(str(row.case)):
			session.free()
			return {ok = false, reason = "helicopter start selection refused"}
	else:
		var lake_load: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
		if not lake_load.ok or not session.set_lake_context(lake_load.lake):
			session.free()
			return {ok = false, reason = "lake installation failed"}
		match str(row.case):
			"trim": session.start_choice = Session.START_AIRBORNE
			"airborne_half_power": session.start_choice = Session.START_HALF_POWER
			"runway": session.start_choice = Session.START_RUNWAY
			"hand_launch": session.start_choice = Session.START_HAND_LAUNCH
			_:
				session.free()
				return {ok = false, reason = "unknown fixed-wing start"}
	# Record the already-published reference owner before the real reset.  A
	# refused reset must retain this exact frame and evaluator set.
	var boundary := _fleet_is_observed_start(row)
	var before: Dictionary = {}
	if boundary:
		var config_row: Dictionary = row.duplicate(true)
		config_row.erase("expected") # classification is not part of the observed setup
		before = {kernel_guard = session.sim._capture_endpoint_guard(), owner_guard = _fleet_owner_snapshot(session),
			live_configuration = _fleet_live_configuration(session), frame = _fleet_frame(session), model = session.sim.model,
			callbacks = _fleet_callbacks(session), status = session.stage_backend_status(),
			reference_callbacks = _fleet_reference_callbacks_match(session),
			selection_valid = _fleet_start_selection_valid(session, row, weather, field.field, str(_options.get("trim-profile", "reference"))),
			helper = session.get("_native_stage"),
			configuration = var_to_bytes([config_row, session.aircraft.get("input_identity", {}), weather, field.field])}
	var reset_ok := true
	if rotorcraft:
		reset_ok = session.reset()
	else:
		session.reset()
	if not session.is_flyable() or not session.start_error.is_empty() or not session.sim.fault_reason.is_empty() \
			or session.sim.paused or not session.crash.is_empty() or (rotorcraft and not reset_ok):
		var reason := str(session.start_error) if not session.start_error.is_empty() else str(session.pause_reason)
		var result := {ok = false, phase = "reset", reason = "reset failed: " + reason}
		if boundary:
			var after_frame := _fleet_frame(session)
			var after_status: Dictionary = session.stage_backend_status()
			var outcome: Dictionary = session.runway_start_outcome.duplicate(true)
			var outcome_bytes := var_to_bytes(outcome)
			var after_callbacks := _fleet_callbacks(session)
			var config_row: Dictionary = row.duplicate(true)
			config_row.erase("expected")
			var after_config := var_to_bytes([config_row, session.aircraft.get("input_identity", {}), weather, field.field])
			var after_live_config := _fleet_live_configuration(session)
			var after_reference_callbacks := _fleet_reference_callbacks_match(session)
			var after_selection_valid := _fleet_start_selection_valid(session, row, weather, field.field, str(_options.get("trim-profile", "reference")))
			# These are the same non-mutating guards used by the reset transaction.
			# reset() intentionally publishes start_error after a refused transaction.
			var owner_guard_retained: bool = _fleet_owner_matches(session, before.owner_guard) and str(session.start_error) == reason
			var kernel_guard_retained: bool = session.sim._endpoint_guard_matches(before.kernel_guard)
			result["startup_proof"] = {
				requested = requested_backend, before_status = before.status, after_status = after_status,
				before_helper_absent = before.helper == null, after_helper_absent = session.get("_native_stage") == null,
				model_retained = before.model == session.sim.model,
				callbacks_retained = before.callbacks == after_callbacks \
					and (before.callbacks[0].is_valid() or before.callbacks[1].is_valid()),
				reference_callbacks_before = before.reference_callbacks,
				reference_callbacks_after = after_reference_callbacks,
				kernel_guard_retained = kernel_guard_retained, owner_guard_retained = owner_guard_retained,
				selection_valid_before = before.selection_valid, selection_valid_after = after_selection_valid,
				input_configuration_retained = before.configuration == after_config,
				live_configuration_retained = before.live_configuration == after_live_config,
				before_live_config_bytes_hex = before.live_configuration.hex_encode(),
				live_config_bytes_hex = after_live_config.hex_encode(),
				live_config_sha256 = _fleet_encoded_sha256(after_live_config),
				aircraft_sha256 = str(session.aircraft.get("input_identity", {}).get("sha256", "")),
				before_frame_bytes_hex = before.frame.hex_encode(), frame_bytes_hex = after_frame.hex_encode(),
				frame_sha256 = _fleet_encoded_sha256(after_frame),
				config_bytes_hex = after_config.hex_encode(), config_sha256 = _fleet_encoded_sha256(after_config),
				outcome_bytes_hex = outcome_bytes.hex_encode(), outcome_sha256 = _fleet_encoded_sha256(outcome_bytes),
				outcome_status = str(outcome.get("status", "")), outcome_ok = outcome.get("ok", null),
				outcome_message = str(outcome.get("message", "")), outcome_dictionary_empty = outcome.is_empty(),
				outcome_empty = outcome.get("state", PackedFloat64Array()).is_empty() \
					and outcome.get("rest_state", PackedFloat64Array()).is_empty() \
					and outcome.get("anchors", PackedFloat64Array()).is_empty(),
			}
		session.free()
		return result
	session.read_raw = _reader(session, str(row.case))
	return {ok = true, session = session}


static func _fleet_frame(session: Node) -> PackedByteArray:
	# As in research/performance/session_probe.gd: Variant encoding includes types,
	# lengths and tick boundaries; previous is part of the published state.
	var sim: Node = session.sim
	var frame: Array = [sim.tick, sim.state, sim.previous, sim.aux, sim.continuous,
		sim.inputs, sim.last_loads, sim.modes, sim.last_events]
	if session.get_script() == HelicopterSession:
		frame.append_array([session.commands, session.raw, session.shaft_phase,
			session.flight_mode, session.trainer_enabled, session.zero_drive_hold, session.power])
	return var_to_bytes(frame)


static func _fleet_callbacks(session: Node) -> Array:
	var model: Variant = session.sim.model
	return [model.stage, model.loads, model.rotor_momentum, model.block_loads,
		model.block_derivative, model.stage_rotor_momentum]


static func _fleet_reference_callbacks_match(session: Node) -> bool:
	var expected: Dictionary = FlightCallbacks.prepare_callbacks(session)
	if not expected.get("ok", false): return false
	var model: Variant = session.sim.model
	for field: String in FlightCallbacks.CALLBACK_FIELDS:
		if model.get(field) != expected.get(field): return false
	return RuntimeSimulation._guard_values_equal(model.events, expected.events) \
		and model.loads == Callable(session, "_loads") and model.rotor_momentum == Callable(session, "rotor_momentum") \
		and model.pre_tick == Callable(session, "_kernel_pre_step")


## Capture exactly the owner fields protected by FlightSession's start transaction.
static func _fleet_owner_snapshot(session: Node) -> Dictionary:
	var snapshot := {}
	for field: String in Session._START_OWNER_FIELDS:
		snapshot[field] = RuntimeSimulation._guard_copy(session.get(field))
	return snapshot


static func _fleet_owner_matches(session: Node, snapshot: Dictionary) -> bool:
	for field: String in Session._START_OWNER_FIELDS:
		if not snapshot.has(field): return false
		if field != "start_error" and not RuntimeSimulation._guard_values_equal(session.get(field), snapshot[field]):
			return false
	return true


## Observe live environment and placement inputs, beyond object-identity owner guards.
static func _fleet_live_configuration(session: Node) -> PackedByteArray:
	# The detached world can be several MiB; retain its exact typed digest in the
	# bounded configuration payload instead of duplicating the entire mesh table.
	var world_sha := _fleet_encoded_sha256(var_to_bytes(session.collision_world()))
	return var_to_bytes([session.weather_configuration(), session.environment.identity(),
		session._checkpoint_configuration(), session.get("_runway_field"), session.ground_field_id,
		session.ground_surfaces, session.airframe_surfaces, world_sha, session.lake_context(),
		session.start_choice, session.soft_hull_contacts, session.trim_throttle, session.selected_trim_throttle()])


static func _fleet_start_selection_valid(session: Node, row: Dictionary, weather: Dictionary, field: Dictionary,
		trim_profile: String = "reference") -> bool:
	var normalized: Dictionary = WindConfig.validate(weather)
	if not normalized.get("ok", false) or not RuntimeSimulation._guard_values_equal(session.weather_configuration(), normalized.config) \
			or not RuntimeSimulation._guard_values_equal(session.get("_runway_field"), field) \
			or str(session.ground_field_id) != str(field.get("id", "")) \
			or typeof(session.soft_hull_contacts) != TYPE_BOOL or session.soft_hull_contacts != row.soft_hull:
		return false
	if _fleet_is_trim_boundary(row):
		return session.start_choice == Session.START_HALF_POWER \
			and RuntimeSimulation._guard_values_equal(session.selected_trim_throttle(), 0.5)
	return session.start_choice == Session.START_RUNWAY and (is_nan(session.selected_trim_throttle()) \
		if trim_profile == "reference" else trim_profile == "production" and session.selected_trim_throttle() == 0.5)


static func _fleet_encoded_sha256(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish().hex_encode()


static func _fleet_hash_tick(digest: HashingContext, session: Node) -> void:
	digest.update(_fleet_frame(session))


static func _fleet_end(session: Node) -> Dictionary:
	return {tick = session.sim.tick, fault = str(session.sim.fault_reason), crashed = not session.crash.is_empty(),
		paused = session.sim.paused, held = not session.holds.is_empty(), pause_reason = str(session.pause_reason)}


static func _fleet_end_ok(end: Variant, ticks: int) -> bool:
	return end is Dictionary and typeof(end.get("tick")) == TYPE_INT and int(end.tick) == ticks \
		and typeof(end.get("fault")) == TYPE_STRING and end.fault.is_empty() \
		and typeof(end.get("crashed")) == TYPE_BOOL and not end.crashed \
		and typeof(end.get("paused")) == TYPE_BOOL and not end.paused \
		and typeof(end.get("held")) == TYPE_BOOL and not end.held


static func _fleet_stats_valid(stats: Variant) -> bool:
	return stats is Dictionary and typeof(stats.get("stage_calls")) == TYPE_INT \
		and typeof(stats.get("context_calls")) == TYPE_INT and stats.stage_calls >= 0 and stats.context_calls >= 0


static func _fleet_backend_error(session: Node, requested: String, identity: Dictionary,
		expected: Dictionary, helper: Variant, native: Object) -> String:
	if not _fleet_end_ok(_fleet_end(session), session.sim.tick):
		return "session is paused, held, crashed or faulted"
	return _fleet_backend_owner_error(session, requested, identity, expected, helper, native)


## The rejecting-tick proof intentionally permits the recorded fault, but still
## checks the same backend identity, helper ownership and callback set.
static func _fleet_backend_owner_error(session: Node, requested: String, identity: Dictionary,
		expected: Dictionary, helper: Variant, native: Object) -> String:
	var status: Dictionary = session.stage_backend_status()
	if status.get("requested") != requested or status.get("identity") != identity \
			or identity.get("backend") != requested:
		return "requested or actual backend changed"
	var model: Variant = session.sim.model
	if model.stage != expected.stage or model.loads != expected.loads or model.rotor_momentum != expected.rotor_momentum \
			or model.block_loads != expected.block_loads or model.block_derivative != expected.block_derivative \
			or model.stage_rotor_momentum != expected.stage_rotor_momentum:
		return "installed evaluators changed"
	if not expected.stage.is_valid() and not expected.loads.is_valid():
		return "no installed stage or body evaluator"
	if requested == NativeStage.BACKEND_NATIVE:
		if helper == null or native == null or session.get("_native_stage") != helper \
				or not helper.has_method("owns_stage") or not helper.owns_stage(session):
			return "production native evaluator is not installed or changed"
		if session.sim.continuous.is_empty():
			if expected.stage.is_valid() or expected.loads != Callable(native, "body_loads") \
					or expected.rotor_momentum != Callable(native, "body_rotor"):
				return "native body-load and rotor callbacks are not installed"
		elif expected.stage != Callable(native, "stage"):
			return "native joint stage is not installed"
	return ""


## Run without timing. The fingerprint includes the initial frame and every
## accepted warm-up/sample tick; a partial digest never becomes passing evidence.
func _fleet_run_session(session: Node, requested: String, warmup: int, samples: int,
		replay := false, bind_start := false) -> Dictionary:
	var status: Dictionary = session.stage_backend_status()
	var identity: Dictionary = status.get("identity", {}) if status.get("identity", {}) is Dictionary else {}
	var result := {complete = false, error = "", requested = requested, actual = str(identity.get("backend", "")),
		identity = identity.duplicate(true), reason = str(status.get("reason", "")),
		warmup_completed = 0, samples_completed = 0, fingerprint_boundaries = 0, fingerprint = "",
		end = _fleet_end(session), stage_in_use = "", stage_calls = 0, context_calls = 0,
		native_covered_every_tick = false, aircraft_sha256 = str(session.aircraft.get("input_identity", {}).get("sha256", "")),
		replay_requested = mini(HELICOPTER_REPLAY_TICKS, warmup + samples) if replay else 0,
		replay_completed = 0, replay_ok = false, replay_native_covered = false}
	if warmup <= 0 or samples <= 0:
		result.error = "warmup and samples must be positive"
		return result
	if not _fleet_end_ok(result.end, 0):
		result.error = "initial session is unhealthy or not at tick zero"
		return result
	if bind_start:
		result.automatic_domain_guarded = false
		result.start_sha256 = MacosDomain.start_sha256(session.get("start"), true)
		if result.start_sha256.is_empty():
			result.error = "production trim start is missing or invalid"
			return result
	var expected := {stage = session.sim.model.stage, loads = session.sim.model.loads,
		rotor_momentum = session.sim.model.rotor_momentum, block_loads = session.sim.model.block_loads,
		block_derivative = session.sim.model.block_derivative, stage_rotor_momentum = session.sim.model.stage_rotor_momentum}
	result.stage_in_use = str(expected.stage.get_method()) if expected.stage.is_valid() \
		else str(expected.loads.get_method()) if expected.loads.is_valid() else ""
	var helper: Variant = session.get("_native_stage") if requested == NativeStage.BACKEND_NATIVE else null
	var native: Object = helper.get("_native") if helper != null else null
	if requested == NativeStage.BACKEND_NATIVE and (native == null or not native.has_method("stage_stats") \
			or not native.has_method("reset_stage_stats")):
		result.error = "production native stage or counters unavailable: " + result.reason
		return result
	var error := _fleet_backend_error(session, requested, identity, expected, helper, native)
	if not error.is_empty():
		result.error = error + (": " + result.reason if not result.reason.is_empty() else "")
		return result
	var domain_context: Variant = null
	var domain_guard: Variant = null
	if bind_start and requested == NativeStage.BACKEND_NATIVE and helper.has_method("_macos_domain_matches"):
		var context: Variant = helper.get("_macos_domain_context")
		if context is Dictionary and not context.is_empty() and typeof(context.get("ok")) == TYPE_BOOL and context.ok \
				and context.get("guard") != null and bool(helper.call("_macos_domain_matches", session)):
			domain_context = context
			domain_guard = context.guard
			result.automatic_domain_guarded = true
	var previous_stats := {}
	if native != null:
		native.reset_stage_stats(false)
		previous_stats = helper.stage_stats()
		if not _fleet_stats_valid(previous_stats):
			result.error = "native counters are malformed"
			return result
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var saved := {}
	var replay_frames: Array[PackedByteArray] = []
	if replay:
		saved = session.checkpoint()
		if saved.is_empty():
			result.error = "helicopter checkpoint unavailable at tick zero"
			return result
		replay_frames.append(_fleet_frame(session))
	_fleet_hash_tick(digest, session)
	result.fingerprint_boundaries = 1
	for phase: String in ["warmup", "samples"]:
		var count: int = warmup if phase == "warmup" else samples
		for index: int in count:
			var tick: int = session.sim.tick
			var reads := _input_reads
			var advanced := _advance(session)
			var current_stats: Dictionary = helper.stage_stats() if native != null else {}
			error = _fleet_backend_error(session, requested, identity, expected, helper, native)
			if error.is_empty() and bind_start and result.automatic_domain_guarded:
				var current_context: Variant = helper.get("_macos_domain_context")
				if not current_context is Dictionary or not is_same(current_context, domain_context) \
						or typeof(current_context.get("ok")) != TYPE_BOOL or not current_context.ok \
						or not is_same(current_context.get("guard"), domain_guard):
					error = "automatic Mac domain guard changed during the flight"
			if error.is_empty() and (not advanced or session.sim.tick != tick + 1 or _input_reads != reads + 1):
				error = "tick or input did not advance exactly once"
			if error.is_empty() and native != null and (not _fleet_stats_valid(current_stats) \
					or not _native_tick_covered(previous_stats, current_stats)):
				error = "native stage or tick context did not cover this tick"
			if not error.is_empty():
				result.error = "%s tick %d: %s" % [phase, index + 1, error]
				result.end = _fleet_end(session)
				if _fleet_stats_valid(current_stats):
					result.stage_calls = current_stats.stage_calls
					result.context_calls = current_stats.context_calls
				return result
			previous_stats = current_stats
			result["warmup_completed" if phase == "warmup" else "samples_completed"] += 1
			_fleet_hash_tick(digest, session)
			result.fingerprint_boundaries += 1
			if replay and replay_frames.size() <= result.replay_requested:
				replay_frames.append(_fleet_frame(session))
	result.fingerprint = digest.finish().hex_encode()
	result.end = _fleet_end(session)
	if native != null:
		result.stage_calls = previous_stats.stage_calls
		result.context_calls = previous_stats.context_calls
		result.native_covered_every_tick = true
	result.complete = _fleet_end_ok(result.end, warmup + samples)
	if not result.complete:
		result.error = "final session is unhealthy or incomplete"
		return result
	if replay:
		var restored: Variant = session.restore_checkpoint(saved)
		if not restored is Dictionary or not restored.get("ok", false) or _fleet_frame(session) != replay_frames[0]:
			result.complete = false
			result.error = "helicopter checkpoint restore refused or changed initial state"
			return result
		session.sim.set_paused(false)
		previous_stats = helper.stage_stats() if native != null else {}
		for index: int in result.replay_requested:
			var tick: int = session.sim.tick
			var reads := _input_reads
			var advanced := _advance(session)
			var current_stats: Dictionary = helper.stage_stats() if native != null else {}
			error = _fleet_backend_error(session, requested, identity, expected, helper, native)
			if error.is_empty() and (not advanced or session.sim.tick != tick + 1 or _input_reads != reads + 1):
				error = "tick or input did not advance exactly once"
			if error.is_empty() and native != null and (not _fleet_stats_valid(current_stats) \
					or not _native_tick_covered(previous_stats, current_stats)):
				error = "native stage or tick context did not cover replay tick"
			if error.is_empty() and _fleet_frame(session) != replay_frames[index + 1]:
				error = "restored continuation differs from the recorded state"
			if not error.is_empty():
				result.complete = false
				result.error = "replay tick %d: %s" % [index + 1, error]
				return result
			result.replay_completed += 1
			previous_stats = current_stats
		result.replay_ok = true
		result.replay_native_covered = native != null
	return result


static func _fleet_pair_error(reference: Dictionary, native: Dictionary, warmup: int, samples: int,
		bind_start := false) -> String:
	if warmup <= 0 or samples <= 0:
		return "warmup and samples must be positive"
	for pair: Array in [[native, NativeStage.BACKEND_NATIVE], [reference, NativeStage.BACKEND_REFERENCE]]:
		var run: Dictionary = pair[0]
		var requested: String = pair[1]
		if not run.get("complete", false):
			return requested + " run incomplete: " + str(run.get("error", "not run"))
		var identity: Variant = run.get("identity", {})
		if run.get("requested") != requested or run.get("actual") != requested \
				or not identity is Dictionary or identity.get("backend") != requested:
			return requested + " run did not use its requested backend"
		if int(run.get("warmup_completed", -1)) != warmup or int(run.get("samples_completed", -1)) != samples \
				or int(run.get("fingerprint_boundaries", -1)) != warmup + samples + 1 \
				or not _fleet_end_ok(run.get("end"), warmup + samples):
			return requested + " run has incomplete or unhealthy ticks"
		var fingerprint: String = str(run.get("fingerprint", ""))
		var aircraft_sha: String = str(run.get("aircraft_sha256", ""))
		if fingerprint.length() != 64 or not fingerprint.is_valid_hex_number() \
				or aircraft_sha.length() != 64 or not aircraft_sha.is_valid_hex_number():
			return requested + " run lacks a complete fingerprint or aircraft identity"
	if not native.get("native_covered_every_tick", false) \
			or int(native.get("context_calls", 0)) < warmup + samples \
			or int(native.get("stage_calls", 0)) < 4 * (warmup + samples):
		return "native run lacked per-tick stage/context coverage"
	var replay_requested: int = int(native.get("replay_requested", 0))
	if replay_requested != int(reference.get("replay_requested", 0)):
		return "reference and native replay lengths differ"
	if replay_requested > 0:
		for run: Dictionary in [reference, native]:
			if not run.get("replay_ok", false) or int(run.get("replay_completed", -1)) != replay_requested:
				return "checkpoint replay incomplete"
		if not native.get("replay_native_covered", false):
			return "native checkpoint replay lacked per-tick coverage"
	if reference.aircraft_sha256 != native.aircraft_sha256:
		return "reference and native aircraft identities differ"
	if bind_start:
		if typeof(reference.get("automatic_domain_guarded")) != TYPE_BOOL \
				or reference.automatic_domain_guarded or typeof(native.get("automatic_domain_guarded")) != TYPE_BOOL:
			return "production domain guard evidence is missing or malformed"
		var reference_start: Variant = reference.get("start_sha256")
		var native_start: Variant = native.get("start_sha256")
		if typeof(reference_start) != TYPE_STRING or reference_start.length() != 64 \
				or not reference_start.is_valid_hex_number() or reference_start != reference_start.to_lower() \
				or typeof(native_start) != TYPE_STRING or native_start != reference_start:
			return "reference and native production start identities differ or are invalid"
	if reference.fingerprint != native.fingerprint:
		return "reference and native typed state fingerprints differ"
	return ""


func _fleet_execute(row: Dictionary, requested: String, warmup: int, samples: int) -> Dictionary:
	var built := _build_fleet_session(row, requested)
	if not built.ok:
		return {complete = false, requested = requested, error = built.reason}
	var session: Node = built.session
	var bind_start: bool = row.vehicle == "fixed-wing" and str(_options.get("trim-profile", "reference")) == "production"
	var result := _fleet_run_session(session, requested, warmup, samples, row.vehicle == "rotorcraft", bind_start)
	session.free()
	return result


# Resolve the observed row independently of its claimed default and expectation.
static func _fleet_start_spec(row: Dictionary) -> Dictionary:
	if row.get("vehicle") != "fixed-wing":
		return {}
	var cases: Dictionary
	match row.get("case"):
		"runway": cases = RUNWAY_START_BOUNDARIES
		"airborne_half_power": cases = TRIM_START_BOUNDARIES
		_: return {}
	var group: Dictionary = cases.get(row.get("aircraft"), {})
	if group.is_empty() or row.get("weather") != group.weather:
		return {}
	return group.batteries.get(row.get("battery"), {})


static func _fleet_is_observed_start(row: Dictionary) -> bool:
	var spec := _fleet_start_spec(row)
	return not spec.is_empty() and typeof(row.get("soft_hull")) == TYPE_BOOL \
		and is_same(row.get("default_battery"), spec.default_battery)


static func _fleet_is_runway_boundary(row: Dictionary) -> bool:
	return row.get("case") == "runway" and _fleet_is_observed_start(row)


static func _fleet_is_trim_boundary(row: Dictionary) -> bool:
	return row.get("case") == "airborne_half_power" and _fleet_is_observed_start(row)


static func _fleet_expected_refusal(row: Dictionary, built: Dictionary) -> bool:
	if row.get("expected") != "reference-refusal" or built.get("ok", false) \
			or built.get("phase") != "reset":
		return false
	if row.get("vehicle") == "rotorcraft" and row.get("aircraft") == "xcell-60-research" \
			and row.get("battery") == "ideal" and row.get("weather") == "hot-high":
		match row.get("case"):
			"airborne":
				return built.get("reason") == "reset failed: Helicopter start refused: " + HELICOPTER_TRIM_REFUSAL
			"ground":
				return built.get("reason") == "reset failed: Ground trainer control reference refused: " + HELICOPTER_TRIM_REFUSAL
		return false
	if _fleet_is_runway_boundary(row):
		return built.get("reason") == STIK_RUNWAY_REFUSAL
	if _fleet_is_trim_boundary(row):
		return built.get("reason") == TRIM_START_BOUNDARIES[row.aircraft].reason
	return _fleet_is_stik_runway_refusal(row) and built.get("reason") == STIK_RUNWAY_REFUSAL


## The declared Stik-family runway refusals (STIK_RUNWAY_REFUSAL_CASES), both contact settings.
static func _fleet_is_stik_runway_refusal(row: Dictionary) -> bool:
	var batteries: Array = STIK_RUNWAY_REFUSAL_CASES.get(str(row.get("weather")), {}).get(str(row.get("aircraft")), [])
	return row.get("vehicle") == "fixed-wing" and row.get("case") == "runway" \
		and str(row.get("battery")) in batteries and typeof(row.get("soft_hull")) == TYPE_BOOL


static func _fleet_expected_refusal_pair(row: Dictionary, reference: Dictionary, native: Dictionary,
		trim_profile: String = "reference") -> bool:
	if not _fleet_expected_refusal(row, reference) or not _fleet_expected_refusal(row, native) \
			or reference.get("reason") != native.get("reason"):
		return false
	if not _fleet_is_observed_start(row):
		return true
	var ref: Variant = reference.get("startup_proof")
	var nat: Variant = native.get("startup_proof")
	if not _fleet_start_proof_valid(row, ref, NativeStage.BACKEND_REFERENCE, trim_profile) \
			or not _fleet_start_proof_valid(row, nat, NativeStage.BACKEND_NATIVE, trim_profile):
		return false
	for key: String in ["frame_bytes_hex", "config_bytes_hex", "outcome_bytes_hex", "live_config_bytes_hex"]:
		if ref.get(key) != nat.get(key): return false
	return true


static func _fleet_linux_observations_apply() -> bool:
	return OS.get_name() == "Linux" and Engine.get_architecture_name() == "x86_64"


static func _fleet_start_proof_valid(row: Dictionary, proof: Variant, requested: String,
		trim_profile: String = "reference") -> bool:
	if not _fleet_is_observed_start(row) or not proof is Dictionary \
			or requested not in [NativeStage.BACKEND_REFERENCE, NativeStage.BACKEND_NATIVE]:
		return false
	var runway := _fleet_is_runway_boundary(row)
	var spec := _fleet_start_spec(row)
	if not runway and not _fleet_linux_observations_apply():
		return false
	var backend_reason := "" if requested == NativeStage.BACKEND_REFERENCE else "pending configuration requires reset"
	var expected_status := {requested = requested, identity = NativeStage.reference_identity(), reason = backend_reason}
	for key: String in ["before_helper_absent", "after_helper_absent", "model_retained", "callbacks_retained",
			"reference_callbacks_before", "reference_callbacks_after", "kernel_guard_retained", "owner_guard_retained",
			"selection_valid_before", "selection_valid_after", "input_configuration_retained",
			"live_configuration_retained", "outcome_empty"]:
		if typeof(proof.get(key)) != TYPE_BOOL or not proof[key]: return false
	if typeof(proof.get("outcome_dictionary_empty")) != TYPE_BOOL: return false
	if proof.get("requested") != requested or proof.get("before_status") != expected_status \
			or proof.get("after_status") != expected_status \
			or proof.get("aircraft_sha256") != spec.aircraft_sha256 \
			or proof.get("before_frame_bytes_hex") != proof.get("frame_bytes_hex") \
			or proof.get("before_live_config_bytes_hex") != proof.get("live_config_bytes_hex"):
		return false
	var live_hex: Variant = proof.get("live_config_bytes_hex")
	if trim_profile not in ["reference", "production"]: return false
	var profile: Dictionary = spec
	if OS.get_name() == "macOS" and Engine.get_architecture_name() == "arm64" and spec.has("macos_arm64"):
		profile = spec.macos_arm64[trim_profile]
	elif trim_profile == "production" and spec.has("production"):
		profile = spec.production
	var expected_live: String
	if runway and is_same(profile, spec):
		var aircraft_pins: Dictionary = RUNWAY_LIVE_CONFIG_V9.get(row.aircraft, {})
		var battery_pins: Dictionary = aircraft_pins.get(row.battery, {})
		expected_live = str(battery_pins.get("on" if row.soft_hull else "off", ""))
	else:
		expected_live = profile.live_config_sha256["on" if row.soft_hull else "off"]
	if typeof(live_hex) != TYPE_STRING or live_hex.is_empty() or live_hex.length() > 1048576 \
			or live_hex.length() % 2 != 0 or not live_hex.is_valid_hex_number() \
			or expected_live.is_empty() or proof.get("live_config_sha256") != expected_live \
			or proof.live_config_sha256 != _fleet_encoded_sha256(live_hex.hex_decode()):
		return false
	var expected_hashes := {frame = profile.frame_sha256,
		config = spec.config_sha256["on" if row.soft_hull else "off"], outcome = profile.outcome_sha256}
	for key: String in ["frame", "config", "outcome"]:
		var encoded: Variant = proof.get(key + "_bytes_hex")
		if typeof(encoded) != TYPE_STRING or encoded.is_empty() or encoded.length() > 262144 \
				or encoded.length() % 2 != 0 or not encoded.is_valid_hex_number() \
				or proof.get(key + "_sha256") != expected_hashes[key] \
				or _fleet_encoded_sha256(encoded.hex_decode()) != expected_hashes[key]:
			return false
	var outcome: Variant = bytes_to_var(str(proof.outcome_bytes_hex).hex_decode())
	if not outcome is Dictionary: return false
	if not runway:
		return outcome.is_empty() and proof.get("outcome_dictionary_empty") == true \
			and proof.get("outcome_status") == "" and proof.get("outcome_ok") == null \
			and proof.get("outcome_message") == "" and proof.get("outcome_empty") == true
	return typeof(outcome.get("ok")) == TYPE_BOOL and not outcome.ok \
		and typeof(proof.get("outcome_ok")) == TYPE_BOOL and not proof.outcome_ok \
		and proof.get("outcome_dictionary_empty") == false \
		and outcome.get("status") == "numerical_unresolved" \
		and outcome.get("message") == STIK_RUNWAY_REFUSAL.trim_prefix("reset failed: ") \
		and proof.get("outcome_status") == outcome.status and proof.get("outcome_ok") == false \
		and proof.get("outcome_message") == outcome.message and proof.get("outcome_empty") == true \
		and outcome.get("state", PackedFloat64Array()).is_empty() \
		and outcome.get("rest_state", PackedFloat64Array()).is_empty() \
		and outcome.get("anchors", PackedFloat64Array()).is_empty()


## Only the six reproduced runway/gusty rows have this source-domain boundary.
static func _fleet_runtime_tick(row: Dictionary) -> int:
	if row.get("expected") != "runtime-domain-refusal" or row.get("vehicle") != "fixed-wing" \
			or row.get("battery") != "ideal" or row.get("case") != "runway" \
			or row.get("weather") != "gusty" or typeof(row.get("soft_hull")) != TYPE_BOOL \
			or not GLOW_REVERSE_CASES.has(row.get("aircraft")):
		return -1
	var expected: int = GLOW_REVERSE_CASES[row.aircraft].tick
	return expected if typeof(row.get("expected_runtime_tick")) == TYPE_INT and row.expected_runtime_tick == expected else -1


static func _fleet_rollback_frame(session: Node) -> PackedByteArray:
	var sim: Node = session.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.aux, sim.continuous,
		sim.modes, sim.last_loads, sim.last_events])


static func _fleet_bytes_sha(value: Variant) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(value))
	return digest.finish().hex_encode()


static func _fleet_finite_array(value: Variant, expected_size: int) -> bool:
	if not value is PackedFloat64Array or value.size() != expected_size:
		return false
	for number: float in value:
		if not is_finite(number): return false
	return true


static func _fleet_runtime_payload_valid(trial: Variant, context: Variant, tick: int, stage_fraction: float) -> bool:
	if not trial is Array or trial.size() != 3 or not context is Array or context.size() != 8 \
			or not _fleet_finite_array(trial[0], RB.SIZE) or not RuntimeSimulation.state_is_valid(trial[0]) \
			or not _fleet_finite_array(trial[1], GlowFlight.SIZE + 3) or typeof(trial[2]) != TYPE_FLOAT \
			or not is_finite(trial[2]) or not _fleet_finite_array(context[0], 14) \
			or not _fleet_finite_array(context[1], 4) or not _fleet_finite_array(context[2], 5):
		return false
	var values: PackedFloat64Array = trial[1]
	if values[0] != 0.0 or values[7] != 0.0 or values[8] != 2.0 \
			or values[GlowFlight.SOURCE_MODE_INDEX] != float(GlowFlight.MODE_MAIN_TANK):
		return false
	for index: int in [3, 4, 5]:
		if typeof(context[index]) != TYPE_FLOAT or not is_finite(context[index]): return false
	var tick_time: float = float(tick) * (1.0 / 240.0)
	return context[3] == tick_time and trial[2] == tick_time + (1.0 / 240.0) * stage_fraction \
		and context[4] == 0.0 and context[5] == 0.0 and context[6] == false and context[7] == false \
		and typeof(context[6]) == TYPE_BOOL and typeof(context[7]) == TYPE_BOOL


## Re-evaluate only the rejected reference trial, with the captured pre-rollback context.
## This observes the existing source law; it changes no aircraft or kernel physics.
static func _fleet_reverse_reference(session: Node, trial: Dictionary, feed_factor: float) -> Dictionary:
	if not trial.get("body") is PackedFloat64Array or not trial.get("continuous") is PackedFloat64Array \
			or not trial.get("aux") is PackedFloat64Array or not trial.get("inputs") is PackedFloat64Array \
			or typeof(trial.get("stage_time")) != TYPE_FLOAT or not is_finite(trial.stage_time) \
			or not is_finite(feed_factor) or feed_factor not in [0.0, 2.0]:
		return {}
	var body: PackedFloat64Array = trial.body
	var values: PackedFloat64Array = trial.continuous
	if not session.sim._array_is_finite(body, RB.SIZE) or not session.sim._array_is_finite(values) \
			or values.size() != GlowFlight.SIZE + session.wheel_count() or values[0] != 0.0 \
			or not session.sim._array_is_finite(trial.aux) or not session.sim._array_is_finite(trial.inputs):
		return {}
	var old_aux: PackedFloat64Array = session.sim.aux
	var old_inputs: PackedFloat64Array = session.sim.inputs
	session.sim.aux = trial.aux.duplicate()
	session.sim.inputs = trial.inputs.duplicate()
	var proof := _fleet_reverse_reference_at_context(session, body, values, trial.stage_time, feed_factor)
	session.sim.aux = old_aux
	session.sim.inputs = old_inputs
	return proof


static func _fleet_reverse_reference_at_context(session: Node, body: PackedFloat64Array,
		values: PackedFloat64Array, at: float, feed_factor: float) -> Dictionary:
	var prop: Dictionary = session.aircraft.model.propulsion
	if not prop.has("glow") or not prop.glow.has("fuel_feed") or session.engine_running:
		return {}
	var install: Dictionary = prop.glow
	var state: Dictionary = GlowFlight.unpack(values, install)
	if state.is_empty() or bool(state.running) or values[GlowFlight.SOURCE_MODE_INDEX] != float(GlowFlight.MODE_MAIN_TANK):
		return {}
	var point: Dictionary = GlowFlight.point(session, body, values, at, true)
	if point.get("ok", false) or point.get("message") != GLOW_FEED_ENDPOINT_ERROR:
		return {}
	var air: Dictionary = session.air_data(body, at)
	var ambient: Dictionary = GlowFlight._environment(session, body)
	var prop_air: Dictionary = FlightPropulsion.stage_air_velocity(body, air, prop)
	if not ambient.get("ok", false) or not prop_air.get("ok", false):
		return {}
	var hub: PackedFloat64Array = prop_air.velocity_body
	var density: float = ambient.rho_kgm3
	var evaluator: Variant = session.get_meta(GlowFlight.PROPELLER_EVALUATOR_META, null)
	var identity_matches: bool = session.get_meta(GlowFlight.EVALUATOR_IDENTITY_META, {}) == install.identity
	var blade: Dictionary = GlowFlight.Blade.evaluate_prepared(evaluator, 0.0, M.dot(hub, prop.axis), density) \
		if evaluator is GlowFlight.Blade.PreparedEvaluator and identity_matches \
		else GlowFlight.Blade.evaluate(0.0, M.dot(hub, prop.axis), density, install.propeller)
	var mass_context: Dictionary = GlowFlight._stage_mass_context(session, values)
	if not blade.get("ok", false) or not mass_context.get("ok", false):
		return {}
	var mass: Dictionary = mass_context.properties
	var airframe: Dictionary = GlowFlight._airframe(session, body, values, air, hub, 0.0, blade, density)
	var coast: Dictionary = GlowFlight.Source.evaluate(install.profile, 0.001,
		GlowFlight.admission_at(install, state.air_fraction, 0.001), values[12],
		1.225 * float(ambient.engine_charge_ratio), false)
	if airframe.is_empty() or not coast.get("ok", false):
		return {}
	var local_cooling: float = M.norm(hub) + sqrt(maxf(0.0, blade.thrust_n) \
		/ (2.0 * density * PI * prop.diameter * prop.diameter / 4.0))
	var life_evaluator: Variant = session.get_meta(GlowFlight.EVALUATOR_META, null)
	var lifecycle_floor: float = 0.0 if install.has("feed_line") else install.unusable_fuel_kg
	var lifecycle: Dictionary = GlowFlight._lifecycle_evaluate(install, state, 0.0, local_cooling, ambient,
		values[12], feed_factor, life_evaluator, identity_matches, session, lifecycle_floor)
	if not lifecycle.get("ok", false):
		return {}
	var rejected_coupling: Dictionary = GlowFlight._stage_coupling(session, body, values, install, state,
		lifecycle.source, blade, airframe, mass, ambient)
	if rejected_coupling.get("ok", false):
		return {}
	var force: PackedFloat64Array = airframe.external.slice(0, 3)
	var torque: PackedFloat64Array = M.sub(airframe.external.slice(3, 6), M.cross(mass.cg_body_m, force))
	var rates: PackedFloat64Array = body.slice(RB.RATE, RB.RATE + 3)
	var alpha: PackedFloat64Array = RB.inertia_mul(mass.inverse,
		M.sub(torque, M.cross(rates, RB.inertia_mul(mass.inertia, rates))))
	var axial_alpha: float = M.dot(prop.axis, alpha)
	var friction: float = -float(coast.shaft_torque_nm)
	var demand: float = -float(blade.torque_nm) - float(prop.rotor_inertia) * axial_alpha
	if not is_finite(friction) or friction <= 0.0 or not is_finite(demand) \
			or not is_finite(axial_alpha) or not is_finite(float(blade.torque_nm)) \
			or not is_finite(float(prop.rotor_inertia)) or float(prop.rotor_inertia) <= 0.0 or demand >= -friction:
		return {}
	return {code = GLOW_REVERSE_CODE, origin = "feed_endpoint", feed_factor = feed_factor, rpm = 0.0,
		demand_nm = demand, friction_nm = friction, prop_load_torque_nm = float(blade.torque_nm),
		axial_acceleration_rad_s2 = axial_alpha, rotor_inertia_kg_m2 = float(prop.rotor_inertia)}


static func _fleet_runtime_proof_error(row: Dictionary, proof: Dictionary, warmup: int, samples: int) -> String:
	var tick := _fleet_runtime_tick(row)
	if tick < 0 or warmup <= 0 or samples <= 0 or warmup + samples <= tick:
		return "undeclared runtime-domain row or horizon"
	var spec: Dictionary = GLOW_REVERSE_CASES[str(row.aircraft)]
	for field: String in ["prefix_equal_every_tick", "terminal_equal", "reference_rollback", "native_rollback",
			"reference_owner_retained", "native_owner_retained", "native_covered_every_tick", "trial_equal",
			"context_equal", "reference_result_empty"]:
		if typeof(proof.get(field)) != TYPE_BOOL or not proof[field]:
			return "runtime-domain proof flag is missing: " + field
	if proof.get("code") != GLOW_REVERSE_CODE or proof.get("origin") != "feed_endpoint" \
			or typeof(proof.get("accepted_ticks")) != TYPE_INT or proof.accepted_ticks != tick \
			or typeof(proof.get("attempted_tick")) != TYPE_INT or proof.attempted_tick != tick + 1 \
			or typeof(proof.get("requested_ticks")) != TYPE_INT or proof.requested_ticks != warmup + samples \
			or typeof(proof.get("warmup_completed")) != TYPE_INT or proof.warmup_completed != mini(warmup, tick) \
			or typeof(proof.get("samples_completed")) != TYPE_INT or proof.samples_completed != maxi(0, tick - warmup):
		return "runtime-domain tick, phase or branch differs"
	if typeof(proof.get("prefix_boundaries")) != TYPE_INT or proof.prefix_boundaries != tick + 1 \
			or typeof(proof.get("reference_prefix_sha256")) != TYPE_STRING \
			or proof.reference_prefix_sha256.length() != 64 or not proof.reference_prefix_sha256.is_valid_hex_number() \
			or proof.get("native_prefix_sha256") != proof.reference_prefix_sha256 \
			or proof.get("prefix_equal_every_tick") != true or proof.get("terminal_equal") != true \
			or proof.get("reference_rollback") != true or proof.get("native_rollback") != true:
		return "runtime-domain accepted prefix or rollback differs"
	var reference_end: Variant = proof.get("reference_end")
	var native_end: Variant = proof.get("native_end")
	if not reference_end is Dictionary or not native_end is Dictionary or reference_end != native_end \
			or reference_end.get("tick") != tick or reference_end.get("fault") != GLOW_REVERSE_FAULT \
			or reference_end.get("paused") != true or reference_end.get("crashed") != false \
			or reference_end.get("held") != false:
		return "runtime-domain terminal state differs"
	var identity: Variant = proof.get("native_identity")
	var reference_identity: Variant = proof.get("reference_identity")
	var aircraft_hash: Variant = proof.get("reference_aircraft_sha256")
	if typeof(aircraft_hash) != TYPE_STRING or aircraft_hash.length() != 64 or not aircraft_hash.is_valid_hex_number() \
			or proof.get("native_aircraft_sha256") != aircraft_hash:
		return "runtime-domain aircraft identities differ"
	if spec.has("aircraft_sha256") and aircraft_hash != spec.aircraft_sha256:
		return "runtime-domain aircraft differs from the observed fixture"
	if not reference_identity is Dictionary or reference_identity.get("backend") != "gdscript_reference" \
			or not identity is Dictionary or identity.get("backend") != "native" or identity.get("abi_version") != 2 \
			or proof.get("native_owner_retained") != true or proof.get("native_covered_every_tick") != true \
			or typeof(proof.get("reference_input_reads")) != TYPE_INT or proof.reference_input_reads != tick + 1 \
			or typeof(proof.get("native_input_reads")) != TYPE_INT or proof.native_input_reads != tick + 1 \
			or typeof(proof.get("native_stage_calls")) != TYPE_INT \
			or proof.native_stage_calls < 4 * tick + spec.rejected_stage_calls \
			or typeof(proof.get("native_context_calls")) != TYPE_INT or proof.native_context_calls < tick + 1 \
			or typeof(proof.get("rejected_stage_calls")) != TYPE_INT \
			or proof.rejected_stage_calls != spec.rejected_stage_calls \
			or typeof(proof.get("rejected_context_calls")) != TYPE_INT or proof.rejected_context_calls != 1 \
			or proof.rejected_stage_calls > proof.native_stage_calls \
			or proof.rejected_context_calls > proof.native_context_calls \
			or typeof(proof.get("native_diagnostic_stage_call")) != TYPE_INT \
			or proof.get("native_diagnostic_stage_call") != proof.native_stage_calls \
			or typeof(proof.get("native_diagnostic_context_call")) != TYPE_INT \
			or proof.get("native_diagnostic_context_call") != proof.native_context_calls:
		return "runtime-domain native ownership, input or stage coverage is incomplete"
	if proof.get("trial_equal") != true or proof.get("context_equal") != true \
			or proof.get("reference_result_empty") != true:
		return "runtime-domain rejected trial or sampled context differs"
	for field: String in ["trial", "context"]:
		var encoded: Variant = proof.get(field + "_bytes_hex")
		var expected_hash: Variant = proof.get(field + "_sha256")
		var native_encoded: Variant = proof.get("native_" + field + "_bytes_hex")
		var native_hash: Variant = proof.get("native_" + field + "_sha256")
		if typeof(encoded) != TYPE_STRING or encoded.is_empty() or encoded.length() > 4096 or encoded.length() % 2 != 0 \
				or not encoded.is_valid_hex_number() or typeof(expected_hash) != TYPE_STRING \
				or expected_hash.length() != 64 or not expected_hash.is_valid_hex_number() \
				or native_encoded != encoded or native_hash != expected_hash:
			return "runtime-domain typed " + field + " evidence is malformed"
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(encoded.hex_decode())
		if digest.finish().hex_encode() != expected_hash:
			return "runtime-domain typed " + field + " hash differs"
		if spec.has(field + "_sha256") and expected_hash != spec[field + "_sha256"]:
			return "runtime-domain typed " + field + " differs from the observed fixture"
	var trial_payload: Variant = bytes_to_var(str(proof.trial_bytes_hex).hex_decode())
	var context_payload: Variant = bytes_to_var(str(proof.context_bytes_hex).hex_decode())
	if not _fleet_runtime_payload_valid(trial_payload, context_payload, tick, float(spec.stage_fraction)):
		return "runtime-domain typed trial or context shape differs"
	var reference: Variant = proof.get("reference_cause")
	var native: Variant = proof.get("native_cause")
	if not reference is Dictionary or not native is Dictionary or reference.get("code") != GLOW_REVERSE_CODE \
			or native.get("code") != GLOW_REVERSE_CODE or reference.get("origin") != "feed_endpoint" \
			or native.get("origin") != "feed_endpoint" or typeof(native.get("feed_factor")) not in [TYPE_FLOAT, TYPE_INT] \
			or typeof(reference.get("feed_factor")) not in [TYPE_FLOAT, TYPE_INT] \
			or not is_finite(float(native.feed_factor)) or float(native.feed_factor) not in [0.0, 2.0]:
		return "runtime-domain rejecting branch is missing"
	if spec.has("feed_factor") and native.feed_factor != spec.feed_factor:
		return "runtime-domain feed factor differs from the observed branch"
	var ref_values := PackedFloat64Array()
	var native_values := PackedFloat64Array()
	for field: String in ["feed_factor", "rpm", "demand_nm", "friction_nm", "prop_load_torque_nm",
			"axial_acceleration_rad_s2", "rotor_inertia_kg_m2"]:
		if typeof(reference.get(field)) not in [TYPE_FLOAT, TYPE_INT] \
				or typeof(native.get(field)) not in [TYPE_FLOAT, TYPE_INT] \
				or not is_finite(float(reference[field])) or not is_finite(float(native[field])):
			return "runtime-domain numeric branch evidence is malformed"
		ref_values.append(float(reference[field]))
		native_values.append(float(native[field]))
	if spec.has("cause_bytes_hex") and ref_values.to_byte_array().hex_encode() != spec.cause_bytes_hex:
		return "runtime-domain cause differs from the observed fixture"
	var computed_demand: float = -ref_values[4] - ref_values[6] * ref_values[5]
	if var_to_bytes(ref_values) != var_to_bytes(native_values) or ref_values[1] != 0.0 \
			or ref_values[2] != computed_demand \
			or ref_values[3] <= 0.0 or ref_values[6] <= 0.0 or ref_values[2] >= -ref_values[3]:
		return "runtime-domain finite reverse-demand violation differs"
	return ""


## The reference stage is wrapped only for the known rejecting attempt. The native
## stage remains installed and its opt-in diagnostic records the actual C++ rejection.
func _fleet_runtime_run(reference: Node, native_session: Node, row: Dictionary,
		warmup: int, samples: int) -> Dictionary:
	var tick := _fleet_runtime_tick(row)
	if tick < 0 or warmup <= 0 or samples <= 0 or warmup + samples <= tick:
		return {error = "undeclared runtime-domain row or horizon"}
	var status: Dictionary = native_session.stage_backend_status()
	var identity: Variant = status.get("identity", {})
	var ref_status: Dictionary = reference.stage_backend_status()
	var ref_identity: Variant = ref_status.get("identity", {})
	var helper: Variant = native_session.get("_native_stage")
	var native: Object = helper.get("_native") if helper != null else null
	if not identity is Dictionary or native == null or not native.has_method("stage_stats") \
			or not native.has_method("reset_stage_stats") \
			or not native.has_method("set_stage_rejection_diagnostics") \
			or not native.has_method("stage_rejection_diagnostic"):
		return {error = "native stage, ownership or rejection diagnostic unavailable"}
	var model: Variant = native_session.sim.model
	var expected := {stage = model.stage, loads = model.loads, rotor_momentum = model.rotor_momentum,
		block_loads = model.block_loads, block_derivative = model.block_derivative,
		stage_rotor_momentum = model.stage_rotor_momentum}
	var ref_model: Variant = reference.sim.model
	var ref_expected := {stage = ref_model.stage, loads = ref_model.loads, rotor_momentum = ref_model.rotor_momentum,
		block_loads = ref_model.block_loads, block_derivative = ref_model.block_derivative,
		stage_rotor_momentum = ref_model.stage_rotor_momentum}
	var ref_aircraft_hash: String = str(reference.aircraft.get("input_identity", {}).get("sha256", ""))
	var native_aircraft_hash: String = str(native_session.aircraft.get("input_identity", {}).get("sha256", ""))
	if not ref_identity is Dictionary or ref_model.stage != GlowFlight.evaluate.bind(reference) \
			or ref_aircraft_hash.length() != 64 or not ref_aircraft_hash.is_valid_hex_number() \
			or ref_aircraft_hash != native_aircraft_hash \
			or not _fleet_backend_error(reference, NativeStage.BACKEND_REFERENCE, ref_identity, ref_expected, null, null).is_empty() \
			or not _fleet_backend_error(native_session, NativeStage.BACKEND_NATIVE, identity, expected, helper, native).is_empty() \
			or _fleet_frame(reference) != _fleet_frame(native_session):
		return {error = "initial reference/native state or native owner differs"}
	native.reset_stage_stats(false)
	var previous: Dictionary = helper.stage_stats()
	if not _fleet_stats_valid(previous):
		return {error = "native counters are malformed"}
	var reference_digest := HashingContext.new()
	var native_digest := HashingContext.new()
	reference_digest.start(HashingContext.HASH_SHA256)
	native_digest.start(HashingContext.HASH_SHA256)
	_fleet_hash_tick(reference_digest, reference)
	_fleet_hash_tick(native_digest, native_session)
	var reference_reads := 0
	var native_reads := 0
	for index in tick:
		var reads := _input_reads
		var ref_advanced := _advance(reference)
		var ref_delta := _input_reads - reads
		reference_reads += ref_delta
		reads = _input_reads
		var native_advanced := _advance(native_session)
		var native_delta := _input_reads - reads
		native_reads += native_delta
		var stats: Dictionary = helper.stage_stats()
		if not ref_advanced or not native_advanced or ref_delta != 1 or native_delta != 1 \
				or reference.sim.tick != index + 1 or native_session.sim.tick != index + 1 \
				or not _fleet_backend_error(reference, NativeStage.BACKEND_REFERENCE, ref_identity, ref_expected, null, null).is_empty() \
				or not _fleet_backend_error(native_session, NativeStage.BACKEND_NATIVE, identity, expected, helper, native).is_empty() \
				or not _fleet_stats_valid(stats) or not _native_tick_covered(previous, stats) \
				or _fleet_frame(reference) != _fleet_frame(native_session):
			return {error = "runtime-domain accepted prefix failed at tick %d" % (index + 1)}
		previous = stats
		_fleet_hash_tick(reference_digest, reference)
		_fleet_hash_tick(native_digest, native_session)
	var reference_before := _fleet_rollback_frame(reference)
	var native_before := _fleet_rollback_frame(native_session)
	var ref_sim: Node = reference.sim
	if ref_sim.model.stage != GlowFlight.evaluate.bind(reference) \
			or not _fleet_backend_error(reference, NativeStage.BACKEND_REFERENCE, ref_identity, ref_expected, null, null).is_empty():
		return {error = "reference evaluator or owner changed before the rejected attempt"}
	var original: Callable = ref_sim.model.stage
	var capture := {calls = 0, invalid = 0, trial = {}}
	var reference_wrapper := func(body: PackedFloat64Array, continuous: PackedFloat64Array, at: float) -> Variant:
		capture.calls += 1
		var candidate: Variant = original.call(body, continuous, at)
		if not ref_sim._joint_stage_is_valid(candidate):
			capture.invalid += 1
			var deflection: Dictionary = reference._deflections(ref_sim.aux)
			var brake_index: int = reference.wheel_brake_input_index()
			var brake: float = ref_sim.inputs[brake_index] if brake_index >= 0 and brake_index < ref_sim.inputs.size() else 0.0
			capture.trial = {body = body.duplicate(), continuous = continuous.duplicate(), stage_time = at,
				aux = ref_sim.aux.duplicate(), inputs = ref_sim.inputs.duplicate(),
				deflections = PackedFloat64Array([deflection.elevator, deflection.aileron_right,
					deflection.aileron_left, deflection.rudder, deflection.get("flap", 0.0)]),
				tick_time = ref_sim.time(), brake = brake, throttle = reference.propulsion_throttle(),
				engine_running = reference.engine_running, injected_cut = reference.failure_power_cut_active(),
				result = candidate}
		return candidate
	ref_sim.model.stage = reference_wrapper
	var wrapped_expected := ref_expected.duplicate()
	wrapped_expected.stage = reference_wrapper
	native.set_stage_rejection_diagnostics(true)
	var reads := _input_reads
	var ref_advanced := _advance(reference)
	var ref_delta := _input_reads - reads
	reference_reads += ref_delta
	reads = _input_reads
	var native_advanced := _advance(native_session)
	var native_delta := _input_reads - reads
	native_reads += native_delta
	var final_stats: Dictionary = helper.stage_stats()
	var diagnostic: Variant = native.stage_rejection_diagnostic()
	if ref_advanced or native_advanced or ref_delta != 1 or native_delta != 1 \
			or capture.invalid != 1 or not capture.trial is Dictionary or capture.trial.is_empty() \
			or not diagnostic is Dictionary or diagnostic.is_empty() or not _fleet_stats_valid(final_stats):
		return {error = "runtime-domain rejecting attempt or diagnostic is missing"}
	var trial: Dictionary = capture.trial
	var ref_trial := [trial.body, trial.continuous, trial.stage_time]
	var native_trial := [diagnostic.get("body"), diagnostic.get("continuous"), diagnostic.get("stage_time")]
	var context_fields := ["aux", "inputs", "deflections", "tick_time", "brake", "throttle", "engine_running", "injected_cut"]
	var ref_context := []
	var native_context := []
	for field: String in context_fields:
		ref_context.append(trial.get(field))
		native_context.append(diagnostic.get(field))
	var trial_bytes := var_to_bytes(ref_trial)
	var context_bytes := var_to_bytes(ref_context)
	var native_trial_bytes := var_to_bytes(native_trial)
	var native_context_bytes := var_to_bytes(native_context)
	var factor: Variant = diagnostic.get("feed_factor")
	var reference_cause := _fleet_reverse_reference(reference, trial, float(factor)) \
		if typeof(factor) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(factor)) else {}
	var native_cause := {}
	for field: String in ["code", "origin", "feed_factor", "rpm", "demand_nm", "friction_nm", "prop_load_torque_nm",
			"axial_acceleration_rad_s2", "rotor_inertia_kg_m2"]:
		native_cause[field] = diagnostic.get(field)
	var proof := {code = diagnostic.get("code"), origin = diagnostic.get("origin"),
		accepted_ticks = tick, attempted_tick = tick + 1, requested_ticks = warmup + samples,
		warmup_completed = mini(warmup, tick), samples_completed = maxi(0, tick - warmup),
		prefix_boundaries = tick + 1, reference_prefix_sha256 = reference_digest.finish().hex_encode(),
		native_prefix_sha256 = native_digest.finish().hex_encode(), prefix_equal_every_tick = true,
		terminal_equal = _fleet_frame(reference) == _fleet_frame(native_session),
		reference_rollback = _fleet_rollback_frame(reference) == reference_before,
		native_rollback = _fleet_rollback_frame(native_session) == native_before,
		reference_end = _fleet_end(reference), native_end = _fleet_end(native_session),
		reference_identity = ref_identity.duplicate(true), reference_owner_retained = original == GlowFlight.evaluate.bind(reference) \
			and _fleet_backend_owner_error(reference, NativeStage.BACKEND_REFERENCE, ref_identity, \
				wrapped_expected, null, null).is_empty(),
		reference_aircraft_sha256 = ref_aircraft_hash, native_aircraft_sha256 = native_aircraft_hash,
		native_identity = identity.duplicate(true), native_owner_retained = _fleet_backend_owner_error(
			native_session, NativeStage.BACKEND_NATIVE, identity, expected, helper, native).is_empty(),
		native_covered_every_tick = true, reference_input_reads = reference_reads, native_input_reads = native_reads,
		native_stage_calls = final_stats.stage_calls, native_context_calls = final_stats.context_calls,
		rejected_stage_calls = int(final_stats.stage_calls) - int(previous.stage_calls),
		rejected_context_calls = int(final_stats.context_calls) - int(previous.context_calls),
		native_diagnostic_stage_call = diagnostic.get("stage_call"),
		native_diagnostic_context_call = diagnostic.get("context_call"),
		trial_equal = trial_bytes == native_trial_bytes, context_equal = context_bytes == native_context_bytes,
		reference_result_empty = trial.result is Dictionary and trial.result.is_empty(),
		trial_bytes_hex = trial_bytes.hex_encode(), trial_sha256 = _fleet_bytes_sha(ref_trial),
		native_trial_bytes_hex = native_trial_bytes.hex_encode(), native_trial_sha256 = _fleet_bytes_sha(native_trial),
		context_bytes_hex = context_bytes.hex_encode(), context_sha256 = _fleet_bytes_sha(ref_context),
		native_context_bytes_hex = native_context_bytes.hex_encode(), native_context_sha256 = _fleet_bytes_sha(native_context),
		reference_cause = reference_cause, native_cause = native_cause}
	if diagnostic.get("stage_call") != final_stats.stage_calls or diagnostic.get("context_call") != final_stats.context_calls \
			or proof.rejected_stage_calls != capture.calls:
		return {error = "runtime-domain diagnostic did not come from the actual rejecting stage"}
	var error := _fleet_runtime_proof_error(row, proof, warmup, samples)
	return {error = error, proof = proof}


func _fleet_runtime_case(row: Dictionary, warmup: int, samples: int) -> void:
	var reference := _build_fleet_session(row, NativeStage.BACKEND_REFERENCE)
	var native := _build_fleet_session(row, NativeStage.BACKEND_NATIVE)
	var outcome: Dictionary
	if not reference.get("ok", false) or not native.get("ok", false):
		outcome = {error = "runtime-domain setup failed: reference=%s; native=%s" \
			% [reference.get("reason", "ok"), native.get("reason", "ok")]}
	else:
		outcome = _fleet_runtime_run(reference.session, native.session, row, warmup, samples)
	if reference.get("ok", false): reference.session.free()
	if native.get("ok", false): native.session.free()
	var error: String = str(outcome.get("error", "runtime-domain proof missing"))
	var result: Dictionary = row.duplicate(true)
	result.status = "runtime-domain-refused" if error.is_empty() else "fail"
	result.reason = GLOW_REVERSE_CODE if error.is_empty() else error
	result.fingerprint_equal = false
	result.reference = {complete = false, requested = NativeStage.BACKEND_REFERENCE}
	result.native = {complete = false, requested = NativeStage.BACKEND_NATIVE}
	result.runtime_domain = outcome.get("proof", {})
	_report.fleet.append(result)
	_compare("fleet_runtime_domain_refusal", PackedFloat64Array([1.0]),
		PackedFloat64Array([1.0 if error.is_empty() else 0.0]), row)
	if not error.is_empty():
		_failures.append("fleet %s/%s/%s/soft=%s runtime-domain proof: %s" \
			% [row.aircraft, row.case, row.weather, row.soft_hull, error])
	print("NK3_FLEET aircraft=%s battery=%s case=%s weather=%s soft_hull=%s status=%s reason=%s" \
		% [row.aircraft, row.battery, row.case, row.weather, row.soft_hull, result.status, result.reason])


static func _fleet_terminal_spec(row: Dictionary) -> Dictionary:
	if row.get("vehicle") != "fixed-wing" or row.get("case") != "hand_launch":
		return {}
	if row.get("weather") == "crosswind" and row.get("aircraft") == "moonrunner-x99":
		if row.get("battery") == "pack":
			return MOONRUNNER_CROSSWIND.pack["on" if is_same(row.get("soft_hull"), true) else "off"]
		if row.get("battery") == "ideal":
			return MOONRUNNER_CROSSWIND.ideal
	if row.get("weather") != "spatial-crosswind-v1":
		return {}
	var batteries: Dictionary = TERMINAL_CASES.get(row.get("aircraft"), {})
	return batteries.get(row.get("battery"), {})


static func _fleet_terminal_tick(row: Dictionary) -> int:
	var spec := _fleet_terminal_spec(row)
	if spec.is_empty() or typeof(row.get("soft_hull")) != TYPE_BOOL \
			or not is_same(row.get("default_battery"), spec.default_battery) \
			or row.get("expected") != "physical-terminal" or not is_same(row.get("expected_terminal_tick"), spec.tick):
		return -1
	return spec.tick


static func _fleet_terminal_snapshot(value: Variant) -> Dictionary:
	if value == null: return {}
	var result := {}
	for property: Dictionary in value.get_property_list():
		var name := str(property.name)
		if name in TERMINAL_SNAPSHOT_FIELDS: result[name] = value.get(property.name)
	return result


static func _fleet_terminal_view(session: Node) -> Dictionary:
	var crash: Dictionary = session.crash.duplicate()
	if crash.has("impact"): crash.impact = _fleet_terminal_snapshot(crash.impact)
	return {tick = session.sim.tick, paused = session.sim.paused, fault = session.sim.fault_reason,
		pause_reason = session.pause_reason, crash = crash, contacts = session.contact_events(),
		scenery_damage = session.scenery_damage(), last_scenery = _fleet_terminal_snapshot(session.last_scenery_event()),
		pending_crash = _fleet_terminal_snapshot(session.get("_pending_crash")),
		pending_scenery = _fleet_terminal_snapshot(session.get("_pending_scenery_event")),
		pending_damage = session.get("_pending_scenery_damage"), raw = session.raw.duplicate(true),
		commands = session.commands.duplicate(true)}


static func _fleet_terminal_physical(session: Node) -> PackedByteArray:
	return var_to_bytes([session.aircraft.model, session.aircraft.get("input_identity", {}), session.sim.mass,
		session.sim.inertia, session.sim.gravity, session.sim.dt(), session.sim.model.state_layout_identity,
		session.input_enabled, session.physics_enabled, session.crash_auto_restart,
		session.start_choice, session.soft_hull_contacts, session.start])


## Check the live selections every tick without repeatedly serializing the full
## detached collision world. Its complete typed identity is checked at the
## initial, committed-terminal and stopped boundaries.
static func _fleet_terminal_live_guard(session: Node) -> PackedByteArray:
	var world: Variant = session.get("_collision_world")
	return var_to_bytes([session.weather_configuration(), session.environment.identity(),
		session.get("_runway_field"), session.ground_field_id, session.ground_surfaces,
		session.airframe_surfaces, world.get("identity", "") if world is Dictionary else null,
		session.lake_context(), session.start_choice, session.soft_hull_contacts,
		session.trim_throttle, session.selected_trim_throttle()])


static func _fleet_terminal_model_snapshot(session: Node) -> Dictionary:
	var fields := {}
	for field: String in RuntimeSimulation._ENDPOINT_MODEL_FIELDS:
		fields[field] = RuntimeSimulation._guard_copy(session.sim.model.get(field))
	return {model = session.sim.model, fields = fields}


static func _fleet_terminal_model_matches(session: Node, snapshot: Dictionary) -> bool:
	if session.sim.model != snapshot.get("model") or not snapshot.get("fields") is Dictionary: return false
	for field: String in RuntimeSimulation._ENDPOINT_MODEL_FIELDS:
		if not snapshot.fields.has(field) \
				or not RuntimeSimulation._guard_values_equal(session.sim.model.get(field), snapshot.fields[field]):
			return false
	return true


static func _fleet_terminal_live_parts_match(reference: PackedByteArray, native: PackedByteArray) -> bool:
	var a: Variant = bytes_to_var(reference)
	var b: Variant = bytes_to_var(native)
	if not a is Array or not b is Array or a.size() != 13 or b.size() != a.size(): return false
	# Checkpoint configuration intentionally includes backend identity.
	for index: int in a.size():
		if index != 2 and var_to_bytes(a[index]) != var_to_bytes(b[index]): return false
	return true


## A soft hull can stop at the session guard after sampling input for the next step.
## The last accepted tick alone still has a healthy endpoint in that case.
static func _fleet_terminal_attempt(spec: Dictionary) -> int:
	return spec.tick + int(spec.get("before_step", false))


static func _fleet_terminal_view_ok(view: Dictionary, spec: Dictionary) -> bool:
	var crash: Variant = view.get("crash")
	var contacts: Variant = view.get("contacts")
	var event_index: int = spec.get("event_index", 0)
	if typeof(view.get("tick")) != TYPE_INT or view.tick != spec.tick \
			or view.get("paused") != true or view.get("fault") != "" \
			or not crash is Dictionary or not contacts is Dictionary \
			or not view.get("raw") is Dictionary or not view.get("commands") is Dictionary \
			or not crash.get("impact") is Dictionary or not contacts.get("events") is Array \
			or contacts.events.size() != spec.get("event_count", 1) or not contacts.events[event_index] is Dictionary \
			or view.get("pending_crash") != {} or view.get("pending_scenery") != {} \
			or view.get("pending_damage") != {}:
		return false
	var impact: Dictionary = crash.impact
	var event: Dictionary = contacts.events[event_index]
	if impact.get("tick") != spec.tick or impact.get("point_index") != spec.point_index \
			or event.get("tick") != spec.tick or event.get("point_index") != spec.point_index \
			or event.get("event_type") != "impact" or event.get("lifecycle") != "new" \
			or event.get("response") != "terminal" or view.raw.get("throttle") != 0.0 \
			or view.commands.get("throttle") != 1.0:
		return false
	if spec.get("code") == "hull_terminal_impact":
		return impact.get("trigger") == "hull_contact" and event.get("source") == "hull" \
			and event.get("contact_id") == spec.probe and event.get("measure", {}).get("speed_mps") == impact.get("speed_mps") \
			and impact.get("soft_rule") == ("impact" if spec.get("before_step", false) else "")
	return impact.get("trigger") == "scenery" \
		and impact.get("obstacle_id") == spec.obstacle \
		and impact.get("obstacle_kind") == "tree_foliage" and impact.get("obstacle_part") == "crown" \
		and impact.get("response_status") == "terminal" \
		and impact.get("terminal") == true and typeof(impact.get("normal_speed_mps")) == TYPE_FLOAT \
		and is_finite(impact.normal_speed_mps) and impact.normal_speed_mps >= 22.0 \
		and var_to_bytes(impact) == var_to_bytes(view.get("last_scenery")) \
		and event.get("contact_id") == impact.obstacle_id and event.get("probe_id") == spec.probe \
		and event.get("source") == "scenery" and event.get("response_status") == "terminal"


## Pinned source observations ensure matching, rehashed forged bytes cannot be
## admitted as the observed physical event or configuration.
static func _fleet_terminal_proof_error(row: Dictionary, proof: Dictionary, warmup: int, samples: int) -> String:
	if not _fleet_linux_observations_apply():
		return "physical-terminal observation requires Linux x86_64"
	var tick := _fleet_terminal_tick(row)
	var spec := _fleet_terminal_spec(row)
	if tick < 0 or warmup <= 0 or samples <= 0 or warmup + samples < _fleet_terminal_attempt(spec):
		return "undeclared physical-terminal row or horizon"
	var attempt := _fleet_terminal_attempt(spec)
	if not is_same(proof.get("terminal_accepted"), attempt == tick):
		return "physical-terminal step acceptance differs"
	for field: String in ["prefix_equal_every_tick", "view_equal_every_tick", "native_owner_every_tick",
			"reference_owner_every_tick", "model_contract_retained", "native_covered_every_tick",
			"physical_configuration_retained", "live_configuration_retained", "no_holds",
			"one_input_each_every_tick", "previous_state_retained", "stopped_unchanged"]:
		if typeof(proof.get(field)) != TYPE_BOOL or not proof[field]: return "missing physical-terminal flag: " + field
	for item: Array in [["accepted_ticks", tick], ["requested_ticks", warmup + samples],
			["warmup_completed", mini(warmup, tick)], ["samples_completed", maxi(0, tick - warmup)],
			["prefix_boundaries", attempt + 1], ["terminal_tick", tick], ["stopped_attempts", 2],
			["reference_input_reads", attempt], ["native_input_reads", attempt],
			["native_context_calls", tick], ["native_stage_calls", 4 * tick]]:
		if typeof(proof.get(item[0])) != TYPE_INT or proof[item[0]] != item[1]:
			return "physical-terminal count differs: " + str(item[0])
	if proof.get("code") != spec.get("code", TERMINAL_CODE) or proof.get("aircraft_sha256") != spec.aircraft_sha256 \
			or proof.get("world_identity") != spec.world \
			or proof.get("reference_prefix_sha256") != spec.prefix \
			or proof.get("native_prefix_sha256") != spec.prefix \
			or proof.get("reference_view_prefix_sha256") != spec.view_prefix \
			or proof.get("native_view_prefix_sha256") != spec.view_prefix:
		return "physical-terminal identity or prefix differs"
	var config: Dictionary = spec.configs["on" if row.soft_hull else "off"]
	var identities: Dictionary = spec.identities.duplicate()
	identities.physical_configuration = config.physical
	identities.reference_live_configuration = config.reference
	identities.native_live_configuration = config.native
	for field: String in identities:
		var value: Variant = proof.get(field + "_bytes_hex")
		if typeof(value) != TYPE_STRING or value.is_empty() or value.length() % 2 != 0 \
				or not value.is_valid_hex_number(): return "malformed typed physical-terminal " + field
		if proof.get(field + "_sha256") != identities[field] \
				or _fleet_encoded_sha256(value.hex_decode()) != identities[field]:
			return "physical-terminal typed identity differs: " + field
	if proof.get("stopped_frame_bytes_hex") != proof.get("terminal_frame_bytes_hex") \
			or proof.get("stopped_view_bytes_hex") != proof.get("terminal_view_bytes_hex"):
		return "stopped physical-terminal state changed"
	var ref_identity: Variant = proof.get("reference_identity")
	var native_identity: Variant = proof.get("native_identity")
	if not ref_identity is Dictionary or ref_identity != {backend = NativeStage.BACKEND_REFERENCE} \
			or not native_identity is Dictionary or typeof(native_identity.get("abi_version")) != TYPE_INT \
			or native_identity != spec.native:
		return "physical-terminal backend identity differs"
	if not proof.get("terminal_view") is Dictionary or not _fleet_terminal_view_ok(proof.terminal_view, spec) \
			or var_to_bytes(proof.terminal_view).hex_encode() != proof.terminal_view_bytes_hex:
		return "physical-terminal event or committed state differs"
	return ""


func _fleet_terminal_run(reference: Node, native_session: Node, row: Dictionary,
		warmup: int, samples: int) -> Dictionary:
	var tick := _fleet_terminal_tick(row)
	var spec := _fleet_terminal_spec(row)
	if tick < 0 or warmup <= 0 or samples <= 0 or warmup + samples < _fleet_terminal_attempt(spec):
		return {error = "undeclared physical-terminal row or horizon"}
	var attempt := _fleet_terminal_attempt(spec)
	var rstatus: Dictionary = reference.stage_backend_status()
	var nstatus: Dictionary = native_session.stage_backend_status()
	var ridentity: Dictionary = rstatus.get("identity", {})
	var nidentity: Dictionary = nstatus.get("identity", {})
	var helper: Variant = native_session.get("_native_stage")
	var native: Object = helper.get("_native") if helper != null else null
	if native == null or not native.has_method("stage_stats") or not native.has_method("reset_stage_stats"):
		return {error = "physical-terminal native stage or counters unavailable"}
	var rm: Variant = reference.sim.model
	var nm: Variant = native_session.sim.model
	var re := {stage = rm.stage, loads = rm.loads, rotor_momentum = rm.rotor_momentum,
		block_loads = rm.block_loads, block_derivative = rm.block_derivative, stage_rotor_momentum = rm.stage_rotor_momentum}
	var ne := {stage = nm.stage, loads = nm.loads, rotor_momentum = nm.rotor_momentum,
		block_loads = nm.block_loads, block_derivative = nm.block_derivative, stage_rotor_momentum = nm.stage_rotor_momentum}
	var rmodel := _fleet_terminal_model_snapshot(reference)
	var nmodel := _fleet_terminal_model_snapshot(native_session)
	var physical := _fleet_terminal_physical(reference)
	var native_physical := _fleet_terminal_physical(native_session)
	var rlive := _fleet_live_configuration(reference)
	var nlive := _fleet_live_configuration(native_session)
	var rlive_guard := _fleet_terminal_live_guard(reference)
	var nlive_guard := _fleet_terminal_live_guard(native_session)
	var rframe := _fleet_frame(reference)
	var nframe := _fleet_frame(native_session)
	var rview := _fleet_terminal_view(reference)
	var nview := _fleet_terminal_view(native_session)
	if physical != native_physical or not _fleet_terminal_live_parts_match(rlive, nlive) \
			or rstatus.get("reason") != "" or nstatus.get("reason") != "" \
			or rframe != nframe or var_to_bytes(rview) != var_to_bytes(nview) \
			or not _fleet_backend_error(reference, NativeStage.BACKEND_REFERENCE, ridentity, re, null, null).is_empty() \
			or not _fleet_backend_error(native_session, NativeStage.BACKEND_NATIVE, nidentity, ne, helper, native).is_empty():
		return {error = "physical-terminal initial configuration, frame or owner differs"}
	native.reset_stage_stats(false)
	var prior: Dictionary = helper.stage_stats()
	if not _fleet_stats_valid(prior) or prior.context_calls != 0 or prior.stage_calls != 0:
		return {error = "physical-terminal native counters did not reset"}
	var rd := HashingContext.new(); rd.start(HashingContext.HASH_SHA256)
	var nd := HashingContext.new(); nd.start(HashingContext.HASH_SHA256)
	var rv := HashingContext.new(); rv.start(HashingContext.HASH_SHA256)
	var nv := HashingContext.new(); nv.start(HashingContext.HASH_SHA256)
	var initial := rframe
	rd.update(rframe); nd.update(nframe); rv.update(var_to_bytes(rview)); nv.update(var_to_bytes(nview))
	var preceding := PackedByteArray()
	var reference_reads := 0
	var native_reads := 0
	var previous_retained := false
	for index: int in attempt:
		var rstate: PackedFloat64Array = reference.sim.state.duplicate()
		var nstate: PackedFloat64Array = native_session.sim.state.duplicate()
		preceding = rframe
		var reads := _input_reads
		var ra := _advance(reference)
		var rr := _input_reads - reads
		reference_reads += rr
		reads = _input_reads
		var na := _advance(native_session)
		var nr := _input_reads - reads
		native_reads += nr
		var stats: Dictionary = helper.stage_stats()
		rframe = _fleet_frame(reference); nframe = _fleet_frame(native_session)
		rview = _fleet_terminal_view(reference); nview = _fleet_terminal_view(native_session)
		var final_tick := index + 1 == attempt
		var guarded := index == tick
		var rerror := _fleet_backend_owner_error(reference, NativeStage.BACKEND_REFERENCE, ridentity, re, null, null) \
			if final_tick else _fleet_backend_error(reference, NativeStage.BACKEND_REFERENCE, ridentity, re, null, null)
		var nerror := _fleet_backend_owner_error(native_session, NativeStage.BACKEND_NATIVE, nidentity, ne, helper, native) \
			if final_tick else _fleet_backend_error(native_session, NativeStage.BACKEND_NATIVE, nidentity, ne, helper, native)
		if guarded and (stats != prior or rframe != preceding):
			return {error = "session guard advanced the kernel or changed the accepted frame"}
		var accepted := mini(index + 1, tick)
		if ra == guarded or na == guarded or rr != 1 or nr != 1 or reference.sim.tick != accepted \
				or native_session.sim.tick != accepted or not rerror.is_empty() or not nerror.is_empty() \
				or reference.stage_backend_status().get("reason") != "" \
				or native_session.stage_backend_status().get("reason") != "" \
				or _fleet_terminal_physical(reference) != physical or _fleet_terminal_physical(native_session) != physical \
				or _fleet_terminal_live_guard(reference) != rlive_guard \
				or _fleet_terminal_live_guard(native_session) != nlive_guard \
				or not _fleet_terminal_model_matches(reference, rmodel) \
				or not _fleet_terminal_model_matches(native_session, nmodel) \
				or not _fleet_stats_valid(stats) or (not guarded and not _native_tick_covered(prior, stats)) \
				or rframe != nframe or var_to_bytes(rview) != var_to_bytes(nview):
			return {error = "physical-terminal paired boundary failed at tick %d" % (index + 1)}
		if not guarded:
			previous_retained = reference.sim.previous == rstate and native_session.sim.previous == nstate
		prior = stats
		rd.update(rframe); nd.update(nframe); rv.update(var_to_bytes(rview)); nv.update(var_to_bytes(nview))
	if not previous_retained or not reference.holds.is_empty() or not native_session.holds.is_empty() \
			or _fleet_live_configuration(reference) != rlive or _fleet_live_configuration(native_session) != nlive \
			or not _fleet_terminal_view_ok(rview, spec) or not _fleet_terminal_view_ok(nview, spec):
		return {error = "physical-terminal committed collision was not observed"}
	var terminal_frame := rframe
	var terminal_view := var_to_bytes(rview)
	for ignored: int in 2:
		if _advance(reference) or _advance(native_session) or _fleet_frame(reference) != terminal_frame \
				or _fleet_frame(native_session) != terminal_frame \
				or var_to_bytes(_fleet_terminal_view(reference)) != terminal_view \
				or var_to_bytes(_fleet_terminal_view(native_session)) != terminal_view \
				or _fleet_terminal_physical(reference) != physical or _fleet_terminal_physical(native_session) != physical \
				or _fleet_live_configuration(reference) != rlive or _fleet_live_configuration(native_session) != nlive \
				or not reference.holds.is_empty() or not native_session.holds.is_empty() \
				or reference.stage_backend_status().get("reason") != "" \
				or native_session.stage_backend_status().get("reason") != "" \
				or not _fleet_terminal_model_matches(reference, rmodel) \
				or not _fleet_terminal_model_matches(native_session, nmodel) \
				or not _fleet_backend_owner_error(reference, NativeStage.BACKEND_REFERENCE, ridentity, re, null, null).is_empty() \
				or not _fleet_backend_owner_error(native_session, NativeStage.BACKEND_NATIVE, nidentity, ne, helper, native).is_empty() \
				or helper.stage_stats() != prior:
			return {error = "physical-terminal changed after a stopped advance"}
	var payloads := {initial_frame = initial, preceding_frame = preceding, terminal_frame = terminal_frame,
		terminal_view = terminal_view, impact = var_to_bytes(rview.crash.impact),
		contact_state = var_to_bytes(rview.contacts), contact_event = var_to_bytes(rview.contacts.events[spec.get("event_index", 0)]),
		physical_configuration = physical, reference_live_configuration = rlive, native_live_configuration = nlive}
	var proof := {code = spec.get("code", TERMINAL_CODE), aircraft_sha256 = str(reference.aircraft.get("input_identity", {}).get("sha256", "")),
		world_identity = str(reference.collision_world().get("identity", "")),
		accepted_ticks = tick, requested_ticks = warmup + samples, warmup_completed = mini(warmup, tick),
		samples_completed = maxi(0, tick - warmup), prefix_boundaries = attempt + 1, terminal_tick = tick,
		stopped_attempts = 2, reference_input_reads = reference_reads, native_input_reads = native_reads,
		native_context_calls = prior.context_calls, native_stage_calls = prior.stage_calls,
		reference_prefix_sha256 = rd.finish().hex_encode(), native_prefix_sha256 = nd.finish().hex_encode(),
		reference_view_prefix_sha256 = rv.finish().hex_encode(), native_view_prefix_sha256 = nv.finish().hex_encode(),
		prefix_equal_every_tick = true, view_equal_every_tick = true, native_owner_every_tick = true,
		reference_owner_every_tick = true, model_contract_retained = true, native_covered_every_tick = true,
		physical_configuration_retained = true, live_configuration_retained = true, no_holds = true,
		one_input_each_every_tick = true, terminal_accepted = attempt == tick, previous_state_retained = true,
		stopped_unchanged = true, reference_identity = ridentity, native_identity = nidentity,
		terminal_view = rview, stopped_frame_bytes_hex = terminal_frame.hex_encode(),
		stopped_view_bytes_hex = terminal_view.hex_encode()}
	for field: String in payloads:
		proof[field + "_bytes_hex"] = payloads[field].hex_encode()
		proof[field + "_sha256"] = _fleet_encoded_sha256(payloads[field])
	var error := _fleet_terminal_proof_error(row, proof, warmup, samples)
	return {error = error, proof = proof}


func _fleet_terminal_case(row: Dictionary, warmup: int, samples: int) -> void:
	var reference := _build_fleet_session(row, NativeStage.BACKEND_REFERENCE)
	var native := _build_fleet_session(row, NativeStage.BACKEND_NATIVE)
	var outcome := {error = "physical-terminal setup failed"}
	if reference.get("ok", false) and native.get("ok", false):
		outcome = _fleet_terminal_run(reference.session, native.session, row, warmup, samples)
	if reference.get("ok", false): reference.session.free()
	if native.get("ok", false): native.session.free()
	var error: String = str(outcome.get("error", "physical-terminal proof missing"))
	var result: Dictionary = row.duplicate(true)
	result.status = "physical-terminal" if error.is_empty() else "fail"
	result.reason = outcome.proof.code if error.is_empty() else error
	result.reference = {complete = false, requested = NativeStage.BACKEND_REFERENCE}
	result.native = {complete = false, requested = NativeStage.BACKEND_NATIVE}
	result.fingerprint_equal = false
	result.physical_terminal = outcome.get("proof", {})
	_report.fleet.append(result)
	_compare("fleet_physical_terminal", PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if error.is_empty() else 0.0]), row)
	if not error.is_empty(): _failures.append("fleet physical terminal: " + error)
	print("NK3_FLEET aircraft=%s case=%s weather=%s soft_hull=%s status=%s reason=%s" % [
		row.aircraft, row.case, row.weather, row.soft_hull, result.status, result.reason])


func _fleet_case(row: Dictionary, warmup: int, samples: int) -> void:
	# Classify from the installation before applying the requested horizon.
	# A missing declaration cannot turn an observed boundary into a flight.
	var terminal_tick := _fleet_terminal_tick(row)
	var expectation: Variant = row.get("expected", "flight")
	var invalid_start: bool = not _fleet_start_spec(row).is_empty() \
		and (expectation != "reference-refusal" or not _fleet_is_observed_start(row))
	if expectation == "unqualified" or invalid_start \
			or (terminal_tick < 0 and (expectation == "physical-terminal" or not _fleet_terminal_spec(row).is_empty())):
		var result: Dictionary = row.duplicate(true)
		result.status = "fail"
		result.reason = "fleet row lacks a matching boundary declaration"
		result.fingerprint_equal = false
		_report.fleet.append(result)
		_failures.append(result.reason)
		return
	if terminal_tick >= 0 and warmup + samples >= _fleet_terminal_attempt(_fleet_terminal_spec(row)):
		_fleet_terminal_case(row, warmup, samples)
		return
	if row.get("expected") == "runtime-domain-refusal" and warmup + samples > _fleet_runtime_tick(row):
		_fleet_runtime_case(row, warmup, samples)
		return
	if row.get("expected", "flight") == "reference-refusal":
		var reference := _build_fleet_session(row, NativeStage.BACKEND_REFERENCE)
		var native := _build_fleet_session(row, NativeStage.BACKEND_NATIVE)
		var expected := _fleet_expected_refusal_pair(row, reference, native, str(_options.get("trim-profile", "reference")))
		var reference_reason := str(reference.get("reason", "reference unexpectedly started"))
		var native_reason := str(native.get("reason", "native unexpectedly started"))
		if reference.get("ok", false): reference.session.free()
		if native.get("ok", false): native.session.free()
		var reason := reference_reason if expected else "reference: %s; native: %s" % [reference_reason, native_reason]
		var result: Dictionary = row.duplicate(true)
		result.status = "reference-refused" if expected else "fail"
		result.reason = reason
		result.reference = {complete = false, requested = NativeStage.BACKEND_REFERENCE,
			phase = str(reference.get("phase", "")), error = reference_reason}
		result.native = {complete = false, requested = NativeStage.BACKEND_NATIVE,
			phase = str(native.get("phase", "")), error = native_reason}
		result.fingerprint_equal = false
		if _fleet_is_observed_start(row):
			result.startup_proof = {reference = reference.get("startup_proof", {}),
				native = native.get("startup_proof", {})}
		_report.fleet.append(result)
		_compare("fleet_reference_refusal", PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if expected else 0.0]), row)
		if not expected:
			_failures.append("fleet %s/%s/%s expected matching reset refusals: %s" % [row.aircraft, row.case, row.weather, reason])
		print("NK3_FLEET aircraft=%s case=%s weather=%s status=%s reason=%s" % [row.aircraft, row.case, row.weather, result.status, reason])
		return
	# Fail admission before spending a second run on a known reference fallback.
	var native := _fleet_execute(row, NativeStage.BACKEND_NATIVE, warmup, samples)
	var reference := _fleet_execute(row, NativeStage.BACKEND_REFERENCE, warmup, samples) if native.get("complete", false) \
		else {complete = false, requested = NativeStage.BACKEND_REFERENCE, error = "not run: native run incomplete"}
	var bind_start: bool = row.vehicle == "fixed-wing" and str(_options.get("trim-profile", "reference")) == "production"
	var error := _fleet_pair_error(reference, native, warmup, samples, bind_start)
	var result: Dictionary = row.duplicate(true)
	result.status = "pass" if error.is_empty() else "fail"
	result.reason = error
	result.reference = reference
	result.native = native
	result.fingerprint_equal = error.is_empty() and reference.fingerprint == native.fingerprint
	_report.fleet.append(result)
	_compare("fleet_pair", PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if error.is_empty() else 0.0]), row)
	if not error.is_empty():
		_failures.append("fleet %s/%s/%s/%s/soft=%s: %s" % [row.aircraft, row.battery, row.case, row.weather,
			row.soft_hull, error])
	print("NK3_FLEET aircraft=%s battery=%s case=%s weather=%s soft_hull=%s status=%s reason=%s" % [
		row.aircraft, row.battery, row.case, row.weather, row.soft_hull, result.status, error])
