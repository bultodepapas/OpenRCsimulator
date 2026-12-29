"""Sweep complete released left and right stacks, including covers, fittings and plugs."""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit import (O, bpy, json, np, hashlib, issue, geom, bvh, select, overlaps, bounds,
                 tree, avoid, aircraft, children, issues, measurements)


def group(n):
    return O[n].users_collection[0].name[:2]


def panels():
    # Keep the through-rod, secondary keys and shell fillets fixed. Release
    # all six transverse lock pins. Off-aircraft, assemble the struts first.
    # The enamel on the wing moves with the panel. The adjacent inboard
    # closeout remains bonded to the shell fairing during withdrawal.
    moving = [n for n in aircraft if group(n) in ('06','07','08','10','11','12','17','18','19')
              and 'root saddle' not in n and not n.startswith(('Root key','Root lock','Inboard closeout'))]
    moving.extend(n for n in aircraft if group(n)=='04' and abs(geom(n)[0][:,0].mean())>135)
    fixed = [n for n in aircraft if n not in moving and not n.startswith('Root lock')]
    exceptions = []
    for n in moving:
        p,t = geom(n)
        sign = int(np.sign(p[:,0].mean()))
        assert min(p[:,0]*sign)>0,n
        obstacles = list(overlaps(np.vstack([p,p+[sign*124,0,0]]),fixed))
        # Only sliding bearing lands and flush mating faces are designed
        # to touch. Sliding clearance is measured separately on the sleeve.
        for dx in (0,.08,.2,.5,1,2,3,4,5,7,10,14,18,24,32,40,50,60,75,90,104,124):
            moved = p+[sign*dx,0,0]
            test = None
            for k in overlaps(moved,obstacles):
                if n.startswith('Joiner landing') and k.startswith('Floating joiner'):
                    continue
                if dx==0 and n.startswith('Panel connector') and ' contact' in k:
                    continue
                if test is None:
                    test = bvh(moved,t)
                if test.overlap(tree(k)):
                    issue('Slide '+n+' vs '+k,dx)
                    obstacles.remove(k)
    measurements['Parts in both released stacks'] = len(moving)


def tools():
    for n in select('Hatch screw'):
        pt = np.mean(bounds(n),axis=0)
        for k in select('Ball link|Locknut|Pushrod|M2 threaded end|Pivot pin|Servo arm|Control horn'):
            for a in np.linspace(0,np.pi*2,17):
                if tree(k).ray_cast(pt+[1.5*np.cos(a),1.5*np.sin(a),-1.2],(0,0,-1),100)[0]:
                    issue('Driver '+n,k)
    for n in select('Servo bearer'):
        if not any(tree(n).overlap(tree(k)) for k in select('.*D-box|.*core rib|Shear web|Pultruded')):
            issue('Bearer unsupported',n)


if __name__=='__main__':
    panels()
    tools()
    path = Path(bpy.data.filepath)
    report = dict(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),issues=issues,measurements=measurements)
    path.with_name('withdraw.json').write_text(json.dumps(report,indent=2)+'\n')
    print(measurements)
    assert not issues
