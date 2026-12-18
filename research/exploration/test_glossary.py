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
    ("V266 · 123MFL | Cámara compacta conformada", "right", "Muffler chamber (right)"),
    ("Ala_fija_Der", "left", "Wing covering (left)"),
    ("Diagonal_Aleron_Der_03", "left", "Aileron truss diagonal 3 (left)"),
    ("V32_M_Cuaderna_2.643_-1", "left", "Former 6 (left)"),
    ("V32_M_Cuaderna_3.659_1", "right", "Former 7 (right)"),
    ("BIP · Diagonal_Flap_Izq_02", "right", "Flap truss diagonal 2, upper wing (right)"),
    # MGS-16 label audit: biplane struts are not upper-wing parts; retract and fitting vocabulary.
    ("BIP · Interplano Der · montante perfilado de doble fijación", "left",
     "Interplane strut, streamlined, two-point attachment (left)"),
    ("BIP · Cabaña Izq trasero · pata cabaña", "right", "Cabane rear leg (right)"),
    ("BIP · Cabaña Der · diagonal de aluminio", "left", "Cabane aluminium diagonal (left)"),
    ("R168 · Caña portante de aluminio Babor", "right", "Aluminium load-bearing leg (right)"),
    ("R168 · Cuello inferior entre ojales Babor", "right", "Lower neck between eyelets (right)"),
    ("B171 · Contacto fijo 1 · Babor", "right", "Fixed contact 1 (right)"),
    ("BIP · Ala_fija_Izq", "right", "Wing covering, upper wing (right)"),
    ("BIP · A09_Inserto_horn_Aleron_Der", "left", "Aileron horn insert, upper wing (left)"),
    ("V266 · 123MFR | Tubo de descarga hueco", "left", "Muffler outlet pipe (left)"),
    ("V266 · 123MFR | Collar de acceso 2", "left", "Muffler access collar 2 (left)"),
    ("V266 · 123MFL | Soldadura perimetral TIG", "right", "Muffler TIG seam (right)"),
    ("V48_H_Pasador_horquilla_Aleron_Izq", "right", "Aileron clevis pin (right)"),
    ("Bloque_bisagra_Flap_Der_3_fijo", "left", "Fixed flap hinge block 3 (left)"),
    ("Costilla_fija_Der_08", "left", "Fixed rib 8 (left)"),
    ("H18_Travesano_delantero_con_labio", "", "Front cross-member with lip"),
    ("V34_Tapon_taladro_C06_no_usado", "", "Unused bore plug C06"),
    ("V29_Servo_gas_tapa", "", "Throttle servo cover"),
    # hierarchical names keep their order; whole components lead
    ("Larguero1_cabeza_superior_Der", "left", "Main spar cap, top (left)"),
    ("Larguero2_alma_Izq_V06_vano_03", "right", "Rear spar web, bay 3 (right)"),
    ("P24_Apoyo_C02_Inf_Der", "left", "Rib 2 cap strip, bottom (left)"),
    ("P24_Apoyo_F01_Sup_Izq", "right", "Flap rib 1 cap strip, top (right)"),
    ("P24_Apoyo_L2_Sup_Der", "left", "Rear spar capping strip, top (left)"),
    ("P24_Apoyo_ABS_Inf_Izq", "right", "Aileron trailing-edge capping strip, bottom (right)"),
    ("F05_Larguero_inferior_Der", "left", "Fuselage longeron, bottom (left)"),
    ("Chapa_tubo_D_Sup_Izq", "right", "D-tube sheeting, top (right)"),
    ("Triangulo_cortafuegos_Der", "left", "Firewall triangle stock (left)"),
    ("V30_Aleron_Izq_tapa_JR", "right", "Aileron servo cover (JR) (right)"),
    ("V50_Toma_SW_IN", "", "Switch input socket"),
    ("P23_Tapeta_ASa_Sup_Der", "left", "Aileron trailing-edge capping strip, top, tip bay (left)"),
    ("V34_Clevis_oreja_Elevador_Der1", "left", "Elevator lug clevis 1 (left)"),
    ("Liston_salida_Aleron_Der", "left", "Aileron trailing strip (left)"),
    ("V11_Receptor_perno_2", "", "Receiver bolt 2"),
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
