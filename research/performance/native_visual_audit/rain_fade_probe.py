"""Compare full rain vertex programs before rasterization using EGL transform feedback."""
from __future__ import annotations

import argparse
import ctypes as C
from dataclasses import asdict, dataclass, replace
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/graphics"))
from shader_math_probe import OffscreenGL

WIDTH_ONLY = "9ae0369d9029e4b82cf73ee765ecacee9a0a07a5"
SHADER = "app/render/lens/rain_streaks.gdshader"
WIDTH_ONLY_SHA256 = "0bb41aad913de9902f27f92e02b17530ffda07191b2a094d7f3a1ab0c6e4ef31"
# Each feedback record is (clip.xyzw, fade, uv.xy, ordinal, diagnostic center.xyz, distance).
RECORD = struct.Struct("=12f")
CORNERS = ((0., 0.), (1., 0.), (0., 1.), (1., 1.))
UINT = C.c_uint
INT = C.c_int
PTR = C.c_void_p


def sha(data):
    return hashlib.sha256(data).hexdigest()


def float32(value):
    return struct.unpack("=f", struct.pack("=f", value))[0]


def adjacent(value, step):
    bits, = struct.unpack("=I", struct.pack("=f", value))
    return struct.unpack("=f", struct.pack("=I", bits + step))[0]


@dataclass(frozen=True)
class Case:
    name: str
    count: int = 4032
    box: tuple = (36., 24., 36.)
    center: tuple = (0., 0., 0.)
    travel: tuple = (0., 0., 0.)
    eye: tuple = (0., 0., 0.)
    fall: tuple = (0., -5.199999809265137, 0.)
    camera_velocity: tuple = (0., 0., 0.)
    yaw: float = 0.
    near_fade: float = 1.2
    far_fade: float = 16.56
    expected_distance: float | None = None
    expected_positive: bool | None = None


def vertex_source(godot):
    # Preserve the complete helper and vertex bodies. Only the engine declarations,
    # instance/vertex plumbing and output capture are supplied by this wrapper.
    if godot.count("void vertex()") != 1 or godot.count("void fragment()") != 1:
        raise ValueError("Unexpected rain shader structure")
    helpers = godot[godot.index("uint lowbias32("):godot.index("void fragment()")]
    vertex = helpers[helpers.index("void vertex()"):]
    centre = re.search(r"uint id = uint\(INSTANCE_ID\);.*?vec3 p = [^;]+;", vertex, re.S)
    if not centre:
        raise ValueError("No production world-space drop center for distance diagnostics")
    # The width-only version calculates velocity before p. It reads fall_velocity,
    # already supplied below. The separate diagnostic never modifies vertex().
    uniforms = re.findall(r"^uniform (float|vec[234]) (\w+)\s*=", godot, re.M)
    declarations = "\n".join(f"uniform {kind} {name};" for kind, name in uniforms)
    return """#version 330 core
#define INSTANCE_ID gl_InstanceID
uniform mat4 VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX;
uniform vec2 VIEWPORT_SIZE;
uniform vec3 CAMERA_POSITION_WORLD;
vec3 VERTEX;
vec4 POSITION;
float fade;
vec2 streak_uv;
out vec4 clip_result, fade_uv_order, center_distance;
""" + declarations + "\n" + helpers + "\nvec3 actual_center() {\n" + centre.group() + """
    return p;
}
void main() {
    float invalid = uintBitsToFloat(0x7fc00000u);
    POSITION=vec4(invalid); streak_uv=vec2(invalid); fade=invalid;
    VERTEX=vec3(vec2(gl_VertexID & 1,(gl_VertexID >> 1) & 1)-0.5,0.0);
    vertex();
    clip_result=POSITION;
    fade_uv_order=vec4(fade,streak_uv,float(1+4*gl_InstanceID+gl_VertexID));
    vec3 center=actual_center();
    center_distance=vec4(center,length(CAMERA_POSITION_WORLD-center));
    gl_Position=POSITION;
}
"""


