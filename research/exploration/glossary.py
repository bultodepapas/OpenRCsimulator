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
    "gas": "throttle", "interior": "inner", "tapeta": "hatch", "pack": "battery pack", "rx": "receiver", "exterior": "outer",
    "bloque": "block", "travesano": "cross-member", "brida": "flange", "cdi": "CDI", "fijacion": "mount",
    "fijo": "fixed", "cuello": "neck", "pasador": "pin", "raiz": "root", "oreja": "lug", "pines": "pins",
    "rodamiento": "bearing", "casquillo": "bushing", "casquillos": "bushings", "movil": "moving", "hoja": "leaf",
    "pie": "foot", "retencion": "retainer", "morro": "nose", "puente": "bridge", "cartela": "gusset",
    "orejeta": "tab", "hall": "Hall", "guia": "guide", "bandeja": "tray", "cierre": "latch",
    "acelerador": "throttle", "contraplaca": "backing plate", "fus": "fuselage", "cil": "cylinder",
    "central": "centre", "tornillos": "screws", "ojal": "eyelet", "elastico": "elastic", "cincha": "strap",
    "pasante": "through", "canto": "edge", "laser": "laser-cut", "fuga": "trailing edge", "radial": "radial",
    "alivio": "strain relief", "montaje": "mounting", "cuerpo": "body", "dosif": "metering", "escape": "exhaust",
    "frente": "front", "anclaje": "anchor", "alojamiento": "housing", "carcasa": "shell", "ign": "ignition",
    "propo": "radio", "sw": "switch", "centro": "centre", "collarin": "collar", "trasera": "rear",
    "iman": "magnet", "reten": "seal", "dorso": "back", "posterior": "rear", "estria": "spline",
    "agarre": "grip", "seguro": "lock", "escalonada": "stepped", "corta": "short", "inserto": "insert",
    "entrada": "inlet", "marco": "frame", "prisionero": "grub screw", "contrapeso": "counterweight",
    "jaula": "cage", "bomba": "pump", "valvula": "valve", "laminas": "reeds", "asa": "handle", "punta": "tip",
    "zapata": "shoe", "testa": "head", "columna": "column", "liquida": "liquid", "puerto": "port",
    "acceso": "access", "hebilla": "buckle", "batt": "battery", "bat": "battery", "abrazadera": "clamp",
    "vaina": "sleeve", "calce": "shim", "manguillo": "sleeve", "modelo": "model", "serie": "series",
    "codo": "elbow", "toma": "socket", "manga": "sleeve", "rigida": "rigid", "cojinete": "bearing",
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
    "ancla": "anchor", "hembra": "female contact", "neg": "negative", "pos": "positive", "conservado": "kept",
    "recorte": "cut-out", "alambre": "wire", "interno": "internal", "palanca": "lever", "plataforma": "platform",
    "aligerada": "lightened", "admision": "intake", "estrangulador": "choke", "resortes": "springs",
    "chaveta": "key", "base": "base", "perforaciones": "holes", "guias": "guides", "cajeado": "pocket",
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
    "preciso": "precision", "sobre": "over", "fina": "thin", "wj71": "WJ71", "phillips": "Phillips", "avellanada": "countersunk",
    "at": "high-tension", "fuera": "outside", "in": "in", "out": "out", "d": "", "i": "",
})
GLOSSARY.update({
    "aguja": "needle", "tamiz": "screen", "aro": "ring", "balancin": "rocker", "dosificacion": "metering",
    "dosif": "metering", "resorte": "spring", "surtidor": "jet", "galeria": "gallery", "diafragma": "diaphragm",
    "boton": "button", "adaptador": "adapter", "estampada": "stamped", "junta": "gasket", "tapon": "plug",
    "sello": "seal", "jaula": "cage", "interior": "inner", "estriado": "spline", "exterior": "outer", "petalo": "petal",
    "bulon": "gudgeon pin", "muneq": "crankpin", "alma": "web", "cuna": "mount cradle", "chispa": "spark",
    # Airframe and retract vocabulary the six masters use (MGS-16 label audit, 2026-12-18).
    "contacto": "contact", "registro": "access hatch", "pivote": "pivot", "abedul": "birch", "cabana": "cabane",
    "anular": "ring", "pegada": "glued", "pegado": "glued", "cautivo": "captive", "cautiva": "captive",
    "mensula": "bracket", "viga": "beam", "embebida": "embedded", "embebido": "embedded", "carro": "carriage",
    "encolado": "glue", "encolada": "glued", "haya": "beech", "extraible": "removable", "portante": "load-bearing",
    "taladrada": "drilled", "taladrado": "drilled", "bastidor": "frame", "adhesiva": "adhesive", "adhesivo": "adhesive",
    "externo": "outer", "externa": "outer", "nervio": "stiffener", "actuador": "actuator", "segmentada": "segmented",
    "camisa": "sleeve", "husillo": "spindle", "fresado": "milled", "fresada": "milled", "cana": "leg",
    "dobladillo": "hem", "escalonado": "stepped", "escalonada": "stepped", "pata": "leg", "enrasada": "flush",
    "enrasado": "flush", "servicio": "service", "llave": "key", "vuelta": "loop", "munon": "stub axle",
    "mecanizada": "machined", "mecanizado": "machined", "autoblocante": "self-locking", "ojales": "eyelets",
    "amortiguador": "damper", "extremo": "end", "talon": "heel", "ventral": "belly", "alar": "wing",
    "mortaja": "mortise", "remate": "trim", "solidaria": "integral", "solidario": "integral", "modulo": "module",
    "auxiliar": "auxiliary", "funda": "sleeve", "refrentado": "facing", "anadida": "added", "anadido": "added",
    "opcional": "optional", "freno": "brake", "tacon": "heel", "rosca": "thread", "helicoidal": "helical",
    "precarga": "preload", "rodillo": "roller", "excentrico": "eccentric", "hueca": "hollow", "hueco": "hollow",
    "electrico": "electric", "portatuerca": "nut-holder", "cielo": "roof", "pozo": "well", "porta": "holder",
    "copa": "cup", "limpiador": "wiper", "neumatico": "tyre", "rin": "rim", "separacion": "spacer",
    "satinado": "satin", "basculante": "tilting", "boca": "socket", "cerrojo": "latch", "reaccion": "reaction",
    "repartidor": "spreader", "entero": "one-piece", "ranurada": "slotted", "pulido": "polished", "disco": "disc",
    "larguerillo": "stringer", "previo": "forward", "paso": "passage", "elevado": "raised", "repisa": "ledge",
    "desgaste": "wear", "doblador": "doubler", "recto": "straight", "piloto": "lamp", "balso": "balsa",
    "largueros": "spars", "macho": "plug", "interfaz": "interface", "programa": "program", "estado": "status",
    "redondo": "round", "relevado": "raised", "costado": "side", "doble": "double", "interplano": "interplane",
    "montante": "strut", "perfilado": "streamlined", "pano": "panel", "cuatro": "four", "canales": "channels",
    "perfil": "airfoil", "ajustada": "fitted", "rapido": "quick", "cuerpo": "body", "pelicula": "film",
    "pestana": "tab", "agarre": "grip", "vano": "bay", "prensaestopa": "gland", "base": "base",
})
SIDE_TOKENS = {"izq", "der", "babor", "estribor"}  # source sides are mirrored; sides come from geometry


