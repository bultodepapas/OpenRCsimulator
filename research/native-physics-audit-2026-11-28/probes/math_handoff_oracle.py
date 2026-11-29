"""Independent near-sphere Decimal oracle and analytic coupled-contact admissions.
No engine, native implementation or installed session is executed.
Run with Python 3.12+; JSON goes to stdout.
"""
from decimal import Decimal as D, localcontext
import json
import math

def exact(a, b):
    with localcontext() as ctx:
        ctx.prec = 110
        a, b = D.from_float(a), D.from_float(b)
        x = 1 - (b/a)**2
        e = x.sqrt()
        u = ((1+e)/(1-e)).ln()/2
        alpha = 2*(1-x)*(u-e)/(x*e)
        beta = 1-alpha/2
        difference = beta-alpha
        rotation = x*x*difference/((2-x)*(2*x-(2-x)*difference))
        return x, alpha/(2-alpha), beta/(2-beta), rotation

def series(a, b):
    d = (a-b)/a
    x = d*(2-d)
    v = 0.
    for j in reversed(range(60)):
        v = 6/((2*j+3)*(2*j+5))+x*v
    u = x*v
    return (.5-1.5*u/(2+u), .5+1.5*u/(4-u), x*x*(v/((2-x)*(2-(2-x)*v))))

def legacy(a,b):
    e = math.sqrt(1-b*b/(a*a))
    x = e*e
    L = math.log((1+e)/(1-e))
    alpha = 2*(1-x)/(x*e)*(.5*L-e)
    beta = 1/x-(1-x)/(2*x*e)*L
    dr = beta-alpha
    return alpha/(2-alpha),beta/(2-beta),x*x*dr/((2-x)*(2*x-(2-x)*dr))

with localcontext() as ctx:
    ctx.prec=90
    points=[(1,1-10.**(-i)) for i in range(2,16)]+[(1.5,math.nextafter(1.5,0.)),(2.5,0.48879801151653546)]
    b0=math.sqrt(1-.5)
    points.extend([(1,b) for b in [math.nextafter(b0,0.),b0,math.nextafter(b0,1.)]])
    rows=[]
    for a,b in points:
        a=float(a)
        X,K1,K2,KR=exact(a,b)
        d=(a-b)/a
        x=d*(2-d)
        f=series if x<=.5 else legacy
        k1,k2,kr=f(a,b)
        errs=[abs(D.from_float(k1)-K1),abs(D.from_float(k2)-K2)]
        ulim=max(float(errs[0])/math.ulp(float(K1)),float(errs[1])/math.ulp(float(K2)))
        sr=abs(D.from_float(kr)/(X*X)-KR/(X*X))
        rows.append(dict(axes=[a,b],branch=f.__name__,x_exact=str(X),translation_max_ulp_error=ulim,scaled_rotation_abs_error=float(sr)))
    m=1.225*math.pi/3
    out=dict(scope="Standalone formula check. Python binary64 candidates vs independent Decimal closed-log oracle (exact binary64 axes, 110-digit subexpression precision). Coupled synthetic row expectations are analytic, outside the installed session.",shape=dict(cases=len(rows),max_translation_ulp_error=max(r['translation_max_ulp_error'] for r in rows),max_scaled_rotation_error=max(r['scaled_rotation_abs_error'] for r in rows),rows=rows,truncation_upper_bound=.4*.5**60/(1-.5)),contact=dict(mass_kg=m,one_contact_1e5_raw=math.sqrt(1e5/m)/24,two_contact_1e5_raw=math.sqrt(2e5/m)/24,one_contact_1e6_raw=math.sqrt(1e6/m)/24,exact_1e6_depth_m=math.sqrt(m/1e6),exact_1e6_impulse_Ns=2*m))
    print(json.dumps(out,indent=2))