def program(gl, source):
    shader = gl.shader(0x8B31, source)
    value = gl.gl("glCreateProgram", UINT)()
    gl.gl("glAttachShader", None, UINT, UINT)(value, shader)
    names = (C.c_char_p * 3)(b"clip_result", b"fade_uv_order", b"center_distance")
    gl.gl("glTransformFeedbackVaryings", None, UINT, INT, C.POINTER(C.c_char_p), UINT)(
        value, 3, names, 0x8C8C)  # GL_INTERLEAVED_ATTRIBS
    gl.gl("glLinkProgram", None, UINT)(value)
    linked = INT()
    gl.gl("glGetProgramiv", None, UINT, UINT, C.POINTER(INT))(value, 0x8B82, C.byref(linked))
    gl.gl("glDeleteShader", None, UINT)(shader)
    if not linked.value:
        log = C.create_string_buffer(8192)
        gl.gl("glGetProgramInfoLog", None, UINT, INT, PTR, PTR)(value, len(log), None, log)
        raise RuntimeError(log.value.decode())
    return value


def matrices(case, sign, rd):
    # Column-major matrices for a 50-degree perspective camera looking along local -Z.
    c, s = math.cos(case.yaw), math.sin(case.yaw)
    x, y, z = case.eye
    view = [c,0,s,0, 0,1,0,0, -s,0,c,0, -c*x+s*z,-y,-s*x-c*z,1]
    inverse = [c,0,-s,0, 0,1,0,0, s,0,c,0, x,y,z,1]
    near, far = .03, 21000.
    focal = 1/math.tan(math.radians(25))
    zz = near/(far-near) if rd else (far+near)/(far-near)
    wz = (1 if rd else 2)*near*far/(far-near)
    projection = [focal/(16/9),0,0,0, 0,sign*focal,0,0, 0,0,zz,-1, 0,0,wz,0]
    return {"VIEW_MATRIX": view, "INV_VIEW_MATRIX": inverse, "PROJECTION_MATRIX": projection}


class Feedback:
    def __init__(self, gl):
        self.gl = gl
        self.buffer, self.framebuffer, self.renderbuffer = UINT(), UINT(), UINT()
        for kind, target in (("Buffers", self.buffer), ("Framebuffers", self.framebuffer),
                             ("Renderbuffers", self.renderbuffer)):
            gl.gl("glGen"+kind, None, INT, C.POINTER(UINT))(1, C.byref(target))
        gl.gl("glBindFramebuffer", None, UINT, UINT)(0x8D40, self.framebuffer)
        gl.gl("glBindRenderbuffer", None, UINT, UINT)(0x8D41, self.renderbuffer)
        gl.gl("glRenderbufferStorage", None, UINT, UINT, INT, INT)(0x8D41, 0x8058, 1, 1)
        gl.gl("glFramebufferRenderbuffer", None, UINT, UINT, UINT, UINT)(
            0x8D40, 0x8CE0, 0x8D41, self.renderbuffer)
        if gl.gl("glCheckFramebufferStatus", UINT, UINT)(0x8D40) != 0x8CD5:
            raise RuntimeError("Incomplete probe framebuffer")
        gl.gl("glEnable", None, UINT)(0x8C89)  # GL_RASTERIZER_DISCARD

    def close(self):
        for kind, target in (("Buffers", self.buffer), ("Framebuffers", self.framebuffer),
                             ("Renderbuffers", self.renderbuffer)):
            self.gl.gl("glDelete"+kind, None, INT, C.POINTER(UINT))(1, C.byref(target))

    def read(self, shader, case, sign=-1, rd=True):
        gl = self.gl
        gl.gl("glUseProgram", None, UINT)(shader)
        location = gl.gl("glGetUniformLocation", INT, UINT, C.c_char_p)
        vectors = {"travel": case.travel, "box_centre": case.center, "box_size": case.box,
                   "fall_velocity": case.fall, "camera_velocity": case.camera_velocity,
                   "CAMERA_POSITION_WORLD": case.eye, "VIEWPORT_SIZE": (1920.,1080.)}
        for name, values in vectors.items():
            gl.gl(f"glUniform{len(values)}f", None, INT, *([C.c_float]*len(values)))(
                location(shader, name.encode()), *values)
        for name, number in {"near_fade_m": case.near_fade, "far_fade_m": case.far_fade,
                             "width_m": .009, "exposure_s": .05, "opacity": .6, "flash": 0.}.items():
            gl.gl("glUniform1f", None, INT, C.c_float)(location(shader, name.encode()), number)
        for name, values in matrices(case, sign, rd).items():
            gl.gl("glUniformMatrix4fv", None, INT, INT, C.c_ubyte, C.POINTER(C.c_float))(
                location(shader, name.encode()), 1, 0, (C.c_float*16)(*values))
        length = case.count*4*RECORD.size
        target = 0x8C8E  # GL_TRANSFORM_FEEDBACK_BUFFER
        gl.gl("glBindBuffer", None, UINT, UINT)(target, self.buffer)
        gl.gl("glBufferData", None, UINT, C.c_ssize_t, PTR, UINT)(target, length, None, 0x88E1)
        gl.gl("glBindBufferBase", None, UINT, UINT, UINT)(target, 0, self.buffer)
        gl.gl("glBeginTransformFeedback", None, UINT)(0)  # GL_POINTS
        gl.gl("glDrawArraysInstanced", None, UINT, INT, INT, INT)(0, 0, 4, case.count)
        gl.gl("glEndTransformFeedback", None)()
        result = C.create_string_buffer(length)
        gl.gl("glGetBufferSubData", None, UINT, C.c_ssize_t, C.c_ssize_t, PTR)(target, 0, length, result)
        error = gl.gl("glGetError", UINT)()
        if error:
            raise RuntimeError(f"GL transform feedback failed: {error:#x}")
        return result.raw


