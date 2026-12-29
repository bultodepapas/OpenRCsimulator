"""Targeted installation tests on an opened Aria file, using evaluated triangles in mm."""
import bpy
import hashlib
import json
import re
import sys
from math import radians
from pathlib import Path
from functools import lru_cache

import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

O = bpy.context.scene.objects
D = bpy.context.evaluated_depsgraph_get()
aircraft = [o.name for o in O if o.type=='MESH' and o.name!='Floor']
issues = {}
measurements = {}
scale = np.array([1000,-1000,1000])


def select(pattern):
    return [n for n in aircraft if re.match(pattern,n)]


def children(name):
    return [ob.name for ob in O[name].children_recursive if ob.type=='MESH']


def issue(key, detail):
    if key not in issues:
        print('CHECK',key,detail,flush=True)
        issues[key] = detail


@lru_cache(None)
def geom(n):
    obj = O[n].evaluated_get(D)
    m = obj.data
    p = np.empty((len(m.vertices),3),np.float32)
    m.vertices.foreach_get('co',p.ravel())
    w = np.array(obj.matrix_world)
    m.calc_loop_triangles()
    tri = np.empty((len(m.loop_triangles),3),np.int32)
    m.loop_triangles.foreach_get('vertices',tri.ravel())
    return (p@w[:3,:3].T+w[:3,3])*scale,tri


def bvh(pts,tri):
    return BVHTree.FromPolygons(pts.tolist(),tri.tolist(),all_triangles=True)


@lru_cache(None)
def tree(n):
    return bvh(*geom(n))


@lru_cache(None)
def bounds(n):
    ob = O[n].evaluated_get(D)
    p = np.array([ob.matrix_world @ Vector(c) for c in ob.bound_box])*scale
    return p.min(axis=0),p.max(axis=0)


def overlaps(p,names):
    lo,hi = p.min(axis=0),p.max(axis=0)
    for n in names:
        a,b = bounds(n)
        if all(lo<=b) and all(hi>=a):
            yield n


def avoid(a,b,required=False):
    assert select(a) and select(b), (a,b)
    for n in select(a):
        contacts = [k for k in overlaps(geom(n)[0],select(b)) if n!=k and tree(n).overlap(tree(k))]
        if required and not contacts:
            issue('Missing seat '+n,b)
        if contacts and not required:
            issue('Interference '+n,contacts)


