"""Extract both shader stages' angular-footprint math; compare to separately projected points."""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys
from dataclasses import asdict, dataclass, replace

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / 'tools' / 'graphics'))
from shader_math_probe import OffscreenGL
BASE = 'a46dc92c99e9ac8d7780548cb2d06139e6e3ce92'
SHADER = 'app/render/rotor/heli_night_rotor.gdshader'
WIDTH, HEIGHT = 1920, 1080
FOCAL_PX = (HEIGHT / 2) / math.tan(math.radians(25.))
STATIONS = (.66, .93)

@dataclass(frozen=True)
class Case:
    label: str
    local_radius: float
    xy_scale: float
    cosine: float
    sine_sign: int
    perspective: bool
    ox: float
    oy: float
    depth: float
    focal_x: float
    focal_y: float
    phase: float

def make_case(label, author=.79136735200882, runtime=.775, fraction=.66, c=.2,
              signed=1, persp=True, off=(0.,0.), depth=None, fx=None, flip=1, phase=0.):
    r = fraction * runtime
    focal = FOCAL_PX if persp else 40. / r
    return Case(label, author * fraction, runtime / author, c, signed, persp, *off,
                depth if depth is not None else FOCAL_PX * r / 40., fx or focal,
                focal * flip, phase)

def fixtures():
    quarter = (0., math.pi*.5)
    base = [make_case('orthographic face-on', c=1., persp=False, phase=a) for a in quarter]
    base += [make_case('orthographic shallow', persp=False, phase=a) for a in quarter]
    base += [make_case('orthographic bottom side and flipped Y', c=-.2, flip=-1,
                       signed=-1, persp=False, phase=a) for a in quarter]
    base += [make_case('perspective shallow', phase=a) for a in quarter]
    base += [make_case('off-axis perspective', depth=8., off=(1.9,1.1), phase=a)
             for a in (0., .47, 1.4, 2.2, math.pi, 4.25, 5.8)]
    base += [make_case('off-axis negative clip w behind camera', depth=-8., off=(1.9,1.1), phase=.8)]
    base += [make_case('valid near point perspective', depth=.12, off=(.031,-.009),
                       c=.08, phase=a, fraction=.66, author=.147432222962379, runtime=.105)
             for a in (.4,1.15,2.4)]
    base += [make_case('retained one px/rad floor', c=.01, persp=False, phase=0.)]
    base += [make_case('far clipped-to-one rate', depth=150., c=.015, phase=0.)]
    for actor, authored, runtime in (
        ('X-Cell main', .79136735200882, .775), ('X-Cell tail', .147432222962379,.13),
        ('HX-700 main', .79136735200882,.7), ('HX-700 tail', .147432222962379,.105)):
        for r_frac in STATIONS:
            for c,signed,flip in ((1.,1,1),(.06,1,-1),(-.45,-1,1),(.7,-1,-1)):
                for n in range(16):
                    base.append(make_case(actor, authored, runtime, r_frac, c, signed,
                        off=(.36,.22), depth=3.5, flip=flip, phase=n*math.tau/16))
    return base

def orbit(c, phi):
    sine = c.sine_sign*math.sqrt(1.-c.cosine*c.cosine)
    r = c.local_radius*c.xy_scale
    return (c.ox+r*math.cos(phi), c.oy+c.cosine*r*math.sin(phi)-.0015*sine,
            -c.depth+sine*r*math.sin(phi)+.0015*c.cosine)

def pixel_point(c, phi):
    x,y,z=orbit(c,phi)
    w = -z if c.perspective else 1.
    # Compute the pixel coordinate directly, with a shifted principal point.
    return (WIDTH*.57+c.focal_x*x/w, HEIGHT*.39+c.focal_y*y/w)

def oracle(c):
    h=1.e-5
    l,r=pixel_point(c,c.phase-h),pixel_point(c,c.phase+h)
    t=math.hypot(r[0]-l[0], r[1]-l[1])/(2.*h)
    x,y,z=orbit(c,c.phase)
    depth_scale=max(-z,.001) if c.perspective else 1.
    physical=.004/c.local_radius
    radial_view_xy=math.hypot(math.cos(c.phase), c.cosine*math.sin(c.phase))
    metres_per_pixel=depth_scale/abs(c.focal_y)
    screen_width=max(.008,2.*metres_per_pixel/max(radial_view_xy,.06))
    speed=max(1.,t)
    edge=max(physical,1./speed)
    gain=(.008/screen_width)*(physical/edge)
    radius=c.local_radius*c.xy_scale
    w = -z if c.perspective else 1.
    weak=max(1.,math.hypot(c.focal_x*radius*math.sin(c.phase)/w,
                          c.focal_y*radius*c.cosine*math.cos(c.phase)/w))
    return t,[speed,gain,edge],weak

