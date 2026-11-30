"""Execute shipped lily vertex and rain width expressions in an EGL component probe.

This runs source-bound arithmetic in a fragment wrapper, not native scene geometry.
Independent world-space and projected-width oracles provide negative controls.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/graphics"))
from shader_math_probe import OffscreenGL

BASE = "a46dc92c99e9ac8d7780548cb2d06139e6e3ce92"
LILY = "app/render/lake/lily_pad.gdshader"
RAIN = "app/render/lens/rain_streaks.gdshader"


def sources(path):
    return [subprocess.check_output(["git", "show", f"{BASE}:{path}"], cwd=ROOT, text=True),
            (ROOT / path).read_text()]


def lily_wrapper(source, waves):
    vertex = source.split("void vertex() {", 1)[1].split("void fragment()", 1)[0]
    parameters = ",".join("vec4(%s)" % ",".join(str(float(w[k])) for k in
                         ("amplitude_m", "wavelength_m", "period_s", "heading_rad")) for w in waves)
    phases = ",".join(str(float(w["phase_rad"])) for w in waves)
    return """
const float TAU=6.283185307179586, shore_fade_m=5.5;
vec4 wave_params[2]=vec4[2](""" + parameters + ");\nfloat wave_phase_rad[2]=float[2](" + phases + """ );
vec3 VERTEX; mat4 MODEL_MATRIX; vec4 INSTANCE_CUSTOM, COLOR;
vec2 UV, leaf_uv; vec3 leaf_color; float sim_clock; int wave_count;
void vertex() {""" + vertex + """
void main() {
 vec4 sample_in=texelFetch(inputs,ivec2(gl_FragCoord.xy),0);
 float s=sample_in.x, c=cos(sample_in.y), sn=sin(sample_in.y);
 MODEL_MATRIX=mat4(vec4(s*c,0,-s*sn,0),vec4(0,s,0,0),
                   vec4(s*sn,0,s*c,0),vec4(129.,-.415,-87.,1));
 VERTEX=vec3(.3,.02,-.17); COLOR=vec4(.9,.88,.8,1); UV=vec2(.2,.6);
 INSTANCE_CUSTOM=vec4(abs(sample_in.w),0,0,1);
 sim_clock=sample_in.z; wave_count=sample_in.w<0.?0:2;
 float before_world=(MODEL_MATRIX*vec4(VERTEX,1)).y;
 vertex();
 result=vec4((MODEL_MATRIX*vec4(VERTEX,1)).y-before_world,VERTEX.y-.02,leaf_color.x,leaf_uv.x);
}
"""


def lily_oracle(row, waves):
    scale, yaw, clock, shore = row
    if shore < 0:
        return 0.0
    x = 129 + scale * (.3 * math.cos(yaw) - .17 * math.sin(yaw))
    z = -87 + scale * (-.3 * math.sin(yaw) - .17 * math.cos(yaw))
    fade_t = max(0, min(1, shore / 5.5))
    fade = fade_t * fade_t * (3 - 2 * fade_t)
    return fade * sum(w["amplitude_m"] * math.sin(math.tau *
        (-z * math.cos(w["heading_rad"]) + x * math.sin(w["heading_rad"])) / w["wavelength_m"]
        - math.tau * clock / w["period_s"] + w["phase_rad"]) for w in waves)


def rain_wrapper(source):
    expression = re.search(r"float metres_per_pixel = [^;]+;\s*float width = [^;]+;", source)
    if not expression:
        raise ValueError("Cannot locate shipped rain width expressions")
    return """
void main() {
 vec4 sample_in=texelFetch(inputs,ivec2(gl_FragCoord.xy),0);
 mat4 PROJECTION_MATRIX=mat4(1.); PROJECTION_MATRIX[1][1]=sample_in.x;
 vec2 VIEWPORT_SIZE=vec2(1920.,sample_in.z);
 float distance_m=sample_in.y, width_m=sample_in.w;
 """ + expression.group(0) + """
 result=vec4(width,abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y*width/(2.*distance_m),0,1);
}
"""


def run():
    lake_path = ROOT / "app/data/fields/lake.json"
    waves = json.loads(lake_path.read_text())["waves"]["components"]
    lily_sources, rain_sources = sources(LILY), sources(RAIN)
    lily_rows = [[scale, yaw, clock, shore] for scale in (.28, .47, 1., 1.25)
                 for yaw in (0., 1.1) for clock in (0., .25, 1., 2., 3., 3.75)
                 for shore in (-5.5, 0., 1.15, 3., 5.5)]
    rain_rows = [[sign / math.tan(math.radians(fov / 2)), depth, height, .009]
                 for sign in (-1., 1.) for fov in (6., 50., 90.) for depth in (1., 3., 6., 12.)
                 for height in (1080., 720.)]
    gl = OffscreenGL()
    try:
        lily_old, lily_new = [gl.render(lily_wrapper(source, waves), lily_rows) for source in lily_sources]
        rain_old, rain_new = [gl.render(rain_wrapper(source), rain_rows) for source in rain_sources]
    finally:
        gl.close()
    lily_checks = []
    for row, old, new in zip(lily_rows, lily_old, lily_new):
        expected = lily_oracle(row, waves)
        # Native world coordinates here are ~100m; this tolerance includes float32
        # dot/sine rounding, not just division precision.
        passed = math.isclose(new[0], expected, rel_tol=0, abs_tol=2.e-6)
        controls = old[2:] == new[2:] and (row[0] != 1. or old == new)
        lily_checks.append({"input_scale_yaw_clock_shore": row, "expected_world_delta_m": expected,
                            "baseline_world_delta_m": old[0], "candidate_world_delta_m": new[0],
                            "pass": passed and controls,
                            "baseline_fails_oracle": not math.isclose(old[0], expected, rel_tol=0, abs_tol=2.e-6),
                            "unchanged_color_uv_and_unit_scale": controls})
    rain_checks = []
    for row, old, new in zip(rain_rows, rain_old, rain_new):
        p11, distance, height, width = row
        # Project the two physical endpoints to pixels, then impose the authored
        # 1.6px coverage goal. Invert that projection for the world-space oracle.
        endpoint = lambda x: height * .5 * (1 + abs(p11) * x / distance)
        physical = endpoint(width / 2) - endpoint(-width / 2)
        expected_px = max(physical, 1.6)
        expected_width = width * expected_px / physical
        passed = math.isclose(new[0], expected_width, rel_tol=2.e-6, abs_tol=1.e-7)
        passed &= math.isclose(new[1], expected_px, rel_tol=2.e-6, abs_tol=1.e-6)
        control = p11 < 0 or old == new
        rain_checks.append({"input_p11_distance_height_width": row, "expected_width_m": expected_width,
                            "expected_nominal_pixels": expected_px, "baseline": old[:2], "candidate": new[:2],
                            "pass": passed and control, "unflipped_control_unchanged": control,
                            "baseline_fails_oracle": not math.isclose(old[0], expected_width, rel_tol=2.e-6, abs_tol=1.e-7)})
    return {"base_commit": BASE, "opengl": gl.identity,
            "probe_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
            "lake_json_sha256": hashlib.sha256(lake_path.read_bytes()).hexdigest(),
            "shader_sha256": {name: {"baseline": hashlib.sha256(src[0].encode()).hexdigest(),
                                     "candidate": hashlib.sha256(src[1].encode()).hexdigest()}
                              for name, src in ((LILY, lily_sources), (RAIN, rain_sources))},
            "scope": "Source expressions executed in EGL fragment wrapper; no native mesh or scene pixels.",
            "lily": {"checks": lily_checks, "cases": len(lily_checks),
                     "candidate_failures": sum(not c["pass"] for c in lily_checks),
                     "baseline_failures": sum(c["baseline_fails_oracle"] for c in lily_checks)},
            "rain": {"checks": rain_checks, "cases": len(rain_checks),
                     "candidate_failures": sum(not c["pass"] for c in rain_checks),
                     "baseline_failures": sum(c["baseline_fails_oracle"] for c in rain_checks)}}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("--out must name a new file")
    report = run()
    args.out.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(json.dumps({key: {k: v for k, v in report[key].items() if k != "checks"} for key in ("lily", "rain")}, indent=2))
    raise SystemExit(int(bool(report["lily"]["candidate_failures"] or report["rain"]["candidate_failures"])))