def static():
    avoid('Input [|] layshaft','Motor [|] rear cap',True)
    avoid('Input [|] layshaft','Motor [|] shaft retainer',True)
    avoid('Input [|] layshaft','Motor [|] stator')
    avoid('Motor [|] phase [ABC]','Motor [|] bearing pedestal',True)
    avoid('.*axle bearing','Left main axle|Right main axle|Tail axle')
    avoid('.*axle bearing','.*axle thrust seal',True)
    avoid('Motor phase','Motor mount plate|Firewall web|Firewall upright')
    avoid('Motor [|] phase [ABC]|Motor [|] stator','Motor [|] rear cap|Motor [|] vented bell|Motor [|] rotor band')
    avoid('Inner [|] flanged','Input [|] flanged')
    avoid('DC input','Cooling vane|DC link capacitor|Capacitor')
    avoid('Braided rudder|Swage collar|Ball eye','Shell |Rudder horn')
    avoid('Gear compression post','Sled tenon',True)
    avoid('Gear compression post','Gear attachment',True)
    avoid('Joiner sleeve','Root socket')
    avoid('Joiner sleeve','Joiner rib shoe',True)
    avoid('Joiner rib shoe','Rib spine|.*core rib',True)
    avoid('PWM lead','Servo bearer|Threaded insert|Ear insert')
    avoid('.*digital servo','Case ear',True)
    avoid('Case ear','Servo bearer',True)
    avoid('Hinge barrel|Hinge dowel','.*D-box|.*moving foil')
    avoid('Swept interplane','.*D-box|Shear web|Pultruded')
    avoid('Strut hard point|Incidence dowel|Strut retention','Pultruded spar cap|Shear web')
    avoid('Root key|Root socket|Floating joiner|.*aileron [LR] sleeve|Elevator [LR] sleeve','Longitudinal carbon tape')
    avoid('Root key','Root lock|Incidence collar|Shell ')
    avoid('Incidence foot','Incidence collar',True)
    avoid('Incidence foot','Rib spine',True)
    avoid('Hinge dowel','Hinge barrel',True)
    assert not select('Servo entry|Ear clearance|Servo bore|Duct throat|Register drill')
    assert all(c.driver.is_valid for obj in O if obj.animation_data for c in obj.animation_data.drivers)
    avoid('Latch plunger','Canopy tongue')
    avoid('Cowl anchor','F00 ',True)
    avoid('PWM lead|.*aileron [LR] sleeve|Elevator [LR] sleeve','Root socket|Joiner sleeve|Floating joiner|Shear web|F0[0-9] |Shell |Rib spine|.*core rib')
    avoid('Hook and loop','Carbon equipment bearer')
    avoid('Balance plug dock','Flange washer|Socket cap')
    avoid('Hatch screw','Threaded insert',True)
    avoid('.*digital servo|Servo arm|Gearcase','.*D-box|Rib spine|.*core rib|Shear web')
    avoid('Servo arm','Gearcase|.*digital servo|Servo access|Inspection seal|Flexible boot')
    avoid('Front [|] 22|Aft [|] 22','.*slotted ogive')
    avoid('.*axle tire','.*wheel pant')
    avoid('Petrol blue|Canopy reveal','Upper •|Root socket|Joiner sleeve|Upper aileron|Inboard closeout|F0[1-4]')
    art = [n for n in aircraft if O[n].users_collection[0].name.startswith('04')]
    for i,a in enumerate(art):
        for b in overlaps(geom(a)[0],art[i+1:]):
            if tree(a).overlap(tree(b)):
                issue('Enamel '+a,b)
    for n in select('.*D-box|.*moving foil|Swept fin$|Rudder$|Shell |Petrol blue|Engine cover |.*[|] 22'):
        p,t = geom(n)
        cross = [(i,j) for i,j in tree(n).overlap(tree(n)) if i<j and not set(t[i])&set(t[j])]
        if cross:
            issue('Self '+n,[len(cross),p[t[cross[0][0]]].mean(axis=0).round(3).tolist()])
    for n in select('Swept interplane blade$|.*D-box$|.*moving foil$'):
        p,t = geom(n)
        target = tree(n+'.001')
        error = max(target.find_nearest(v)[3] for v in p*[-1,1,1])
        measurements[n+' reflected to mate mm'] = error
        if error>.01:
            issue('Mirror '+n,error)


def lift(root, obstacles, heights):
    for n in children(root):
        p,t = geom(n)
        near = list(overlaps(np.vstack([p,p+[0,0,max(heights)]]),obstacles))
        for z in heights:
            moved = p+[0,0,z]
            test = None
            for k in overlaps(moved,near):
                if test is None:
                    test = bvh(moved,t)
                if test.overlap(tree(k)):
                    issue('Lift '+n+' vs '+k,z)
                    near.remove(k)


def service():
    hood = children('canopy_hatch')
    fixed = [k for k in aircraft if k not in hood and not k.startswith(('Latch washer','Flush socket','Latch plunger'))]
    lift('canopy_hatch',fixed,[.12,.25,.5,.75,1,2,4,6,10,15,22,30,40,50,65,90,150,230,300])
    straps = select('Hook and loop|Finger tab|Hook return|Moulded buckle|Webbing selvedge')
    for pack in ('pack_left','pack_right'):
        near = [n for n in fixed if n not in children(pack)+straps]
        def unplug(distance):
            O[pack]['unplug_mm'] = float(distance)
            O[pack].update_tag()
            bpy.context.view_layer.update()
            for fn in (geom,tree,bounds):
                fn.cache_clear()
        for separation in (.12,.25,.5,1,3,5,8):
            unplug(separation)
            for n in children(pack+'_plug'):
                for k in overlaps(geom(n)[0],near):
                    if tree(n).overlap(tree(k)):
                        issue('Unplug '+n+' vs '+k,separation)
        lift(pack,near,[.12,.25,.5,1,*range(2,283,4)])
        unplug(0)
    for x,s,z in [(38,955,0),(-38,955,0),(-32,788,-4),(7,807,-5),(0,394,-4)]:
        for n in select('Shell |Root socket|Hatch return|.*D-box|F0'):
            if tree(n).ray_cast((x,s,z),(0,0,1))[0]:
                issue('Tool path '+str((x,s,z)),n)