# Spanish part names come in two conventions: hierarchical ("GP123_Carburador_Acelerador": engine, carburettor,
# throttle) and noun phrases ("Tornillo_horn_Aleron": screw of the aileron horn). A phrase starts at one of these
# head nouns; English puts its modifiers first, in reverse order ("aileron horn screw"). Words before the head are
# a hierarchical prefix and keep their order.
HEADS = {
    "tornillo", "tornillos", "tuerca", "arandela", "perno", "pasador", "bulon", "chaveta", "inserto", "contraplaca",
    "placa", "pletina", "horquilla", "rotula", "varilla", "brazo", "horn", "soporte", "refuerzo", "apoyo", "tapa",
    "tapon", "cable", "conector", "mazo", "latiguillo", "manguera", "tubo", "racor", "film", "costilla", "bloque",
    "collarin", "collar", "casquillo", "casquillos", "prisionero", "rueda", "eje", "tren", "aguja", "resorte",
    "resortes", "diafragma", "membrana", "palanca", "junta", "reten", "tamiz", "asiento", "fijacion", "boton",
    "cuello", "cabeza", "limpiador", "anillo", "oreja", "orejeta", "ojo", "puente", "mejilla", "brida", "cana",
    "vastago", "copa", "carenado", "abrazadera", "bandeja", "caja", "correa", "cincha", "hebilla", "interruptor",
    "antena", "filtro", "cono", "helice", "neumatico", "rin", "llanta", "aro", "inserto", "camisa", "cuna",
    "separador", "bancada", "liston", "listones", "cuaderna", "travesano", "marco", "guia", "tope", "alojamiento",
    "cartela", "cartabon", "espiga", "taco", "pasacable", "grommet", "eyelet", "ojal", "manguito", "manga",
    "punta", "surtidor", "galeria", "tabla", "calce", "zapata", "segmento", "piston", "biela", "rodamiento",
    "terminal", "enchufe", "capuchon", "iman", "sensor", "modulo", "silenciador", "codo", "toma",
    "hoja", "fondo", "pack", "tapeta", "clevis", "buje", "conjunto", "cubo", "nariz", "reductor", "estriado",
    "alivio", "canto", "pad",
    "contacto", "registro", "mensula", "viga", "cuerpo", "pelicula", "pestana", "nervio", "prensaestopa",
    "dobladillo", "vuelta", "talon", "mortaja", "funda", "tacon", "rosca", "rodillo", "cerrojo", "repartidor",
    "larguerillo", "paso", "repisa", "doblador", "piloto", "cielo", "boca", "separacion", "base", "llave",
    "diagonal",
}
PREPOSITIONS = {"con": "with", "sin": "without", "contra": "against", "para": "for", "sobre": "over",
                "entre": "between", "hacia": "toward"}
# Whole components named first in the engine file's hierarchical names ("Piston_D_Pasador": piston, pin).
PARENTS = {"piston", "biela", "rodamiento", "bujia", "ciguenal", "valvula", "cilindro", "carter", "contrapeso",
           "carburador", "gp123", "wj71", "encendido", "cable"}
PHRASES = {("borde", "fuga"): "trailing edge", ("borde", "salida"): "trailing edge", ("borde", "ataque"): "leading edge",
           ("timon", "direccion"): "rudder", ("valvula", "laminas"): "reed valve", ("cuello", "entrada"): "inlet neck",
           ("canto", "salida"): "trailing edge", ("canto", "recorte"): "cut-out edge", ("no", "usado"): "unused",
           ("servo", "gas"): "throttle servo"}
