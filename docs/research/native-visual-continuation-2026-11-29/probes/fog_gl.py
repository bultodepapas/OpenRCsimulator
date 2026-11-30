"""Mesa OpenGL compute fixture for current and committed native landscape fog blocks."""
import ctypes as C
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

import numpy as np

os.environ['EGL_PLATFORM'] = 'surfaceless'
os.environ['LIBGL_ALWAYS_SOFTWARE'] = 'true'
os.environ['MESA_SHADER_CACHE_DISABLE'] = 'true'
import sys
root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[4]
rev='1d93f9075'
paths = ['app/render/landscape_upgrade/ridge_haze.gdshader','app/render/landscape_upgrade/countryside_surface.gdshader','app/render/lake/bank.gdshader']
lib=C.CDLL('libEGL.so.1'); gl=C.CDLL('libGL.so.1')
v=C.c_void_p; i=C.c_int; u=C.c_uint; s=C.c_char_p; pi=C.POINTER(i)
def func(lib,name,ret,*args):
 fn=getattr(lib,name);fn.restype=ret;fn.argtypes=args;return fn

def attrs(*a): return (i * (len(a)+1))(*a, 0x3038)
display=func(lib,'eglGetDisplay',v,v)(None); major=i(); minor=i()
assert func(lib,'eglInitialize',u,v,pi,pi)(display,C.byref(major),C.byref(minor))
assert func(lib,'eglBindAPI',u,u)(0x30A2)
config=v(); found=i()
assert func(lib,'eglChooseConfig',u,v,pi,C.POINTER(v),i,pi)(display,attrs(0x3033,1,0x3040,8),C.byref(config),1,C.byref(found)) and found.value
ctx=func(lib,'eglCreateContext',v,v,v,v,pi)(display,config,None,attrs(0x3098,4,0x30FB,3))
assert ctx and func(lib,'eglMakeCurrent',u,v,v,v,v)(display,None,None,ctx)

def glfn(name,ret,*args):return func(gl,name,ret,*args)
get_string=glfn('glGetString',s,u)

def compile_shader(shader):
 cs=glfn('glCreateShader',u,u)(0x91b9)
 lines=(s*1)(shader.encode());glfn('glShaderSource',None,u,i,C.POINTER(s),pi)(cs,1,lines,None)
 glfn('glCompileShader',None,u)(cs);good=i(); glfn('glGetShaderiv',None,u,u,pi)(cs,0x8B81,C.byref(good))
 if not good.value:
  log=C.create_string_buffer(16000);glfn('glGetShaderInfoLog',None,u,i,pi,v)(cs,len(log),None,log);raise RuntimeError(log.value)
 p=glfn('glCreateProgram',u)();glfn('glAttachShader',None,u,u)(p,cs);glfn('glLinkProgram',None,u)(p);glfn('glGetProgramiv',None,u,u,pi)(p,0x8b82,C.byref(good));assert good.value
 return p

def evaluate(p, params):
 glfn('glUseProgram',None,u)(p)
 for name, values in params.items():
  loc=glfn('glGetUniformLocation',i,u,s)(p,name.encode()); assert loc>=0, name
  glfn('glUniform'+str(len(values))+'f',None,i,*([C.c_float]*len(values)))(loc,*values)
 b=u();glfn('glGenBuffers',None,i,C.POINTER(u))(1,C.byref(b));t=0x90d2
 glfn('glBindBuffer',None,u,u)(t,b.value);out=np.zeros((COUNT,4),np.float32);glfn('glBufferData',None,u,C.c_ssize_t,v,u)(t,out.nbytes,None,0x88e8)
 glfn('glBindBufferBase',None,u,u,u)(t,0,b.value);glfn('glDispatchCompute',None,u,u,u)(COUNT,1,1);glfn('glMemoryBarrier',None,u)(0xffffffff)
 glfn('glGetBufferSubData',None,u,C.c_ssize_t,C.c_ssize_t,v)(t,0,out.nbytes,out.ctypes.data);assert glfn('glGetError',u)()==0
 glfn('glDeleteBuffers',None,i,C.POINTER(u))(1,C.byref(b))
 return out.copy()

import math
import itertools
COUNT=40
fixed={"lobe_lin":(0.,0.,0.),"lobe_dir":(1.,0.,0.),"lobe_k":(8.,),"lobe_height":(1.5708,),
       "haze_lin":(.584,.768,.846),"sun_lin":(3.14159,3.14159,3.14159),"sun_dir":(0.,.707,.707),"sun_scatter":(.08,),"beta":(.00017,)}