def poses():
    surfaces = select('.*moving foil$|.*moving foil.001$|Rudder$')
    for n in surfaces:
        h = O[n].parent
        pivot = np.array(h.matrix_world.translation)*scale
        rudder = n=='Rudder'
        axis = np.array(h.matrix_world)[:3,2 if rudder else 0]*[-1,1,-1]
        fixed = select('Shell |Swept fin$|.*D-box|Inboard closeout|Tail • moving foil|.*post closeout' if rudder
                       else 'Shell |.*D-box|Inboard closeout|Rudder$')
        fixed += [k for k in select('Hinge dowel|Hinge barrel|Hinge leaf|Hinge spool|Rudder hinge') if O[k].parent.name=='airplane']
        parts = [k for k in children(h.name) if k in surfaces or k.startswith(
            ('Hinge barrel','Hinge leaf','Rudder hinge moving','Control horn','Rudder horn','Clevis pivot','Ball eye','Shear web','Pivot pin','Ball link','Rudder rib'))]
        for part in parts:
            p,t = geom(part)
            for a in range(-30,31,1 if rudder else 2):
                rot = np.asarray(Matrix.Rotation(radians(a),3,Vector(axis)))
                v = (p-pivot)@rot.T+pivot
                test = None
                for k in overlaps(v,fixed):
                    if test is None:
                        test = bvh(v,t)
                    if test.overlap(tree(k)):
                        issue('Pose '+part+' vs '+k,a)



def outside():
    # Outside-in rays find reinforcement showing through the lacquer.
    for n in select('Longitudinal carbon tape|Firewall upright|Pultruded spar cap|Carbon edge tape|PWM lead'):
        p = geom(n)[0]
        side = 1 if p[:,0].mean()>0 else -1
        mx = -1000
        if n.startswith(('Longitudinal','Firewall')):
            skin = tree('Shell '+('R' if side>0 else 'L'))
            for x,s,z in p:
                if s<311:
                    continue
                pt = skin.ray_cast((side*160,s,z),(-side,0,0))[0]
                if pt:
                    mx = max(mx,abs(x)-abs(pt.x))
        else:
            key,z0 = min([('Upper',164),('Lower',-107),('Tail',30)],key=lambda k:abs(k[1]-p[:,2].mean()))
            kind = 'moving foil' if O[n].parent.name.endswith('_hinge') else 'D-box'
            skin = tree(key+' • '+kind+('.001' if side>0 else ''))
            covers = [tree(k) for k in select('Servo access|Inspection seal') if
                      bounds(k)[0][0]*side>0 and abs(bounds(k)[0][2]-z0)<30]
            for x,s,z in p:
                sign = 1 if z>z0 else -1
                pt = skin.ray_cast((x,s,z0+sign*50),(0,0,-sign))[0]
                if n.startswith('PWM') and (not pt or sign*(pt.z-z0)<0):
                    # A ray through a service port sees the other skin.
                    # Test the exposed face of the fitted cover as well.
                    points = [t.ray_cast((x,s,z0+sign*50),(0,0,-sign))[0] for t in covers]
                    pt = next((v for v in points if v and (v.z-z0)*sign>0),None)
                    if not pt:
                        issue('Uncovered cable '+n,[x,s,z])
                if pt:
                    mx = max(mx,sign*(z-pt.z))
        if mx>.015:
            issue('Breakthrough '+n,round(float(mx),4))
        k = 'Peak exposure mm '+n.split('.')[0]
        measurements[k] = max(measurements.get(k,-1000),float(mx))