NUMBER_WORDS = {"dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho"}
FILLERS = {"de", "del", "la", "el", "en", "al", "a", "los", "las", "y"}
# Names the rules cannot render well, by their normalized Spanish stem (codes, sides and indices removed).
OVERRIDES = {
    "carburador acelerador": "Carburettor throttle shaft and plate",
    "carburador estrangulador": "Carburettor choke shaft and plate",
    "carburador cuerpo": "Carburettor body",
    "carburador agujas": "Carburettor mixture needles",
    "carburador membrana": "Carburettor pump diaphragm",
    "carburador membrana dosif": "Carburettor metering diaphragm",
    "carburador tapa dosif": "Carburettor metering cover",
    "carburador tapa": "Carburettor pump cover",
    "carburador placa": "Carburettor gasket plate",
    "carburador admision": "Carburettor intake adapter",
    "carburador racor": "Carburettor fuel inlet fitting",
    "carburador resortes": "Carburettor return springs",
    "ciguenal": "Crankshaft",
    "contraplaca seis ventanas": "Six-window spinner backplate",
    "cono carbono": "Carbon spinner",
    "helice tripala madera": "Three-blade wooden propeller",
    "chispa": "Spark",
    "techo translucido": "Translucent canopy",
    "deriva angular": "Fin",
    "timon direccion": "Rudder",
    "ala fija": "Wing covering",
    "interplano montante perfilado doble fijacion": "Interplane strut, streamlined, two-point attachment",
    "cabana delantero pata cabana": "Cabane front leg",
    "tubo pasante carbono mm": "Carbon through-tube, 1,018 mm",
    "funda co axial": "Coaxial sleeve",
    "cabana trasero pata cabana": "Cabane rear leg",  # Ala_fija_Der/Izq: the wing's covering film over the fixed (non-moving) panel
    "suelo estudio": "Studio floor",
    "piston pasador": "Piston pin", "piston segmento": "Piston ring", "piston clip": "Piston pin clip",
    "rodamiento trasero bolas": "Rear main ball bearing", "rodamiento delantero bolas": "Front main ball bearing",
    "rodamiento delantero interior": "Front main bearing inner race", "rodamiento trasero interior": "Rear main bearing inner race",
    "bujia metal": "Spark plug shell", "bujia ceramica": "Spark plug insulator", "bujia hex": "Spark plug hex",
    "bujia arandela": "Spark plug washer", "contrapeso w": "Tungsten counterweight insert",
    "cable casquillo": "Sensor lead ferrule", "cable conector": "Sensor lead connector", "cable sensor": "Hall sensor lead",
    "cable at": "High-tension lead", "ciguenal muneq": "Crankpin", "biela agujas": "Con-rod needle bearing",
    "biela": "Con-rod", "valvula laminas base": "Reed valve block", "valvula laminas petalo": "Reed valve petal",
    "valvula laminas tope": "Reed valve stop", "encendido modulo": "Ignition module (CDI)",
    "capuchon bujia": "Spark plug cap", "buje arandela": "Hub washer", "junta": "Cylinder base gasket",
    "rodamiento delantero exterior": "Front main bearing outer race", "rodamiento trasero exterior": "Rear main bearing outer race",
    "rodamiento delantero jaula": "Front main bearing cage", "rodamiento trasero jaula": "Rear main bearing cage",
    "rodamiento delantero sello": "Front main bearing seal", "rodamiento trasero sello": "Rear main bearing seal",
    "wj71 palanca estampada con retorno": "WJ71 stamped throttle lever with return spring",
    "wj71 placa 123cbp gp": "WJ71 GP 123CBP identification plate",
    "wj71 fijacion independiente adaptador": "WJ71 adapter mounting screw",
    "wj71 fijacion avellanada visible": "WJ71 countersunk mounting screw",
    "wj71 fijacion central acelerador": "WJ71 throttle plate screw", "wj71 fijacion central estrangulador": "WJ71 choke plate screw",
    "wj71 asiento tapa": "WJ71 pump cover screw seat", "wj71 asiento tapa dosif": "WJ71 metering cover screw seat",
    "wj71 tornillo phillips tapa": "WJ71 pump cover Phillips screw",
    "wj71 tornillo phillips tapa dosif": "WJ71 metering cover Phillips screw",
    "wj71 tornillo reten eje": "WJ71 rocker shaft retaining screw", "wj71 eje balancin": "WJ71 metering rocker shaft",
    "wj71 punta aguja": "WJ71 mixture needle tip", "wj71 inserto surtidor principal": "WJ71 main jet insert",
    "wj71 arandela horquilla": "WJ71 throttle clevis washer", "piston clips": "Piston pin clips",
    "triangulo cortafuegos superior": "Firewall triangle stock, top",
    "triangulo cortafuegos inferior": "Firewall triangle stock, bottom",
    "triangulo cortafuegos": "Firewall triangle stock",
    "mamparo frontal sin perforaciones": "Firewall",
    "tornillo bancada": "Mount tray screw", "tornillo carb": "Carburettor mounting screw",
    "tornillo tapa": "Crankcase cover screw", "tornillo cil": "Cylinder screw",
    "alimentacion filtro carburador": "Feed line, filter to carburettor", "alimentacion tanque filtro": "Feed line, tank to filter",
    "columna liquida filtro carburador": "Fuel in the feed line, filter to carburettor",
    "columna liquida tanque filtro": "Fuel in the feed line, tank to filter",
    "columna liquida pescante sumergido": "Fuel around the submerged clunk",
    "columna liquida llenado puerto cerrado": "Fuel in the closed fill line", "tanque combustible": "Fuel in the tank (half full)",
    "respiradero tanque rebose": "Vent line, tank to overflow", "interior llenado": "Fill line inside the tank",
    "interior respiradero": "Vent line inside the tank", "pescante lastrado": "Weighted clunk",
    "espuma bajo tanque": "Foam pad under the tank", "filtro cuerpo": "Fuel filter body", "filtro banda": "Fuel filter band",
    "filtro racor": "Fuel filter fitting", "pasamuros alimentacion": "Feed-line bulkhead fitting",
    "reborde pasamuros fuera": "Feed-line bulkhead fitting rim", "rebose pasante": "Overflow through-fitting",
    "reborde rebose": "Overflow fitting rim", "tanque carcasa": "Fuel tank shell", "bandeja tanque": "Tank tray",
    "iman encendido": "Flywheel ignition magnet", "gp123 iman encendido": "Flywheel ignition magnet",
}
MODIFIER_ORDER_FIX = {("upper", "fixed"): ("fixed", "upper"), ("lower", "fixed"): ("fixed", "lower")}


def _tokens(name):
    text = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    text = re.sub(r"\.\d+$", "", text)
    out = []
    for raw in re.split(r"[^A-Za-z0-9]+", text):
        token = raw.lower()
        if not token or token in SIDE_TOKENS or token in {"d", "i", "t"}:
            continue
        if re.fullmatch(r"[A-HJ-SU-Z]", raw):
            out.append("#" + raw)  # kept only if it ends the name (crankpin A, needle H); else a drawing code
            continue
        joined = re.fullmatch(r"([a-z]{3,})(\d+)", token)
        if joined and joined.group(1) in SIDE_TOKENS:  # "Elevador_Der1": the side is measured, keep the index
            out.append(joined.group(2))
        elif joined:  # "larguero2" -> spar 2
            out += [joined.group(1), joined.group(2)]
        elif re.fullmatch(r"\d{1,2}", token):
            out.append(token)
        elif out and re.fullmatch(r"[acls]\d{1,2}", token):
            out.append("#" + raw.upper())  # a station or position index later in the name: A02, C02, L2
        elif re.fullmatch(r"v\d+|[a-z]?\d+[a-z]?|p\d+|m|f|h|e\d*|r\d", token):
            continue  # author's revision and drawing codes
        else:
            out.append(token)
    return out


