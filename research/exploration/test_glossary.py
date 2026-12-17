#!/usr/bin/env python3
"""XPL-09: English part names and metadata from the delivery's Spanish source names.

    python3 research/exploration/test_glossary.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from glossary import METADATA, label, metadata  # noqa: E402

CASES = [
    # noun phrases invert ("screw of the aileron horn"), indices and measured sides follow
    ("W08_Tornillo_cabeza_1_1_Aleron_Der", "left", "Aileron cap screw 1 (left)"),
    ("V48_H_Pasador_horquilla_Aleron_Izq", "right", "Aileron clevis pin (right)"),
    ("Bloque_bisagra_Flap_Der_3_fijo", "left", "Fixed flap hinge block 3 (left)"),
    ("Costilla_fija_Der_08", "left", "Fixed rib 8 (left)"),
    ("H18_Travesano_delantero_con_labio", "", "Front cross-member with lip"),
    ("V34_Tapon_taladro_C06_no_usado", "", "Unused bore plug C06"),
    ("V29_Servo_gas_tapa", "", "Throttle servo cover"),
    # hierarchical names keep their order; whole components lead
    ("Larguero1_cabeza_superior_Der", "left", "Spar upper cap 1 (left)"),
    ("Piston_D_Pasador", "left", "Piston pin (left)"),
    ("Rodamiento_Trasero_Interior", "", "Rear main bearing inner race"),
    ("Ciguenal_Muneq_B", "right", "Crankpin B"),
    # the carburettor in English
    ("WJ71 · R6 aguja de entrada", "", "WJ71 inlet needle"),
    ("WJ71 · tornillo Phillips Tapa_Dosif 1", "right", "WJ71 metering cover Phillips screw 1"),
    ("WJ71 · palanca estampada con retorno", "left", "WJ71 stamped throttle lever with return spring"),
    ("Carburador_Acelerador", "", "Carburettor throttle shaft and plate"),
    # a side is shown only when the source name has one
    ("Separador_1", "right", "Standoff 1"),
]


def main() -> int:
    failures = 0
    for name, side, expected in CASES:
        got = label(name, side)
        if got != expected:
            failures += 1
            print(f"FAIL {name!r}: {got!r} != {expected!r}")
    for spanish, english in (("acero 8.8 zincado", "steel, property class 8.8, zinc plated"),
                             ("troquelada", "stamped"), ("ISO 4762 M4x14 - 8.8", "ISO 4762 M4x14 - 8.8")):
        if metadata(spanish) != english:
            failures += 1
            print(f"FAIL metadata {spanish!r}: {metadata(spanish)!r}")
    if any(not v or v != v.strip() for v in METADATA.values()):
        failures += 1
        print("FAIL metadata values must be trimmed and nonempty")
    print("glossary: %d cases, %d failed" % (len(CASES) + 3, failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
