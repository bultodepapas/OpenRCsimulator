"""Check rigid link lengths and steering in an opened Blender master."""
from math import radians
import bpy
from mathutils import Vector


def inspect():
    objs = bpy.context.scene.objects
    links = [o for o in objs if "eye_distance_mm" in o]
    spans = [o for o in objs if "span_length" in o]
    assert len(links) == 3 and len(spans) == 4
    inputs = [objs[n] for n in ("aileron_L_hinge", "aileron_R_hinge", "elevator_hinge", "rudder_hinge")]
    original = [o.rotation_euler.copy() for o in inputs]
    error = 0
    try:
        for angle in range(-55, 56):
            for i, ob in enumerate(inputs):
                ob.rotation_euler["XYZ".index(ob["axis"])] = radians(-angle if i == 1 else angle)
            bpy.context.view_layer.update()
            for ob in links:
                length = ob["eye_distance_mm"]
                eye = ob.constraints[0].target
                end = ob.matrix_world @ Vector((0, -length*.001, 0))
                err = (eye.matrix_world.translation - end).length*1000
                assert err < .005, (ob.name, angle, err)
                error = max(err, error)
            for ob in spans:
                anchor = ob.constraints[0].target
                end = ob.matrix_world @ Vector((0, ob["span_length"], 0))
                err = (anchor.matrix_world.translation-end).length*1000
                assert err < .005, (ob.name, angle, err)
                error = max(err, error)
            assert abs(objs["tail_steer"].rotation_euler.z-radians(angle)) < 1e-5
    finally:
        for ob, rotation in zip(inputs, original):
            ob.rotation_euler = rotation
        bpy.context.view_layer.update()
    print(f"111 angles, three rods and four cable spans, maximum endpoint error {error:.6f} mm. Steering synchronized.")


inspect()