_FACE = {"sup": "top", "superior": "top", "inf": "bottom", "inferior": "bottom"}
_SPAR = {"1": "Main spar", "2": "Rear spar"}
_EDGE = {"A": "leading-edge", "S": "trailing-edge"}
_SURFACE = {"A": "Aileron", "F": "Flap"}
_SERVO = {"aleron": "Aileron", "flap": "Flap", "elevador": "Elevator", "timon": "Rudder", "gas": "Throttle"}
_MAKE = {"jr": "JR", "cnc": "CNC", "propo": "radio"}
_LEAD = {"BATT_RX": "Receiver-battery", "PACK": "Battery pack", "SW_IN": "Switch input", "SW_OUT": "Switch output"}
_CONTACT = {"toma": "socket", "pines": "pins", "casquillos": "terminal sleeves"}
_HALF = {"FUS": "fuselage", "ALA": "wing"}
_TIP = {"BA": "leading-edge", "BS": "trailing-edge", "AFr": "aileron leading-edge", "ASa": "aileron trailing-edge"}

# Families whose generic reading is wrong or loses a number: the wing's P24 "apoyo" strips are the capping strips
# the covering rests on (RHB Ultra Stick plan: "1/16 x 3/8 cap strip on all ribs"); "larguero" 1 and 2 are the
# main and rear spars, and the F05 "larguero" pair are fuselage longerons. Matched on the source name; the side
# is added as usual.
SOURCE_RULES = (
    (r"MGS · Casquillo de rueda", lambda m: "Wheel hub bushing"),
    (r"MGS · Tubo interior", lambda m: "Retract inner tube"),
    (r"MGS · Guía de bronce", lambda m: "Retract bronze guide"),
    (r"MGS · Rascador", lambda m: "Retract wiper seal"),
    (r"MGS · Tope de compresión", lambda m: "Retract compression stop"),
    (r"Valvula_Laminas_Petalo_([NP])_Retenedor", lambda m: f"Reed {m[1]} retainer"),
    (r"Valvula_Laminas_Petalo_([NP])_Tornillo_([12])", lambda m: f"Reed {m[1]} clamp screw {m[2]}"),
    (r"P24_Apoyo_C(\d+)_(Sup|Inf)", lambda m: "Rib %d cap strip, %s" % (int(m[1]), _FACE[m[2].lower()])),
    (r"P24_Apoyo_A(\d+)_(Sup|Inf)", lambda m: "Aileron rib %d cap strip, %s" % (int(m[1]), _FACE[m[2].lower()])),
    (r"P24_Apoyo_F(\d+)_(Sup|Inf)", lambda m: "Flap rib %d cap strip, %s" % (int(m[1]), _FACE[m[2].lower()])),
    (r"P24_Apoyo_L([12])_(Sup|Inf)", lambda m: "%s capping strip, %s" % (_SPAR[m[1]], _FACE[m[2].lower()])),
    (r"P24_Apoyo_([AF])B([AS])_(Sup|Inf)",
     lambda m: "%s %s capping strip, %s" % (_SURFACE[m[1]], _EDGE[m[2]], _FACE[m[3].lower()])),
    (r"Larguero([12])_cabeza_(superior|inferior)", lambda m: "%s cap, %s" % (_SPAR[m[1]], _FACE[m[2].lower()])),
    (r"Larguero([12])_alma_.*vano_(\d+)", lambda m: "%s web, bay %d" % (_SPAR[m[1]], int(m[2]))),
    (r"F05_Larguero_(superior|inferior)", lambda m: "Fuselage longeron, %s" % _FACE[m[1].lower()]),
    (r"Chapa_tubo_D_(Sup|Inf)", lambda m: "D-tube sheeting, %s" % _FACE[m[1].lower()]),  # airframe_additions.py
    # The rear fuselage's half formers (two halves per station, aft of F05 formers 1 to 5).
    (r"V32_M_Cuaderna_(2\.643|3\.659)_-?1$", lambda m: "Former %d" % {"2.643": 6, "3.659": 7}[m[1]]),
    (r"Diagonal_(Aleron|Flap|Elevador)_(Der|Izq)_(\d+)", lambda m: "%s truss diagonal %d" % (
        {"Aleron": "Aileron", "Flap": "Flap", "Elevador": "Elevator"}[m[1]], int(m[3]))),  # airframe_additions.py
    # The airframe's own GP123 mufflers (V266 "123MF" L/R; the side comes from geometry, the letter is the author's).
    (r"V266 · 123MF[LR] \| (Brida de montaje|Collar de acceso \d|Cuello de entrada|Cámara compacta conformada|"
     r"Soldadura perimetral TIG|Tubo de descarga hueco)", lambda m: "Muffler " + _MUFFLER_PART(m[1])),
    # The tip bay's P23 "tapeta" pieces are its cap strips (rib 12, aileron rib 6) and capping strips.
    (r"P23_Tapeta_R(\d+)_(Sup|Inf)", lambda m: "Rib %d cap strip, %s" % (int(m[1]), _FACE[m[2].lower()])),
    (r"P23_Tapeta_AR(\d+)_(Sup|Inf)", lambda m: "Aileron rib %d cap strip, %s" % (int(m[1]), _FACE[m[2].lower()])),
    (r"P23_Tapeta_L([12])[SI]_(Sup|Inf)", lambda m: "%s capping strip, %s, tip bay" % (_SPAR[m[1]], _FACE[m[2].lower()])),
    (r"P23_Tapeta_BA_Frente", lambda m: "Leading-edge nose strip, tip bay"),
    (r"P23_Tapeta_(BA|BS|AFr|ASa)_(Sup|Inf)",
     lambda m: ("%s capping strip, %s, tip bay" % (_TIP[m[1]], _FACE[m[2].lower()])).capitalize()),
    # Radio installation (E10, V50, V52): sockets, pins and terminal sleeves of the receiver, battery and switch leads.
    (r"V50_(Toma|Pines|Casquillos)_(BATT_RX|PACK|SW_IN|SW_OUT)",
     lambda m: "%s %s" % (_LEAD[m[2].upper()], _CONTACT[m[1].lower()])),
    (r"V50_RX_(Pines|Casquillos)_C(\d+)", lambda m: "Receiver %s, connector %d" % (_CONTACT[m[1].lower()], int(m[2]))),
    (r"V50_Raiz_(Pines|Casquillos)_(FUS|ALA)_C(\d+)",
     lambda m: "Wing-root %s, %s side, connector %d" % (_CONTACT[m[1].lower()], _HALF[m[2].upper()], int(m[3]))),
    (r"E10_Conector_raiz_C(\d+)_(FUS|ALA)", lambda m: "Wing-root connector %d, %s side" % (int(m[1]), _HALF[m[2].upper()])),
    (r"E10_Conector_RX_C(\d+)", lambda m: "Receiver connector %d" % int(m[1])),
    (r"V52_P01_RCY_SY([PR])02T", lambda m: "RCY SY%s-02T %s housing" % (m[1], "plug" if m[1] == "P" else "receptacle")),
    (r"V52_P01_Hembra_(NEG|POS)", lambda m: "Female contact, %s" % ("negative" if m[1] == "NEG" else "positive")),
    # Servos (V30, V42, V44, W08): the case parts carry the surface they drive.
    (r"V30_(Aleron|Flap|Elevador|Timon|Gas)_(?:(?:Der|Izq)_)?tapa_(JR|cnc|PROPO)",
     lambda m: "%s servo cover (%s)" % (_SERVO[m[1].lower()], _MAKE[m[2].lower()])),
    (r"V30_Gas_etiqueta_(JR|PROPO)", lambda m: "Throttle servo label (%s)" % _MAKE[m[1].lower()]),
    (r"V30_Gas_alivio_cable", lambda m: "Throttle servo lead strain relief"),
    (r"V44_(Aleron|Flap|Elevador|Timon|Gas)_(?:(?:Der|Izq)_)?laser_(modelo|serie)",
     lambda m: "%s servo laser-etched %s" % (_SERVO[m[1].lower()], "model marking" if m[2] == "modelo" else "serial number")),
    (r"V42_JR_Orejeta_corta_(Aleron|Flap|Elevador|Timon|Gas)_(?:(?:Der|Izq)_)?(Cola|Frente)",
     lambda m: "%s servo mounting ear, %s" % (_SERVO[m[1].lower()], "rear" if m[2] == "Cola" else "front")),
    (r"W08_Cojinete_salida_(Aleron|Flap)", lambda m: "%s servo output bearing" % _SERVO[m[1].lower()]),
    (r"V31_(Elevador|Timon|Aleron|Flap|Gas)_(?:(?:Der|Izq)_)?collar_salida", lambda m: "%s servo output collar" % _SERVO[m[1].lower()]),
    (r"E10_Conector_switch_salida", lambda m: "Switch output connector"),
    (r"E10_Receptor_generico", lambda m: "Generic receiver"),
    (r"E10_Pie_pack", lambda m: "Battery pack foot"),
    (r"E10_Plataforma_pack", lambda m: "Battery pack platform"),
    (r"Hall · salida baja tensi", lambda m: "Hall sensor low-voltage lead to the CDI"),
    (r"Hall · salida con alivio", lambda m: "Hall sensor lead exit with strain relief"),
    # Hinges and trailing edges.
    (r"CA20_Hoja_(Aleron|Flap|Elevador|Timon)", lambda m: "%s CA hinge leaf" % _SERVO[m[1].lower()]),
    (r"P25_Fuga_(Aleron|Flap)", lambda m: "%s trailing edge" % _SERVO[m[1].lower()]),
    (r"V(?:53|97)_M_Puente_balsa_fuga_(centro|lamina_intrados)",
     lambda m: "Centre trailing-edge balsa bridge, %s" % ("top" if m[1] == "centro" else "bottom")),
    (r"V34_Puente_elevadores", lambda m: "Elevator joiner"),
    # Fuselage, covering and gear.
    (r"V32_F_Flanco_(?:Babor|Estribor)_(anterior|asiento)",
     lambda m: "Fuselage flank, %s" % ("front" if m[1] == "anterior" else "at the wing seat")),
    (r"Film retorno (Dorso|Panza anterior|Panza de popa)( preciso)?",
     lambda m: "Covering wrap, %s%s" % ({"Dorso": "top deck", "Panza anterior": "front belly", "Panza de popa": "rear belly"}[m[1]],
                                         ", trimmed" if m[2] else "")),
    (r"Film de corona de F2", lambda m: "Covering over the F2 crown"),
    (r"Filtro · collar torneado (salida|entrada)", lambda m: "Fuel filter %s collar" % ("outlet" if m[1] == "salida" else "inlet")),
    (r"H18_Lengueta_delantera_tapa", lambda m: "Hatch cover front tongue"),
    (r"V51_PACK_Solapa", lambda m: "Battery pack strap flap"),
    (r"Fleje_continuo_HAN(\d+)", lambda m: "Main gear strap, one piece (HAN%s pattern)" % m[1]),
)