def scenarios(center):
    held = Case("held medium volume")
    yield held
    yield replace(held, name="translated, wrapped volume", count=768, box=(72.,48.,72.),
                  center=(39.,-4.,-61.), eye=(37.,2.,-55.), yaw=.48, travel=(-298.,174.,299.),
                  fall=(4.5,-10.,-2.75), camera_velocity=(-3.25,1.75,7.5), near_fade=2.4, far_fade=61.2)
    near, far = float32(held.near_fade), float32(held.far_fade)
    for name, distance, expected in [
            ("zero distance",0.,False), ("near -1 ULP",adjacent(near,-1),False), ("near exact",near,False),
            ("near +1 ULP",adjacent(near,1),True), ("near interior",2.5,True), ("far interior",far-.02,True),
            ("far -1 ULP",adjacent(far,-1),None), ("far exact",far,False), ("far +1 ULP",adjacent(far,1),False)]:
        yield replace(held, name=name, count=1, box=(1.,1.,1.), eye=(distance,center[1],center[2]),
                      expected_distance=float32(distance), expected_positive=expected)
    yield replace(held, name="zero relative speed and parallel side fallback", count=1, box=(1.,1.,1.),
                  eye=(center[0],center[1]+7.,center[2]), fall=(0.,0.,0.), expected_positive=True)


