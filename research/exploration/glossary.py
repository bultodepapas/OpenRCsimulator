"""XPL-09: English part labels from the delivery's Spanish source names (pure Python, shared by the pack exporters).

label("V48_H_Pasador_horquilla_Aleron_Izq", "right") -> "Pin clevis aileron (right)". Source sides (Izq/Der,
Babor/Estribor) are mirrored in the masters, so callers pass the side measured from geometry.
"""
from __future__ import annotations

import re
import unicodedata

GLOSSARY = {
    "ala": "wing", "fija": "fixed", "aleron": "aileron", "flap": "flap", "timon": "rudder", "direccion": "",
    "elevador": "elevator", "estabilizador": "stabilizer", "deriva": "fin", "angular": "", "fuselaje": "fuselage",
    "lateral": "side", "fondo": "bottom", "tapa": "cover", "delantera": "front", "desmontable": "removable",
    "mamparo": "bulkhead", "frontal": "front", "cubierta": "deck", "dorsal": "top", "costilla": "rib",
    "larguero": "spar", "cabeza": "cap", "superior": "upper", "inferior": "lower", "borde": "edge",
    "ataque": "leading", "salida": "trailing", "film": "covering", "pelicula": "film", "rueda": "wheel",
    "principal": "main", "cola": "tail", "llanta": "rim", "eje": "axle", "tren": "gear", "fleje": "strap",
    "tornillo": "screw", "tuerca": "nut", "arandela": "washer", "perno": "bolt", "caja": "case", "brazo": "arm",
    "varilla": "pushrod", "horquilla": "clevis", "rotula": "ball link", "placa": "plate", "bisagra": "hinge",
    "tanque": "tank", "tapon": "stopper", "tubo": "tube", "filtro": "filter", "manguera": "hose",
    "alimentacion": "feed", "respiradero": "vent", "llenado": "fill", "receptor": "receiver", "bateria": "battery",
    "interruptor": "switch", "cable": "lead", "conector": "connector", "antena": "antenna", "mazo": "harness",
    "correa": "strap", "soporte": "bracket", "bancada": "tray", "cilindro": "cylinder", "carter": "crankcase",
    "trasero": "rear", "delantero": "front", "carburador": "carburettor", "piston": "piston", "biela": "con-rod",
    "ciguenal": "crankshaft", "bujia": "spark plug", "silenciador": "muffler", "helice": "propeller",
    "cono": "spinner", "buje": "hub", "cuaderna": "former", "refuerzo": "doubler", "junta": "joint",
    "madera": "wood", "contrachapado": "plywood", "tripala": "three-blade", "carbono": "carbon",
    "estructura": "structure", "union": "joint", "pletina": "plate", "espiga": "dowel", "taco": "block",
    "pasacable": "grommet", "tapa_servo": "servo cover", "apoyo": "support", "asiento": "seat", "patin": "skid",
    "pantalon": "wheel pant", "carenado": "fairing", "techo": "roof", "flanco": "flank", "anterior": "front",
    "retorno": "return", "panza": "belly", "popa": "tail end", "proa": "nose", "listón": "strip", "liston": "strip",
    "chapa": "sheet", "balsa": "balsa", "triplex": "plywood", "cuna": "cradle", "motor": "engine",
    "encendido": "ignition", "capuchon": "plug cap", "separador": "standoff", "cortafuegos": "firewall",
}
GLOSSARY.update({
    "gp123": "GP123", "inf": "lower", "sup": "upper", "alma": "web", "vano": "bay", "vastago": "shank",
    "gas": "throttle", "interior": "inner", "tapeta": "hatch", "rx": "receiver", "exterior": "outer",
    "bloque": "block", "travesano": "cross-member", "brida": "flange", "cdi": "CDI", "fijacion": "mount",
    "fijo": "fixed", "cuello": "neck", "pasador": "pin", "raiz": "root", "oreja": "lug", "pines": "pins",
    "rodamiento": "bearing", "casquillo": "bushing", "casquillos": "bushings", "movil": "moving", "hoja": "leaf",
    "pie": "foot", "retencion": "retainer", "morro": "nose", "puente": "bridge", "cartela": "gusset",
    "orejeta": "tab", "hall": "Hall", "guia": "guide", "bandeja": "tray", "cierre": "latch",
    "acelerador": "throttle", "contraplaca": "backing plate", "fus": "fuselage", "cil": "cylinder",
    "central": "centre", "tornillos": "screws", "ojal": "eyelet", "elastico": "elastic", "cincha": "strap",
    "pasante": "through", "canto": "edge", "laser": "laser-cut", "fuga": "leak", "radial": "radial",
    "alivio": "relief", "montaje": "mounting", "cuerpo": "body", "dosif": "metering", "escape": "exhaust",
    "frente": "front", "anclaje": "anchor", "alojamiento": "housing", "carcasa": "shell", "ign": "ignition",
    "propo": "radio", "sw": "switch", "centro": "centre", "collarin": "collar", "trasera": "rear",
    "iman": "magnet", "reten": "seal", "dorso": "back", "posterior": "rear", "estria": "spline",
    "agarre": "grip", "seguro": "lock", "escalonada": "stepped", "corta": "short", "inserto": "insert",
    "entrada": "inlet", "marco": "frame", "prisionero": "grub screw", "contrapeso": "counterweight",
    "jaula": "cage", "bomba": "pump", "valvula": "valve", "laminas": "reeds", "asa": "handle", "punta": "tip",
    "zapata": "shoe", "testa": "head", "columna": "column", "liquida": "liquid", "puerto": "port",
    "acceso": "access", "hebilla": "buckle", "batt": "battery", "bat": "battery", "abrazadera": "clamp",
    "vaina": "sleeve", "calce": "shim", "manguillo": "sleeve", "modelo": "model", "serie": "series",
    "codo": "elbow", "toma": "intake", "manga": "sleeve", "rigida": "rigid", "cojinete": "bearing",
    "agujas": "needle-bearing", "racor": "fitting", "adm": "intake", "bolas": "ball", "sello": "seal",
    "cartabon": "gusset", "continuo": "continuous", "continua": "continuous", "pescante": "clunk",
    "tach": "tachometer", "conductor": "lead", "enchufe": "plug", "pestana": "tab", "corredera": "slide",
    "hombro": "shoulder", "banda": "band", "pasamuros": "bulkhead fitting", "rebose": "overflow",
    "resalte": "boss", "laton": "brass", "encolada": "glued", "taladro": "bore", "ciega": "blind",
    "lecho": "bed", "elemento": "element", "generico": "generic", "ceramica": "ceramic", "membrana": "diaphragm",
    "muneq": "crank", "bulon": "gudgeon pin", "segmento": "ring", "carb": "carburettor", "petalo": "petal",
    "armadura": "armature", "lengueta": "tongue", "labio": "lip", "nariz": "nose", "tabla": "board",
    "estriado": "splined", "compresion": "compression", "recortada": "trimmed", "torneado": "turned",
    "camara": "chamber", "compacta": "compact", "conformada": "formed", "soldadura": "weld",
    "perimetral": "perimeter", "tig": "TIG", "descarga": "discharge", "hueco": "hollow", "separado": "separate",
    "latiguillo": "lead", "prensacable": "cable gland", "metalica": "metal", "acero": "steel",
    "termorretractil": "heat-shrink", "mallado": "braided", "espuma": "foam", "avellanado": "countersunk",
    "hexagonal": "hex", "reparto": "distribution", "ext": "outer", "lado": "side", "reborde": "rim",
    "etiqueta": "label", "cara": "face", "mejilla": "cheek", "tope": "stop", "reductor": "reducer",
    "silicona": "silicone", "corto": "short", "largo": "long", "larga": "long", "solapa": "flap",
    "ancla": "anchor", "hembra": "female", "neg": "negative", "pos": "positive", "conservado": "kept",
    "recorte": "cut-out", "alambre": "wire", "interno": "internal", "palanca": "lever", "plataforma": "platform",
    "aligerada": "lightened", "admision": "intake", "estrangulador": "choke", "resortes": "springs",
    "chaveta": "key", "base": "base", "perforaciones": "holes", "guias": "guides", "cajeado": "pocketed",
    "retornos": "returns", "corona": "crown", "alta": "high", "cerrado": "closed", "sumergido": "submerged",
    "combustible": "fuel", "almohadilla": "pad", "bicilindrica": "twin-cylinder", "anillo": "ring",
    "arnes": "harness", "polarizada": "polarised", "ramal": "branch", "baja": "low", "tension": "voltage",
    "independiente": "independent", "dos": "two", "celdas": "cells", "onoff": "on-off", "adherido": "bonded",
    "antivibracion": "anti-vibration", "fina": "fine", "aluminio": "aluminium", "negro": "black",
    "anclada": "anchored", "acoplado": "coupled", "indice": "index", "rojo": "red", "int": "inner",
    "ojo": "eye", "bajo": "low", "lastrado": "ballasted", "embellecedor": "trim", "cubo": "hub",
    "goma": "rubber", "translucido": "translucent", "encastre": "socket", "nucleo": "core", "rebaje": "recess",
    "tablero": "board", "elevadores": "elevators", "adaptado": "adapted", "usado": "used", "compartido": "shared",
    "servos": "servos", "capa": "layer", "cajera": "pocket", "presion": "pressure", "seis": "six",
    "ventanas": "windows", "lamina": "sheet", "intrados": "lower surface", "propuesta": "proposed",
    "diagonal": "diagonal", "collar": "collar", "visible": "visible", "metal": "metal", "circular": "circular",
    "axial": "axial", "keeper": "keeper", "plug": "plug", "switch": "switch", "clips": "clips", "clip": "clip",
    "socket": "socket", "pin": "pin", "pad": "pad", "hex": "hex", "front": "front", "rear": "rear",
    "sensor": "sensor", "terminal": "terminal", "local": "local", "nylon": "nylon", "radio": "radio",
    "visual": "visual", "lite": "lite", "screw": "screw", "set": "set", "contra": "counter",
    "de": "", "del": "", "la": "", "con": "with", "en": "", "al": "", "sin": "without", "a": "", "no": "not",
    "preciso": "precision", "sobre": "over", "wj71": "WJ71", "phillips": "Phillips", "avellanada": "countersunk",
    "at": "high-tension", "fuera": "outside", "in": "in", "out": "out", "d": "", "i": "",
})
SIDE_TOKENS = {"izq", "der", "babor", "estribor"}  # source sides are mirrored; sides come from geometry


def label(name, side):
    text = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode().lower()
    words = []
    for token in re.split(r"[^a-z0-9]+", text):
        if not token or token in SIDE_TOKENS or re.fullmatch(r"v\d+|[a-z]?\d+[a-z]?|p\d+|m|f|h|e\d*", token):
            continue
        stem = re.fullmatch(r"([a-z]{3,})(\d+)", token)
        word = GLOSSARY.get(stem.group(1), stem.group(1)) + " " + stem.group(2) if stem else GLOSSARY.get(token, token)
        if word and (not words or words[-1] != word):
            words.append(word)
    caption = " ".join(words) or name
    caption = caption[0].upper() + caption[1:]
    return caption + (" (%s)" % side if side else "")