def _MUFFLER_PART(text):
    index = re.search(r"\d", text)
    base = re.sub(r" \d$", "", text)
    english = {"Brida de montaje": "mounting flange", "Collar de acceso": "access collar", "Cuello de entrada": "inlet neck",
               "Cámara compacta conformada": "chamber", "Soldadura perimetral TIG": "TIG seam",
               "Tubo de descarga hueco": "outlet pipe"}[base]
    return english + (" " + index.group(0) if index else "")


def _source_rule(name):
    for pattern, caption in SOURCE_RULES:
        match = re.search(pattern, name, re.IGNORECASE)
        if match:
            return caption(match)
    return None


def stem(name):
    """The normalized Spanish name without codes, sides and indices (OVERRIDES keys)."""
    return " ".join(t for t in _tokens(name) if not t.isdigit() and not t.startswith("#"))


def has_side(name):
    """True when the source name carries a side (Izq/Der, Babor/Estribor, _D/_I)."""
    if re.search(r"123MF[LR] \|", name) or re.search(r"V32_M_Cuaderna_[\d.]+_-?1$", name):  # one per side
        return True
    text = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode().lower()
    return any(re.sub(r"\d+$", "", t) in SIDE_TOKENS or t in {"d", "i"}  # "der1": a side glued to an index
               for t in re.split(r"[^a-z0-9]+", re.sub(r"\.\d+$", "", text)))