raw_tiny=(1.09094e-13,1.32514e-14,9.91059e-16)
cases={
 'day':fixed,
 'signed_zero':dict(fixed,lobe_lin=(-0.,0.,-0.)),
 'tiny_lut':dict(fixed,lobe_lin=raw_tiny,haze_lin=(0.,0.,0.),sun_scatter=(0.,)),
 'tiny_one_channel':dict(fixed,lobe_lin=(0.,0.,2**-126),haze_lin=(0.,0.,0.),sun_scatter=(0.,)),
 'dusk':dict(fixed,lobe_lin=(.1,.014,.002),lobe_dir=(0.,0.,-1.),lobe_k=(2.62177,),lobe_height=(math.radians(8.44832),)),
 'white_moon':dict(fixed,lobe_lin=(.002,.003,.004),lobe_dir=(-1.,0.,0.),lobe_k=(39.8631,),lobe_height=(math.radians(1.01335),)),
}
rays=[(0,0,0),(1e-8,0,0),(0,1,0),(0,-1,0),(1,0,0),(-1,0,0),(0,0,1),(0,0,-1)]
rays.extend((1000*math.cos(a)*math.cos(e),1000*math.sin(e),1000*math.sin(a)*math.cos(e)) for a,e in itertools.product(map(math.radians,range(0,360,45)),map(math.radians,(-60,-.001,.001,60))))
assert len(rays)==COUNT
ray_decl=','.join('vec3('+','.join('%.10e'%v for v in ray)+')' for ray in rays)
uniforms='\n'.join('uniform '+('float' if len(vals)==1 else 'vec3')+' '+name+';' for name,vals in fixed.items())
shader_header='#version 430 core\n'+uniforms+'''
layout(local_size_x=1) in;
layout(std430,binding=0) buffer Dest { vec4 result[]; };
void main(){
int j=int(gl_GlobalInvocationID.x); const vec3 positions['''+str(COUNT)+']=vec3[]('+ray_decl+''');
vec3 world_pos=positions[j]; vec3 CAMERA_POSITION_WORLD=vec3(0.0); vec4 FOG;
'''
def sha(b):
    return hashlib.sha256(b).hexdigest()
report={'host':get_string(0x1f01).decode(),'api':get_string(0x1f02).decode(),'rev':rev,'rays_per_case':COUNT,'cases':list(cases),'materials':{}}
for path in paths:
    material={}
    results={}
    exceptions={}
    for tag in ('original','candidate'):
        source=subprocess.check_output(['git','-C',str(root),'show',rev+':'+path]) if tag=='original' else (root/path).read_bytes()
        begin=r'vec3 (?:ray|to_frag) = world_pos - CAMERA_POSITION_WORLD;'
        end=r'FOG = [^;]+;'
        block=re.search(begin+r'.*?'+end,source.decode(),flags=re.S).group(0)
        bank=path.endswith('bank.gdshader')
        distance='float d = distance(world_pos, CAMERA_POSITION_WORLD);\n' if bank else ''
        if bank:assert distance.strip() in source.decode()
        glsl=shader_header+distance+block+'\nresult[j]=FOG; }'
        prog=compile_shader(glsl)
        arrays={key:evaluate(prog,params) for key,params in cases.items()}
        assert all(np.isfinite(a).all() for a in arrays.values())
        assert np.all(arrays['tiny_lut'][4,:3]>0)
        assert arrays['tiny_one_channel'][4,2] == np.float32(2**-126)
        results[tag]=arrays
        invalid_sets = {
          'zero_rgb_zero_height':dict(fixed,lobe_height=(0.,)),
          'zero_rgb_cancelling_direction':dict(fixed,lobe_dir=(-1e-6,0.,0.)),
          'nan_in_rgb':dict(fixed,lobe_lin=(float('nan'),0.,0.))
        }
        exceptions[tag]={key:int(np.count_nonzero(~np.isfinite(evaluate(prog,params)[:,:3]))) for key,params in invalid_sets.items()}
        material[tag]={'file_sha256':sha(source),'extracted_sha256':sha((distance+block).encode()),'glsl_sha256':sha(glsl.encode()),'outputs_sha256':sha(b''.join(a.tobytes() for a in arrays.values()))}
    for key in cases:
        assert np.array_equal(results['original'][key].view('u4'),results['candidate'][key].view('u4')),(path,key)
    material['all_rgba_bit_identical']=True
    material['nonfinite_rgb_components_on_invalid_supplemental_inputs']=exceptions
    material['tiny_lut_on_axis']=results['candidate']['tiny_lut'][4,:3].tolist()
    material['tiny_one_channel_on_axis']=float(results['candidate']['tiny_one_channel'][4,2])
    report['materials'][path]=material
print(json.dumps(report,indent=2))