def shader_wrapper(source, speed_var):
    verts=source.split('void vertex() {',1)[1].split('void fragment() {',1)[0]
    frag=source.split('void fragment() {',1)[1].split('float edge = ',1)
    edges=frag[0]+'float edge = '+frag[1].split(';',1)[0]+';'
    varyings='\n'.join(line.replace('varying ', '') for line in source.splitlines() if line.startswith('varying '))
    return """
uniform vec3 rad_scale_cos;
uniform vec3 origin;
uniform vec3 focal_mode;
uniform float tilt_sign;
mat4 MODELVIEW_MATRIX, PROJECTION_MATRIX;
vec2 UV, VIEWPORT_SIZE;
vec3 VERTEX, NORMAL;
const float width_m=.008, min_px=2., omega_rad_s=0., shutter_s=.016666667;
""" + varyings + '\nvoid vertex() {' + verts + """
void main() {
 float angle_in=texelFetch(inputs, ivec2(gl_FragCoord.xy), 0).x;
 float s=tilt_sign*sqrt(max(0.,1.-rad_scale_cos.z*rad_scale_cos.z));
 float c=rad_scale_cos.z;
 MODELVIEW_MATRIX=mat4(vec4(rad_scale_cos.y,0,0,0),
     vec4(0,rad_scale_cos.y*c,rad_scale_cos.y*s,0),vec4(0,-s,c,0),vec4(origin,1));
 VIEWPORT_SIZE=vec2(1920,1080);
 PROJECTION_MATRIX=mat4(0.);
 PROJECTION_MATRIX[0][0]=2.*focal_mode.x/VIEWPORT_SIZE.x;
 PROJECTION_MATRIX[1][1]=2.*focal_mode.y/VIEWPORT_SIZE.y;
 if(focal_mode.z>0.) {
   PROJECTION_MATRIX[2]=vec4(-.14,.22,-1.,-1.);
 } else { PROJECTION_MATRIX[3]=vec4(.14,-.22,0.,1.); }
 NORMAL=vec3(cos(angle_in),sin(angle_in),0.);
 VERTEX=vec3(rad_scale_cos.x*NORMAL.xy, .0015);
 UV=vec2(-1,0);
 vertex();
""" + edges + '\nresult=vec4('+speed_var+',screen_area_gain,edge,side_facing);\n}'

def number(x):
    return float(f'{x:.9g}')

def run(candidate):
    before=subprocess.check_output(['git','show',f'{BASE}:{SHADER}'],cwd=REPO,text=True)
    after=candidate.read_text()
    programs = [shader_wrapper(before,'projected_radius_px'),
                shader_wrapper(after,'angular_speed_px_per_rad')]
    groups={}
    for c in fixtures():
        common=replace(c,phase=0.)
        groups.setdefault(common,[]).append(c)
    gl=OffscreenGL()
    checks=[]
    try:
        for common,items in groups.items():
            u={'rad_scale_cos':(common.local_radius,common.xy_scale,common.cosine),
               'origin':(common.ox,common.oy,-common.depth),
               'focal_mode':(common.focal_x,common.focal_y,float(common.perspective)),
               'tilt_sign':float(common.sine_sign)}
            src_rows = [[case.phase,0.,0.,0.] for case in items]
            baseline,actual=[gl.render(p,src_rows,uniforms=u) for p in programs]
            for c,old,new in zip(items,baseline,actual):
                true_speed,expected,weak=oracle(c)
                close=[math.isclose(v,e,rel_tol=4.e-5,abs_tol=2.e-6) for v,e in zip(new,expected)]
                checks.append({'label':c.label, 'phase':number(c.phase), 'raw_oracle':number(true_speed),
                   'oracle':list(map(number,expected)), 'old':list(map(number,old[:3])),
                   'actual':list(map(number,new[:3])), 'weak':number(weak),
                   'side_facing_old':number(old[3]), 'side_facing_actual':number(new[3]),
                   'pass':all(close) and old[3]==new[3],
                   'old_failed':any(not math.isclose(v,e,rel_tol=1.e-4,abs_tol=2.e-6) for v,e in zip(old,expected)),
                   'weak_failed':not math.isclose(weak,expected[0],rel_tol=1.e-4,abs_tol=2.e-6)})
    finally:
        gl.close()
    return {'candidate_sha256':hashlib.sha256(after.encode()).hexdigest(),
            'base_sha256':hashlib.sha256(before.encode()).hexdigest(),
            'base_commit':BASE,'opengl':gl.identity,'case_count':len(checks),
            'candidate_failures':sum(not v['pass'] for v in checks),
            'old_failures':sum(v['old_failed'] for v in checks),
            'weak_failures':sum(v['weak_failed'] for v in checks),'checks':checks}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--shader',type=Path,default=REPO / SHADER)
    parser.add_argument('--out',type=Path,required=True)
    args=parser.parse_args()
    report=run(args.shader)
    if args.out.exists():
        parser.error('--out must name a new file')
    report['probe_sha256'] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    args.out.write_text(json.dumps(report,indent=1,allow_nan=False)+'\n')
    print(json.dumps({k:v for k,v in report.items() if k!='checks'},indent=2))
    if report['candidate_failures']:
        print([v for v in report['checks'] if not v['pass']][:5])
        sys.exit(1)