def _english(tokens):
    words = []
    for token in tokens:
        if token.startswith("="):
            word = token[1:]
        elif token.isdigit():
            word = token
        elif re.search(r"\d", token) or (len(token) <= 3 and token not in GLOSSARY and token not in {"eje", "aro", "rin"}):
            word = token.upper()  # part and drawing codes: CA20, 123MFL, CDI, AFr
        else:
            word = GLOSSARY.get(token, token)
        if word and (not words or words[-1] != word):
            words.append(word)
    return words


UPPER_WING_PREFIX = "BIP · "  # the biplane's upper wing: a copy of the low wing under this prefix
BETWEEN_WINGS = ("Cabaña", "Interplano", "Externo")  # BIP-prefixed parts that carry the upper wing


def label(name, side):
    """English label: hierarchical prefix, then the inverted noun phrase, then indices, then the measured side."""
    if name.startswith(UPPER_WING_PREFIX):
        base = label(name[len(UPPER_WING_PREFIX):], side)
        if name[len(UPPER_WING_PREFIX):].startswith(BETWEEN_WINGS):
            return base  # cabane and interplane struts join the wings; they are not upper-wing parts
        match = re.search(r" \((left|right)\)$", base)
        return (base[:match.start()] + ", upper wing" + match.group(0)) if match else base + ", upper wing"
    ruled = _source_rule(name)
    if ruled is not None:
        return ruled + (" (%s)" % side if side and has_side(name) else "")
    tokens = [t for t in _tokens(name) if t not in FILLERS]
    alpha = [i for i, t in enumerate(tokens) if not t.isdigit()]
    tokens = [t for i, t in enumerate(tokens)
              if not t.startswith("#") or re.search(r"\d", t) or (alpha and i == alpha[-1])]
    digits = [t for t in tokens if t.isdigit()]
    letters = [t[1:] for t in tokens if t.startswith("#")]
    words = [t for t in tokens if not t.isdigit() and not t.startswith("#")]
    key = " ".join(words)
    if key in OVERRIDES:
        caption = OVERRIDES[key]
    else:
        merged, i = [], 0
        while i < len(words):  # fixed multi-word terms become one already-English token
            pair = tuple(words[i:i + 2])
            if pair in PHRASES:
                merged.append("=" + PHRASES[pair]); i += 2
            else:
                merged.append(words[i]); i += 1
        words = merged
        start = 0
        while start < len(words) and words[start] in PARENTS:
            start += 1
        head = next((i for i, t in enumerate(words) if i >= start and t in HEADS), None)
        if head is None:
            english = _english(words)
        else:
            prefix, noun, modifiers = words[:head], words[head], words[head + 1:]
            tail = []
            cut = next((k for k, t in enumerate(modifiers) if t in PREPOSITIONS), None)
            if cut is not None:  # "con labio" -> "with lip", kept after the noun
                tail = [PREPOSITIONS[modifiers[cut]]] + _english(list(reversed(modifiers[cut + 1:])))
                modifiers = modifiers[:cut]
            groups, i = [], 0
            while i < len(modifiers):  # keep "seis ventanas" (six windows) together
                if modifiers[i] in NUMBER_WORDS and i + 1 < len(modifiers):
                    groups.append(modifiers[i:i + 2]); i += 2
                else:
                    groups.append([modifiers[i]]); i += 1
            ordered = [t for group in reversed(groups) for t in group]
            english = _english(prefix) + _english(ordered) + _english([noun]) + tail
            for pair, fixed in MODIFIER_ORDER_FIX.items():
                for k in range(len(english) - 1):
                    if tuple(english[k:k + 2]) == pair:
                        english[k:k + 2] = list(fixed)
        english = [w for w in english if w]
        caption = " ".join(english) if english else name
    if letters:
        caption += " " + " ".join(letters)
    if digits and digits[-1].lstrip("0"):
        caption += " " + digits[-1].lstrip("0")
    caption = caption[0].upper() + caption[1:]
    return caption + (" (%s)" % side if side and has_side(name) else "")


SIDE_THRESHOLD_M = 0.002  # a part this far off the centreline is on a side (used only if its name has a side)


def side_of(x):
    """'left', 'right' or '' from the part's model-frame x (+X is the pilot's right)."""
    return "left" if x < -SIDE_THRESHOLD_M else ("right" if x > SIDE_THRESHOLD_M else "")


def disambiguate(labels):
    """Equal labels (identical source stems) get an ordinal in list order: "Former 1 · 2"."""
    counts, seen, out = {}, {}, []
    for text in labels:
        counts[text] = counts.get(text, 0) + 1
    for text in labels:
        if counts[text] > 1:
            seen[text] = seen.get(text, 0) + 1
            out.append("%s · %d" % (text, seen[text]))
        else:
            out.append(text)
    return out


def pack_labels(rows):
    """Every airframe pack row's label from its source name, geometry side and flags, as the exporter writes it:
    label(), " (added)" for generated parts, spar-web bays counted from the root on each side (the masters number
    them from the tip on one side), then ordinals for equal labels. Rows need source_name, seat and optional added."""
    for row in rows:
        text = label(row["source_name"], side_of(row["seat"][0]))
        if row.get("added"):
            text = re.sub(r" \((left|right)\)$", r", \1", text) + " (added)"
        row["label"] = text
    webs = {}
    for row in rows:
        match = re.match(r"(BIP · )?Larguero([12])_alma_(Der|Izq)_", row["source_name"])
        if match:
            webs.setdefault(match.groups(), []).append(row)
    for (upper, spar, _), group in webs.items():
        for bay, row in enumerate(sorted(group, key=lambda r: abs(r["seat"][0])), start=1):
            side = side_of(row["seat"][0])
            row["label"] = ("%s spar web, bay %d" % ("Main" if spar == "1" else "Rear", bay) + (", upper wing" if upper else "")
                            + (" (%s)" % side if side else ""))
    for row, text in zip(rows, disambiguate([r["label"] for r in rows])):
        row["label"] = text


