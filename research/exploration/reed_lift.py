"""Carry the clamped GP123 reeds through the rigid-part exploration exporters."""
from mathutils import Matrix


def is_leaf(obj):
    keys = obj.data.shape_keys
    return keys is not None and "Reed lift" in keys.key_blocks


def attach(obj, copy, transform):
    """After centring the copy, restore both poses in its local frame.

    The evaluated mesh can already be partway through a stroke. Read the
    absolute key positions and leave the exported weight at zero for Godot.
    """
    if not is_leaf(obj):
        return
    keys = obj.data.shape_keys.key_blocks
    if len(copy.data.vertices) != len(keys["Seated"].data):
        raise ValueError("Reed topology changed during export: " + obj.name)
    local = Matrix.Translation(-copy.location) @ transform
    for source, target in (("Seated", "Basis"), ("Reed lift", "ReedLift")):
        key = copy.shape_key_add(name=target, from_mix=False)
        for point, original in zip(key.data, keys[source].data):
            point.co = local @ original.co
    copy.data.update()
