"""Bind the Blender assemblies before the flight GLB consolidates meshes."""

ASSEMBLIES = {
    "wing_L": "wing_left",
    "wing_R": "wing_right",
    # The manifest uses whole sections. The crash binder subdivides moving
    # parts only after the importer has checked the complete hierarchy.
    "aileron_L_hinge": "wing_left",
    "aileron_R_hinge": "wing_right",
    "elevator_hinge": "horizontal_tail",
    "rudder_hinge": "vertical_tail",
    "gear": "gear",
    "wheel_L": "gear",
    "wheel_R": "gear",
    "wheel_tail": "gear",
    "motor": "engine",
    "cowling": "engine",
    "propeller": "propeller",
    "hatch": "canopy",
}


def assign_sections(gltf: dict) -> None:
    """Keep each drive with its mount. The fixed tail has no assembly roots."""
    nodes = gltf["nodes"]
    seen = set()

    def visit(node, section):
        name = node["name"]
        if name in ASSEMBLIES:
            seen.add(name)
            section = ASSEMBLIES[name]
        elif section == "core":
            if name.startswith(("Stabilizer •", "Hinge barrel", "Hinge plate", "Elevator bearing")):
                section = "horizontal_tail"
            elif name.startswith(("Fin •", "Rudder knuckle", "Rudder hinge leaf")):
                section = "vertical_tail"
        node.setdefault("extras", {})["openrc_section"] = section
        for child in node.get("children", ()):
            visit(nodes[child], section)

    visit(next(node for node in nodes if node["name"] == "airplane"), "core")
    if missing := ASSEMBLIES.keys() - seen:
        raise ValueError(f"Missing Impulso XL assemblies {sorted(missing)}")