def articulated():
    hinges = [o for o in O if o.type=='EMPTY' and o.name.endswith('_hinge')]
    assert len(hinges)==7
    front = O['propeller']
    def update():
        bpy.context.view_layer.update()
        for fn in (geom,tree,bounds):
            fn.cache_clear()
    def spun(name,owner,deg):
        p,t = geom(name)
        mat = O[owner].matrix_world
        tr = np.array(mat @ Matrix.Rotation(radians(deg),4,'Y') @ mat.inverted())
        return bvh(((p/scale)@tr[:3,:3].T+tr[:3,3])*scale,t)
    for a in np.linspace(0,22.5,37):
        pinion = spun('Input | helical pinion','motor_rotor',a)
        wheel = spun('Outer | helical wheel','propeller_rear',-a/3.875)
        if pinion.overlap(wheel):
            issue('Meshing overlap',a)
    error = rigid = 0
    worst = [0.,0.]
    for a,elevator in [(a,a) for a in (0,5,-5,10,-10,15,-15,20,-20,25,-25,30,-30)]+[(30,-30),(-30,30),(0,0)]:
        for h in hinges:
            angle = elevator if h.name.startswith('elevator') else -a if 'aileron_right' in h.name else a
            h.rotation_euler[2 if h.name=='rudder_hinge' else 0] = radians(angle)
        front.rotation_euler[1] = radians(a)
        update()
        assert abs(O['propeller_rear'].rotation_euler[1]+radians(a))<1e-5
        assert abs(O['motor_rotor'].rotation_euler[1]-3.875*radians(a))<1e-5
        lengths = [0.,0.]
        for n in select('Pushrod|Braided rudder aft|Braided rudder cable'):
            part = O[n].parent
            track = part.constraints[0]
            if n.startswith('Pushrod'):
                assert track.type=='DAMPED_TRACK'
                length = part['length_mm']*.001
                separation = (part.matrix_world.translation-track.target.matrix_world.translation).length
                rigid = max(rigid,abs(separation-length)*1000)
                assert max(abs(v-1) for v in part.matrix_world.to_scale())<1e-5
            else:
                length = track.rest_length
                side = int(part.matrix_world.translation.x>0)
                lengths[side] += ((part.matrix_world.translation-track.target.matrix_world.translation).length-length)*1000
            reached = part.matrix_world @ Vector((0,length,0))
            error = max(error,(reached-track.target.matrix_world.translation).length*1000)
        worst = [max(v,abs(d)) for v,d in zip(worst,lengths)]
        for left,right in [
                ('Servo arm|Pushrod|Ball link|Pivot pin|M2 threaded end|Locknut|Output spline','Servo access|Inspection seal|Flexible boot|.*D-box|Gearcase|.*digital servo'),
                ('Braided rudder|Swage collar|Ball eye','Shell |Rudder horn|Fairlead liner'),
                ('Rudder$|Rudder horn|Ball eye|Clevis pivot','Tail • moving foil|.*post closeout'),
                ('Motor [|] phase [ABC]','Motor [|] rear cap|Motor [|] vented bell|Motor [|] rotor band')]:
            for n in select(left):
                for k in overlaps(geom(n)[0],select(right)):
                    if tree(n).overlap(tree(k)):
                        issue('Articulated '+n+' vs '+k,a)
    measurements['Rudder free path variation left and right mm'] = worst
    if max(worst)>.1:
        issue('Rudder length',worst)
    measurements['Max pushrod length deviation mm'] = rigid
    if rigid>.002:
        issue('Rod length',rigid)
    measurements['Largest tracking error mm'] = error
    if error>.002:
        issue('Endpoint tracking',error)
    for h in hinges:
        h.rotation_euler[2 if h.name=='rudder_hinge' else 0] = 0
    front.rotation_euler[1] = 0
    update()


if __name__=='__main__':
    static()
    outside()
    service()
    if '--quick' not in sys.argv:
        poses()
        articulated()
    path = Path(bpy.data.filepath)
    report = dict(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),issues=issues,measurements=measurements)
    print(json.dumps(report,indent=2))
    path.with_name('fit.json').write_text(json.dumps(report,indent=2)+'\n')
    assert not issues