def compare(case, sign, rd, old, new):
    zeros = 0
    errors = []
    failures = 0
    positive_positions = set()
    instance_fade = None
    for index, (a, b) in enumerate(zip(RECORD.iter_unpack(old), RECORD.iter_unpack(new), strict=True)):
        reason = []
        if not all(math.isfinite(v) for v in (*a,*b)):
            reason.append("nonfinite or unwritten output")
        if a[7] != index+1 or b[7] != index+1 or a[5:7] != CORNERS[index%4]:
            reason.append("instance/corner readback")
        if index % 4 == 0:
            instance_fade = a[4]
        if a[4] != instance_fade or not 0 <= a[4] <= 1:
            reason.append("fade varies within the quad or is unbounded")
        if a[4:] != b[4:]:
            reason.append("fade, UV, instance, or sampled world center changed")
        if case.expected_distance is not None and a[11] != case.expected_distance:
            reason.append("targeted float32 distance missed")
        if case.expected_positive is not None and (a[4]>0) != case.expected_positive:
            reason.append("targeted fade classification")
        if a[4] == 0:
            zeros += 1
            if b[3] <= 0 or b[0] <= b[3]:
                reason.append("culled position inside or behind requested clip plane")
        else:
            start = index * RECORD.size
            # Require identical float32 bit patterns, including signed zero.
            if old[start:start + 28] != new[start:start + 28]:
                reason.append("positive-fade output differs")
            positive_positions.add(b[:4])
        if reason:
            failures += 1
            if len(errors)<3:
                errors.append({"index":index,"reason":reason,"old":list(a),"new":list(b)})
    if zeros%4 or (case.name=="held medium volume" and zeros!=1811*4):
        failures += 1
        errors.append({"reason":"wrong held-volume or per-quad zero classification"})
    return {"case":asdict(case),"projection_y_sign":sign,"reverse_z_depth_range":"0..1" if rd else "-1..1",
            "vertices":case.count*4,"zero_fade_vertices":zeros,"positive_fade_vertices":case.count*4-zeros,
            "distinct_visible_clip_positions":len(positive_positions), "width_only_feedback_sha256":sha(old),
            "candidate_feedback_sha256":sha(new),"failures":failures,"examples":errors,
            "one_instance_fade":RECORD.unpack_from(old)[4] if case.count==1 else None}


def run(path):
    old = subprocess.check_output(["git","show",f"{WIDTH_ONLY}:{SHADER}"],cwd=ROOT)
    new = path.read_bytes()
    if sha(old) != WIDTH_ONLY_SHA256:
        raise ValueError("Expected the width-corrected pre-cull comparator")
    gl = OffscreenGL()
    programs = []
    feedback = None
    rows = []
    try:
        programs = [program(gl, vertex_source(source.decode())) for source in (old,new)]
        feedback = Feedback(gl)
        calibrate = Case("ID zero center",count=1,box=(1.,1.,1.))
        center = RECORD.unpack_from(feedback.read(programs[0],calibrate))[8:11]
        if center[0] != 0:
            raise RuntimeError("X-axis boundary setup missed the exact reference center")
        for case in scenarios(center):
            for sign in [-1,1]:
                # Test both depth conventions independently of the sign of the Y axis.
                for rd in [False,True]:
                    results = [feedback.read(p,case,sign,rd) for p in programs]
                    rows.append(compare(case,sign,rd,*results))
    finally:
        if feedback:
            feedback.close()
        for p in programs:
            gl.gl("glDeleteProgram",None,UINT)(p)
        gl.close()
    return {"format":"openrc-rain-fade-vertex-probe v1","width_only_commit":WIDTH_ONLY,"shader":SHADER,
            "width_only_sha256":sha(old),"candidate_sha256":sha(new),"probe_sha256":sha(Path(__file__).read_bytes()),
            "opengl":gl.identity,"checks":rows,"vertex_comparisons":sum(r["vertices"] for r in rows),
            "positive_fade_vertices":sum(r["positive_fade_vertices"] for r in rows),
            "zero_fade_vertices":sum(r["zero_fade_vertices"] for r in rows),
            "failures":sum(r["failures"] for r in rows),
            "scope":"Compiled complete production vertex function and hash helpers on native OpenGL with transform feedback and rasterization disabled. Positive-fade clip position, fade and UV compared bit-for-bit across all four quad corners. Zero-fade outputs must be finite and completely outside the x>w clip plane. Synthetic uniforms reproduce held input and controlled projections. No pixel, framebuffer blending, Godot scene, GPU timing, or hardware qualification."}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shader",type=Path,default=ROOT/SHADER)
    parser.add_argument("--out",type=Path,required=True)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("--out must be a new file")
    report = run(args.shader)
    with args.out.open("x") as dest:
        json.dump(report,dest,indent=2,allow_nan=False)
        dest.write("\n")
    print(f"Rain-fade vertex probe: {report['vertex_comparisons']} vertex comparisons, {report['failures']} failures.")
    return int(bool(report["failures"]))


if __name__ == "__main__":
    sys.exit(main())