# Part metadata (material, process, standard) as the delivery records it, in English. Grades and standards stay.
METADATA = {
    "acero 8.8 zincado": "steel, property class 8.8, zinc plated",
    "acero 200 HV zincado": "steel 200 HV, zinc plated",
    "acero clase 8 zincado": "steel, property class 8, zinc plated",
    "acero 10.9 zincado": "steel, property class 10.9, zinc plated",
    "42CrMo4 templado y revenido": "42CrMo4, quenched and tempered",
    "acero C15 niquelado": "C15 steel, nickel plated",
    "16MnCr5 cementado y rectificado": "16MnCr5, case-hardened and ground",
    "aleación pesada W-Ni-Fe (tipo Densimet 18)": "tungsten heavy alloy W-Ni-Fe (Densimet 18 type)",
    "fibra celulosa-NBR 0.4 mm": "cellulose fibre-NBR, 0.4 mm",
    "acero DC04": "DC04 steel", "acero DC04 cromado": "DC04 steel, chrome plated",
    "NBR con armadura": "reinforced NBR", "cobre Cu-ETP recocido": "Cu-ETP copper, annealed",
    "alúmina Al2O3 96 %": "alumina Al2O3 96 %", "acero inoxidable 1.4301": "stainless steel 1.4301",
    "acero inoxidable 1.4310": "stainless steel 1.4310", "latón CuZn39Pb3": "brass CuZn39Pb3",
    "latón CuZn39Pb3 niquelado": "brass CuZn39Pb3, nickel plated",
    "EN AC-46000 (AlSi9Cu3(Fe), ADC12)": "EN AC-46000 die-cast aluminium (AlSi9Cu3(Fe), ADC12)",
    "EN AC-46000 (ADC12)": "EN AC-46000 die-cast aluminium (ADC12)",
    "EN AC-42100 (AlSi7Mg0.3, A356-T6)": "EN AC-42100 cast aluminium (AlSi7Mg0.3, A356-T6)",
    "fibra aramida-NBR 0.4 mm": "aramid fibre-NBR, 0.4 mm", "fibra aramida-NBR 0.3 mm": "aramid fibre-NBR, 0.3 mm",
    "grafito expandido con alma de acero 0.4 mm": "expanded graphite with steel core, 0.4 mm",
    "AA 4032-T6 (Al-Si12 hipereutéctico)": "AA 4032-T6 (hypereutectic Al-Si12)",
    "acero de muelles C75S": "C75S spring steel", "acero de muelles inox 1.4310": "stainless spring steel 1.4310",
    "fundición gris aleada, flanco cromado": "alloyed grey cast iron, chrome-plated flank",
    "PA66-GF30": "PA66-GF30 (glass-filled nylon)", "PA66-GF30 (aislante térmico)": "PA66-GF30 (thermal insulator)",
    "epoxi-vidrio G10 0.35 mm": "G10 glass-epoxy, 0.35 mm", "AA 7075-T6": "AA 7075-T6 aluminium",
    "AA 6061-T6": "AA 6061-T6 aluminium", "100Cr6 (AISI 52100)": "100Cr6 bearing steel (AISI 52100)",
    "silicona con trenza de cobre": "silicone with copper braid", "NBR-tejido 0.4 mm": "fabric-reinforced NBR, 0.4 mm",
    "NBR-tejido 0.3 mm": "fabric-reinforced NBR, 0.3 mm", "C45 estirado": "C45 steel, cold drawn",
    "NdFeB N42 niquelado": "NdFeB N42 magnet, nickel plated", "FKM con armadura de acero": "FKM with steel insert",
    "silicona con conductor de cobre de 7 mm": "silicone with 7 mm copper conductor",
    "latón niquelado con supresor de 5 kΩ": "nickel-plated brass with 5 kΩ suppressor",
    "contrachapado de abedul 6,35 mm (1/4\")": "birch plywood 6.35 mm (1/4 in)",
    "contrachapado de abedul 3,2 mm (1/8\")": "birch plywood 3.2 mm (1/8 in)",
    "caja de PA66 con electrónica encapsulada": "PA66 case with potted electronics", "haya laminada": "laminated beech",
    "estampado en frío, rosca laminada": "cold headed, rolled thread", "troquelada": "stamped",
    "rodamiento rígido de bolas": "deep-groove ball bearing", "mecanizado": "machined",
    "torneado y laminado": "turned and rolled", "sinterizado, prensado en el contrapeso": "sintered, pressed into the counterweight",
    "estampado en frío": "cold headed", "inyectado": "injection moulded",
    "forjado; brazos con alojamientos H7 para muñequillas prensadas": "forged; webs with H7 bores for pressed crankpins",
    "jaula de chapa estampada y remachada": "stamped and riveted sheet-metal cage", "obturación 2RS": "2RS sealed",
    "torneado": "turned", "forjada, ojos rectificados, recubrimiento de cobre": "forged, ground eyes, copper coated",
    "rodillos de agujas con jaula": "caged needle rollers", "arandela de estanqueidad": "sealing washer",
    "sinterizada": "sintered", "estampado y remachado": "stamped and riveted",
    "fundición a presión, caras de junta y alojamientos mecanizados": "die cast, gasket faces and bores machined",
    "muñequilla prensada H7/s6": "crankpin pressed H7/s6",
    "fundición en coquilla, camisa con Nikasil (Ni-SiC)": "permanent-mould cast, Nikasil (Ni-SiC) bore",
    "forjado y mecanizado": "forged and machined", "tubo rectificado": "ground tube", "alambre conformado": "formed wire",
    "pasador antigiro del segmento, prensado": "ring anti-rotation pin, pressed", "cortado": "cut",
    "torneada, cara fresada a 2,24°": "turned, face milled at 2.24°",
    "torneado CNC, caras de llave fresadas, pie a 2,24°, anodizado tipo II gris": "CNC turned, milled wrench flats, 2.24° foot, grey type II anodized",
    "ISO 7380, rosca laminada": "ISO 7380, rolled thread", "mecanizado, anodizado azul": "machined, blue anodized",
    "fundición a presión, venturi mecanizado": "die cast, machined venturi", "membrana de la bomba": "pump diaphragm",
    "membrana de la cámara de dosificación": "metering chamber diaphragm", "estampado": "stamped",
    "alambre enrollado": "wound wire", "DIN 6885 A": "DIN 6885 A", "sinterizado": "sintered", "retén de labio": "lip seal",
    "mecanizado, anodizado negro": "machined, black anodized", "cable de alta tensión": "high-tension lead",
    "capuchón apantallado": "shielded plug cap", "bote soldado, brida mecanizada": "welded can, machined flange",
    "torneado, anodizado azul": "turned, blue anodized", "cortado (estructura del avión)": "cut (airframe structure)",
    "módulo CDI": "CDI module", "hélice 26x10 mecanizada y barnizada": "26x10 propeller, machined and varnished",
    "pegado con epoxi detrás del cortafuegos": "epoxy-bonded behind the firewall",
    "ISO 8673 M10x1.25 - 8 (latón niquelado)": "ISO 8673 M10x1.25 - 8 (nickel-plated brass)",
}


