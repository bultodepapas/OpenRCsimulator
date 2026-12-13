"""Pose and reduce the admitted static HX-700 exterior for the Club workbench."""
import io
import json
import math
from pathlib import Path
import struct
import subprocess
import tempfile

from PIL import Image


def unpack(data):
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), bytearray(data[28 + size:])


def pack(doc, data):
    doc["buffers"] = [{"byteLength": len(data)}]
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    data += bytes(-len(data) % 4)
    return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON")
            + header + struct.pack("<I4s", len(data), b"BIN\0") + data)


def bake(root, mat_glb, tier, gltfpack):
    version = subprocess.check_output([gltfpack, "-v"], stderr=subprocess.STDOUT, text=True).strip()
    if version != "gltfpack 0.25":
        raise ValueError(f"Club equipment requires gltfpack 0.25, found {version}")
    doc, data = unpack((root / "app/assets/aircraft/hx-700/hx-700.glb").read_bytes())
    nodes = {node["name"]: node for node in doc["nodes"]}
    body = nodes["HX-700"]
    hidden = {"Electronica", "Bateria_12S", "Motor_12S"}
    if tier < 2:
        hidden.add("Tornilleria")
    if tier == 0:
        hidden.update({"Servos_Ciclicos", "Modulo_Transmision"})
    body["children"] = [n for n in body["children"] if doc["nodes"][n]["name"] not in hidden]
    for name in hidden:
        nodes[name].pop("mesh")
    body.pop("extras", None)
    # Match the accepted bench mat and stopped rotor span, height and sweep.
    length = .852 / .942
    height = (.433 - .01) / .345
    body.update(scale=[length, height, 1], translation=[0, .01, 0])
    q = math.sqrt(.5)
    nodes["Pivote_Rotor_Principal"].update(rotation=[0, q, 0, q], scale=[0.82, 1, 1 / length])
    nodes["Pivote_Rotor_Cola"].update(rotation=[q, 0, 0, q], scale=[1, 1, .1065 / (.1474 * height)])
    nodes["Pivote_Rotor_Cola"]["translation"][2] -= .036

    # Lift the tail about the boom socket so the stationary tail rotor sweeps its
    # existing contact box; this also keeps the gearbox, pushrod and fin together.
    rear = {"Botalon_Carbono", "Caja_Cola", "Aleta_Vertical", "Servo_Cola_y_Varilla",
            "Soportes_Botalon", "Pivote_Rotor_Cola"}
    rear_nodes = [i for i in body["children"] if doc["nodes"][i]["name"] in rear]
    angle = -math.asin((.276 - (.01 + height*.197)) / (height*(.942-.11)))
    c, s = math.cos(angle), math.sin(angle)
    x, y = -.11, .197
    doc["nodes"].append(dict(children=rear_nodes, rotation=[0, 0, math.sin(angle/2), math.cos(angle/2)],
                             translation=[x-(c*x-s*y), y-(s*x+c*y), 0]))
    body["children"] = [i for i in body["children"] if i not in rear_nodes] + [len(doc["nodes"])-1]

    # Bake the installed factory finish into the distributable scenery asset.
    # No flight-model builder, skin loader or animated scene is needed in the field.
    mats = {m["name"]: m for m in doc["materials"]}
    doc["images"] = []
    doc["textures"] = []
    paint = root / "app/assets/vehicle-paints/hx-700"
    limits = (256, 512, 1024)
    def texture(name):
        with Image.open(paint / name) as im:
            size = (512, 1024, 1536)[tier] if name == "original_canopy.png" else limits[tier]
            im.thumbnail((size, size), Image.Resampling.LANCZOS)
            out = io.BytesIO()
            im.convert("RGB").save(out, "PNG", optimize=False)
        raw = out.getvalue()
        data.extend(bytes(-len(data) % 4))
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=len(raw)))
        data.extend(raw)
        doc["images"].append(dict(name=Path(name).stem, mimeType="image/png", bufferView=len(doc["bufferViews"]) - 1))
        doc["textures"].append(dict(source=len(doc["images"]) - 1))
        return {"index": len(doc["textures"]) - 1}

    for name, file, metallic, rough in [
        ("Pintura_Carenado", "original_canopy.png", 0, .3),
        ("Pintura_Botalon", "original_boom.png", .13, .32),
        ("Pala_Carbono", "factory_main_blade_albedo.png", .1, .35),
    ]:
        mats[name]["pbrMetallicRoughness"] = dict(baseColorTexture=texture(file), metallicFactor=metallic, roughnessFactor=rough)
    carbon = mats["Fibra_de_Carbono"]["pbrMetallicRoughness"]
    carbon.update(baseColorFactor=[.035, .044, .049, 1], roughnessFactor=.4)
    doc["materials"].append(dict(name="Tail blades", pbrMetallicRoughness=dict(
        baseColorTexture=texture("factory_tail_blade_albedo.png"), metallicFactor=.1, roughnessFactor=.35)))
    for name in ("Pala_Cola_A", "Pala_Cola_B"):
        for prim in doc["meshes"][nodes[name]["mesh"]]["primitives"]:
            if doc["materials"][prim["material"]]["name"] == "Pala_Carbono":
                prim["material"] = len(doc["materials"]) - 1

    if tier == 0:
        # Replace untextured hardware with one vertex-coloured finish before
        # gltfpack merges the posed frame, skids, head and linkage.
        finish = len(doc["materials"])
        doc["materials"].append(dict(name="Fittings", pbrMetallicRoughness=dict(metallicFactor=.28, roughnessFactor=.45)))
        for mesh in doc["meshes"]:
            for prim in mesh["primitives"]:
                pbr = doc["materials"][prim["material"]]["pbrMetallicRoughness"]
                if "baseColorTexture" in pbr:
                    continue
                tint = bytes(round(255*x) for x in pbr["baseColorFactor"])
                attrs = prim["attributes"]
                n = doc["accessors"][attrs["POSITION"]]["count"]
                data.extend(bytes(-len(data) % 4))
                doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=n*4))
                data.extend(tint*n)
                attrs["COLOR_0"] = len(doc["accessors"])
                doc["accessors"].append(dict(bufferView=len(doc["bufferViews"])-1, count=n,
                                             type="VEC4", componentType=5121, normalized=True))
                prim["material"] = finish
    with tempfile.TemporaryDirectory() as working:
        src, dst = (Path(working) / x for x in ("posed.glb", "bench.glb"))
        src.write_bytes(pack(doc, data))
        subprocess.run([gltfpack, "-i", str(src), "-o", str(dst), "-si", ("0.056", "0.27", "0.86")[tier],
                        "-se", ("0.012", "0.002", "0.0007")[tier], "-noq"], check=True)
        result = dst.read_bytes()
    cooked, cooked_data = unpack(result)
    instances = [n for n in cooked["nodes"] if "mesh" in n]
    if not instances or any(set(n) - {"mesh", "name"} for n in instances):
        raise ValueError(f"Expected one transform-baked bench mesh, found {instances}")
    primitives = [p for n in instances for p in cooked["meshes"][n["mesh"]]["primitives"]]
    # The slim graduations on the mat must survive even the coarsest aircraft reduction.
    mat, mat_data = unpack(mat_glb)
    cooked_data.extend(bytes(-len(cooked_data) % 4))
    offset = len(cooked_data)
    first_view = len(cooked["bufferViews"])
    first_access = len(cooked["accessors"])
    for view in mat["bufferViews"]:
        cooked["bufferViews"].append(dict(view, byteOffset=offset + view.get("byteOffset", 0)))
    cooked_data.extend(mat_data)
    for a in mat["accessors"]:
        cooked["accessors"].append(dict(a, bufferView=a["bufferView"] + first_view))
    prim = mat["meshes"][0]["primitives"][0]
    cooked["materials"].append(dict(name="Work mat", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=.91)))
    primitives.append(dict(attributes={key: v + first_access for key, v in prim["attributes"].items()},
                           indices=prim["indices"] + first_access, material=len(cooked["materials"]) - 1))
    cooked["meshes"] = [dict(name="HX-700 on mat", primitives=primitives)]
    cooked["nodes"] = [dict(name="Bench helicopter", mesh=0)]
    cooked["scenes"] = [dict(nodes=[0])]
    return pack(cooked, cooked_data)
