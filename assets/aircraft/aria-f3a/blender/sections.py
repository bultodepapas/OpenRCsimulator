"""Section samples on the released master. No scene mutation."""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit import (O, bpy, json, np, hashlib, issue, geom, bvh, select, overlaps, bounds,
                 tree, avoid, aircraft, children, issues, measurements)

for a,b in [('Root socket','Root reinforcement'),('Joiner sleeve','Joiner landing'),('Root key','Register bush'),('Strut retention','Swept interplane'),('Hinge spool','Rudder hinge'),('Gear compression post','Sled tenon')]:
    avoid(a,b,True)
for n in select('.*digital servo|Gearcase|Servo arm|Output spline|Servo gland|Case ear|PWM pickup'):
    p,t = geom(n)
    obs = select('.*D-box|Servo bearer|Threaded insert|Rib spine|.*core rib|Shear web|PWM lead|PWM ferrule')
    # With the arm disconnected, release the screws and ease the complete
    # cartridge 0.20 mm outboard to unseat its spring contact. Lower through
    # the bearer notches with all four ears, gland, arm and pickup attached.
    for dx,dz in [(0,0),(.04,0),(.12,0),(.2,0)]+[(.2,z) for z in (.12,.25,.5,1,*range(2,41,2))]:
        v = p+[np.sign(p[:,0].mean())*dx,0,-dz]
        tr = bvh(v,t)
        for key in overlaps(v,obs):
            # The tab covers the bearing ledge by 0.1 mm when clamped.
            if dz==0 and n.startswith('Case ear') and key.startswith('Servo bearer'):
                continue
            if dx==0 and n.startswith('PWM pickup') and key.startswith('PWM ferrule'):
                continue
            if tr.overlap(tree(key)):
                issue('Withdrawal '+n+' vs '+key,[dx,dz])
for n in ['Rudder','Swept fin','Upper • moving foil','Upper • moving foil.001','Lower • moving foil','Tail • moving foil']:
    p,t = geom(n)
    a,b,c = p[t].transpose(1,0,2)
    cross = np.linalg.norm(np.cross(b-a,c-a),axis=-1)
    longest = np.maximum.reduce([((v-u)**2).sum(axis=-1) for v,u in [(a,b),(b,c),(a,c)]])
    measurements[n+' aspect'] = float((longest/cross).max())
for side,name in ((1,'R'),(-1,'L')):
    from body import sidepoint
    # A piecewise centreline threads the inlet vanes, passes the aft lip
    # of the inner duct and turns across the cowl wall into the bay.
    passage = [sidepoint(side,s,-26,4.8) for s in (160,170,179,190,202,211,216)]
    passage.append(sidepoint(side,216,-26,-10))
    for a,b in zip(passage,passage[1:]):
        delta = np.subtract(b,a)
        for obj in select('Cheek duct|Engine cover |Intake vane'):
            if tree(obj).ray_cast(a,delta,float(np.linalg.norm(delta)))[0]:
                issue('Inlet '+obj,a)
    for x,s,z,axis,n in [(side*27.6,897+29*i,-188,(0,0,1),'Shell ') for i in range(3)]:
        pt = tree(n+name).ray_cast((x,s,z),axis,62)[0]
        if pt:
            issue('Opening '+n+name,list(pt))
for n in ['Upper • moving foil','Lower • moving foil','Tail • moving foil']:
    h = O[n].parent
    base = np.abs(geom(n)[0][:,0]).min()
    parts = [key for key in children(h.name) if key.startswith(('Rib spine','Shear web','Pultruded spar','Carbon edge','Tip closeout')) or 'core rib' in key]
    gap = min(np.abs(geom(k)[0][:,0]).min() for k in parts)-base
    measurements[n+' truss inset mm'] = float(gap)
    if gap<=0:
        issue('Root '+n,float(gap))
for n in select('Strut cap|Root lock'):
    low,high = bounds(n)
    center = (low+high)*.5
    sign = 1 if n.startswith('Strut') and center[2]>100 else -1
    for key in select('.*D-box|Shell |Swept interplane'):
        if tree(key).ray_cast(center+[0,0,sign*12],(0,0,sign),200)[0]:
            issue('Tool '+n,key)
# Slide the sleeves along the shafts. Only the short bushings are press
# fits in the illustration. The sleeve walls must stay off the rods.
sleeves = select('Joiner sleeve')
assert len(sleeves)==6
stations = []
for n in sleeves:
    p,t = geom(n)
    sign = np.sign(p[:,0].mean())
    rods = select('Floating joiner')
    rod = min(rods,key=lambda k:abs(geom(k)[0][:,2].mean()-p[:,2].mean()))
    q,_ = geom(rod)
    here,there = p[:,1:].mean(axis=0),q[:,1:].mean(axis=0)
    offset = float(np.linalg.norm(here-there))
    stations.append(offset)
    if offset>.001:
        issue('Axis offset '+n,offset)
    for dx in range(0,125,4):
        shifted = p+[sign*dx,0,0]
        if bvh(shifted,t).overlap(tree(rod)):
            issue('Sleeve vs rod '+n,dx)
    if np.min(np.abs(shifted[:,0]))<=np.max(np.abs(q[:,0])):
        issue('Sleeve still engaged '+n,124)
measurements['Worst joiner axis offset mm'] = max(stations)
for layer in bpy.context.scene.view_layers:
    mesh = [o.name for o in layer.objects if o.name in aircraft]
    measurements[layer.name] = (len(layer.objects),len(mesh),sum(len(geom(n)[1]) for n in mesh))
r = dict(issues=issues,measurements=measurements,sha256=hashlib.sha256(Path(bpy.data.filepath).read_bytes()).hexdigest())
print(json.dumps(r,indent=2))
Path(bpy.data.filepath).with_name('sections.json').write_text(json.dumps(r,indent=2)+'\n')

assert not issues
