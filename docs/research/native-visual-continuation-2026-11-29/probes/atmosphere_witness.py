"""Run in the repository root. Standard library, no engine, no rendered output."""
import json
import math
import struct
from pathlib import Path

def luminance(rgb):
    return sum(x*w for x,w in zip(rgb,(.2126,.7152,.0722)))

def linear(s):
    return s/12.92 if s<.04045 else ((s+.055)/1.055)**2.4

rows = {r["elevation_deg"]:r for r in json.loads(Path("app/data/sky/sky_table.json").read_text())["rows"]}
cal = [linear(n/255)/h for n,h in zip((201,227,237),rows[45]["haze"])]
for sa,ma in ((-14,14),(-14.5,14.5),(45,-14)):
    sun = [k*x for k,x in zip(cal,rows[sa]["lobe"])]
    moon = [k*x*t*2.5e-6 for k,x,t in zip(cal,rows[ma]["lobe"],(.62,.78,1))]
    hi,lo = sorted((sun,moon),key=luminance,reverse=True)
    if luminance(lo) < 1e-4*luminance(hi):
        lo=[0.0]*3
    print(sa,ma,"primary", "Sun" if hi==sun else "Moon",luminance(hi),"secondary",luminance(lo),lo)

def f32(x):
    return struct.unpack("f",struct.pack("f",x))[0]

def adjacent(x,delta):
    bits = struct.unpack("I",struct.pack("f",x))[0]
    return struct.unpack("f",struct.pack("I",bits+delta))[0]

tau = f32(math.tau)
for sign in (1,-1):
    for step in (-1,0,1):
        omega = sign*adjacent(f32(60*math.tau),step)
        span = f32(abs(omega)*f32(1/60))
        turns = math.floor(f32(span/tau))
        residual = f32(span-f32(tau*turns))
        # At end phase one of two spots is centered, the other pi radians away.
        coverage = 2*turns+int(residual>1e-8) if turns>0 and residual<.001 else None
        print(omega,span,turns,residual,coverage)
