"""Packed print sheets, oriented wood fibre and woven carbon for Blender."""
from math import pi

import bpy
import drive

import workshop as g

PALETTE = {
    "balsa": "ffd996", "birch": "efb96f", "oak": "be7339", "edge": "844321",
    "walnut": "69351f", "carbon": "292e3c", "steel": "838999", "alloy": "b6bdc7",
    "chrome": "e5ebfa", "black": "1c202c", "rubber": "242431", "copper": "dc732d",
    "gold": "ffb83c", "red": "eb1232", "orange": "ff6022", "ivory": "fffaf0",
    "navy": "081735", "teal": "026588", "cyan": "0ddce7", "amber": "ffb334",
    "smoke": "473023", "led": "fff0cd", "slate": "202735"
}


def linear(code):
    return tuple(((int(code[i:i+2], 16)/255+.055)/1.055)**2.4 for i in (0, 2, 4)) + (1,)


def set_up(directory):
    for name, hexcode in PALETTE.items():
        m = g.materials[name] = bpy.data.materials.new(name)
        p = m.node_tree.nodes.get("Principled BSDF")
        m.diffuse_color = p.inputs["Base Color"].default_value = linear(hexcode)
        metal = name in {"alloy", "steel", "chrome", "gold", "copper"}
        gloss = name in {"red", "teal", "ivory", "navy", "cyan", "carbon", "orange"}
        p.inputs["Roughness"].default_value = .23 if metal or gloss else .53
        p.inputs["Metallic"].default_value = .86 if metal else .08
        if gloss:
            p.inputs["Coat Weight"].default_value = .36
        if name == "smoke":
            p.inputs["Roughness"].default_value = .135
            p.inputs["Metallic"].default_value = .27
            p.inputs["Coat Weight"].default_value = .55
            p.inputs["Alpha"].default_value = .44
            m.diffuse_color[3] = .44
        if name == "led":
            p.inputs["Emission Color"].default_value = linear("ffe1ad")
            p.inputs["Emission Strength"].default_value = 4
    for name in ("port", "starboard", "upper", "checks", "tail", "equipment"):
        m = g.materials[name] = bpy.data.materials.new("Print • "+name)
        m.diffuse_color = linear("eb1232")
        n = m.node_tree
        p = n.nodes.get("Principled BSDF")
        tex = n.nodes.new("ShaderNodeTexImage")
        tex.location = (-500, 320)
        tex.image = bpy.data.images.load(str(directory / (name+".png")))
        tex.image.pack()
        tex.extension = "EXTEND"
        n.links.new(tex.outputs["Color"], p.inputs["Base Color"])
        if name != "equipment":
            n.links.new(tex.outputs["Alpha"], p.inputs["Alpha"])
        p.inputs["Metallic"].default_value = .065
        p.inputs["Roughness"].default_value = .245
        p.inputs["Coat Weight"].default_value = .28


def grain():
    # Retain simple fallback colors for the interchange file.
    for name in ("port", "starboard", "upper", "checks", "tail"):
        tree = g.materials[name].node_tree
        mix = tree.nodes.new("ShaderNodeMixShader")
        mix.inputs[0].default_value = .32 if name in ("port", "starboard") else .19
        mix.location = (365, 300)
        thin = tree.nodes.new("ShaderNodeBsdfTranslucent")
        thin.location = (0, -480)
        dest = tree.nodes["Material Output"]
        dest.location = (620, 300)
        tree.links.new(tree.nodes["Image Texture"].outputs["Color"], thin.inputs["Color"])
        tree.links.new(tree.nodes["Principled BSDF"].outputs[0], mix.inputs[1])
        tree.links.new(thin.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], dest.inputs["Surface"])
    variants = {}
    wood = {"birch", "oak", "balsa", "walnut", "edge", "carbon"}
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or not any(m.name in wood for m in ob.data.materials):
            continue
        blade = "Laminated blade" in ob.name
        span = [max(c[i] for c in ob.bound_box)-min(c[i] for c in ob.bound_box) for i in range(3)]
        axis = span.index(max(span))
        if blade:
            axis = 2
        for slot, base in enumerate(ob.data.materials):
            if base.name not in wood:
                continue
            key = base.name, axis, blade
            if key in variants:
                ob.data.materials[slot] = variants[key]
                continue
            m = variants[key] = base.copy()
            m.name = base.name + " • grain " + ("prop" if blade else "XYZ"[axis])
            tree = m.node_tree
            def add(kind, x, y):
                n = tree.nodes.new("ShaderNode"+kind)
                n.location = (x, y)
                return n
            link = tree.links.new
            p = tree.nodes.get("Principled BSDF")
            tc = add("TexCoord", -1200, 300)
            mapping = add("Mapping", -1000, 300)
            coords = tc.outputs["Object"]
            if blade:
                tc.location.x -= 260
                orient = add("VectorRotate", -1230, 300)
                orient.rotation_type = 'Y_AXIS'
                orient.inputs["Angle"].default_value = drive.BLADE-pi/2
                link(coords, orient.inputs["Vector"])
                coords = orient.outputs["Vector"]
                p.inputs["Coat Weight"].default_value = .45
                p.inputs["Coat Roughness"].default_value = .2
            link(coords, mapping.inputs["Vector"])
            carbon = base.name == "carbon"
            if carbon:
                mapping.inputs["Rotation"].default_value = (.7, .0, .72)
                tex = add("TexChecker", -770, 300)
                tex.inputs["Scale"].default_value = 680
            else:
                mapping.inputs["Scale"].default_value = [35 if i == axis else 625 for i in range(3)]
                tex = add("TexNoise", -770, 300)
                tex.inputs["Scale"].default_value = 1
                tex.inputs["Detail"].default_value = 3
                tex.inputs["Distortion"].default_value = .28
            link(mapping.outputs[0], tex.inputs["Vector"])
            ramp = add("ValToRGB", -515, 285)
            for i, stop in enumerate(ramp.color_ramp.elements):
                stop.position = (.28, .72)[i]
                k = (.35, 1.3)[i] if carbon else (.61, 1.13)[i]
                stop.color = [min(1, v*k) for v in m.diffuse_color[:3]]+[1]
            link(tex.outputs["Fac"], ramp.inputs["Fac"])
            link(ramp.outputs[0], p.inputs["Base Color"])
            bump = add("Bump", -485, -70)
            bump.inputs["Strength"].default_value = .15
            bump.inputs["Distance"].default_value = .00012
            link(tex.outputs["Fac"], bump.inputs["Height"])
            link(bump.outputs[0], p.inputs["Normal"])
            ob.data.materials[slot] = m
