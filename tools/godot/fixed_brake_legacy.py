"""GP-12 strict historical golden and same-host fixed-brake regression gate.

The reconstructed R3 owner must first reproduce every original OS golden under
the historical engine with the original CRLF fuel registry. A disposable reference
then matches pinned candidate inputs and strictly derived data/identity overlays.
Its historical dynamics remain intact; no outputs are normalized.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import subprocess
import sys
import tempfile

from get_historical_godot import (
    ENGINE_LINUX_SHA512, ENGINE_WINDOWS_CONSOLE_SHA512, ENGINE_WINDOWS_SHA512,
    HISTORICAL_VERSION, ensure_historical_godot,
)

ROOT = Path(__file__).resolve().parents[2]
CONSTRUCTION = ROOT / "docs/research/ground-physics/GP-12/evidence/fixed-brake-input/construction"
CAPTURE = ROOT / "docs/research/release-readiness/PT1-v0.1.9/capture_fixed_brake_values.gd"
FIELDS = ("checkpoint", "metadata", "trace_csv", "after_three_ticks")
IDS = {"gp-extra-300s-60", "jensen-das-ugly-stik-60", "p51d-mustang-120", "sebart-avanti-s-a200-p100rx"}
FUEL_LF = "6f4908ba7ea67eac4f5c01580ce88aae95355b76852586ee9ef299ba03f7e043"
FUEL_CRLF = "cae59374afdc9345a05774342c9c9be1fdec8573f6f75c97eed8aae6257d5df1"
AVANTI_OLD = "3ebd08c2869207e869c3c127da6f0db7be1409a32ab0903b17d3211d0b2807b1"
AVANTI_R4_PRIOR = "048305d4000829fbcf4b1854bd0a89e506b7b01a6ed4a64f1c758519716dbbbd"
AVANTI_PRIOR = "77674df18312f6235352a28a797c497013ef18451a41eb0141e3f16dffd220b9"
AVANTI_CURRENT = "826eac6c2889a577fd3b5489d64d1a531f41df5148059484d4ed540e5c2bffba"
EXTRA_PRIOR = "0485b9f5713d0f4c7608c027a1ab3dbe2b0d8999820ec0c8548aa452c2f3ecfc"
EXTRA_FWU_PRIOR = "0f1824940a58aa121bf001ccbf74234c0473a59a607561b0b91ad2b6fc912edf"
EXTRA_CURRENT = "243e42a0742b18a7baddd3caa96277df3fa7b909f0e148b1e806ac3b2347a81d"
STIK_PRIOR = "5635e7f7b2a44bdfc7db5ad2646c74654af42944133bc39a91a0908bac887b66"
STIK_CURRENT = "07e5e219f80abe61d176d2d4b64ba4538844e25f654e7c9bdb0c73c9d43d8908"
P51_PRIOR = "45a9b854007e4ceed22f4c8ad8bcff166904ef3bb5c23c87f308174e6b31489c"
P51_CURRENT = "8674c7a7d0eeb372f221045061c2734d5d0d79cf7e477be5eef092705aec9ffd"
SESSION_OLD = "2bc02a0f52601a60193c4724c597f47d57b11f5fb0a7a851095fd08c5f29a864"
SESSION_IDENTITY_OVERLAY = "7e42668a49c54014c7565666cb6dfeed9c75d421ed05c376f2cd95c9188ef68b"
TRACE_OLD = "1c529262fb33b7db3137f9cba064be0e32a6d9c7620ae224cc06500a5a05a62e"
TRACE_LAW_OVERLAY = "7e912b8ccba5f5863194e5f2c63a2eb3be8f699860f97f625c32784a5b111da3"
GLOW_FLIGHT_OLD_LF = "37b5e2d58ffb3615a8aabcaceb26db4408835135723200d07fb5f6b4dd8b60a0"
GLOW_FLIGHT_LAW_OVERLAY_LF = "4ab6672f10cd040db430b0f0b7aa3b5b1c3dd305f60c32410c8d6ed31cac4f5a"
GLOW_FLIGHT_PATH = "physics/glow/flight.gd"
TRACE_PATH = "sim/trace.gd"
AERO_PATH = "physics/aero.gd"
PROPULSION_PATH = "physics/propulsion.gd"
SESSION_PATH = "sim/flight_session.gd"
EXTRA_PATH = "data/aircraft/gp_extra_300s_60.json"
STIK_PATH = "data/aircraft/jensen_ugly_stik_60.json"
P51_PATH = "data/aircraft/p51d_mustang_120.json"
AIRCRAFT_DATA_PATH = "physics/aircraft_data.gd"
CONTRACT_PATH = "data/schema/aircraft-contract-v2.json"
CONTRACT_OLD_LF = "e06159d51a54feea95c498ee81e05903d85246bb512e7dcc7af95f0d8079af34"
CONTRACT_OVERLAY_LF = "8bc39e9820a7f4562636d035a4a3fc7e172f7d4143917f41528034f75670fc39"
# FWU-22/23: the historical module registry (not a pinned source) rejects an unregistered hub H-force field; the
# overlay registers it and the two conditional laws in the candidate's order. Registration only, no equation.
MODULES_PATH = "data/schema/aircraft-modules-v1.json"
MODULES_OLD_LF = "9d66d0fb0c69cea2db143bcbba9b3d3489b1a9cb89d95fad4c467584caafc840"
MODULES_OVERLAY_LF = "cfb58a0661eff8673c905ee2c9c701f28da9b58863af308b59339f8e8db202d2"
MODULES_FWU22_23_EDITS = (
    (b'          "normal_force",\n          "pfactor_moment",\n',
     b'          "normal_force",\n          "hover_h_force",\n          "pfactor_moment",\n'),
    (b'    {\n      "family": "glow_prop",\n      "path": "propeller.pfactor_moment",\n',
     b'    {\n      "family": "glow_prop",\n      "path": "propeller.hover_h_force",\n      "law": "propeller.hub_h_force.v1"\n    },\n'
     b'    {\n      "family": "glow_prop",\n      "path": "propeller.pfactor_moment",\n'),
    (b'      "path": "propeller.slipstream",\n      "law": "propeller.slipstream.v1"\n    }\n',
     b'      "path": "propeller.slipstream",\n      "law": "propeller.slipstream.v1"\n    },\n'
     b'    {\n      "family": "glow_prop",\n      "path": "propeller.slipstream.wing_stations",\n      "law": "propeller.slipstream.hover_wing.v1"\n    }\n'),
)
# AV-17-R4 changes only this quantity and its provenance (AVANTI_R4_PRIOR -> AVANTI_PRIOR). Both the full
# bytes and the exact recovered previous bytes are checked before admission.
AVANTI_CMQ_PRIOR = (
    b'      "Cmq": {\r\n'
    b'        "value": -7.751139,\r\n'
    b'        "unit": "1/rad",\r\n'
    b'        "kind": "derived",\r\n'
    b'        "source": "research/avanti-s/av06/derive_physics.py: tail damping about the CG x1.1 for wing/fuselage"\r\n'
    b'      },\r\n'
)
AVANTI_CMQ_CURRENT = (
    b'      "Cmq": {\r\n'
    b'        "value": -8.165939,\r\n'
    b'        "unit": "1/rad",\r\n'
    b'        "kind": "derived",\r\n'
    b'        "source": "research/avanti-s/av06/derive_physics.py: tail damping about authored inventory CG x1.1 for wing/fuselage, minus CLq*(x_CG-x_ARP)/c for the ARP moment contract; AV-17-R4"\r\n'
    b'      },\r\n'
)
# The FWU jet landing (FWU-39 fin roll arms in Clb/Clp/Clr; FWU-30/37/25 body keys; FWU-31 ground effect; FWU-38 step 1: the Clp
# value and the wing_aileron_effectiveness) changes
# only these regions of the AV-17-R4 bytes (AVANTI_PRIOR): (current block, prior block) pairs, both checked.
AVANTI_FWU_EDITS = (
    ((
        b'      "Clb": {\r\n'
        b'        "value": -0.135701,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: wing sweep at CL_ref + dihedral + wing-body + fin, the fin arm from the ARP (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.446026,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: FWU-38: kappa-Weissinger wing and stabiliser roll damping on the generator\'s own lift slopes and kappa (research/aero/roll_damping.py) + wing strip drag + fin about CG, minus CYp*(z_ARP-z_CG)/b for the ARP moment contract (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.096613,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: wing CL_ref/4 in body axes (FWU-48) + fin about CG, minus CYr*(z_ARP-z_CG)/b for the ARP moment contract (FWU-39)"\r\n'
        b'      },\r\n'
    ), (
        b'      "Clb": {\r\n'
        b'        "value": -0.13917,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: wing sweep at CL_ref + dihedral + wing-body + fin"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.606879,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: strip theory with taper + stab + fin"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.123898,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: CL_ref/4 + fin"\r\n'
        b'      },\r\n'
    )),
    ((
        b'        }\r\n'
        b'      },\r\n'
        b'      "wing_body_cl_beta": {\r\n'
        b'        "value": -0.055184538795106194,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: FWU-30: exact residual of the oracle Clb minus the loader\'s fin term -a_v S_v/S (z_fin - z_ARP)/b: wing sweep at CL_ref -0.0371, dihedral -0.0164 and DATCOM wing-body -0.0016, all estimates; not flight identified"\r\n'
        b'      },\r\n'
        b'      "body_cy_beta": {\r\n'
        b'        "value": -0.19487725224876284,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: FWU-37: exact residual of the oracle CYb minus the loader\'s fin term -a_v S_v/S, i.e. the estimated DATCOM body slope -2 K_i S0/S (K_i 1.0 mid wing); not flight identified"\r\n'
        b'      },\r\n'
        b'      "body_crossflow_area": {\r\n'
        b'        "value": 0.36845,\r\n'
        b'        "unit": "m2",\r\n'
        b'        "kind": "estimated",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: FWU-37 (EX-14d method): Allen-Perkins eta 0.65 x crossflow c_d 1.4 (both estimated) x fuselage side area 0.404890 m2 over the stations from the nose to the tail cone (canopy, intakes, gear and fin left out) from assets/aircraft/avanti-s-a200/geometry.json (AV-02 visual blockout, estimated); not flight identified"\r\n'
        b'      },\r\n'
        b'      "body_crossflow_position": {\r\n'
        b'        "value": [\r\n'
        b'          0.031297,\r\n'
        b'          0.0,\r\n'
        b'          0.012418\r\n'
        b'        ],\r\n'
        b'        "unit": "m",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: FWU-25: centroid of the same fuselage side profile (station top and bottom lines) from assets/aircraft/avanti-s-a200/geometry.json (AV-02 visual blockout, estimated)"\r\n'
        b'      }\r\n'
        b'    },\r\n'
        b'    "ground_effect": {\r\n'
        b'      "induced_coefficient": {\r\n'
        b'        "value": 18.809232,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/fit_ground_effect.py: least-squares fit of the faded runtime law to the same-CL induced-drag ratio of the P51-20 image-method Weissinger VLM on this polyline wing (15 deg quarter-chord sweep, taper, dihedral, strip incidences), x = ARP height / span 0.06-1.5, rms 0.004; ratio 0.60 at x 0.12 (wheels). No fuselage, flaps up; not measured"\r\n'
        b'      },\r\n'
        b'      "induced_exponent": {\r\n'
        b'        "value": 1.193237,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/fit_ground_effect.py: least-squares fit of the faded runtime law to the same-CL induced-drag ratio of the P51-20 image-method Weissinger VLM on this polyline wing (15 deg quarter-chord sweep, taper, dihedral, strip incidences), x = ARP height / span 0.06-1.5, rms 0.004; ratio 0.60 at x 0.12 (wheels). No fuselage, flaps up; not measured"\r\n'
        b'      },\r\n'
        b'      "downwash_coefficient": {\r\n'
        b'        "value": 16.81318,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/fit_ground_effect.py: least-squares fit of the faded runtime law to the VLM\'s tail downwash ratio per unit wing lift over the stabilizer quarter-chord line (0.065 m above the wing plane), rms 0.019; ratio 0.45 at x 0.12. No fuselage, flaps up; not measured"\r\n'
        b'      },\r\n'
        b'      "downwash_exponent": {\r\n'
        b'        "value": 1.385681,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/fit_ground_effect.py: least-squares fit of the faded runtime law to the VLM\'s tail downwash ratio per unit wing lift over the stabilizer quarter-chord line (0.065 m above the wing plane), rms 0.019; ratio 0.45 at x 0.12. No fuselage, flaps up; not measured"\r\n'
        b'      }\r\n'
    ), (
        b'        }\r\n'
        b'      }\r\n'
    )),
    ((
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.325857,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (FWU-38 step 2 antisymmetric map, 48-strip rolling response); model consistency, not flight calibration"\r\n'
        b'      },\r\n'
    ), (
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.38063,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (six equal-area strips); model consistency, not flight calibration"\r\n'
        b'      },\r\n'
    )),
    # The FWU-33 landing (2026-12-17): the added horizontal elevator_camber_fraction, as on the Extra (EXTRA_FWU_EDITS).
    ((
        b'        },\r\n'
        b'        "elevator_camber_fraction": {\r\n'
        b'          "value": 0.6,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "estimated",\r\n'
        b'          "source": "research/avanti-s/av06/derive_physics.py: FWU-33 (BG-05d law): the first tenth that leaves no installed pitch-moment reversal in either elevator direction (0.5 is the first with positive small-signal isolated-tail authority, with thin margin), on this tail\'s tau, slope and provisional stall limits (docs/research/fixed-wing-unification/FWU-33-p51-jet.md); removes the installed up- and down-elevator reversals past the tail stall. No measured Avanti tail polar"\r\n'
        b'        }\r\n'
    ), (
        b'        }\r\n'
    )),
    # FWU-38 step 3 (2026-12-25): aileron power, and dihedral where the wing has it, with the antisymmetric lattice factor.
    ((
        b'      "Clda_right": {\r\n'
        b'        "value": -0.10911,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: strip theory x antisymmetric lattice factor (FWU-38 step 3), body axes (FWU-48)"\r\n'
        b'      },\r\n'
        b'      "Clda_left": {\r\n'
        b'        "value": 0.10911,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: strip theory x antisymmetric lattice factor (FWU-38 step 3), body axes (FWU-48)"\r\n'
    ), (
        b'      "Clda_right": {\r\n'
        b'        "value": -0.143336,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: strip theory"\r\n'
        b'      },\r\n'
        b'      "Clda_left": {\r\n'
        b'        "value": 0.143336,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: strip theory"\r\n'
    )),
    ((
        b'      "Cnda_right": {\r\n'
        b'        "value": -0.001921,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: wing induced drag K CL_ref Clda, K from the lattice, in body axes (FWU-48)"\r\n'
        b'      },\r\n'
        b'      "Cnda_left": {\r\n'
        b'        "value": 0.001921,\r\n'
    ), (
        b'      "Cnda_right": {\r\n'
        b'        "value": 0.013334,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: adverse yaw 2 K CL_ref Clda, K 0.15 (Nelson)"\r\n'
        b'      },\r\n'
        b'      "Cnda_left": {\r\n'
        b'        "value": -0.013334,\r\n'
    )),
    # FWU-48 (2026-12-30): the wing's roll and yaw terms in body axes.
    ((
        b'      "Cnp": {\r\n'
        b'        "value": 0.000104,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: wing tilted lift and induced drag in body axes (FWU-48) + fin about CG, minus CYp*(x_CG-x_ARP)/b for the ARP moment contract; AV-17-R3"\r\n'
    ), (
        b'      "Cnp": {\r\n'
        b'        "value": 0.009509,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: -CL_ref/8 + fin about CG, minus CYp*(x_CG-x_ARP)/b for the ARP moment contract; AV-17-R3"\r\n'
    )),
    ((
        b'      "Cnr": {\r\n'
        b'        "value": -0.142132,\r\n'
    ), (
        b'      "Cnr": {\r\n'
        b'        "value": -0.144102,\r\n'
    )),
)
# These are the only two changes from the previously pinned Extra. Both the
# full current bytes and the exact recovered previous bytes are checked.
EXTRA_ADDITIONS = (
    b'      "wing_body_cl_beta": {\r\n'
    b'        "value": 0.004131611225752681,\r\n'
    b'        "unit": "1/rad",\r\n'
    b'        "kind": "derived",\r\n'
    b'        "source": "research/extra-300/ex05/derive_physics.py: EX-14j: existing DATCOM wing-at-CL_ref plus low-wing interference, carried into the local law; exact closure of the serialized oracle Clb and fin force arm; estimated, not separated-flow identification"\r\n'
    b'      },\r\n',
    b'      "wing_separated_force_offset": {\r\n'
    b'        "value": 0.25,\r\n'
    b'        "unit": "1",\r\n'
    b'        "kind": "estimated",\r\n'
    b'        "source": "EX-14i candidate: maximum aft shift in strip chords relative to the modeled wing force point; quasi-steady separated-pressure estimate, SAND80-2114 NACA 0015 moment trend; not Extra flight identification"\r\n'
    b'      },\r\n',
)
# The FWU-33 landing on the Extra (2026-12-17) changes only this region of EXTRA_FWU_PRIOR: the added horizontal
# elevator_camber_fraction. Its FWU-25 crossflow point was qualified and not adopted (waits for FWU-41).
# The FWU-38 step 1 landing (2026-12-17) adds the Clp and wing_aileron_effectiveness pairs: the kappa-Weissinger roll damping and the
# aileron effectiveness re-derived through the antisymmetric strip map. Neither touches the symmetric launch the gate captures.
# FWU-22/23 (2026-12-17): the wing stations at the end of the slipstream and the hub H-force after it; neither acts at
# the symmetric 22 m/s launch the gate captures. The same regeneration takes the EX-14h polar refit (a2e4bffc2): last-digit
# polar rows and two RMS figures in a source string (the next pair).
# (current block, prior block) pairs, both checked; the prior then reduces to EXTRA_PRIOR by EXTRA_ADDITIONS.
EXTRA_FWU_EDITS = (
    ((
        b'        ],\r\n'
        b'        "wing_stations": {\r\n'
        b'          "value": [\r\n'
        b'            0.075819,\r\n'
        b'            0.262,\r\n'
        b'            0.8042,\r\n'
        b'            0.288622\r\n'
        b'          ],\r\n'
        b'          "unit": "m",\r\n'
        b'          "kind": "derived",\r\n'
        b'          "source": "research/extra-300/ex05/derive_physics.py: FWU-23: BG-05c wing film from assets/aircraft/extra-300s-60/geometry.json (EX-01 metrology): fuselage side at the root quarter chord, aileron inner and outer ends, inboard hinge x aft of the root LE"\r\n'
        b'        }\r\n'
        b'      },\r\n'
        b'      "hover_h_force": {\r\n'
        b'        "value": 0.021,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "borrowed",\r\n'
        b'        "source": "FWU-22: Gill and D\'Andrea 2019 table A5, APC Electric 12x6 k4 (P/D 0.5 as this APC 12x6 Sport); isolated propeller, no installed Extra measurement"\r\n'
    ), (
        b'        ]\r\n'
    )),
    ((
        b'          0.5716679342925676,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          10.0,\r\n'
        b'          0.7145849291926595,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          14.0,\r\n'
        b'          0.9289604215427973,\r\n'
        b'          0.070042,\r\n'
        b'          0.85,\r\n'
        b'          17.0,\r\n'
        b'          0.9289604215427973,\r\n'
        b'          0.11913290909090908,\r\n'
        b'          0.3,\r\n'
        b'          20.0,\r\n'
        b'          0.8856089352041335,\r\n'
        b'          0.16822381818181817,\r\n'
        b'          0.0,\r\n'
        b'          24.0,\r\n'
        b'          0.7989059625268057,\r\n'
        b'          0.23367836363636363,\r\n'
        b'          0.0,\r\n'
        b'          30.0,\r\n'
        b'          0.7989059625268057,\r\n'
        b'          0.34617912500000003,\r\n'
        b'          0.0,\r\n'
        b'          36.0,\r\n'
        b'          0.7617475456650937,\r\n'
        b'          0.46154367500000004,\r\n'
        b'          0.0,\r\n'
        b'          45.0,\r\n'
        b'          0.7291119298934287,\r\n'
        b'          0.6487898595031245,\r\n'
        b'          0.0,\r\n'
        b'          55.0,\r\n'
        b'          0.644422801950557,\r\n'
        b'          0.8551771235962038,\r\n'
        b'          0.0,\r\n'
        b'          65.0,\r\n'
        b'          0.5051471660178659,\r\n'
        b'          1.0352853025961954,\r\n'
        b'          0.0,\r\n'
        b'          77.0,\r\n'
        b'          0.2796468266920135,\r\n'
        b'          1.1857307167056574,\r\n'
        b'          0.0,\r\n'
        b'          90.0,\r\n'
        b'          0.0,\r\n'
        b'          1.239139,\r\n'
        b'          0.0\r\n'
        b'        ],\r\n'
        b'        "unit": "deg, 1, 1, 1",\r\n'
        b'        "kind": "estimated",\r\n'
        b'        "source": "EX-14h, research/extra-300/ex14/fit_wing_polar.gd: the D8b-R2d post-stall v2 recipe (make_v2.gd) on this wing\'s calibrated attached line; post-peak knots [1.0, 0.86, 0.86, 0.82] of the strip peak at [18.0, 24.0, 30.0, 36.0] deg fitted with full spanwise progression to NASA FASER\'s measured whole-aircraft lift retention and stall-onset roll damping (Ultra Stick 120, Re ~3.6e5; Owens et al. AIAA 2006-3306 Fig. 2a, Hoe et al. AIAA 2012-4645 Fig. 14): RMS errors 0.059 retention, 0.239 Clp. Replaces the legacy blend\'s 14-18 deg roll instability (the violent stall wing drop; owners report a mild mushing stall). Analog RC airframe, not an Extra measurement; pre-peak knots and profile CD from the D8b-R2 fixture recipe, separated from 20 deg, Viterna beyond 36 deg"\r\n'
        b'      },\r\n'
        b'      "negative": {\r\n'
        b'        "value": [\r\n'
        b'          8.0,\r\n'
        b'          0.5716680249081673,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          10.0,\r\n'
        b'          0.7145850198082592,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          14.0,\r\n'
        b'          0.928960512158397,\r\n'
        b'          0.070042,\r\n'
        b'          0.85,\r\n'
        b'          25.0,\r\n'
        b'          0.8360644609425574,\r\n'
    ), (
        b'          0.5716679342925678,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          10.0,\r\n'
        b'          0.7145849291926596,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          14.0,\r\n'
        b'          0.9289604215427976,\r\n'
        b'          0.070042,\r\n'
        b'          0.85,\r\n'
        b'          17.0,\r\n'
        b'          0.9289604215427976,\r\n'
        b'          0.11913290909090908,\r\n'
        b'          0.3,\r\n'
        b'          20.0,\r\n'
        b'          0.8856089352041338,\r\n'
        b'          0.16822381818181817,\r\n'
        b'          0.0,\r\n'
        b'          24.0,\r\n'
        b'          0.7989059625268059,\r\n'
        b'          0.23367836363636363,\r\n'
        b'          0.0,\r\n'
        b'          30.0,\r\n'
        b'          0.7989059625268059,\r\n'
        b'          0.34617912500000003,\r\n'
        b'          0.0,\r\n'
        b'          36.0,\r\n'
        b'          0.761747545665094,\r\n'
        b'          0.46154367500000004,\r\n'
        b'          0.0,\r\n'
        b'          45.0,\r\n'
        b'          0.7291119298934288,\r\n'
        b'          0.6487898595031245,\r\n'
        b'          0.0,\r\n'
        b'          55.0,\r\n'
        b'          0.6444228019505571,\r\n'
        b'          0.8551771235962038,\r\n'
        b'          0.0,\r\n'
        b'          65.0,\r\n'
        b'          0.5051471660178659,\r\n'
        b'          1.0352853025961954,\r\n'
        b'          0.0,\r\n'
        b'          77.0,\r\n'
        b'          0.2796468266920136,\r\n'
        b'          1.1857307167056574,\r\n'
        b'          0.0,\r\n'
        b'          90.0,\r\n'
        b'          0.0,\r\n'
        b'          1.239139,\r\n'
        b'          0.0\r\n'
        b'        ],\r\n'
        b'        "unit": "deg, 1, 1, 1",\r\n'
        b'        "kind": "estimated",\r\n'
        b'        "source": "EX-14h, research/extra-300/ex14/fit_wing_polar.gd: the D8b-R2d post-stall v2 recipe (make_v2.gd) on this wing\'s calibrated attached line; post-peak knots [1.0, 0.86, 0.86, 0.82] of the strip peak at [18.0, 24.0, 30.0, 36.0] deg fitted with full spanwise progression to NASA FASER\'s measured whole-aircraft lift retention and stall-onset roll damping (Ultra Stick 120, Re ~3.6e5; Owens et al. AIAA 2006-3306 Fig. 2a, Hoe et al. AIAA 2012-4645 Fig. 14): RMS errors 0.059 retention, 0.255 Clp. Replaces the legacy blend\'s 14-18 deg roll instability (the violent stall wing drop; owners report a mild mushing stall). Analog RC airframe, not an Extra measurement; pre-peak knots and profile CD from the D8b-R2 fixture recipe, separated from 20 deg, Viterna beyond 36 deg"\r\n'
        b'      },\r\n'
        b'      "negative": {\r\n'
        b'        "value": [\r\n'
        b'          8.0,\r\n'
        b'          0.5716680249081675,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          10.0,\r\n'
        b'          0.7145850198082593,\r\n'
        b'          0.030042,\r\n'
        b'          1.0,\r\n'
        b'          14.0,\r\n'
        b'          0.9289605121583973,\r\n'
        b'          0.070042,\r\n'
        b'          0.85,\r\n'
        b'          25.0,\r\n'
        b'          0.8360644609425576,\r\n'
    )),
    ((
        b'        },\r\n'
        b'        "elevator_camber_fraction": {\r\n'
        b'          "value": 0.5,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "estimated",\r\n'
        b'          "source": "FWU-33 (BG-05d split-camber elevator law): this share of the effective elevator angle adds camber lift without moving the tail\'s stall; the first tenth with a positive minimum dCN/d(delta) in the BG-05d isolated tail normal-force scan of this tail (research/fixed-wing-unification/tail_camber_scan.gd: +0.074 /rad, 0.4 gives -0.30, 0 gives -1.80); docs/research/fixed-wing-unification/FWU-extra-300s-landing.md. No measured Extra tail polar"\r\n'
        b'        }\r\n'
    ), (
        b'        }\r\n'
    )),
    ((
        b'      "Clp": {\r\n'
        b'        "value": -0.420345,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: FWU-38: kappa-Weissinger wing and stabiliser roll damping on the generator\'s own lift slopes and kappa (research/aero/roll_damping.py) + wing strip drag + fin at reference CG, transferred with CYp to ARP"\r\n'
        b'      },\r\n'
    ), (
        b'      "Clp": {\r\n'
        b'        "value": -0.598009,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: strip theory with taper + stab + fin at reference CG, transferred with CYp to ARP"\r\n'
        b'      },\r\n'
    )),
    ((
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.383818,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (FWU-38 step 2 antisymmetric map, 48-strip rolling response); model consistency, not flight calibration"\r\n'
        b'      },\r\n'
    ), (
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.467909,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (six equal-area strips); model consistency, not flight calibration"\r\n'
        b'      },\r\n'
    )),
    # FWU-38 step 3 (2026-12-25): aileron power, and dihedral where the wing has it, with the antisymmetric lattice factor.
    ((
        b'      "Clda_right": {\r\n'
        b'        "value": -0.123849,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: strip theory x antisymmetric lattice factor (FWU-38 step 3), body axes (FWU-48)"\r\n'
        b'      },\r\n'
        b'      "Clda_left": {\r\n'
        b'        "value": 0.123849,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: strip theory x antisymmetric lattice factor (FWU-38 step 3), body axes (FWU-48)"\r\n'
    ), (
        b'      "Clda_right": {\r\n'
        b'        "value": -0.169766,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: strip theory"\r\n'
        b'      },\r\n'
        b'      "Clda_left": {\r\n'
        b'        "value": 0.169766,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: strip theory"\r\n'
    )),
    ((
        b'      "Cnda_right": {\r\n'
        b'        "value": -0.001793,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: wing induced drag K CL_ref Clda, K from the lattice, in body axes (FWU-48)"\r\n'
        b'      },\r\n'
        b'      "Cnda_left": {\r\n'
        b'        "value": 0.001793,\r\n'
    ), (
        b'      "Cnda_right": {\r\n'
        b'        "value": 0.013406,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: adverse yaw 2 K CL_ref Clda, K 0.15 (Nelson, AR 5.5, taper 0.5)"\r\n'
        b'      },\r\n'
        b'      "Cnda_left": {\r\n'
        b'        "value": -0.013406,\r\n'
    )),
    # FWU-48 (2026-12-30): the wing's roll and yaw terms in body axes.
    ((
        b'      "Clr": {\r\n'
        b'        "value": 0.077308,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: wing CL_ref/4 in body axes (FWU-48) + fin at reference CG, transferred with CYr to ARP"\r\n'
    ), (
        b'      "Clr": {\r\n'
        b'        "value": 0.101796,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: CL_ref/4 + fin at reference CG, transferred with CYr to ARP"\r\n'
    )),
    ((
        b'      "Cnp": {\r\n'
        b'        "value": -0.009564,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: wing tilted lift and induced drag in body axes (FWU-48) + fin at reference CG, transferred with CYp to ARP"\r\n'
    ), (
        b'      "Cnp": {\r\n'
        b'        "value": -0.002239,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/extra-300/ex05/derive_physics.py: -CL_ref/8 + fin at reference CG, transferred with CYp to ARP"\r\n'
    )),
    ((
        b'      "Cnr": {\r\n'
        b'        "value": -0.181459,\r\n'
    ), (
        b'      "Cnr": {\r\n'
        b'        "value": -0.183008,\r\n'
    )),
)
# The two FWU P-51 landings (FWU-39 roll/yaw/pitch arms from the ARP in Clb/Clp/Clr/Cmq/Cnb/Cnp/Cnr; FWU-30/37/25
# body keys after a re-fitted body_cn_beta; FWU-38 step 1: the Clp value and the wing_aileron_effectiveness) change only these regions of the pinned P-51 (P51_PRIOR, the
# historical reference bytes): (current block, prior block) pairs, both checked. The old evaluator implements
# body_cn_beta, wing_body_cl_beta, body_cy_beta and the crossflow at the ARP; it ignores body_crossflow_position.
P51_FWU_EDITS = (
    ((
        b'      "Clb": {\r\n'
        b'        "value": -0.070462,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: 5 deg dihedral (strip theory x antisymmetric lattice factor, P51-27) + wing at CL_ref + low-wing interference + fin (roll arm from the ARP, FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.419373,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: FWU-38: kappa-Weissinger wing (5 deg dihedral) and stabiliser roll damping on the generator\'s own lift slopes and kappa (research/aero/roll_damping.py) + wing strip drag + fin about the CG, transferred to the ARP (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.105159,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: wing CL_ref/4 in body axes (FWU-48) + fin about the CG, transferred to the ARP (FWU-39)"\r\n'
    ), (
        b'      "Clb": {\r\n'
        b'        "value": -0.079791,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: 5 deg dihedral (strip theory) + wing at CL_ref + low-wing interference + fin"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.559333,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: strip theory with taper + stab + fin"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.125743,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: CL_ref/4 + fin"\r\n'
    )),
    ((
        b'      "Cmq": {\r\n'
        b'        "value": -9.042237,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: tail damping about the CG (undownwashed tail slope) x1.1 for wing/fuselage, transferred to the ARP with CLq (FWU-39)"\r\n'
    ), (
        b'      "Cmq": {\r\n'
        b'        "value": -8.40151,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: tail damping about the CG (undownwashed tail slope) x1.1 for wing/fuselage"\r\n'
    )),
    ((
        b'      "Cnb": {\r\n'
        b'        "value": 0.048357757748591204,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: vertical-fin contribution plus the flight-calibrated body term aero.surfaces.body_cn_beta (P51-25); the shared rule requires Cnb = fin + body"\r\n'
        b'      },\r\n'
        b'      "Cnp": {\r\n'
        b'        "value": -0.028664,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: wing tilted lift and induced drag in body axes (FWU-48) + fin about the CG, transferred to the ARP (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Cnr": {\r\n'
        b'        "value": -0.155187,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: fin + wing profile drag + fuselage (-0.02 estimated) about the CG, transferred to the ARP (FWU-39)"\r\n'
    ), (
        b'      "Cnb": {\r\n'
        b'        "value": 0.0554177577485912,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: vertical-fin contribution plus the flight-calibrated body term aero.surfaces.body_cn_beta (P51-25); the shared rule requires Cnb = fin + body"\r\n'
        b'      },\r\n'
        b'      "Cnp": {\r\n'
        b'        "value": -0.024743,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: -CL_ref/8 + fin"\r\n'
        b'      },\r\n'
        b'      "Cnr": {\r\n'
        b'        "value": -0.152994,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: fin + wing profile drag + fuselage (-0.02 estimated)"\r\n'
    )),
    ((
        b'      "body_cn_beta": {\r\n'
        b'        "value": -0.091129,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: CALIBRATED (P51-25): destabilizing body yaw about the ARP so the oracle steady sideslip, balanced about the CG, needs 0.55 deg rudder per deg sideslip, the production P-51D value at 200 mph (NACA RM L6J25 Table I, ntrs.nasa.gov/citations/20050019329; approximate slopes over +-1 deg, climb power); DATCOM fuselage alone -0.0232. Lumps fuselage, spinner, canopy and propeller in yaw; geometric scaling does not establish it for the RC model"\r\n'
        b'      },\r\n'
        b'      "wing_body_cl_beta": {\r\n'
        b'        "value": -0.0335687417813877,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: FWU-30: exact residual of the oracle Clb minus the loader\'s fin term -a_v S_v/S (z_fin - z_ARP)/b. Carries the dihedral -0.0573 (strip theory x antisymmetric factor, P51-27), the DATCOM low-wing interference +0.0358 and the wing at CL_ref -0.0120, all estimates; the oracle Clb takes the fin\'s roll arm from the ARP (FWU-39), so the residual is the wing-body part alone; not flight identified"\r\n'
        b'      },\r\n'
        b'      "body_cy_beta": {\r\n'
        b'        "value": -0.13621560436548363,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: FWU-37: exact residual of the oracle CYb minus the loader\'s fin term -a_v S_v/S, i.e. the estimated DATCOM body slope -2 K_i S0/S (K_i 1.3 low wing); not flight identified"\r\n'
        b'      },\r\n'
        b'      "body_crossflow_area": {\r\n'
        b'        "value": 0.639563,\r\n'
        b'        "unit": "m2",\r\n'
        b'        "kind": "estimated",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: FWU-37 (EX-14d method): Allen-Perkins eta 0.65 x crossflow c_d 1.4 (both estimated) x fuselage side area 0.702817 m2 (0.642014 over the fuselage stations from the spinner tip, 0.060803 belly scoop below the bottom line; canopy, gear and fin left out) from assets/aircraft/p51d-mustang-120/geometry.json (P51-01: full-size P-51D dimensions scaled to the kit span); not flight identified"\r\n'
        b'      },\r\n'
        b'      "body_crossflow_position": {\r\n'
        b'        "value": [\r\n'
        b'          0.498997,\r\n'
        b'          0.0,\r\n'
        b'          -0.030085\r\n'
        b'        ],\r\n'
        b'        "unit": "m",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: FWU-25: centroid of the side profile behind body_crossflow_area (0.642014 m2 of fuselage stations from the spinner tip on the thrust line, 0.060803 m2 of belly scoop below the bottom line), where a crossflow load uniform in eta c_d along the body acts; 327 mm aft of and +41 mm above the flight CG, from assets/aircraft/p51d-mustang-120/geometry.json (P51-01: full-size P-51D dimensions scaled to the kit span); the canopy, gear and fin are left out as in the area; not flight identified"\r\n'
    ), (
        b'      "body_cn_beta": {\r\n'
        b'        "value": -0.084069,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: CALIBRATED (P51-25): destabilizing body yaw about the ARP so the oracle steady sideslip, balanced about the CG, needs 0.55 deg rudder per deg sideslip, the production P-51D value at 200 mph (NACA RM L6J25 Table I, ntrs.nasa.gov/citations/20050019329; approximate slopes over +-1 deg, climb power); DATCOM fuselage alone -0.0232. Lumps fuselage, spinner, canopy and propeller in yaw; geometric scaling does not establish it for the RC model"\r\n'
    )),
    ((
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.225896,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (FWU-38 step 2 antisymmetric map, 48-strip rolling response); model consistency, not flight calibration"\r\n'
        b'      },\r\n'
    ), (
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.27786,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (six equal-area strips); model consistency, not flight calibration"\r\n'
        b'      },\r\n'
    )),
    # The FWU-33 landing (2026-12-17): the added horizontal elevator_camber_fraction, as on the Extra (EXTRA_FWU_EDITS).
    ((
        b'        },\r\n'
        b'        "elevator_camber_fraction": {\r\n'
        b'          "value": 0.6,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "estimated",\r\n'
        b'          "source": "research/p51/p51-05/derive_physics.py: FWU-33 (BG-05d law): the first tenth that leaves no installed pitch-moment reversal in either elevator direction (0.5 is the first with positive small-signal isolated-tail authority, with thin margin), on this tail\'s tau, slope and provisional stall limits (docs/research/fixed-wing-unification/FWU-33-p51-jet.md); removes the installed up- and down-elevator reversals past the tail stall. No measured P-51 tail polar"\r\n'
        b'        }\r\n'
    ), (
        b'        }\r\n'
    )),
    # P51-27 (2026-12-25): aileron power and its adverse yaw with the antisymmetric lattice factor. The other P51-27
    # values (Clb, Cnb, body_cn_beta, wing_body_cl_beta, wing_aileron_effectiveness) are in the blocks above.
    ((
        b'      "Clda_right": {\r\n'
        b'        "value": -0.0726,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: strip theory x antisymmetric lattice factor (P51-27), body axes (FWU-48)"\r\n'
        b'      },\r\n'
        b'      "Clda_left": {\r\n'
        b'        "value": 0.0726,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: strip theory x antisymmetric lattice factor (P51-27), body axes (FWU-48)"\r\n'
    ), (
        b'      "Clda_right": {\r\n'
        b'        "value": -0.098712,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: strip theory"\r\n'
        b'      },\r\n'
        b'      "Clda_left": {\r\n'
        b'        "value": 0.098712,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: strip theory"\r\n'
    )),
    ((
        b'      "Cnda_right": {\r\n'
        b'        "value": -0.000492,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: wing induced drag K CL_ref Clda, K from the lattice, in body axes (FWU-48)"\r\n'
        b'      },\r\n'
        b'      "Cnda_left": {\r\n'
        b'        "value": 0.000492,\r\n'
    ), (
        b'      "Cnda_right": {\r\n'
        b'        "value": 0.011884,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: adverse yaw 2 K CL_ref Clda, K 0.15 (Nelson, AR 5.8, taper 0.48)"\r\n'
        b'      },\r\n'
        b'      "Cnda_left": {\r\n'
        b'        "value": -0.011884,\r\n'
    )),
)
# The Stik family promotion (2026-12-17, docs/research/fixed-wing-unification/FWU-stik-family-promotion.md) changes
# only these regions of the previously admitted Stik (STIK_PRIOR): the FWU-38 step 2 wing_aileron_effectiveness, the
# FWU-37/25 body side force and crossflow keys (W2), the FWU-34 axial thrust_angles with the McCormick normal-force and
# P-factor tables (W3), and the segmented tail wake with swirl 0 (W4). (current block, prior block) pairs, applied in
# order, both checked; every intermediate is valid JSON. The historical decoder reads all of them except
# body_crossflow_position, which joins the normalized model through CROSSFLOW_DECODER while the pinned historical
# evaluator keeps the crossflow at the ARP (zero at the captured trimmed launch, sideslip 0). The full-value comparison
# decides.
def _stik_rows(rows: tuple[tuple[bytes, bytes], ...]) -> bytes:
    """[J, coefficient] rows exactly as the Stik file writes them (CRLF, ten-space indent)."""
    return b",\r\n".join(b"          [\r\n            " + j + b",\r\n            " + v + b"\r\n          ]"
                         for j, v in rows) + b"\r\n"


STIK_NORMAL_FORCE_ROWS = (
    (b'0.0', b'0.0'), (b'0.05', b'8.6e-05'), (b'0.1', b'0.00029'), (b'0.15', b'0.000628'),
    (b'0.2', b'0.001111'), (b'0.25', b'0.001741'), (b'0.3', b'0.00252'), (b'0.35', b'0.003446'),
    (b'0.4', b'0.004461'), (b'0.45', b'0.005481'), (b'0.5', b'0.006544'), (b'0.55', b'0.007607'),
    (b'0.6', b'0.008701'), (b'0.65', b'0.009805'), (b'0.7', b'0.010867'), (b'0.75', b'0.011885'),
    (b'0.8', b'0.012766'), (b'0.85', b'0.013507'), (b'0.9', b'0.014099'), (b'0.95', b'0.014516'),
    (b'1.0', b'0.01473'), (b'1.05', b'0.014715'),
)
STIK_PFACTOR_ROWS = (
    (b'0.0', b'0.0'), (b'0.05', b'0.000881'), (b'0.1', b'0.001761'), (b'0.15', b'0.002636'),
    (b'0.2', b'0.003507'), (b'0.25', b'0.004369'), (b'0.3', b'0.005219'), (b'0.35', b'0.006055'),
    (b'0.4', b'0.00673'), (b'0.45', b'0.007104'), (b'0.5', b'0.007352'), (b'0.55', b'0.007432'),
    (b'0.6', b'0.007445'), (b'0.65', b'0.007376'), (b'0.7', b'0.007173'), (b'0.75', b'0.006861'),
    (b'0.8', b'0.006346'), (b'0.85', b'0.005663'), (b'0.9', b'0.004835'), (b'0.95', b'0.003857'),
    (b'1.0', b'0.002728'), (b'1.05', b'0.001446'),
)
STIK_FWU_EDITS = (
    ((
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.24969956187487058,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-38 step 2 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): research/aero/aileron_effectiveness.py with the D11-R1 inputs on the loader\'s antisymmetric induced map (docs/research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md); matches the borrowed Clda_right through the calibrated section slope; the plain map gives the former D11-R1 0.215115; model consistency, not measured flight calibration"\r\n'
        b'      },\r\n'
    ), (
        b'      "wing_aileron_effectiveness": {\r\n'
        b'        "value": 0.21511460134103116,\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "D11-R1: research/aero/aileron_effectiveness.py; matches the borrowed Clda_right through the calibrated section slope and induced-flow map (six equal-area strips). Replaces uncoupled CLa estimate 0.144; model consistency, not measured flight calibration. docs/research/aero-consistency/D11-R1/README.md"\r\n'
        b'      },\r\n'
    )),
    ((
        b'      "body_cy_beta": {\r\n'
        b'        "value": -0.23883272553093016,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-37 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): exact residual of the borrowed oracle CYb -0.4889 minus the fin -0.25006727 (-a_v S_v/S) as the loader computes it, so the local side force equals the oracle\'s; a consistency residual of a borrowed coefficient, 6.8 times the slender-body estimate -2 S0/S = -0.0349 (S0 = 0.8 w h of the largest station); not measured"\r\n'
        b'      },\r\n'
        b'      "body_crossflow_area": {\r\n'
        b'        "value": 0.074035,\r\n'
        b'        "unit": "m2",\r\n'
        b'        "kind": "estimated",\r\n'
        b'        "source": "FWU-37 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md), EX-14d method (research/extra-300/ex05/derive_physics.py): eta 0.65 x c_d 1.4 x side area 0.081357 m2 of the nine fuselage stations in assets/aircraft/ugly-stik-60/geometry.json, firewall to tail post (engine, gear, fin and ventral left out); L/h 11.1 against the Extra\'s 6.7, so eta 0.65 is on the low side; not measured"\r\n'
        b'      },\r\n'
        b'      "body_crossflow_position": {\r\n'
        b'        "value": [\r\n'
        b'          0.284982,\r\n'
        b'          0.0,\r\n'
        b'          -0.006157\r\n'
        b'        ],\r\n'
        b'        "unit": "m",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-25 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): area centroid of the same side profile in the LE frame [aft, right, up] (uniform crossflow loading assumed); not measured"\r\n'
        b'      },\r\n'
    ), b''),
    ((
        b'      },\r\n'
        b'      "thrust_angles": {\r\n'
        b'        "value": [\r\n'
        b'          0.0,\r\n'
        b'          0.0\r\n'
        b'        ],\r\n'
        b'        "unit": "deg",\r\n'
        b'        "kind": "estimated",\r\n'
        b'        "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): axial shaft, as every Stik variant; the propeller laws require an authored axis; no measured downthrust or right thrust"\r\n'
        b'      },\r\n'
        b'      "normal_force": {\r\n'
        b'        "value": [\r\n'
    ) + _stik_rows(STIK_NORMAL_FORCE_ROWS) + (
        b'        ],\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md), EX-14c method: McCormick blade-element normal force per rad of disc angle of attack (Selig, AIAA 2010-7938), x rho n2 D4; Ct(J) of this propeller\'s own ct_table (APC 12x6 Sport (LP12060)), solidity 0.0517, section slope and cd0 of the same APC Sport 12x6 blade of app/data/glow/stik_61fx_2t.json; not measured"\r\n'
        b'      },\r\n'
        b'      "pfactor_moment": {\r\n'
        b'        "value": [\r\n'
    ) + _stik_rows(STIK_PFACTOR_ROWS) + (
        b'        ],\r\n'
        b'        "unit": "1",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md), EX-14c method: McCormick P-factor yawing moment per rad of disc angle of attack (Selig, AIAA 2010-7938), x rho n2 D5; same Ct(J) and section; not measured"\r\n'
    ), b''),
    ((
        b'      },\r\n'
        b'      "slipstream": {\r\n'
        b'        "hub": {\r\n'
        b'          "value": [\r\n'
        b'            -0.293276,\r\n'
        b'            0.0,\r\n'
        b'            0.0\r\n'
        b'          ],\r\n'
        b'          "unit": "m",\r\n'
        b'          "kind": "derived",\r\n'
        b'          "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): this installation\'s propeller disc centre (datum plus thrust_line_offset; the base Stik hub of research/propwash/e0b2/derive_geometry.py)"\r\n'
        b'        },\r\n'
        b'        "wash_factor": {\r\n'
        b'          "value": [\r\n'
        b'            0.8,\r\n'
        b'            1.8\r\n'
        b'          ],\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "borrowed",\r\n'
        b'          "source": "velocity added at the tail per disc induced velocity w (Selig, AIAA 2010-7938, eqs. 17-19, m = V/(V + w)): 0.8 at m = 0 and 1.8 at m >= 0.75 (Fig. 5); the fleet value (P-51, Extra). No Stik wake measurement"\r\n'
        b'        },\r\n'
        b'        "swirl_factor": {\r\n'
        b'          "value": 0.0,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "estimated",\r\n'
        b'          "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): swirl left out. With the fleet\'s 0.6 the scripted full-throttle dive (app/tests/test_glow_dive_support.gd, pitch and roll held, no rudder) yaws off and ends at -59 deg instead of -79 deg; the torque-scaled swirl has no measurement (physics/slipstream.gd); pilot acceptance of 0.6 is open (docs/research/fixed-wing-unification/FWU-stik-61fx-witness.md)"\r\n'
        b'        },\r\n'
        b'        "vertical_drift": {\r\n'
        b'          "value": 0.543,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "derived",\r\n'
        b'          "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): 1 - d(eps)/d(alpha) of aero.surfaces.horizontal.downwash_gradient: the wake drifts with the downwashed flow"\r\n'
        b'        },\r\n'
        b'        "propeller_sidewash": {\r\n'
        b'          "value": 1.0,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "borrowed",\r\n'
        b'          "source": "Ribner, NACA ARR L4I12a (1944) eq. 8: far-wake crossflow of a propeller at incidence, applied as published (1); also selects the piecewise swirl quadrature (P51-26). The quasi-static segmented wake is the one the Glow and prescribed routes support (EX-14c)"\r\n'
        b'        },\r\n'
        b'        "pieces": [\r\n'
        b'          {\r\n'
        b'            "surface": "vertical",\r\n'
        b'            "area": {\r\n'
        b'              "value": 0.0484,\r\n'
        b'              "unit": "m2",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): vertical footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); the aero surface\'s own area (vertical/fin), so the per-area tail law is unchanged; footprint 0.047589 m2"\r\n'
        b'            },\r\n'
        b'            "root": {\r\n'
        b'              "value": [\r\n'
        b'                0.8609,\r\n'
        b'                0.0,\r\n'
        b'                -0.02667\r\n'
        b'              ],\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): vertical footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); x at the aero surface position, height of the rudder bottom edge"\r\n'
        b'            },\r\n'
        b'            "span_dir": {\r\n'
        b'              "value": [\r\n'
        b'                0.0,\r\n'
        b'                0.0,\r\n'
        b'                1.0\r\n'
        b'              ],\r\n'
        b'              "unit": "1",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): vertical footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); outward from the root"\r\n'
        b'            },\r\n'
        b'            "span": {\r\n'
        b'              "value": 0.209804,\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): vertical footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); footprint span"\r\n'
        b'            },\r\n'
        b'            "chords": {\r\n'
        b'              "value": [\r\n'
        b'                0.259605,\r\n'
        b'                0.194045\r\n'
        b'              ],\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): vertical footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); linear chord with the footprint\'s area and spanwise centroid (0.0998 m from the root)"\r\n'
        b'            }\r\n'
        b'          },\r\n'
        b'          {\r\n'
        b'            "surface": "horizontal",\r\n'
        b'            "area": {\r\n'
        b'              "value": 0.0478,\r\n'
        b'              "unit": "m2",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_right footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); the aero surface\'s own area (half the horizontal/stabilizer), so the per-area tail law is unchanged; footprint 0.046295 m2"\r\n'
        b'            },\r\n'
        b'            "root": {\r\n'
        b'              "value": [\r\n'
        b'                0.8409,\r\n'
        b'                0.0,\r\n'
        b'                -0.04064\r\n'
        b'              ],\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_right footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); x at the aero surface position, height of the neutral stabilizer plane"\r\n'
        b'            },\r\n'
        b'            "span_dir": {\r\n'
        b'              "value": [\r\n'
        b'                0.0,\r\n'
        b'                1.0,\r\n'
        b'                0.0\r\n'
        b'              ],\r\n'
        b'              "unit": "1",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_right footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); outward from the root"\r\n'
        b'            },\r\n'
        b'            "span": {\r\n'
        b'              "value": 0.2794,\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_right footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); footprint span"\r\n'
        b'            },\r\n'
        b'            "chords": {\r\n'
        b'              "value": [\r\n'
        b'                0.195365,\r\n'
        b'                0.136021\r\n'
        b'              ],\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_right footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); linear chord with the footprint\'s area and spanwise centroid (0.1314 m from the root)"\r\n'
        b'            }\r\n'
        b'          },\r\n'
        b'          {\r\n'
        b'            "surface": "horizontal",\r\n'
        b'            "area": {\r\n'
        b'              "value": 0.0478,\r\n'
        b'              "unit": "m2",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_left footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); the aero surface\'s own area (half the horizontal/stabilizer), so the per-area tail law is unchanged; footprint 0.046295 m2"\r\n'
        b'            },\r\n'
        b'            "root": {\r\n'
        b'              "value": [\r\n'
        b'                0.8409,\r\n'
        b'                0.0,\r\n'
        b'                -0.04064\r\n'
        b'              ],\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_left footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); x at the aero surface position, height of the neutral stabilizer plane"\r\n'
        b'            },\r\n'
        b'            "span_dir": {\r\n'
        b'              "value": [\r\n'
        b'                0.0,\r\n'
        b'                -1.0,\r\n'
        b'                0.0\r\n'
        b'              ],\r\n'
        b'              "unit": "1",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_left footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); outward from the root"\r\n'
        b'            },\r\n'
        b'            "span": {\r\n'
        b'              "value": 0.2794,\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_left footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); footprint span"\r\n'
        b'            },\r\n'
        b'            "chords": {\r\n'
        b'              "value": [\r\n'
        b'                0.195365,\r\n'
        b'                0.136021\r\n'
        b'              ],\r\n'
        b'              "unit": "m",\r\n'
        b'              "kind": "derived",\r\n'
        b'              "source": "FWU-34 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-family-promotion.md): horizontal_left footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/geometry.json, the R06-A piece geometry); linear chord with the footprint\'s area and spanwise centroid (0.1314 m from the root)"\r\n'
        b'            }\r\n'
        b'          }\r\n'
        b'        ]\r\n'
    ), b''),
    # The FWU-39/33 round 2 landing (2026-12-17, docs/research/fixed-wing-unification/FWU-stik-round2-landing.md):
    # the fleet rule's CYp, CYr, Clb, Clp, Clr and wing_body_cl_beta (research/glow-engines/stik_witness.py lateral()),
    # D11g's CLq, Cmq (source) and Cnr (research/aero/d11g/apply_rate_derivatives.py --write), and the added
    # horizontal elevator_camber_fraction 0.5. One exact block per leaf group; these bytes take 07e5e219… back to 9a8c92ae….
    # lateral rule: CYp, CYr
    ((
        b'      "CYp": {\r\n'
        b'        "value": -0.024544537500833793,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-39 fleet rule (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), candidate GD: fin 2 CYb_v z_v/b, CG arm 0.0748 m; derived, not measured"\r\n'
        b'      },\r\n'
        b'      "CYr": {\r\n'
        b'        "value": 0.24662394742032037,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-39 fleet rule (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), candidate GD: fin -2 CYb_v l_v/b, CG arm 0.7515 m; derived, not measured"\r\n'
        b'      },\r\n'
    ), (
        b'      "CYp": {\r\n'
        b'        "value": -0.0375,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "borrowed",\r\n'
        b'        "source": "OpenFlightSim UltraStick25e"\r\n'
        b'      },\r\n'
        b'      "CYr": {\r\n'
        b'        "value": 0.15,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "borrowed",\r\n'
        b'        "source": "OpenFlightSim UltraStick25e"\r\n'
        b'      },\r\n'
    )),
    # lateral rule: Clb, Clp, Clr
    ((
        b'      "Clb": {\r\n'
        b'        "value": -0.06772095632773859,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-39 fleet rule (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), candidate GD: wing-body couple -0.066901 (D10-R5 lifting-line dihedral -0.038181, DATCOM high wing -0.01549, wing -0.03 CL_ref -0.013230 at CL_ref 0.4410) + fin about the ARP -0.000820; derived, not measured"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.44508313438841857,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-39 fleet rule (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), candidate GD: kappa-Weissinger wing -0.429226 (research/aero/roll_damping.py, CLa_w 4.2198, kappa 0.9) + stabiliser -0.007939 + strip drag -0.007838 + fin -0.001205 about the CG, transferred with CYp to the ARP; derived, not measured"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.11105518066262274,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-39 fleet rule (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), candidate GD: CL_ref/4 (CL_ref 0.4410, level at 15 m/s) + fin 0.012103 about the CG, transferred with CYr to the ARP; derived, not measured"\r\n'
        b'      },\r\n'
    ), (
        b'      "Clb": {\r\n'
        b'        "value": -0.0545,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "borrowed",\r\n'
        b'        "source": "OpenFlightSim UltraStick25e"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.4496,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "borrowed",\r\n'
        b'        "source": "OpenFlightSim UltraStick25e"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.1086,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "borrowed",\r\n'
        b'        "source": "OpenFlightSim UltraStick25e"\r\n'
        b'      },\r\n'
    )),
    # lateral rule: wing_body_cl_beta residual
    ((
        b'      "wing_body_cl_beta": {\r\n'
        b'        "value": -0.06690052563722326,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "FWU-39 (research/glow-engines/stik_witness.py; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), candidate GD: exact residual of the oracle Clb minus the fin about the ARP -0.00082043 as the loader computes it; D10-R5 lifting-line dihedral, DATCOM high-wing interference and the wing at CL_ref; not measured"\r\n'
        b'      },\r\n'
    ), (
        b'      "wing_body_cl_beta": {\r\n'
        b'        "value": -0.05367956930948468,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "D10-R5 (docs/research/flight-dynamics/stik-roll-sideslip-2026-10-19, research/flight-dynamics/stik-lateral-directional/directional_prediction.py, roll_regimes.gd): borrowed Clb -0.0545 less the vertical-fin term about the ARP -0.00082, so the local law matches the oracle; independently predicted -0.0537 (lifting-line dihedral -0.0134 per deg of the estimated 2.86 deg plus DATCOM high-wing interference -0.0155); not measured"\r\n'
        b'      },\r\n'
    )),
    # D11g: CLq
    ((
        b'      "CLq": {\r\n'
        b'        "value": 2.358,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/aero/d11g/derive_rate_derivatives.gd (D11g/R02, ARP-referred since D6e-R1): current section-plane-source-weighted-wake-velocity-v4 local-law central difference at the 15 m/s level trim, controls neutral and dimensional wake settled. About-CG CLq=2.358. Model-derived, not measured or physically validated."\r\n'
        b'      },\r\n'
    ), (
        b'      "CLq": {\r\n'
        b'        "value": 2.357,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/aero/d11g/derive_rate_derivatives.gd (D11g/R02, ARP-referred since D6e-R1): current section-plane-source-weighted-wake-velocity-v3 local-law central difference at the 15 m/s level trim, controls neutral and dimensional wake settled. About-CG CLq=2.3574. Model-derived, not measured or physically validated."\r\n'
        b'      },\r\n'
    )),
    # D11g: Cmq (source)
    ((
        b'      "Cmq": {\r\n'
        b'        "value": -8.082,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/aero/d11g/derive_rate_derivatives.gd (D11g/R02, ARP-referred since D6e-R1): current section-plane-source-weighted-wake-velocity-v4 local-law central difference at the 15 m/s level trim, controls neutral and dimensional wake settled. About-CG Cmq=-7.9283 and CLq=2.358; ARP Cmq=-8.082 includes the CLq lift arm. Model-derived, not measured or physically validated."\r\n'
        b'      },\r\n'
    ), (
        b'      "Cmq": {\r\n'
        b'        "value": -8.082,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/aero/d11g/derive_rate_derivatives.gd (D11g/R02, ARP-referred since D6e-R1): current section-plane-source-weighted-wake-velocity-v3 local-law central difference at the 15 m/s level trim, controls neutral and dimensional wake settled. About-CG Cmq=-7.9288 and CLq=2.3574; ARP Cmq=-8.082 includes the CLq lift arm. Model-derived, not measured or physically validated."\r\n'
        b'      },\r\n'
    )),
    # D11g: Cnr
    ((
        b'      "Cnr": {\r\n'
        b'        "value": -0.1376,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/aero/d11g/derive_rate_derivatives.gd (D11g/R02, ARP-referred since D6e-R1): current section-plane-source-weighted-wake-velocity-v4 local-law central difference at the 15 m/s level trim, controls neutral and dimensional wake settled. About-CG Cnr=-0.13352; ARP Cnr=-0.1376 includes the CYr side-force arm. Model-derived, not measured or physically validated."\r\n'
        b'      },\r\n'
    ), (
        b'      "Cnr": {\r\n'
        b'        "value": -0.136,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/aero/d11g/derive_rate_derivatives.gd (D11g/R02, ARP-referred since D6e-R1): current section-plane-source-weighted-wake-velocity-v3 local-law central difference at the 15 m/s level trim, controls neutral and dimensional wake settled. About-CG Cnr=-0.13358; ARP Cnr=-0.136 includes the CYr side-force arm. Model-derived, not measured or physically validated."\r\n'
        b'      },\r\n'
    )),
    # FWU-33 split camber 0.5 (added leaf)
    ((
        b'        },\r\n'
        b'        "elevator_camber_fraction": {\r\n'
        b'          "value": 0.5,\r\n'
        b'          "unit": "1",\r\n'
        b'          "kind": "estimated",\r\n'
        b'          "source": "FWU-33 (research/fixed-wing-unification/tail_camber_scan.gd on this file, 20 deg throw): first tenth with positive small-signal authority past the tail stall (f 0.4 -0.290, 0.5 +0.091 /rad); split-camber-v1; docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md; not measured"\r\n'
        b'        }\r\n'
    ), (
        b'        }\r\n'
    )),
)
GLOW_LAW_OLD = b"glow-mean-cycle-carburettor-v4"
GLOW_LAW_CURRENT = b"glow-mean-cycle-zero-line-trial-v7"
REFERENCE_LAW_DECLARATIONS = {
    GLOW_FLIGHT_PATH: (b'const LAW := "' + GLOW_LAW_OLD + b'"',
                       b'const LAW := "' + GLOW_LAW_CURRENT + b'"'),
    TRACE_PATH: (b'const GLOW_LAW_V4: String = "' + GLOW_LAW_OLD + b'"',
                 b'const GLOW_LAW_V4: String = "' + GLOW_LAW_CURRENT + b'"'),
}
# 431dedf8d changed only how the trace header WRITES the two liquid-fuel bounds (full JSON precision instead of str());
# no stored state, physics value or column changed. The same exact-once edit gives the reference the candidate's
# encoding; _liquid_trace already exists in the pinned owner.
TRACE_HEADER_ENCODING = (
    b'\t\tvar encoded: String = JSON.stringify(written_meta[key], "", true, true) if (_weather != null or _continuous_turbine'
    b' or _glow or _flaps) and key == "dt_s" else str(written_meta[key])\n',
    b'\t\t# Match the precision of recording_start_continuous. Rounding either tank\n'
    b'\t\t# bound can put a full store above the capacity reconstructed by readers.\n'
    b'\t\tvar precise: bool = ((_weather != null or _continuous_turbine or _glow or _flaps) and key == "dt_s") \\\n'
    b'\t\t\tor (_liquid_trace and key in ["fuel_capacity_kg", "fuel_unusable_kg"])\n'
    b'\t\tvar encoded: String = JSON.stringify(written_meta[key], "", true, true) if precise else str(written_meta[key])\n',
)
# Only identities are backported into the pre-brake owner. In particular, these
# edits do not substitute the new flap or extrapolation equations into the old
# evaluator. The exact same-host capture remains the discriminating comparison.
AERO_OLD = b'const LOADS_LAW := "section-plane-source-weighted-wake-velocity-v2"'
AERO_CURRENT = b'const LOADS_LAW := "section-plane-source-weighted-wake-velocity-v4"'
COEFFICIENT_DECLARATION = b'const COEFFICIENT_LAW := "piecewise-linear-table-aware-floor-v1"'
SESSION_OLD_CONFIG = (b'\tif Turbine.is_turbine(aircraft.model.propulsion):\n'
                      b'\t\tparts.append(Turbine.LOADS_LAW)\n\tif gear_is_retractable():')
SESSION_CURRENT_CONFIG = (b'\tif Turbine.is_turbine(aircraft.model.propulsion):\n'
                          b'\t\tparts.append(Turbine.LOADS_LAW)\n\telse:\n'
                          b'\t\tparts.append(Propulsion.COEFFICIENT_LAW)\n\tif gear_is_retractable():')
# The historical decoder ignores the new field. Admit and decode it only for
# matching the normalized aircraft model used in the checkpoint identity;
# the independently pinned historical aerodynamic evaluator never reads it.
EXTRA_DECODER = (b'\tif node.has("wing_separated_force_offset"):\n'
                 b'\t\tvar cp_offset = _dq(domain, errors, "aero.surfaces.wing_separated_force_offset", node.get("wing_separated_force_offset"), "1", 0.0, 0.25)\n'
                 b'\t\tif cp_offset != null:\n'
                 b'\t\t\tout.wing_separated_force_offset = float(cp_offset)\n')
# The same holds for the jet's FWU-25 crossflow point: the identical decoder joins the normalized model, while the
# pinned historical evaluator keeps the crossflow force at the ARP. That force is -1/2 rho eta c_d S_side
# sqrt(v^2+w^2) v in body side velocity v. The captured launch states are trimmed level flight at 30 m (the jet's
# v exactly 0, above the 5 m ground-effect reach), where its point of action has left the jet's and the P-51's
# checkpoints and three-tick states bit-identical; the full-value comparison, not this argument, decides.
CROSSFLOW_DECODER = (b'\tif node.has("body_crossflow_position"):\n'
                     b'\t\tvar crossflow_at = _dq(domain, errors, "aero.surfaces.body_crossflow_position", node.get("body_crossflow_position"), "m", -5.0, 5.0, 3)\n'
                     b'\t\tif float(out.get("body_crossflow_area", 0.0)) <= 0.0:\n'
                     b'\t\t\terrors.append("aero.surfaces.body_crossflow_position: requires a positive aero.surfaces.body_crossflow_area")\n'
                     b'\t\telif crossflow_at != null:\n'
                     b'\t\t\tif absf(crossflow_at[1]) > 1.0e-9:\n'
                     b'\t\t\t\terrors.append("aero.surfaces.body_crossflow_position: y %s m must be 0 (a centreline body)" % crossflow_at[1])\n'
                     b'\t\t\telse:\n'
                     b'\t\t\t\tout.body_crossflow_position = crossflow_at\n')
# The Extra's, P-51's, jet's and Stik's FWU-33 split elevator camber is admitted the same way: the candidate's exact decoder and its derived
# gain (elevator_tau x fraction, in _induced_map) join the normalized model, while the pinned historical tail law
# never reads them. Camber acts only where the tail's angle, or its stall coordinate e - f tau delta, passes the
# 12 deg blend onset; the captured launch is the trimmed 22 m/s level flight (alpha 3.6 deg, elevator -2.0 deg),
# where both stay a few degrees from zero, so the old and new tail lift are the same arithmetic. The full-value
# comparison decides.
HORIZONTAL_RAW_LINE = (b'\tvar horizontal_raw := _dictionary(errors, "aero.surfaces.horizontal", node.get("horizontal", {}))'
                       b' if not tailless else {}\n')
ELEVATOR_CAMBER_DECODER = (
    b'\tif horizontal_raw.has("elevator_camber_fraction"):\n'
    b'\t\tif horizontal_raw.get("downwash_gradient") == null:\n'
    b'\t\t\terrors.append("aero.surfaces.horizontal.elevator_camber_fraction requires downwash_gradient")\n'
    b'\t\tout.horizontal.elevator_camber_fraction = _dq(domain, errors, "aero.surfaces.horizontal.elevator_camber_fraction",\n'
    b'\t\t\thorizontal_raw.elevator_camber_fraction, "1", 0.0, 1.0)\n')
ELEVATOR_TAU_LINE = b'\t\thorizontal.elevator_tau = float(horizontal.control_effectiveness) * keep\n'
ELEVATOR_CAMBER_GAIN = (b'\t\tif horizontal.has("elevator_camber_fraction"):\n'
                        b'\t\t\thorizontal.elevator_camber_gain = horizontal.elevator_tau * horizontal.elevator_camber_fraction\n')
# Pinned historical bytes between the two insertion points, so one exact-once edit places both decoders where the
# candidate has them (dictionary insertion order is part of the normalized model).
BODY_DECODER_SPAN = (
    b"\t# Optional (P51-25): the fuselage's destabilizing yaw derivative about the ARP, a Munk-type pure couple in the local\n"
    b"\t# model (Aero._local_loads). The oracle's Cnb then carries fin + body; absent = 0 = no couple, byte-identical.\n"
    b'\tif node.has("body_cn_beta"):\n'
    b'\t\tvar body_cn = _dq(domain, errors, "aero.surfaces.body_cn_beta", node.get("body_cn_beta"), "1/rad", -0.5, 0.0)\n'
    b'\t\tif body_cn != null:\n'
    b'\t\t\tout.body_cn_beta = float(body_cn)\n'
    b'\t# Optional (D10-R5): the wing-body dihedral effect (geometric dihedral, wing-fuselage interference) that the flat\n'
    b"\t# strips do not resolve, a pure rolling couple in the local model (Aero._local_loads). The oracle's Clb then carries\n"
    b'\t# fin + wing-body; absent = no couple and no rule, byte-identical.\n'
    b'\tif node.has("wing_body_cl_beta"):\n'
    b'\t\tvar wing_body_cl = _dq(domain, errors, "aero.surfaces.wing_body_cl_beta", node.get("wing_body_cl_beta"), "1/rad", -0.3, 0.1)\n'
    b'\t\tif wing_body_cl != null:\n'
    b'\t\t\tout.wing_body_cl_beta = float(wing_body_cl)\n'
    b"\t# Optional (D10-R3): the fuselage's side force, which neither the strips nor the fin carry, applied at the ARP in the\n"
    b"\t# local model (Aero._local_loads): an attached slender-body slope (the oracle's CYb then carries fin + body) and an\n"
    b'\t# Allen-Perkins crossflow drag area eta*c_d*S_side that grows into knife-edge and spins. Absent = no force, no rule.\n'
    b'\tif node.has("body_cy_beta"):\n'
    b'\t\tvar body_cy = _dq(domain, errors, "aero.surfaces.body_cy_beta", node.get("body_cy_beta"), "1/rad", -1.0, 0.0)\n'
    b'\t\tif body_cy != null:\n'
    b'\t\t\tout.body_cy_beta = float(body_cy)\n'
    b'\tif node.has("body_crossflow_area"):\n'
    b'\t\tvar body_cda = _dq(domain, errors, "aero.surfaces.body_crossflow_area", node.get("body_crossflow_area"), "m2", 0.0, 1.0)\n'
    b'\t\tif body_cda != null:\n'
    b'\t\t\tout.body_crossflow_area = float(body_cda)\n'
)
DECODER_TAIL = b'\tfor name in (["vertical"] if tailless else ["horizontal", "vertical"]):'
# The span runs on through the horizontal tail rule, whose allowed keys gain the FWU-33 camber fraction of the Extra, the P-51, the jet and the Stik.
CONTRACT_HORIZONTAL_RULE = (b'\n      "required": [\n        "area",\n        "position",\n        "lift_slope",\n'
                            b'        "control_effectiveness",\n        "incidence"\n      ],\n      "allowed": [\n'
                            b'        "area",\n        "position",\n        "lift_slope",\n        "control_effectiveness",\n'
                            b'        "incidence",\n        "downwash_gradient"')
CONTRACT_BEFORE = (b'        "horizontal",\n        "vertical"\n      ]\n    },\n'
                   b'    {\n      "path": "/aero/surfaces/horizontal",' + CONTRACT_HORIZONTAL_RULE + b'\n      ]')
CONTRACT_AFTER = (b'        "horizontal",\n        "vertical",\n'
                  b'        "wing_separated_force_offset",\n        "body_crossflow_position"\n      ]\n    },\n'
                  b'    {\n      "path": "/aero/surfaces/horizontal",' + CONTRACT_HORIZONTAL_RULE
                  + b',\n        "elevator_camber_fraction"\n      ]')
# Trace identity lines the candidate session writes and the historical one does not (b3e343110, 826e6a16a). The old
# owner has no split-camber elevator and no hub H-force: its own decoder produces neither elevator_camber_gain nor
# hover_h_force. For it these exact candidate expressions evaluate to its historical laws, "effective-angle-v1" (or
# "none" without a stabilizer) and "none", except for the Extra, the P-51, the jet and the Stik, whose FWU-33 fraction the backported
# decoder above admits, so both sides declare "split-camber-v1" for them in states where the two tail laws coincide.
TRACE_AERO_MODEL = (b'\t\taero_model = "global-derivatives-v1" if model.get("envelope", {}).is_empty() else Aero.LOADS_LAW'
                    b' + " with bounded attached oracle",\n')
ELEVATOR_MODEL_DECLARATION = (
    b'\t\televator_model = "none" if not model.get("surfaces", {}).has("horizontal") else (\n'
    b'\t\t\t"split-camber-v1" if model.surfaces.horizontal.has("elevator_camber_gain") else "effective-angle-v1"),\n')
TRACE_PROPULSION_MODEL = b'\t\tpropulsion_model = propulsion_model,\n'
# FWU-44a: the candidate names its stopped-propeller law, or "none" for the four fuel and electric-start gate aircraft.
# The pinned loader predates the field, so the reference declares "none" for every one of them.
PROPELLER_DECLARATIONS = (
    b'\t\tpropeller_h_force = "hub-h-force-v1" if prop.has("hover_h_force") else "none",\n'
    b'\t\tpropeller_stopped_drag = Propulsion.STOPPED_DRAG_LAW if prop.has("stopped_drag") else "none",\n')
PROPELLER_REFERENCE_DECLARATIONS = PROPELLER_DECLARATIONS.replace(
    b'Propulsion.STOPPED_DRAG_LAW if prop.has("stopped_drag") else "none"', b'"none"')
# FWU-38 step 2 (2026-12-17, docs/research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md): the loader now
# stores induced_map = E(a0)P_S + (a0_A/a0)E(a0_A)P_A, a0_A fitted to the 48-strip roll damping. The map is derived
# aircraft data that every gate aircraft's normalized model (and so its checkpoint configuration hash) carries, and its
# antisymmetric part moves trims that hold aileron. These are the candidate's seven loader hunks, exact bytes with
# their diff context (the tailless ground-effect hunks of FWU-24 are not included), backported into the pinned
# historical loader so the reference flies the same derived map; the historical aerodynamic evaluator is unchanged.
# Diagnosis on a matched reference: without these edits all four aircraft differ (the Avanti in its configuration
# hash only); with them alone all four checkpoints, metadata, CSV and three-tick states are byte-identical.
def _lf_lines(*lines: str) -> bytes:
    """UTF-8 source lines, each ending in LF (the overlay adapts the line ending)."""
    return "".join(line + "\n" for line in lines).encode("utf-8")


FWU38_STEP2_EDITS = (
    (_lf_lines(
        '## The full-envelope blend may not start below this |α|: the linear model is the test oracle up to here (D9a).',
        'const ORACLE_ALPHA_DEG := 8.0',
        "## CR-01d: names a crash-hull point may carry (crash_hull_components). Same list as the contract's enum path;",
        '## test_crash_hull_labels.gd keeps them equal. Left/right follow y_right in the le frame. GP-07b: `engine` names an',
    ), _lf_lines(
        '## The full-envelope blend may not start below this |α|: the linear model is the test oracle up to here (D9a).',
        'const ORACLE_ALPHA_DEG := 8.0',
        "## FWU-38 step 2: equal-area strips per side of the converged map that sets the three-strip map's rolling response.",
        'const CONVERGED_STRIPS_PER_SIDE := 48',
        "## CR-01d: names a crash-hull point may carry (crash_hull_components). Same list as the contract's enum path;",
        '## test_crash_hull_labels.gd keeps them equal. Left/right follow y_right in the le frame. GP-07b: `engine` names an',
    )),
    (_lf_lines(
        '\tif errors.is_empty() and not envelope.is_empty() and not surfaces.is_empty():',
        '\t\tif not _induced_map(envelope, surfaces, aero, area, span, chords):',
        '\t\t\terrors.append("aero.surfaces: induced wing calibration cannot reproduce CLa with a finite positive section slope in [0.1, 50] 1/rad")',
        '\t\telif tailless:',
        '\t\t\t_derive_tailless(errors, envelope, surfaces, aero, chord, arp)',
    ), _lf_lines(
        '\tif errors.is_empty() and not envelope.is_empty() and not surfaces.is_empty():',
        '\t\tif not _induced_map(envelope, surfaces, aero, area, span, chords):',
        '\t\t\terrors.append("aero.surfaces: induced wing calibration cannot reproduce CLa and the converged roll damping with finite positive section slopes in [0.1, 50] 1/rad")',
        '\t\telif tailless:',
        '\t\t\t_derive_tailless(errors, envelope, surfaces, aero, chord, arp)',
    )),
    (_lf_lines(
        '## chords = [root, tip] (linear taper to the tip) or empty (rectangular). Each strip carries S / (2n) and its load',
        "## acts at the strip's area centroid, so the strips' rolling moments add up to the wing's. Rectangular: ±(k + ½)/n.",
        'static func station_ys(span: float, chords: PackedFloat64Array) -> PackedFloat64Array:',
        '\tvar n: int = Aero.WING_STATIONS_PER_SIDE',
        '\tvar h := span / 2.0',
        '\tvar centres := PackedFloat64Array()',
    ), _lf_lines(
        '## chords = [root, tip] (linear taper to the tip) or empty (rectangular). Each strip carries S / (2n) and its load',
        "## acts at the strip's area centroid, so the strips' rolling moments add up to the wing's. Rectangular: ±(k + ½)/n.",
        "## per_side other than the runtime's count serves only the converged reference map (FWU-38 step 2).",
        'static func station_ys(span: float, chords: PackedFloat64Array, per_side: int = Aero.WING_STATIONS_PER_SIDE) -> PackedFloat64Array:',
        '\tvar n: int = per_side',
        '\tvar h := span / 2.0',
        '\tvar centres := PackedFloat64Array()',
    )),
    (_lf_lines(
        '',
        '## D11d: strip edges (m, left tip … right tip, 2n + 1 values) with the same equal-area split as station_ys().',
        'static func station_edges(span: float, chords: PackedFloat64Array) -> PackedFloat64Array:',
        '\tvar n: int = Aero.WING_STATIONS_PER_SIDE',
        '\tvar h := span / 2.0',
        '\tvar right := PackedFloat64Array([0.0])',
    ), _lf_lines(
        '',
        '## D11d: strip edges (m, left tip … right tip, 2n + 1 values) with the same equal-area split as station_ys().',
        'static func station_edges(span: float, chords: PackedFloat64Array, per_side: int = Aero.WING_STATIONS_PER_SIDE) -> PackedFloat64Array:',
        '\tvar n: int = per_side',
        '\tvar h := span / 2.0',
        '\tvar right := PackedFloat64Array([0.0])',
    )),
    (_lf_lines(
        '## per-strip offset strip_cl0 makes their CL at α 0 equal aero.CL0 (the same airplane in two models, not a fit to',
        '## flight data). Clp is then a prediction. Stores envelope.strip_slope (a0), strip_cl0 (per strip), induced_map (E).',
        '## Returns false if the target cannot be reproduced; publish derived fields only after a finite solve.',
        'static func _induced_map(envelope: Dictionary, surfaces: Dictionary, aero: Dictionary, area: float, span: float,',
    ), _lf_lines(
        '## per-strip offset strip_cl0 makes their CL at α 0 equal aero.CL0 (the same airplane in two models, not a fit to',
        '## flight data). Clp is then a prediction. Stores envelope.strip_slope (a0), strip_cl0 (per strip), induced_map (E).',
        '## FWU-38 step 2: induced_map is E(a0)·P_S + (a0_A/a0)·E(a0_A)·P_A (antisymmetric_blend), a0_A fitted so the rolling',
        "## response equals the same map's converged at 48 strips per side (converged_roll_damping); symmetric loads keep E(a0).",
        '## Returns false if the target cannot be reproduced; publish derived fields only after a finite solve.',
        'static func _induced_map(envelope: Dictionary, surfaces: Dictionary, aero: Dictionary, area: float, span: float,',
    )),
    (_lf_lines(
        '\t\tcl0.append(offset)',
        '\t\trow_sums.append(row)',
        '\tenvelope.strip_slope = a0',
        '\tenvelope.strip_cl0 = cl0',
        '\tenvelope.induced_map = e_map',
        "\t# M5-GE-1: the strips' zero-lift shift and map row sums; strip i's induced angle at uniform α is",
        '\t# (α + strip_alpha_zero)·(1 − strip_row_sum[i]). Derived bookkeeping, not additional aircraft data.',
    ), _lf_lines(
        '\t\tcl0.append(offset)',
        '\t\trow_sums.append(row)',
        '\t# FWU-38 step 2: three strips per side overstate the antisymmetric (rolling) response by 12–17 % against the same',
        "\t# map converged at 48. The antisymmetric slope a0_A makes the three-strip roll damping equal the converged map's;",
        '\t# the stored map keeps E(a0) on symmetric angles, so everything above (a0, offsets, row sums) is unchanged.',
        '\tvar converged := converged_roll_damping(span, area, chords, target, a0)',
        '\tvar a0_anti := antisymmetric_slope(k_map, ys, span, converged) if is_finite(converged) else NAN',
        '\tif not is_finite(a0_anti):',
        '\t\treturn false',
        '\tvar blended := antisymmetric_blend(e_map, effective_angle_map(k_map, a0_anti, n), a0_anti / a0, n)',
        '\tfor value in blended:',
        '\t\tif not is_finite(value):',
        '\t\t\treturn false',
        '\tenvelope.strip_slope = a0',
        '\tenvelope.strip_cl0 = cl0',
        '\tenvelope.induced_map = blended',
        "\t# M5-GE-1: the strips' zero-lift shift and map row sums; strip i's induced angle at uniform α is",
        '\t# (α + strip_alpha_zero)·(1 − strip_row_sum[i]). Derived bookkeeping, not additional aircraft data.',
    )),
    (_lf_lines(
        '',
        '',
        '## z-velocity (up) at planar point (px, py) from a unit vortex segment (x1, y1) → (x2, y2) in the wing plane.',
        'static func _vortex_z(px: float, py: float, x1: float, y1: float, x2: float, y2: float) -> float:',
    ), _lf_lines(
        '',
        '',
        '## FWU-38 step 2: wing roll damping Clp (per p̂ = pb/2V; lift only, moment about the root) of a strip map at section',
        '## slope a0 over equal-area stations ys: strip angles α_k = 2·y_k/b, lift a0·(E·α), each strip carrying S/n.',
        'static func strip_roll_damping(e_map: PackedFloat64Array, a0: float, ys: PackedFloat64Array, span: float) -> float:',
        '\tvar n := ys.size()',
        '\tvar moment := 0.0',
        '\tfor i in n:',
        '\t\tvar mapped := 0.0',
        '\t\tfor k in n:',
        '\t\t\tmapped += e_map[i * n + k] * 2.0 * ys[k] / span',
        '\t\tmoment += a0 * mapped * ys[i]',
        '\treturn -moment / (float(n) * span)',
        '',
        '',
        '## FWU-38 step 2: the stored map E′ = E(a0)·P_S + (a0_A/a0)·E(a0_A)·P_A over mirror-paired stations (station k pairs',
        "## with n − 1 − k): P_S, P_A take the mirror-symmetric and -antisymmetric parts of the strip angles. The runtime's one",
        '## slope a0 then lifts a symmetric angle distribution by a0·E(a0) and an antisymmetric one by a0_A·E(a0_A).',
        "## Row sums are E's: P_A removes uniform angles exactly.",
        'static func antisymmetric_blend(e_sym: PackedFloat64Array, e_anti: PackedFloat64Array, ratio: float, n: int) -> PackedFloat64Array:',
        '\tvar out := PackedFloat64Array()',
        '\tout.resize(n * n)',
        '\tfor i in n:',
        '\t\tfor k in n:',
        '\t\t\tvar mirror := n - 1 - k',
        '\t\t\tout[i * n + k] = 0.5 * (e_sym[i * n + k] + e_sym[i * n + mirror]) \\',
        '\t\t\t\t+ ratio * 0.5 * (e_anti[i * n + k] - e_anti[i * n + mirror])',
        '\treturn out',
        '',
        '',
        '## FWU-38 step 2: the antisymmetric section slope a0_A at which the strip map k_map (stations ys) has roll damping',
        '## `target` (< 0). |Clp| rises monotonically with the slope, as the lift slope does; bisection over [0.1, 50] 1/rad.',
        '## Returns NAN when the target lies outside that range.',
        'static func antisymmetric_slope(k_map: PackedFloat64Array, ys: PackedFloat64Array, span: float, target: float) -> float:',
        '\tvar n := ys.size()',
        '\tvar lo := 0.1',
        '\tvar hi := 50.0',
        '\tfor iteration in 80:',
        '\t\tvar a := 0.5 * (lo + hi)',
        '\t\tif a == lo or a == hi:',
        '\t\t\tbreak',
        '\t\tif strip_roll_damping(effective_angle_map(k_map, a, n), a, ys, span) > target:',
        '\t\t\tlo = a',
        '\t\telse:',
        '\t\t\thi = a',
        '\tvar a := 0.5 * (lo + hi)',
        '\tvar solved := strip_roll_damping(effective_angle_map(k_map, a, n), a, ys, span)',
        '\tif not is_finite(solved) or absf(solved - target) > 1e-10 * maxf(1.0, absf(target)):',
        '\t\treturn NAN',
        '\treturn a',
        '',
        '',
        '## FWU-38 step 2: wing roll damping Clp of the same strip map with per_side equal-area strips per side, its section',
        '## slope refitted so the strips carry `target` per radian of uniform α (the converged column of the FWU-38 record:',
        '## a map refined from 3 to 48 strips per side moves Clp by 12–17 %, the next doubling by under 2 %). Mirror symmetry',
        '## splits the 2·per_side system into a symmetric (lift) and an antisymmetric (roll) half. Newton from `start` on',
        '## a·mean(x), x = (I + a·K_S)⁻¹·1, whose derivative is mean(x) − a·mean((I + a·K_S)⁻¹·K_S·x). NAN if not converged.',
        'static func converged_roll_damping(span: float, area: float, chords: PackedFloat64Array, target: float, start: float,',
        '\t\tper_side: int = CONVERGED_STRIPS_PER_SIDE) -> float:',
        '\tvar edges := station_edges(span, chords, per_side)',
        '\tvar ys := station_ys(span, chords, per_side)',
        '\tvar h := span / 2.0',
        '\tvar chord := PackedFloat64Array()',
        '\tfor y in ys:',
        '\t\tchord.append(area / span if chords.is_empty() else chords[0] + (chords[1] - chords[0]) * absf(y) / h)',
        '\tvar halves := _half_influence(edges, ys, chord)',
        '\tvar k_sym: PackedFloat64Array = halves[0]',
        '\tvar k_anti: PackedFloat64Array = halves[1]',
        '\tvar m := per_side',
        '\tvar ones := PackedFloat64Array()',
        '\tones.resize(m)',
        '\tones.fill(1.0)',
        '\tvar a := start',
        '\tvar converged := false',
        '\tfor iteration in 40:',
        "\t\t# The converged map's own slope is reference arithmetic, not admitted data: a three-strip a0 at its 50 1/rad bound",
        '\t\t# needs several hundred here, because the finer map saturates lower. Only nonfinite or runaway values fail.',
        '\t\tif not is_finite(a) or not (a > 0.0) or a > 1e4:',
        '\t\t\treturn NAN',
        '\t\tvar factors := _lu_factor(k_sym, a, m)',
        '\t\tif factors.is_empty():',
        '\t\t\treturn NAN',
        '\t\tvar x := _lu_solve(factors, ones)',
        '\t\tvar mean_x := 0.0',
        '\t\tfor r in m:',
        '\t\t\tmean_x += x[r] / float(m)',
        '\t\tvar residual := a * mean_x - target',
        '\t\tif not is_finite(residual):',
        '\t\t\treturn NAN',
        '\t\t# The same tolerance as the three-strip a0 fit, tightened a hundredfold: Newton reaches it quadratically.',
        '\t\tif absf(residual) <= 1e-12 * maxf(1.0, absf(target)):',
        '\t\t\tconverged = true',
        '\t\t\tbreak',
        '\t\tvar w := _lu_solve(factors, _mat_vec(k_sym, x))',
        '\t\tvar mean_w := 0.0',
        '\t\tfor r in m:',
        '\t\t\tmean_w += w[r] / float(m)',
        '\t\tvar slope := mean_x - a * mean_w',
        '\t\tif not is_finite(slope) or not (slope > 0.0):',
        '\t\t\treturn NAN',
        '\t\ta -= residual / slope',
        '\tif not converged:',
        '\t\treturn NAN',
        '\tvar anti := _lu_factor(k_anti, a, m)',
        '\tif anti.is_empty():',
        '\t\treturn NAN',
        '\tvar angles := PackedFloat64Array()',
        '\tfor r in m:',
        '\t\tangles.append(2.0 * ys[m + r] / span)',
        '\tvar z := _lu_solve(anti, angles)',
        '\tvar moment := 0.0',
        '\tfor r in m:',
        '\t\tmoment += a * z[r] * ys[m + r]',
        "\t# The left half mirrors the right (z and y both change sign): Σ over 2m strips is twice the right half's.",
        '\treturn -moment / (float(m) * span)',
        '',
        '',
        '## FWU-38 step 2: the right half (root → tip) of strip_influence() folded with its mirror image: K_S[r][s] adds and',
        "## K_A[r][s] subtracts the influence of right strip s's mirror. Same element formula as strip_influence().",
        'static func _half_influence(edges: PackedFloat64Array, ys: PackedFloat64Array, chord: PackedFloat64Array) -> Array:',
        '\tvar m := ys.size() / 2',
        '\tvar k_sym := PackedFloat64Array()',
        '\tvar k_anti := PackedFloat64Array()',
        '\tk_sym.resize(m * m)',
        '\tk_anti.resize(m * m)',
        '\tfor r in m:',
        '\t\tvar i := m + r',
        '\t\tvar px: float = chord[i] / 2.0',
        '\t\tvar py: float = ys[i]',
        '\t\tfor s in m:',
        '\t\t\tvar own := 0.0',
        '\t\t\tvar mirrored := 0.0',
        '\t\t\tfor side in 2:',
        '\t\t\t\tvar j := m + s if side == 0 else m - 1 - s',
        '\t\t\t\tvar a: float = edges[j]',
        '\t\t\t\tvar b: float = edges[j + 1]',
        '\t\t\t\tvar w: float = _vortex_z(px, py, 1e5, a, 0.0, a) + _vortex_z(px, py, 0.0, a, 0.0, b) + _vortex_z(px, py, 0.0, b, 1e5, b)',
        '\t\t\t\tvar value: float = -w * 0.5 * chord[j] - (1.0 / TAU if i == j else 0.0)',
        '\t\t\t\tif side == 0:',
        '\t\t\t\t\town = value',
        '\t\t\t\telse:',
        '\t\t\t\t\tmirrored = value',
        '\t\t\tk_sym[r * m + s] = own + mirrored',
        '\t\t\tk_anti[r * m + s] = own - mirrored',
        '\treturn [k_sym, k_anti]',
        '',
        '',
        '## LU factors of (I + a·K) (row-major m×m) with partial pivoting: [factors, pivots], or [] when singular.',
        'static func _lu_factor(k_map: PackedFloat64Array, a: float, m: int) -> Array:',
        '\tvar lu := PackedFloat64Array()',
        '\tlu.resize(m * m)',
        '\tfor i in m:',
        '\t\tfor j in m:',
        '\t\t\tlu[i * m + j] = (1.0 if i == j else 0.0) + a * k_map[i * m + j]',
        '\tvar pivots := PackedInt32Array()',
        '\tpivots.resize(m)',
        '\tfor col in m:',
        '\t\tvar pivot := col',
        '\t\tfor r in range(col + 1, m):',
        '\t\t\tif absf(lu[r * m + col]) > absf(lu[pivot * m + col]):',
        '\t\t\t\tpivot = r',
        '\t\tpivots[col] = pivot',
        '\t\tif pivot != col:',
        '\t\t\tfor k in m:',
        '\t\t\t\tvar t := lu[col * m + k]',
        '\t\t\t\tlu[col * m + k] = lu[pivot * m + k]',
        '\t\t\t\tlu[pivot * m + k] = t',
        '\t\tvar d := lu[col * m + col]',
        '\t\tif not is_finite(d) or absf(d) < 1e-14:',
        '\t\t\treturn []',
        '\t\tfor r in range(col + 1, m):',
        '\t\t\tvar f := lu[r * m + col] / d',
        '\t\t\tlu[r * m + col] = f',
        '\t\t\tif f != 0.0:',
        '\t\t\t\tfor k in range(col + 1, m):',
        '\t\t\t\t\tlu[r * m + k] -= f * lu[col * m + k]',
        '\treturn [lu, pivots]',
        '',
        '',
        "## Solves (I + a·K)·x = rhs from _lu_factor()'s factors.",
        'static func _lu_solve(factors: Array, rhs: PackedFloat64Array) -> PackedFloat64Array:',
        '\tvar lu: PackedFloat64Array = factors[0]',
        '\tvar pivots: PackedInt32Array = factors[1]',
        '\tvar m := pivots.size()',
        '\tvar x := rhs.duplicate()',
        '\tfor col in m:',
        '\t\tvar pivot := pivots[col]',
        '\t\tif pivot != col:',
        '\t\t\tvar t := x[col]',
        '\t\t\tx[col] = x[pivot]',
        '\t\t\tx[pivot] = t',
        '\tfor i in m:',
        '\t\tvar sum := x[i]',
        '\t\tfor k in i:',
        '\t\t\tsum -= lu[i * m + k] * x[k]',
        '\t\tx[i] = sum',
        '\tfor i in range(m - 1, -1, -1):',
        '\t\tvar sum := x[i]',
        '\t\tfor k in range(i + 1, m):',
        '\t\t\tsum -= lu[i * m + k] * x[k]',
        '\t\tx[i] = sum / lu[i * m + i]',
        '\treturn x',
        '',
        '',
        '## Row-major m×m matrix times vector.',
        'static func _mat_vec(matrix: PackedFloat64Array, vector: PackedFloat64Array) -> PackedFloat64Array:',
        '\tvar m := vector.size()',
        '\tvar out := PackedFloat64Array()',
        '\tout.resize(m)',
        '\tfor i in m:',
        '\t\tvar sum := 0.0',
        '\t\tfor k in m:',
        '\t\t\tsum += matrix[i * m + k] * vector[k]',
        '\t\tout[i] = sum',
        '\treturn out',
        '',
        '',
        '## z-velocity (up) at planar point (px, py) from a unit vortex segment (x1, y1) → (x2, y2) in the wing plane.',
        'static func _vortex_z(px: float, py: float, x1: float, y1: float, x2: float, y2: float) -> float:',
    )),
)
# FWU-22/23 (2026-12-17, docs/research/fixed-wing-unification/FWU-22-23-hover-admissions.md): the Extra authors the hub
# H-force and the wing stations. The old owner decodes neither, so it would declare "none" and normalize a different
# model. These are the candidate's exact decoder bytes, backported so the reference model carries the same keys, the
# same derived stations and the same trace declarations. Neither law acts at the captured 22 m/s launch: the hub force
# returns the table exactly when V^2 + 8U^2 >= (0.3 Omega R)^2, and the wing jet is zero above 1.5 w.
NORMAL_FORCE_LINE = b'\t\tout.normal_force = _table(errors, "propulsion.propeller.normal_force", pr.get("normal_force"), 0.0, 1.0)\n'
HOVER_DECODER = (
    b'\t# FWU-22: any rotor with shaft dynamics (legacy shaft or glow installation; electric in _electric_propeller_terms).\n'
    b'\t# The prescribed-RPM lag route has none and stays refused.\n'
    b'\tif pr.has("hover_h_force"):\n'
    b'\t\tif not (out.has("shaft") or e.has("glow_installation")) or not out.has("normal_force"):\n'
    b'\t\t\terrors.append("propulsion.propeller.hover_h_force: requires shaft dynamics (engine.shaft or engine.glow_installation) and normal_force")\n'
    b'\t\tout.hover_h_force = _q(errors, "propulsion.propeller.hover_h_force", pr.hover_h_force, "1", .001, .1)\n'
)
SIDEWASH_COMMENT = b"\t# P51-26 opt-in: piecewise swirl quadrature and Ribner's sidewash on the legacy pieces (1 = the published relation).\n"
WING_DECODER = (b'\tif ss.has("wing_stations"):\n'
                b'\t\tout.wing_stations = _dq(domain, errors, "propulsion.propeller.slipstream.wing_stations", ss.wing_stations, "m", 0.0, 2.0, 4)\n')
PROPULSION_CALL = b'\tvar prop := _propulsion(errors, raw.get("propulsion"), domain)\n'
WING_STATIONS_BLOCK = (
    b"\t# Hover wing strips use the aircraft's trapezoid and measured control bounds.\n"
    b'\t# Append the two derived chords once, outside the force evaluator.\n'
    b'\t# FWU-23: any propeller tractor (glow, shaft or electric) and any thrust angles; the law turns the jet tube with\n'
    b'\t# the shaft. A pusher hub (behind the reference point) has no wake over the wing.\n'
    b'\tif errors.is_empty() and prop.get("slipstream", {}).has("wing_stations"):\n'
    b'\t\tvar stations: PackedFloat64Array = prop.slipstream.wing_stations\n'
    b'\t\tvar root: float = area/span if chords.is_empty() else float(chords[0])\n'
    b'\t\tif tailless or raw.has("flaps") or surfaces.has("station_incidence") \\\n'
    b'\t\t\t\tor not (prop.get("kind", "glow_prop") in ["glow_prop", "electric_prop"]) or not prop.slipstream.has("propeller_sidewash") \\\n'
    b'\t\t\t\tor not prop.has("axis") or prop.slipstream.hub[0] >= arp[0] \\\n'
    b'\t\t\t\tor stations[0] >= stations[1] or stations[1] >= stations[2] or stations[2] > span * .5 \\\n'
    b'\t\t\t\tor stations[3] <= arp[0] or stations[3] > root:\n'
    b'\t\t\terrors.append("slipstream.wing_stations: requires a propeller tractor hub ahead of the reference point, segmented wake, conventional untwisted unflapped wing and ordered stations")\n'
    b'\t\telse:\n'
    b'\t\t\tstations.append_array(chords if not chords.is_empty() else PackedFloat64Array([area/span, area/span]))\n'
    b'\t\t\tprop.slipstream.wing_stations = stations\n'
)
FWU22_23_DECODER_EDITS = ((NORMAL_FORCE_LINE, NORMAL_FORCE_LINE + HOVER_DECODER), (SIDEWASH_COMMENT, SIDEWASH_COMMENT + WING_DECODER),
                          (PROPULSION_CALL, PROPULSION_CALL + WING_STATIONS_BLOCK))
# FWU-12 folded the candidate's three propeller decoders into one (same bounds, key order and refusals), so the hover
# decoder above is now the reference's backport only. These blocks carry the same rule on the candidate: which drives
# have shaft dynamics, the quantity decoder, the ordered opt-in terms and their transfer into the normalized model.
HOVER_CANDIDATE_DRIVE = (
    b'\tvar drive := PropellerDrive.PRESCRIBED\n'
    b'\tif e.has("shaft"):\n'
    b'\t\tdrive = PropellerDrive.SHAFT\n'
    b'\telif e.has("glow_installation"):\n'
    b'\t\tdrive = PropellerDrive.INSTALLED_GLOW\n'
)
HOVER_CANDIDATE_QUANTITY = (
    b'static func _propeller_quantity(errors: PackedStringArray, prop: Dictionary, key: String,\n'
    b'\t\tunit: String, lo: float, hi: float, size: int, drive: PropellerDrive, domain: Dictionary) -> Variant:\n'
    b'\tvar path := "propulsion.propeller." + key\n'
    b'\tif drive == PropellerDrive.ELECTRIC:\n'
    b'\t\treturn _electric_q(errors, path, prop.get(key), unit, lo, hi, size)\n'
    b'\treturn _dq(domain, errors, path, prop.get(key), unit, lo, hi, size)\n'
)
HOVER_CANDIDATE_TERMS = (
    b'static func _propeller_terms(errors: PackedStringArray, prop: Dictionary, drive: PropellerDrive,\n'
    b'\t\taxis: PackedFloat64Array, offset: Variant, domain: Dictionary = {}) -> Dictionary:\n'
    b'\tvar out := {}\n'
    b'\tvar electric := drive == PropellerDrive.ELECTRIC\n'
    b'\tvar authored_axis := prop.has("thrust_angles") and not axis.is_empty()\n'
    b'\tvar keys := ["hover_h_force", "normal_force", "pfactor_moment"] if electric \\\n'
    b'\t\telse ["normal_force", "hover_h_force", "pfactor_moment"]\n'
    b'\tfor key: String in keys:\n'
    b'\t\tif not prop.has(key):\n'
    b'\t\t\tcontinue\n'
    b'\t\tvar path := "propulsion.propeller." + key\n'
    b'\t\tif key == "hover_h_force":\n'
    b'\t\t\tif drive == PropellerDrive.PRESCRIBED or not prop.has("normal_force"):\n'
    b'\t\t\t\terrors.append(path + (": requires normal_force" if electric else\n'
    b'\t\t\t\t\t": requires shaft dynamics (engine.shaft or engine.glow_installation) and normal_force"))\n'
    b'\t\t\tvar hover = _propeller_quantity(errors, prop, key, "1", .001, .1, 0, drive, {})\n'
    b'\t\t\tif hover != null or not electric:\n'
    b'\t\t\t\tout[key] = hover\n'
    b'\t\t\tcontinue\n'
)
HOVER_CANDIDATE_TRANSFER = (
    b'\tvar terms := _propeller_terms(errors, pr, drive, axis, core.offset, domain)\n'
    b'\tfor key in terms:\n'
    b'\t\tout[StringName(key)] = terms[key]\n'
)
HOVER_CANDIDATE_BLOCKS = (HOVER_CANDIDATE_DRIVE, HOVER_CANDIDATE_QUANTITY, HOVER_CANDIDATE_TERMS, HOVER_CANDIDATE_TRANSFER)
PROPWASH_OLD = (b'\t\tpropwash_model = "tail-slipstream-axial-transport-v1" if WashTransport.enabled(prop) else (\n'
                b'\t\t\t"none" if prop.get("slipstream", {}).is_empty() else "tail-slipstream-increment-v1"),\n')
PROPWASH_DECLARATION = (b'\t\tpropwash_model = "tail-slipstream-axial-transport-v1" if WashTransport.enabled(prop) else (\n'
                        b'\t\t\t"wing-hover-and-tail-v1" if prop.get("slipstream", {}).has("wing_stations") else\n'
                        b'\t\t\t"none" if prop.get("slipstream", {}).is_empty() else "tail-slipstream-increment-v1"),\n')
# The glow propeller rule admits the hub H-force and the slipstream rule the wing stations (candidate contract).
CONTRACT_FWU22_23_EDITS = (
    (b'        "normal_force",\n        "pfactor_moment",\n        "slipstream"\n      ]',
     b'        "normal_force",\n        "hover_h_force",\n        "pfactor_moment",\n        "slipstream"\n      ]'),
    (b'        "reverse_fade",\n        "propeller_sidewash"\n      ]',
     b'        "reverse_fade",\n        "propeller_sidewash",\n        "wing_stations"\n      ]'),
)
# Each path takes exact-once (before, after) edits, applied in order.
REFERENCE_IDENTITY_EDITS = {
    AERO_PATH: ((AERO_OLD, AERO_CURRENT),),
    PROPULSION_PATH: ((b'const CP_FLOOR := 0.0', b'const CP_FLOOR := 0.0\n' + COEFFICIENT_DECLARATION),),
    SESSION_PATH: ((SESSION_OLD_CONFIG, SESSION_CURRENT_CONFIG),
                   (TRACE_AERO_MODEL, TRACE_AERO_MODEL + ELEVATOR_MODEL_DECLARATION),
                   (TRACE_PROPULSION_MODEL, TRACE_PROPULSION_MODEL + PROPELLER_REFERENCE_DECLARATIONS),
                   (PROPWASH_OLD, PROPWASH_DECLARATION)),
    AIRCRAFT_DATA_PATH: ((b'\t\t\tout.wing_cm_ac = float(cm_ac)\n' + BODY_DECODER_SPAN + DECODER_TAIL,
                          b'\t\t\tout.wing_cm_ac = float(cm_ac)\n' + EXTRA_DECODER + BODY_DECODER_SPAN
                          + CROSSFLOW_DECODER + DECODER_TAIL),
                         (ELEVATOR_TAU_LINE, ELEVATOR_TAU_LINE + ELEVATOR_CAMBER_GAIN),
                         (HORIZONTAL_RAW_LINE, HORIZONTAL_RAW_LINE + ELEVATOR_CAMBER_DECODER),
                         *FWU38_STEP2_EDITS, *FWU22_23_DECODER_EDITS),
}
# LF-normalized hashes still bind every byte apart from checkout line endings.
REFERENCE_IDENTITY_HASHES = {
    AERO_PATH: ("069b76f54efdc6266c9991c31f0f925339396a023aceff14e990cf1e74c68d32",
                "00c6e9e8f48ffadb46240fb376d53342252d6c2cc2912ced7d047dcd8b4e8e8a"),
    PROPULSION_PATH: ("e515fb3eaa513cb2508cad7c9a8ed8cf164f9196c69ba11ec52795cb8cc9dcf8",
                      "fec3f41604cd5e012d6df12662efa5db05549fbd5f345ba8f7fcc55542b1992d"),
    SESSION_PATH: ("32b4ce2a20bee139d59260ef0f93da0904a9fc72e4537f018a9de8dad74d5654",
                   "eed787aa2248b8c459ecf7d21b826765ce09cbaa2e50211e3b9dafbfed5e921f"),
    AIRCRAFT_DATA_PATH: ("189e1178c1c939804528e1036e2f67299f5b8c51af3d35ee002f48f0e574fa2b",
                         # Decoders and camber gain, FWU38_STEP2_EDITS, then FWU22_23_DECODER_EDITS (was 09ff9adf… before
                         # FWU-38 step 2, 9a327ea0… before FWU-22/23).
                         "e1eb91c1d6f4ea7fa8c22d7c87b2b6313bbc81c3509a9d78c73abf4f70c5dd0c"),
}
# SG-01 adds an unpowered branch only to the candidate. Keep the historical
# decoder and the four powered captures on their original propulsion paths.
CANDIDATE_PROPULSION_CALL = b'\tvar prop := {kind = "absent"} if absent else _propulsion(errors, raw.get("propulsion"), domain)\n'
CANDIDATE_IDENTITY_MARKERS = {
    AERO_PATH: (AERO_CURRENT,
                b'flap_couple -= lift_q_area * flap_delta_cl * float(flap_model.lift_reference_offset_m) * (f0 / plane_speed)'),
    PROPULSION_PATH: (COEFFICIENT_DECLARATION,
                      b'return maxf(minf(floor_value, table[2 * n - 1]), table[2 * n - 1] + slope * (J - jb))'),
    SESSION_PATH: (b'\tif is_unpowered():\n\t\tparts.append(PropulsionRuntime.ABSENT_LAW)\n'
                   b'\telif Turbine.is_turbine(aircraft.model.propulsion):\n'
                   b'\t\tparts.append(Turbine.LOADS_LAW)\n\telse:\n'
                   b'\t\t# Propeller Ct/Cp, engine power and optional crossflow tables share this continuation.\n'
                   b'\t\tparts.append(Propulsion.COEFFICIENT_LAW)\n'
                   b'\t\tif aircraft.model.propulsion.has("stopped_drag"):\n'
                   b'\t\t\tparts.append(Propulsion.STOPPED_DRAG_LAW)\n\tif gear_is_retractable():',
                   TRACE_AERO_MODEL + ELEVATOR_MODEL_DECLARATION,
                   TRACE_PROPULSION_MODEL + PROPELLER_DECLARATIONS, PROPWASH_DECLARATION),
    AIRCRAFT_DATA_PATH: (EXTRA_DECODER, CROSSFLOW_DECODER, ELEVATOR_TAU_LINE + ELEVATOR_CAMBER_GAIN,
                         HORIZONTAL_RAW_LINE + ELEVATOR_CAMBER_DECODER, *(after for _, after in FWU38_STEP2_EDITS),
                         *HOVER_CANDIDATE_BLOCKS, SIDEWASH_COMMENT + WING_DECODER,
                         CANDIDATE_PROPULSION_CALL + WING_STATIONS_BLOCK),
    TRACE_PATH: (TRACE_HEADER_ENCODING[1],),
}
CARB_R3 = "16d8065ae5ce49d1d79d8d6f14ea3f7e613983587b5b00eeb0f357e536505505"
FROZEN_FIXTURE = "61b27a375e3d29808b2f84a0e69dfaa4057a6b0c58b3e1abe8a1c62bd31dc9bd"
CAPTURE_SOURCE = "ea3918c0661db3a497d1149c057875890f7b44af1d462f8d5172800ecd33c85b"
RECONSTRUCTOR_SOURCE = "48b46620a7ed91cfc8b3f4c3dd98f24d16eca8917b81141270e41be769fc9d50"
SOURCE_PINS = "c186c5432377e62ea3045281c20fc4c8aaacab3063fd3bbda75ef96f18410f55"
REFERENCE_PROJECT = "5f54ed734e87ede917879857c6cbc4a86787d0a1484e448b2c1714b3b1e6d11e"
CURRENT_LINUX_SHA512 = "428dca05774fb1b163d13a362bb00d0eb82a447634bf717d24fca9944d9f10e75a8bca30222b648ec87da7125339895d8c6985de0a8767b4df5a44d00de35dc9"
CURRENT_WINDOWS_CONSOLE_SHA512 = "dd05e00ff13faac6b863aa1e4c51599cfaa973c9b8d2e31158d717b499a4ee0b08d46661c0c91215dcce77ce1edfb33595b8af476b2862a47465ec27545962ea"
CURRENT_WINDOWS_SHA512 = "e83c615fb181c6e1c83f204801e8c73a9340ea500d0da3d7e598f6c4213051de5df8073041c27790838b9e4eff4770c483d7dbb75545da7ad4382c53e23f6a55"
CURRENT_VERSION = "4.8.beta2.official.cafc17a19"
CURRENT_CAPTURE_ENGINE = "4.8-beta2 (official)"


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_sha(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def pin_paths() -> dict[str, str]:
    pins = json.loads((CONSTRUCTION / "loaded-source-pins.json").read_text(encoding="utf-8"))
    prefix = "C:\\DEVELOPMENT\\OpenRCsimulator\\"
    paths = {}
    for name, digest in list(pins["scripts"].items()) + list(pins["data"].items()):
        rel = name[len(prefix):].replace("\\", "/") if name.startswith(prefix) else name
        if rel.startswith("app/"):
            paths[rel.removeprefix("app/")] = digest
    require(len(paths) == 400, "candidate source list differs")
    return paths


def candidate_manifest(project: Path) -> dict[str, str]:
    # Candidate source paths evolve independently of the frozen historical tree.
    paths = {str(path.relative_to(project)).replace("\\", "/") for path in project.rglob("*.gd")
             if ".godot" not in path.relative_to(project).parts}
    require(paths and (project / "data").is_dir(), "candidate sources or data are missing")
    paths.update(str(path.relative_to(project)).replace("\\", "/") for path in (project / "data").rglob("*") if path.is_file())
    paths.update({"data/fuels/openrc-fuel-registry.json", "project.godot",
                  "tests/fixtures/fixed_brake_legacy_outputs.json", "tests/test_fixed_gear_brake_input.gd"})
    manifest = {path: file_sha(project / path) for path in sorted(paths)}
    manifest["capture_script"] = file_sha(CAPTURE)
    manifest["gate_script"] = file_sha(Path(__file__))
    manifest["historical_engine_getter"] = file_sha(ROOT / "tools/godot/get_historical_godot.py")
    manifest["checked_runner"] = file_sha(ROOT / "tools/godot/run_checked.py")
    manifest["reconstructor"] = file_sha(CONSTRUCTION / "reconstruct_legacy_reference.py")
    manifest["historical_pins"] = file_sha(CONSTRUCTION / "loaded-source-pins.json")
    return manifest


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def check_input_bytes(fuel: bytes, avanti: bytes, extra: bytes, stik: bytes) -> None:
    require(sha(fuel) in {FUEL_LF, FUEL_CRLF}, "candidate fuel registry is not a pinned identity")
    avanti_sha = sha(avanti)
    require(avanti_sha in {AVANTI_OLD, AVANTI_R4_PRIOR, AVANTI_PRIOR, AVANTI_CURRENT}, "candidate Avanti is not a pinned identity")
    if avanti_sha == AVANTI_CURRENT:
        for current_block, prior_block in AVANTI_FWU_EDITS:
            avanti = replace_once(avanti, current_block, prior_block, "candidate Avanti FWU block")
        require(sha(avanti) == AVANTI_PRIOR, "candidate Avanti evolution differs from the pinned prior data")
        avanti_sha = AVANTI_PRIOR
    if avanti_sha == AVANTI_PRIOR:
        previous_avanti = replace_once(avanti, AVANTI_CMQ_CURRENT, AVANTI_CMQ_PRIOR, "candidate Avanti Cmq")
        require(sha(previous_avanti) == AVANTI_R4_PRIOR, "candidate Avanti evolution differs from the pinned prior data")
    require(sha(extra) == EXTRA_CURRENT, "candidate Extra is not the pinned identity")
    previous = extra
    for current_block, prior_block in EXTRA_FWU_EDITS:
        previous = replace_once(previous, current_block, prior_block, "candidate Extra FWU block")
    require(sha(previous) == EXTRA_FWU_PRIOR, "candidate Extra evolution differs from the pinned prior data")
    for block in EXTRA_ADDITIONS:
        previous = replace_once(previous, block, b"", "candidate Extra addition")
    require(sha(previous) == EXTRA_PRIOR, "candidate Extra evolution differs from the pinned prior data")
    require(sha(stik) == STIK_CURRENT, "candidate Stik is not the pinned identity")
    previous = stik
    for current_block, prior_block in STIK_FWU_EDITS:
        previous = replace_once(previous, current_block, prior_block, "candidate Stik FWU block")
    require(sha(previous) == STIK_PRIOR, "candidate Stik evolution differs from the pinned prior data")


def check_p51_bytes(p51: bytes) -> None:
    require(sha(p51) == P51_CURRENT, "candidate P-51 is not the pinned identity")
    previous = p51
    for current_block, prior_block in P51_FWU_EDITS:
        previous = replace_once(previous, current_block, prior_block, "candidate P-51 FWU block")
    require(sha(previous) == P51_PRIOR, "candidate P-51 evolution differs from the pinned prior data")


def check_candidate_glow_law(data: bytes) -> None:
    declarations = re.findall(rb"(?m)^[ \t]*const[ \t]+LAW[ \t]*(?::[^=\r\n]*)?=[^\r\n]*", data)
    require(declarations == [REFERENCE_LAW_DECLARATIONS[GLOW_FLIGHT_PATH][1]],
            "candidate glow LAW declaration differs from the supported v7 identity")


def check_candidate_physics_identity(project: Path) -> None:
    """Require the expected law declarations and implementation markers."""
    declarations = {AERO_PATH: (b"LOADS_LAW", AERO_CURRENT),
                    PROPULSION_PATH: (b"COEFFICIENT_LAW", COEFFICIENT_DECLARATION)}
    for path, markers in CANDIDATE_IDENTITY_MARKERS.items():
        data = (project / path).read_bytes().replace(b"\r\n", b"\n")
        if path in declarations:
            name, expected = declarations[path]
            found = re.findall(rb"(?m)^[ \t]*const[ \t]+" + name + rb"[ \t]*(?::[^=\r\n]*)?=[^\r\n]*", data)
            require(found == [expected], "candidate physics identity or law differs: " + path)
        for marker in markers:
            require(data.count(marker) == 1, "candidate physics identity or law differs: " + path)


def replace_once(data: bytes, before: bytes, after: bytes, path: str) -> bytes:
    require(data.count(before) == 1, "reference overlay anchor missing or duplicated: " + path)
    return data.replace(before, after, 1)


def reference_law_overlay(project: Path) -> dict[str, bytes]:
    """Derive the only allowed edits from independently pinned original bytes."""
    pins = pin_paths()
    require(set(REFERENCE_LAW_DECLARATIONS).issubset(pins), "reference glow-law source pins missing")
    overlay = {}
    for path, (before, after) in REFERENCE_LAW_DECLARATIONS.items():
        original = (project / path).read_bytes()
        lf = original.replace(b"\r\n", b"\n")
        require(pins[path] in {sha(original), sha(lf), sha(lf.replace(b"\n", b"\r\n"))},
                "reference input changed before glow-law overlay: " + path)
        patched = replace_once(original, before, after, path)
        if path == TRACE_PATH:
            newline = b"\r\n" if b"\r\n" in original else b"\n"
            old_encoding, new_encoding = TRACE_HEADER_ENCODING
            patched = replace_once(patched, old_encoding.replace(b"\n", newline), new_encoding.replace(b"\n", newline), path)
        if path == GLOW_FLIGHT_PATH:
            require(sha(lf) == GLOW_FLIGHT_OLD_LF and sha(patched.replace(b"\r\n", b"\n")) == GLOW_FLIGHT_LAW_OVERLAY_LF,
                    "reference glow flight overlay identity differs")
        else:
            require(sha(original) == TRACE_OLD and sha(patched) == TRACE_LAW_OVERLAY,
                    "reference trace overlay identity differs")
        overlay[path] = patched
    return overlay


def reference_identity_overlay(project: Path) -> dict[str, bytes]:
    """Apply pinned, exact-once identity edits to the independent pre-brake source."""
    pins = pin_paths()
    require(set(REFERENCE_IDENTITY_EDITS).issubset(pins), "reference identity source pins missing")
    overlay = {}
    for path, edits in REFERENCE_IDENTITY_EDITS.items():
        original = (project / path).read_bytes()
        lf = original.replace(b"\r\n", b"\n")
        expected_old, expected_new = REFERENCE_IDENTITY_HASHES[path]
        require(pins[path] in {sha(original), sha(lf), sha(lf.replace(b"\n", b"\r\n"))}
                and sha(lf) == expected_old, "reference identity input changed: " + path)
        newline = b"\r\n" if b"\r\n" in original else b"\n"
        patched = original
        for before, after in edits:
            patched = replace_once(patched, before.replace(b"\n", newline), after.replace(b"\n", newline), path)
        require(sha(patched.replace(b"\r\n", b"\n")) == expected_new,
                "reference identity overlay differs: " + path)
        overlay[path] = patched
    return overlay


def reference_contract_overlay(project: Path) -> bytes:
    """Admit the exact new conventional-wing fields without changing their equations."""
    original = (project / CONTRACT_PATH).read_bytes()
    lf = original.replace(b"\r\n", b"\n")
    require(sha(lf) == CONTRACT_OLD_LF, "reference aircraft contract input changed")
    newline = b"\r\n" if b"\r\n" in original else b"\n"
    patched = replace_once(original, CONTRACT_BEFORE.replace(b"\n", newline),
                           CONTRACT_AFTER.replace(b"\n", newline), CONTRACT_PATH)
    for before, after in CONTRACT_FWU22_23_EDITS:
        patched = replace_once(patched, before.replace(b"\n", newline), after.replace(b"\n", newline), CONTRACT_PATH)
    require(sha(patched.replace(b"\r\n", b"\n")) == CONTRACT_OVERLAY_LF,
            "reference aircraft contract overlay differs")
    return patched


def reference_modules_overlay(project: Path) -> bytes:
    """Register the hub H-force field and the two FWU-22/23 conditional laws without changing an equation."""
    original = (project / MODULES_PATH).read_bytes()
    lf = original.replace(b"\r\n", b"\n")
    require(sha(lf) == MODULES_OLD_LF, "reference module registry input changed")
    newline = b"\r\n" if b"\r\n" in original else b"\n"
    patched = original
    for before, after in MODULES_FWU22_23_EDITS:
        patched = replace_once(patched, before.replace(b"\n", newline), after.replace(b"\n", newline), MODULES_PATH)
    require(sha(patched.replace(b"\r\n", b"\n")) == MODULES_OVERLAY_LF, "reference module registry overlay differs")
    return patched


def check_reference_inputs(project: Path, fuel: bytes, avanti: bytes,
                           law_overlay: dict[str, bytes] | None = None,
                           identity_overlay: dict[str, bytes] | None = None,
                           data_overlay: dict[str, bytes] | None = None,
                           contract_overlay: bytes | None = None) -> None:
    require((project / "data/fuels/openrc-fuel-registry.json").read_bytes() == fuel, "reference fuel changed")
    require((project / "data/aircraft/sebart_avanti_s_a200.json").read_bytes() == avanti, "reference Avanti changed")
    require(sha((project / "project.godot").read_bytes().replace(b"\r\n", b"\n")) == REFERENCE_PROJECT,
            "reference project settings changed")
    contract = (project / CONTRACT_PATH).read_bytes()
    expected_contract = CONTRACT_OLD_LF if contract_overlay is None else CONTRACT_OVERLAY_LF
    require(sha(contract.replace(b"\r\n", b"\n")) == expected_contract,
            "reference aircraft contract identity differs")
    if contract_overlay is not None:
        require(contract == contract_overlay and sha(contract_overlay.replace(b"\r\n", b"\n")) == CONTRACT_OVERLAY_LF,
                "reference aircraft contract overlay changed")
    pins = pin_paths()
    if law_overlay is not None:
        require(set(law_overlay) == set(REFERENCE_LAW_DECLARATIONS) and set(law_overlay).issubset(pins),
                "reference glow-law overlay set differs")
        require(sha(law_overlay[GLOW_FLIGHT_PATH].replace(b"\r\n", b"\n")) == GLOW_FLIGHT_LAW_OVERLAY_LF
                and sha(law_overlay[TRACE_PATH]) == TRACE_LAW_OVERLAY,
                "reference glow-law overlay identity differs")
    if identity_overlay is not None:
        require(set(identity_overlay) == set(REFERENCE_IDENTITY_EDITS) and set(identity_overlay).issubset(pins),
                "reference identity overlay set differs")
        for path, data in identity_overlay.items():
            require(sha(data.replace(b"\r\n", b"\n")) == REFERENCE_IDENTITY_HASHES[path][1],
                    "reference identity overlay identity differs: " + path)
        require(sha(identity_overlay[SESSION_PATH]) == SESSION_IDENTITY_OVERLAY,
                "reference session overlay identity differs")
    if data_overlay is not None:
        require(set(data_overlay) == {EXTRA_PATH, STIK_PATH, P51_PATH} and set(data_overlay).issubset(pins),
                "reference aircraft overlay set differs")
        require(sha(data_overlay[EXTRA_PATH]) == EXTRA_CURRENT and sha(data_overlay[STIK_PATH]) == STIK_CURRENT
                and sha(data_overlay[P51_PATH]) == P51_CURRENT,
                "reference aircraft overlay identity differs")
    for path, digest in pins.items():
        data = (project / path).read_bytes()
        if law_overlay is not None and path in law_overlay:
            require(data == law_overlay[path], "reference glow-law overlay changed: " + path)
            continue
        if identity_overlay is not None and path in identity_overlay:
            require(data == identity_overlay[path], "reference identity overlay changed: " + path)
            continue
        if data_overlay is not None and path in data_overlay:
            require(data == data_overlay[path], "reference aircraft overlay changed: " + path)
            continue
        if path == "data/aircraft/sebart_avanti_s_a200.json":
            continue
        if path == "physics/glow/carburetor.gd":
            require(sha(data) == CARB_R3, "reference R3 carburetor changed")
            continue
        lf = data.replace(b"\r\n", b"\n")
        require(digest in {sha(data), sha(lf), sha(lf.replace(b"\n", b"\r\n"))}, "reference input changed: " + path)


def load_capture(path: Path, fixture: dict, reference: bool, engine: str,
                 reference_trace_sha: str = TRACE_OLD, reference_session_sha: str = SESSION_OLD) -> dict:
    capture = json.loads(path.read_text(encoding="utf-8"))
    require(capture.get("format") == "openrc-fixed-brake-legacy-capture v1", "invalid capture format")
    require(capture.get("engine") == engine and capture.get("physics_hz") == fixture["physics_hz"], "engine or physics rate differs")
    os_name = capture.get("os")
    require(os_name in fixture["os_captures"], "no frozen reference for this OS")
    require(set(capture.get("outputs", {})) == IDS, "capture aircraft set differs")
    for aircraft, row in capture["outputs"].items():
        require(all(isinstance(row.get(key), str) and re.fullmatch(r"[0-9a-f]{64}", row[key]) for key in FIELDS),
                "missing digest for " + aircraft)
        require(isinstance(row.get("checkpoint_value"), dict) and isinstance(row.get("metadata_value"), dict)
                and isinstance(row.get("csv_value"), str) and bool(row["csv_value"]), "missing full values for " + aircraft)
    if reference:
        require(capture.get("session_sha256") == reference_session_sha and capture.get("trace_sha256") == reference_trace_sha,
                "historical owner identity differs")
    return capture


def check_goldens(capture: dict, fixture: dict) -> None:
    os_name = capture["os"]
    require(set(fixture["outputs"]) == IDS, "fixture aircraft set differs")
    for aircraft in sorted(IDS):
        expected = dict(fixture["outputs"][aircraft])
        expected.update(fixture.get("outputs_by_os", {}).get(os_name, {}).get(aircraft, {}))
        for key in FIELDS:
            require(capture["outputs"][aircraft][key] == expected.get(key), "historical golden mismatch: " + aircraft + " " + key)


def check_comparison(reference: dict, candidate: dict) -> None:
    require(reference["os"] == candidate["os"] and reference["engine"] == candidate["engine"]
            and reference["physics_hz"] == candidate["physics_hz"], "capture host or engine differs")
    for aircraft in sorted(IDS):
        for key in FIELDS:
            require(reference["outputs"][aircraft][key] == candidate["outputs"][aircraft][key],
                    "candidate differs: " + aircraft + " " + key)
        for key in ("checkpoint_value", "metadata_value", "csv_value"):
            # Python equality conflates true/1, 1/1.0 and positive/negative zero.
            # Supplement the raw Godot digests with type-sensitive full values.
            expected = json.dumps(reference["outputs"][aircraft][key], sort_keys=True, allow_nan=False)
            actual = json.dumps(candidate["outputs"][aircraft][key], sort_keys=True, allow_nan=False)
            require(expected == actual,
                    "candidate full value differs: " + aircraft + " " + key)


def checked(godot: Path, project: Path, out: Path, label: str, args: list[str], timeout: int = 180,
            extra_env: dict[str, str] | None = None, required_text: tuple[str, ...] = ()) -> None:
    env = os.environ.copy()
    env.update(extra_env or {})
    command = [sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--label", label,
               "--timeout", str(timeout), "--out-dir", str(out)]
    for marker in required_text:
        command += ["--require-text", marker]
    command += ["--", str(godot), "--headless", "--path", str(project), "--audio-driver", "Dummy", *args]
    subprocess.run(command, check=True, env=env)


def check_engine(godot: Path, historical: bool) -> dict[str, str]:
    def digest512(path: Path) -> str:
        with path.open("rb") as stream:
            return hashlib.file_digest(stream, "sha512").hexdigest()
    label = "historical" if historical else "current"
    version = HISTORICAL_VERSION if historical else CURRENT_VERSION
    if platform.system() == "Linux":
        expected = ENGINE_LINUX_SHA512 if historical else CURRENT_LINUX_SHA512
        require(digest512(godot) == expected, label + " Linux engine bytes differ from the pinned editor")
        identity = {"path": str(godot), "sha512": expected, "version": version}
    elif platform.system() == "Windows":
        expected = ENGINE_WINDOWS_CONSOLE_SHA512 if historical else CURRENT_WINDOWS_CONSOLE_SHA512
        gui_expected = ENGINE_WINDOWS_SHA512 if historical else CURRENT_WINDOWS_SHA512
        gui = godot.with_name("Godot_v4.8-beta1_win64.exe" if historical else "Godot_v4.8-beta2_win64.exe")
        require(digest512(godot) == expected and digest512(gui) == gui_expected,
                label + " Windows engine bytes differ from the pinned editor")
        identity = {"path": str(godot), "sha512": expected, "version": version,
                    "gui_path": str(gui), "gui_sha512": gui_expected}
    else:
        raise ValueError("no pinned fixed-brake engine for this OS")
    require(subprocess.check_output([str(godot), "--version"], text=True).strip() == version,
            label + " engine build differs")
    return identity


def run(repo: Path, project: Path, godot: Path, historical_godot: Path, out: Path, scratch: Path) -> None:
    require(project.is_dir() and godot.is_file() and (project / ".godot/imported").is_dir(), "candidate project must be imported")
    require(historical_godot.is_file(), "historical beta1 engine is missing: " + str(historical_godot))
    current_engine = check_engine(godot, False)
    historical_engine = check_engine(historical_godot, True)
    fixture_path = project / "tests/fixtures/fixed_brake_legacy_outputs.json"
    for path, expected in ((fixture_path, FROZEN_FIXTURE), (CAPTURE, CAPTURE_SOURCE),
                           (CONSTRUCTION / "reconstruct_legacy_reference.py", RECONSTRUCTOR_SOURCE),
                           (CONSTRUCTION / "loaded-source-pins.json", SOURCE_PINS)):
        require(sha(path.read_bytes().replace(b"\r\n", b"\n")) == expected, "frozen gate source differs: " + str(path))
    fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
    fuel_path = Path("data/fuels/openrc-fuel-registry.json")
    avanti_path = Path("data/aircraft/sebart_avanti_s_a200.json")
    extra_path = Path(EXTRA_PATH)
    stik_path = Path(STIK_PATH)
    candidate_fuel = (project / fuel_path).read_bytes()
    candidate_avanti = (project / avanti_path).read_bytes()
    candidate_extra = (project / extra_path).read_bytes()
    candidate_stik = (project / stik_path).read_bytes()
    candidate_p51 = (project / P51_PATH).read_bytes()
    check_input_bytes(candidate_fuel, candidate_avanti, candidate_extra, candidate_stik)
    check_p51_bytes(candidate_p51)
    candidate_sources = candidate_manifest(project)
    for path, data in ((fuel_path, candidate_fuel), (avanti_path, candidate_avanti),
                       (extra_path, candidate_extra), (stik_path, candidate_stik), (Path(P51_PATH), candidate_p51)):
        require(candidate_sources[path.as_posix()] == sha(data), "candidate data changed during inventory: " + str(path))
    candidate_glow_flight = (project / GLOW_FLIGHT_PATH).read_bytes()
    require(sha(candidate_glow_flight) == candidate_sources[GLOW_FLIGHT_PATH],
            "candidate glow source changed during inventory")
    check_candidate_glow_law(candidate_glow_flight)
    check_candidate_physics_identity(project)
    out.mkdir(parents=True, exist_ok=True)
    scratch.mkdir(parents=True, exist_ok=True)
    require(out.resolve() != scratch.resolve() and out.resolve() not in scratch.resolve().parents
            and scratch.resolve() not in out.resolve().parents, "checked receipts and scratch must be disjoint")
    run_dir = Path(tempfile.mkdtemp(prefix="fixed-brake-", dir=scratch))
    isolated_data, isolated_config, isolated_cache = (run_dir / name for name in ("user-data", "user-config", "user-cache"))
    for directory in (isolated_data, isolated_config, isolated_cache):
        directory.mkdir()
    run_env = {"XDG_DATA_HOME": str(isolated_data), "XDG_CONFIG_HOME": str(isolated_config),
               "XDG_CACHE_HOME": str(isolated_cache), "APPDATA": str(isolated_config),
               "LOCALAPPDATA": str(isolated_data)}
    ref = run_dir / "reference"
    subprocess.run([sys.executable, str(CONSTRUCTION / "reconstruct_legacy_reference.py"), str(repo), str(ref),
                    "--nitro-06-r3", "--focused-checkout"], check=True, timeout=1200)
    identity = json.loads((ref / "app/reference.json").read_text(encoding="utf-8"))
    require(identity.get("pinned_inputs_verified") == 400 and identity.get("base_commit") == "fa9f387f6"
            and identity.get("nitro_06_r3") == "20662f264" and identity.get("carburetor_sha256") == CARB_R3,
            "reconstructed source identity differs")
    (run_dir / "input-identities.json").write_text(json.dumps({"candidate": candidate_sources,
                                                                "historical": identity,
                                                                "engines": {"historical": historical_engine,
                                                                            "current": current_engine}}, indent=2, sort_keys=True) + "\n",
                                                    encoding="utf-8")
    historical_avanti = (ref / "app" / avanti_path).read_bytes()
    require(sha(historical_avanti) == AVANTI_OLD, "historical Avanti identity differs")
    reconstructed_fuel = (ref / "app" / fuel_path).read_bytes().replace(b"\r\n", b"\n")
    require(sha(reconstructed_fuel) == FUEL_LF, "historical fuel content differs")
    (ref / "app" / fuel_path).write_bytes(reconstructed_fuel.replace(b"\n", b"\r\n"))
    require(sha((ref / "app" / fuel_path).read_bytes()) == FUEL_CRLF, "historical fuel identity differs")
    require((repo / "assets").is_dir(), "reference asset source is missing")
    os.symlink(repo / "assets", ref / "assets", target_is_directory=True)
    # The old custom font is read before a fresh project's first import. Disable
    # that setting only to bootstrap resources, restore the exact original bytes,
    # then require a second error-free checked import with the real settings.
    project_file = ref / "app/project.godot"
    project_bytes = project_file.read_bytes()
    theme_line = b'theme/custom_font="res://assets/fonts/interface_font.tres"'
    require(project_bytes.count(theme_line) == 1, "historical font setting differs")
    try:
        project_file.write_bytes(project_bytes.replace(theme_line, b";" + theme_line))
        checked(historical_godot, ref / "app", out, "fixed-brake-reference-bootstrap", ["--import"], timeout=1200, extra_env=run_env)
    finally:
        project_file.write_bytes(project_bytes)
    require(project_file.read_bytes() == project_bytes, "historical project settings were not restored")
    checked(historical_godot, ref / "app", out, "fixed-brake-reference-import", ["--import"], timeout=1200, extra_env=run_env)
    historical_fuel = reconstructed_fuel.replace(b"\n", b"\r\n")
    check_reference_inputs(ref / "app", historical_fuel, historical_avanti)
    gold_path = run_dir / "historical-goldens.json"
    checked(historical_godot, ref / "app", out, "fixed-brake-historical-goldens", ["--script", str(CAPTURE), "--", "--out=" + str(gold_path)], extra_env=run_env)
    golden = load_capture(gold_path, fixture, True, fixture["engine"])
    check_goldens(golden, fixture)
    check_reference_inputs(ref / "app", historical_fuel, historical_avanti)
    # Keep the historical capture intact; import the same verified source with
    # the current engine before constructing the current-engine oracle.
    checked(godot, ref / "app", out, "fixed-brake-current-reference-import", ["--import"], timeout=1200, extra_env=run_env)
    check_reference_inputs(ref / "app", historical_fuel, historical_avanti)
    # Only after the historical goldens and original reference checks pass,
    # derive exact input/identity substitutions from the pinned old files. The
    # historical equations remain unchanged; only captured states are compared.
    law_overlay = reference_law_overlay(ref / "app")
    identity_overlay = reference_identity_overlay(ref / "app")
    contract_overlay = reference_contract_overlay(ref / "app")
    modules_overlay = reference_modules_overlay(ref / "app")
    data_overlay = {EXTRA_PATH: candidate_extra, STIK_PATH: candidate_stik, P51_PATH: candidate_p51}
    overlays = {**law_overlay, **identity_overlay, **data_overlay,
                CONTRACT_PATH: contract_overlay, MODULES_PATH: modules_overlay,
                fuel_path.as_posix(): candidate_fuel, avanti_path.as_posix(): candidate_avanti}
    overlay_identities = {
        path: {"original_sha256": file_sha(ref / "app" / path), "patched_sha256": sha(patched)}
        for path, patched in overlays.items()
    }
    for path, patched in overlays.items():
        (ref / "app" / path).write_bytes(patched)
    check_reference_inputs(ref / "app", candidate_fuel, candidate_avanti, law_overlay, identity_overlay, data_overlay, contract_overlay)
    require((ref / "app" / MODULES_PATH).read_bytes() == modules_overlay, "reference module registry overlay changed")
    (run_dir / "reference-overlays.json").write_text(json.dumps({
        "reference": overlay_identities,
        "scope": "pinned inputs, contract/decoder and identity declarations only; historical numerical equations retained",
    }, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    matched_path, candidate_path = run_dir / "matched-reference.json", run_dir / "candidate.json"
    checked(godot, ref / "app", out, "fixed-brake-matched-reference", ["--script", str(CAPTURE), "--", "--out=" + str(matched_path)], extra_env=run_env)
    checked(godot, project, out, "fixed-brake-candidate-capture", ["--script", str(CAPTURE), "--", "--out=" + str(candidate_path)], extra_env=run_env)
    matched = load_capture(matched_path, fixture, True, CURRENT_CAPTURE_ENGINE, TRACE_LAW_OVERLAY, SESSION_IDENTITY_OVERLAY)
    candidate = load_capture(candidate_path, fixture, False, CURRENT_CAPTURE_ENGINE)
    check_reference_inputs(ref / "app", candidate_fuel, candidate_avanti, law_overlay, identity_overlay, data_overlay, contract_overlay)
    require((ref / "app" / MODULES_PATH).read_bytes() == modules_overlay, "reference module registry overlay changed")
    check_comparison(matched, candidate)
    checked(godot, project, out, "fixed-brake-input", ["--script", "res://tests/test_fixed_gear_brake_input.gd"],
            timeout=180, extra_env={**run_env, "OPENRC_FIXED_BRAKE_REFERENCE": str(matched_path)},
            required_text=("Fixed brake candidate:", "0 failed"))
    check_reference_inputs(ref / "app", candidate_fuel, candidate_avanti, law_overlay, identity_overlay, data_overlay, contract_overlay)
    require((ref / "app" / MODULES_PATH).read_bytes() == modules_overlay, "reference module registry overlay changed")
    require(candidate_manifest(project) == candidate_sources, "candidate inputs changed during the comparison")
    require(check_engine(historical_godot, True) == historical_engine and check_engine(godot, False) == current_engine,
            "engine identity changed during the comparison")
    print("Fixed-brake: all 16 beta1 original goldens and beta2 same-host candidate values and digests match; evidence:", run_dir)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--historical-godot", type=Path, help="verified beta1 editor; otherwise obtain it in the repository .tools cache")
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--scratch-dir", type=Path, default=ROOT / "tmp/fixed-brake-evidence")
    parser.add_argument("--repo", type=Path, default=ROOT)
    parser.add_argument("--project", type=Path, default=ROOT / "app")
    args = parser.parse_args()
    try:
        repo = args.repo.resolve()
        historical_godot = (args.historical_godot or ensure_historical_godot(repo)).resolve()
        run(repo, args.project.resolve(), args.godot.resolve(), historical_godot, args.out_dir.resolve(), args.scratch_dir.resolve())
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        print("Fixed-brake gate failed:", error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
