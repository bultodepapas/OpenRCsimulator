"""Compile candidate pigment statements verbatim in a Mesa surfaceless GL compute fixture."""
import ctypes as C
import hashlib
import json
import sys
import os
from pathlib import Path
import re
import subprocess

import numpy as np

os.environ['EGL_PLATFORM'] = 'surfaceless'
os.environ['LIBGL_ALWAYS_SOFTWARE'] = 'true'
os.environ['MESA_SHADER_CACHE_DISABLE'] = 'true'
root=Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[4]
rev='1d93f9075'
paths=['app/render/landscape_upgrade/countryside_surface.gdshader','app/render/lake/bank.gdshader','app/scenery/vertex_color_linear.gdshaderinc']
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
summary={'renderer':get_string(0x1f01).decode(),'GL':get_string(0x1f02).decode(),'EGL':f'{major.value}.{minor.value}','scenarios_per_variant':45,'source_sha256':{},'variants':{}}

def chunk(source,pattern):
 m=re.search(pattern,source,re.S);assert m,pattern;return m.group(0)

def run(shader):
 cs=glfn('glCreateShader',u,u)(0x91b9)
 lines=(s*1)(shader.encode());glfn('glShaderSource',None,u,i,C.POINTER(s),pi)(cs,1,lines,None)
 glfn('glCompileShader',None,u)(cs);good=i(); glfn('glGetShaderiv',None,u,u,pi)(cs,0x8B81,C.byref(good))
 if not good.value:
  log=C.create_string_buffer(16000);glfn('glGetShaderInfoLog',None,u,i,pi,v)(cs,len(log),None,log);raise RuntimeError(log.value)
 p=glfn('glCreateProgram',u)();glfn('glAttachShader',None,u,u)(p,cs);glfn('glLinkProgram',None,u)(p);glfn('glGetProgramiv',None,u,u,pi)(p,0x8b82,C.byref(good));assert good.value
 glfn('glUseProgram',None,u)(p);b=u();glfn('glGenBuffers',None,i,C.POINTER(u))(1,C.byref(b));t=0x90d2
 glfn('glBindBuffer',None,u,u)(t,b.value);out=np.zeros((45,2,4),np.float32);glfn('glBufferData',None,u,C.c_ssize_t,v,u)(t,out.nbytes,None,0x88e8)
 glfn('glBindBufferBase',None,u,u,u)(t,0,b.value);glfn('glDispatchCompute',None,u,u,u)(45,1,1);glfn('glMemoryBarrier',None,u)(0xffffffff)
 glfn('glGetBufferSubData',None,u,C.c_ssize_t,C.c_ssize_t,v)(t,0,out.nbytes,out.ctypes.data);assert glfn('glGetError',u)()==0
 return out[:,:,:3].copy()

# Deliberately independent float64 scalar evaluation of coefficients and transfers.
def decode(rgb):return np.where(rgb<=.04045,rgb/12.92,((rgb+.055)/1.055)**2.4)
def blend(a,b,w):return a*(1-w)+b*w

def reference(srgb):
 median=np.array([.29,.34,.19]);dry=np.array([.4,.36,.29]);wetp=np.array([.27,.29,.25]);weights=np.array([.2126,.7152,.0722]); road=np.array([.10,.12,.13]); tints=[.12,.28,.44]; photos=[.62,1,1.48];gs=[0,.5,1]
 if not srgb:median,dry,wetp=map(decode,[median,dry,wetp]);
 output=[]
 for j in range(45):
  w=(j%5)*.25; cover=((j//5)%3)*.5; profile=j//15
  grass=np.full(3,[0,.25,1][profile]);turf=np.array([.12,tints[profile],.11]);
  photo_value=.86+.28*min(1,float(np.dot(weights,grass))*2)
  soil=blend(dry,wetp,w)*(.85+.25*min(1,turf[1]*3))*(.82+.34*gs[profile])*(1+.9*cover*(photos[profile]-1));
  output.append([blend(road,median*photo_value,cover),blend(turf,soil,cover)])
 return np.array(output)

records={}
for tag in ['before','candidate']:
 texts=[(subprocess.check_output(['git','-C',str(root),'show',f'{rev}:{path}']) if tag=='before' else (root/path).read_bytes()) for path in paths]
 summary['source_sha256'][tag]={path:hashlib.sha256(t).hexdigest() for path,t in zip(paths,texts)}
 roadsrc,bank,helper=[t.decode() for t in texts];assert 'vertex_color_linear.gdshaderinc' in roadsrc
 if tag=='candidate':assert 'vertex_color_linear.gdshaderinc' in bank
 extract=[chunk(roadsrc,r'float luminance\([^}]+\}'),chunk(roadsrc,r'float photo_value\([^}]+\}'),chunk(roadsrc,r'vec3 median_palette = [^;]+;\s*albedo = mix\(road,[^;]+;'),chunk(bank,r'vec3 soil = [^;]+;'),chunk(bank,r'soil \*= \(0\.85[^;]+;'),chunk(bank,r'soil \*= mix\(vec3\(1\.0\), clamp\(photo_color[^;]+;'),chunk(bank,r'ALBEDO = mix\(turf, soil, earth\);')]
 for srgb in [True,False]:
  label=('Compatibility-domain' if srgb else 'Forward+-domain');src='#version 430 core\n#define OUTPUT_IS_SRGB '+str(srgb).lower()+'\n'+helper+'\n'+extract[0]+'\n'+extract[1]+'''\nlayout(local_size_x=1) in; layout(std430,binding=0) buffer Dest { vec4 result[]; };
void main(){ int j=int(gl_GlobalInvocationID.x);float wet=float(j%5)*.25;float earth=float(j/5%3)*.5;float median=earth;int profile=j/15;
vec3 turf=vec3(.12,float[3](.12,.28,.44)[profile],.11);vec3 road=vec3(.10,.12,.13);vec3 grass=vec3(float[3](0,.25,1)[profile]);
float sediment=float(profile)*.5;float photo_weight=earth;vec3 mean_color=vec3(.3,.2,.1);vec3 photo_color=mean_color*float[3](.62,1,1.48)[profile];vec3 albedo;vec3 ALBEDO;
'''+'\n'.join(extract[2:])+'''\nresult[2*j]=vec4(albedo,1);result[2*j+1]=vec4(ALBEDO,1); }'''
  actual=run(src); records[tag,srgb]=actual; error=np.max(abs(actual-reference(srgb)),axis=2); mask=error>2e-6
  summary['variants'][f'{tag}-{label}']={'max_abs_error_against_art_oracle':np.max(error,axis=0).tolist(),'failing_cases_median_bank':np.sum(mask,axis=0).tolist(),'shader_sha256':hashlib.sha256(src.encode()).hexdigest()}
  if tag=='candidate' or srgb: assert not np.any(mask)
  else:assert np.all(np.sum(mask,axis=0)>0)
assert np.array_equal(records['before',True],records['candidate',True]);no_coverage=np.arange(45)//5%3==0
assert np.array_equal(records['before',False][no_coverage],records['candidate',False][no_coverage]);summary['unchanged_Compatibility_paired_cases']=45;summary['unchanged_zero_coverage_Forward_paired_cases']=int(no_coverage.sum())
print(json.dumps(summary,indent=2))