def metadata(text):
    """English rendering of a part's material, process or standard text; unknown text is returned unchanged."""
    if not isinstance(text, str):
        return text
    return METADATA.get(text, text)


# XPL-09: short explanations for the part card, by engine assembly and by airframe system. Explanatory text from
# general RC and two-stroke practice; nothing here is measured from the models.
NOTES_SOURCE = "Explanatory text from general RC and two-stroke practice; not measured from the model."
ENGINE_NOTES = {
    "crankcase": "The two halves carry the crankshaft on ball bearings and form the sealed chamber the pistons pump: "
                 "each upstroke draws mixture in through the reed valve, each downstroke pushes it up the transfer ports.",
    "rotating": "Opposed pistons move out and in together on crankpins 180° apart, so both cylinders fire at once. "
                "Needle bearings carry the connecting rods; the counterweights balance the crank.",
    "cylinders": "Nikasil-plated bores with intake, transfer and exhaust ports that the piston uncovers in turn. "
                 "Each cylinder has its own spark plug and exhaust gasket.",
    "intake": "The reed valve opens when crankcase pressure falls below the intake and closes as the pistons descend; "
              "the stop limits how far the petals lift.",
    "carburettor": "A diaphragm carburettor: crankcase pulses drive the pump diaphragm, which lifts fuel through the "
                   "inlet screen. When the engine draws air through the venturi, the metering diaphragm opens the inlet "
                   "needle through its lever. The H and L needles set the mixture; the throttle and choke are butterflies.",
    "ignition": "A Hall sensor sees the flywheel magnet pass and the CDI module fires both plugs through the high-tension "
                "leads, a little before the pistons reach the top.",
    "exhaust": "Each cylinder exhausts into its own muffler through a gasket.",
    "mount": "Standoffs carry the engine ahead of the firewall at the airframe's thrust line.",
    "propeller": "The hub is keyed to the crankshaft; the spinner and backplate clamp the propeller.",
}
SYSTEM_NOTES = {
    "structure": "Built-up balsa and plywood. In the wing the ribs hold the airfoil shape, the main and rear spars with "
                 "their vertical-grain shear webs carry the bending, and the leading-edge sheeting closes a D-tube with "
                 "the main spar that stops the wing twisting. The fuselage is a lite-ply box of sides, formers and "
                 "doublers; the plywood firewall carries the engine on through-bolts with a backing plate.",
    "covering": "Heat-shrink film stretched over the frame: it carries the colour and closes the lifting surfaces.",
    "controls": "Each surface has its own servo. The servo arm turns, a pushrod and clevis carry the motion to the horn, "
                "and the horn turns the surface on its hinges.",
    "radio": "Receiver, battery, switch and harness: the receiver drives the servos and the throttle from the transmitter.",
    "fuel": "Tank with a weighted clunk that follows the fuel, a feed line to the carburettor and vent and fill lines.",
    "engine": "GP123 twin: open the engine tab for its parts and its operation.",
    "propeller": "The propeller turns with the crankshaft.",
    "gear": "Main gear and wheels take the landing loads; the tailwheel steers with the rudder.",
}


# XPL-07: the path fuel takes, in order, for the explorer's illustrative fuel-path animation.
FLOW_SOURCE = ("Illustrative: the order fuel passes these parts; timing and quantity are not simulated. "
               "General diaphragm-carburettor practice.")
ENGINE_FUEL_PATH = (
    "carburador_racor", "wj71_r6_tamiz_de_entrada", "wj71_diafragma_de_bomba", "carburador_membrana",
    "wj71_r6_aguja_de_entrada", "wj71_r6_palanca_de_dosificacion", "wj71_diafragma_de_dosificacion",
    "carburador_membrana_dosif", "wj71_r7_inserto_del_surtidor_principal", "carburador_cuerpo", "carburador_admision",
    "junta_adm_3", "valvula_laminas_base", "valvula_laminas_petalo_n", "valvula_laminas_petalo_p", "carter_delantero",
)
AIRFRAME_FUEL_PATH = (
    "v264_tanque_combustible_al_50", "v264_columna_liquida_pescante_sumergido", "v29_pescante_lastrado",
    "v29_tubo_laton_alimentacion", "v264_columna_liquida_tanque_filtro", "v29_alimentacion_tanque_a_filtro",
    "v29_filtro_racor_0", "v29_filtro_cuerpo", "v29_filtro_racor_1", "v264_columna_liquida_filtro_carburador",
    "v29_alimentacion_filtro_a_carburador", "v29_pasamuros_alimentacion", "gp123_carburador_racor",
    "gp123_carburador_membrana", "gp123_carburador_membrana_dosif", "gp123_carburador_cuerpo",
    "gp123_carburador_admision", "gp123_valvula_laminas_petalo_n", "gp123_valvula_laminas_petalo_p",
)


def flows(path, part_ids):
    """The pack's flow list: the fuel path restricted to parts this pack has, in order."""
    present = [p for p in path if p in part_ids]
    return [{"id": "fuel", "label": "Fuel path", "parts": present, "source": FLOW_SOURCE}] if len(present) >= 2 else []
