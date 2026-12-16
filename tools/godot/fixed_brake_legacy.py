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
AVANTI_CURRENT = "cde5e976b666afa1988c0469a50b90519930d6376bc6adbdf0eee61cee345fc3"
EXTRA_PRIOR = "0485b9f5713d0f4c7608c027a1ab3dbe2b0d8999820ec0c8548aa452c2f3ecfc"
EXTRA_CURRENT = "0f1824940a58aa121bf001ccbf74234c0473a59a607561b0b91ad2b6fc912edf"
STIK_CURRENT = "5635e7f7b2a44bdfc7db5ad2646c74654af42944133bc39a91a0908bac887b66"
P51_PRIOR = "45a9b854007e4ceed22f4c8ad8bcff166904ef3bb5c23c87f308174e6b31489c"
P51_CURRENT = "942866606b0965806bf8e7ccb04ab407ffa7f370df046363d65319651906044d"
SESSION_OLD = "2bc02a0f52601a60193c4724c597f47d57b11f5fb0a7a851095fd08c5f29a864"
SESSION_IDENTITY_OVERLAY = "76ad2006378d7796054a7b24e628ece954a09984ee3b2fc6f5532460a99896f0"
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
CONTRACT_OVERLAY_LF = "6bbb824dd0f9c840f310065ec52893018378f270d56bebc745c012a9171d0eea"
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
# The FWU jet landing (FWU-39 fin roll arms in Clb/Clp/Clr; FWU-30/37/25 body keys; FWU-31 ground effect) changes
# only these two regions of the AV-17-R4 bytes (AVANTI_PRIOR): (current block, prior block) pairs, both checked.
AVANTI_FWU_EDITS = (
    ((
        b'      "Clb": {\r\n'
        b'        "value": -0.140897,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: wing sweep at CL_ref + dihedral + wing-body + fin, the fin arm from the ARP (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.607291,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: strip theory with taper + stab + fin about CG, minus CYp*(z_ARP-z_CG)/b for the ARP moment contract (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.124915,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: CL_ref/4 + fin about CG, minus CYr*(z_ARP-z_CG)/b for the ARP moment contract (FWU-39)"\r\n'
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
        b'        "value": -0.0603805387951062,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/avanti-s/av06/derive_physics.py: FWU-30: exact residual of the oracle Clb minus the loader\'s fin term -a_v S_v/S (z_fin - z_ARP)/b: wing sweep at CL_ref -0.0371, dihedral -0.0216 and DATCOM wing-body -0.0016, all estimates; not flight identified"\r\n'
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
# The two FWU P-51 landings (FWU-39 roll/yaw/pitch arms from the ARP in Clb/Clp/Clr/Cmq/Cnb/Cnp/Cnr; FWU-30/37/25
# body keys after a re-fitted body_cn_beta) change only these four regions of the pinned P-51 (P51_PRIOR, the
# historical reference bytes): (current block, prior block) pairs, both checked. The old evaluator implements
# body_cn_beta, wing_body_cl_beta, body_cy_beta and the crossflow at the ARP; it ignores body_crossflow_position.
P51_FWU_EDITS = (
    ((
        b'      "Clb": {\r\n'
        b'        "value": -0.089621,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: 5 deg dihedral (strip theory) + wing at CL_ref + low-wing interference + fin (roll arm from the ARP, FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clp": {\r\n'
        b'        "value": -0.561203,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: strip theory with taper + stab + fin about the CG, transferred to the ARP (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Clr": {\r\n'
        b'        "value": 0.134975,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: CL_ref/4 + fin about the CG, transferred to the ARP (FWU-39)"\r\n'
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
        b'        "value": 0.056600757748591204,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: vertical-fin contribution plus the flight-calibrated body term aero.surfaces.body_cn_beta (P51-25); the shared rule requires Cnb = fin + body"\r\n'
        b'      },\r\n'
        b'      "Cnp": {\r\n'
        b'        "value": -0.023625,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: -CL_ref/8 + fin about the CG, transferred to the ARP (FWU-39)"\r\n'
        b'      },\r\n'
        b'      "Cnr": {\r\n'
        b'        "value": -0.15851,\r\n'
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
        b'        "value": -0.082886,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: CALIBRATED (P51-25): destabilizing body yaw about the ARP so the oracle steady sideslip, balanced about the CG, needs 0.55 deg rudder per deg sideslip, the production P-51D value at 200 mph (NACA RM L6J25 Table I, ntrs.nasa.gov/citations/20050019329; approximate slopes over +-1 deg, climb power); DATCOM fuselage alone -0.0232. Lumps fuselage, spinner, canopy and propeller in yaw; geometric scaling does not establish it for the RC model"\r\n'
        b'      },\r\n'
        b'      "wing_body_cl_beta": {\r\n'
        b'        "value": -0.052727741781387706,\r\n'
        b'        "unit": "1/rad",\r\n'
        b'        "kind": "derived",\r\n'
        b'        "source": "research/p51/p51-05/derive_physics.py: FWU-30: exact residual of the oracle Clb minus the loader\'s fin term -a_v S_v/S (z_fin - z_ARP)/b. Carries the strip-theory dihedral -0.0765, the DATCOM low-wing interference +0.0358 and the wing at CL_ref -0.0120, all estimates; the oracle Clb takes the fin\'s roll arm from the ARP (FWU-39), so the residual is the wing-body part alone; not flight identified"\r\n'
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
CONTRACT_BEFORE = (b'        "horizontal",\n        "vertical"\n      ]\n    },\n'
                   b'    {\n      "path": "/aero/surfaces/horizontal",')
CONTRACT_AFTER = (b'        "horizontal",\n        "vertical",\n'
                  b'        "wing_separated_force_offset",\n        "body_crossflow_position"\n      ]\n    },\n'
                  b'    {\n      "path": "/aero/surfaces/horizontal",')
# Trace identity lines the candidate session writes and the historical one does not (b3e343110, 826e6a16a). The old
# owner has no split-camber elevator and no hub H-force: its decoder produces neither elevator_camber_gain nor
# hover_h_force and its contract admits neither authored key. For it these exact candidate expressions therefore
# evaluate to the historical laws, "effective-angle-v1" (or "none" without a stabilizer) and "none".
TRACE_AERO_MODEL = (b'\t\taero_model = "global-derivatives-v1" if model.get("envelope", {}).is_empty() else Aero.LOADS_LAW'
                    b' + " with bounded attached oracle",\n')
ELEVATOR_MODEL_DECLARATION = (
    b'\t\televator_model = "none" if not model.get("surfaces", {}).has("horizontal") else (\n'
    b'\t\t\t"split-camber-v1" if model.surfaces.horizontal.has("elevator_camber_gain") else "effective-angle-v1"),\n')
TRACE_PROPULSION_MODEL = b'\t\tpropulsion_model = propulsion_model,\n'
PROPELLER_H_FORCE_DECLARATION = b'\t\tpropeller_h_force = "hub-h-force-v1" if prop.has("hover_h_force") else "none",\n'
# Each path takes exact-once (before, after) edits, applied in order.
REFERENCE_IDENTITY_EDITS = {
    AERO_PATH: ((AERO_OLD, AERO_CURRENT),),
    PROPULSION_PATH: ((b'const CP_FLOOR := 0.0', b'const CP_FLOOR := 0.0\n' + COEFFICIENT_DECLARATION),),
    SESSION_PATH: ((SESSION_OLD_CONFIG, SESSION_CURRENT_CONFIG),
                   (TRACE_AERO_MODEL, TRACE_AERO_MODEL + ELEVATOR_MODEL_DECLARATION),
                   (TRACE_PROPULSION_MODEL, TRACE_PROPULSION_MODEL + PROPELLER_H_FORCE_DECLARATION)),
    AIRCRAFT_DATA_PATH: ((b'\t\t\tout.wing_cm_ac = float(cm_ac)\n' + BODY_DECODER_SPAN + DECODER_TAIL,
                          b'\t\t\tout.wing_cm_ac = float(cm_ac)\n' + EXTRA_DECODER + BODY_DECODER_SPAN
                          + CROSSFLOW_DECODER + DECODER_TAIL),),
}
# LF-normalized hashes still bind every byte apart from checkout line endings.
REFERENCE_IDENTITY_HASHES = {
    AERO_PATH: ("069b76f54efdc6266c9991c31f0f925339396a023aceff14e990cf1e74c68d32",
                "00c6e9e8f48ffadb46240fb376d53342252d6c2cc2912ced7d047dcd8b4e8e8a"),
    PROPULSION_PATH: ("e515fb3eaa513cb2508cad7c9a8ed8cf164f9196c69ba11ec52795cb8cc9dcf8",
                      "fec3f41604cd5e012d6df12662efa5db05549fbd5f345ba8f7fcc55542b1992d"),
    SESSION_PATH: ("32b4ce2a20bee139d59260ef0f93da0904a9fc72e4537f018a9de8dad74d5654",
                   "b59e6473dd07dda778fa8eb52cfdd22f3f2fa5229540200c1bd9cabb7bef5bda"),
    AIRCRAFT_DATA_PATH: ("189e1178c1c939804528e1036e2f67299f5b8c51af3d35ee002f48f0e574fa2b",
                         "8c32b9479b4ebeece8d1f1149d2b09e65c49ed809f114007398209d2175d6541"),
}
CANDIDATE_IDENTITY_MARKERS = {
    AERO_PATH: (AERO_CURRENT,
                b'flap_couple -= lift_q_area * flap_delta_cl * float(flap_model.lift_reference_offset_m) * (f0 / plane_speed)'),
    PROPULSION_PATH: (COEFFICIENT_DECLARATION,
                      b'return maxf(minf(floor_value, table[2 * n - 1]), table[2 * n - 1] + slope * (J - jb))'),
    SESSION_PATH: (b'\tif Turbine.is_turbine(aircraft.model.propulsion):\n'
                   b'\t\tparts.append(Turbine.LOADS_LAW)\n\telse:\n'
                   b'\t\t# Propeller Ct/Cp, engine power and optional crossflow tables share this continuation.\n'
                   b'\t\tparts.append(Propulsion.COEFFICIENT_LAW)\n\tif gear_is_retractable():',
                   TRACE_AERO_MODEL + ELEVATOR_MODEL_DECLARATION,
                   TRACE_PROPULSION_MODEL + PROPELLER_H_FORCE_DECLARATION),
    AIRCRAFT_DATA_PATH: (EXTRA_DECODER, CROSSFLOW_DECODER),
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
    for block in EXTRA_ADDITIONS:
        previous = replace_once(previous, block, b"", "candidate Extra addition")
    require(sha(previous) == EXTRA_PRIOR, "candidate Extra evolution differs from the pinned prior data")
    require(sha(stik) == STIK_CURRENT, "candidate Stik is not the pinned identity")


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
    require(sha(patched.replace(b"\r\n", b"\n")) == CONTRACT_OVERLAY_LF,
            "reference aircraft contract overlay differs")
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
    data_overlay = {EXTRA_PATH: candidate_extra, STIK_PATH: candidate_stik, P51_PATH: candidate_p51}
    overlays = {**law_overlay, **identity_overlay, **data_overlay,
                CONTRACT_PATH: contract_overlay,
                fuel_path.as_posix(): candidate_fuel, avanti_path.as_posix(): candidate_avanti}
    overlay_identities = {
        path: {"original_sha256": file_sha(ref / "app" / path), "patched_sha256": sha(patched)}
        for path, patched in overlays.items()
    }
    for path, patched in overlays.items():
        (ref / "app" / path).write_bytes(patched)
    check_reference_inputs(ref / "app", candidate_fuel, candidate_avanti, law_overlay, identity_overlay, data_overlay, contract_overlay)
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
    check_comparison(matched, candidate)
    checked(godot, project, out, "fixed-brake-input", ["--script", "res://tests/test_fixed_gear_brake_input.gd"],
            timeout=180, extra_env={**run_env, "OPENRC_FIXED_BRAKE_REFERENCE": str(matched_path)},
            required_text=("Fixed brake candidate:", "0 failed"))
    check_reference_inputs(ref / "app", candidate_fuel, candidate_avanti, law_overlay, identity_overlay, data_overlay, contract_overlay)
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
