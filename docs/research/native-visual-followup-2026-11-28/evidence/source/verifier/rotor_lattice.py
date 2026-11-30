"""Geometric fragment-center diagnostic for the hosted stopped-rotor poses."""
import itertools
import json
import math
import numpy as np
from pathlib import Path

N = 64
F = 540 / math.tan(math.radians(25))
SCALE = .775 / .79136735200882
SAMPLES = ((.375,.125),(.875,.375),(.125,.625),(.625,.875))

def evaluate(center,cosine,phase,candidate,pixel_y_offset=0):
    sine=math.sqrt(1-cosine*cosine)
    orientation=np.array([[1,0,0],[0,cosine,-sine],[0,sine,cosine]])
    o=np.array(center,dtype=float)
    xz=orientation@np.diag([SCALE,SCALE,1])
    hits=set()
    best=100.
    winner=None
    for fraction,side in itertools.product((.66,.93),(-1,1)):
        radius=.79136735200882*fraction
        theta=np.arange(N+1)*math.tau/N
        pos=np.column_stack((np.cos(theta)*radius,np.sin(theta)*radius,np.repeat(.0015*side,N+1)))
        pos_view=pos@xz.T+o
        depths=-pos_view[:,2]
        radial=np.column_stack((np.cos(theta),np.sin(theta),np.zeros(N+1)))@orientation.T
        projected=np.linalg.norm(radial[:,:2],axis=1)
        width=np.maximum(.008,2*depths/F/np.maximum(projected,.06))
        norm=(pos_view@(-orientation[:,2]))/np.linalg.norm(pos_view,axis=1)
        if max(norm*side)<=0:continue
        if candidate:
            tangent=np.column_stack((-pos[:,1],pos[:,0],np.zeros(N+1)))@xz.T
            differential=F*(tangent[:,:2]/depths[:,None]+pos_view[:,:2]*tangent[:,2,None]/depths[:,None]**2)
            speed=np.maximum(np.linalg.norm(differential,axis=1),1)
        else:
            raw=(pos*np.array([1,1,0]))@xz.T
            speed=np.maximum(F*np.linalg.norm(raw[:,:2],axis=1)/depths,1)
        points=np.repeat(pos_view,2,axis=0)+np.repeat(radial*width[:,None]*1.5,2,axis=0)*np.tile([-1,1],N+1)[:,None]
        z=-points[:,2];screen=np.array([960,540. + pixel_y_offset])+points[:,:2]/z[:,None]*np.array([F,-F])
        varying=np.repeat(np.column_stack((pos[:,0],pos[:,1],speed,norm*side)),2,axis=0)/z[:,None]
        for i in range(N*2):
            indices=[i,i+1,i+2]
            vertices=screen[indices]
            m=np.column_stack((vertices[1]-vertices[0],vertices[2]-vertices[0]))
            inv=np.linalg.inv(m)
            lo=np.floor(vertices.min(axis=0)-1).astype(int)
            hi=np.ceil(vertices.max(axis=0)+1).astype(int)
            coords=np.array(list(itertools.product(range(lo[0],hi[0]+1),range(lo[1],hi[1]+1))),dtype=float)
            def bary(samples):
                b=(samples-vertices[0])@inv.T
                return np.column_stack((1-b.sum(axis=1),b))
            eligible=np.any(np.stack([np.all(bary(coords+offs)>=0,axis=1) for offs in SAMPLES]),axis=0)
            if not np.any(eligible):continue
            pixels=coords[eligible]
            beta=bary(pixels+.5)
            attr=(beta@varying[indices])/((beta@(1/z[indices]))[:,None])
            angle=np.arctan2(attr[:,1],attr[:,0])
            distance=np.abs((angle-phase+math.pi/2)%math.pi-math.pi/2)
            edge=np.maximum(.5*.008/radius,1/np.maximum(attr[:,2],1))
            ratios=distance/edge
            for p,relative,sided in zip(pixels,ratios,attr[:,3]):
                if sided<=0:continue
                if relative<best:
                    best=relative;winner=[*p.tolist(),fraction,side]
                if relative<1:
                    hits.add(tuple(p.astype(int)))
    return {"lit_fragment_lattice_candidates":len(hits),"smallest_angle_over_support_halfwidth":best,
            "nearest_pixel_ring_fraction_surface":winner}

if __name__=="__main__":
    results={}
    for tag,where,cosine,phase in (("shallow0",(0,0,-14.8083564),.2,0),("shallow90",(0,0,-14.8083564),.2,math.pi/2),("faceon0",(0,0,-14.8083564),1,0),("backside",(0,0,-14.8083564),-.2,0),("offaxis",(1.9,1.1,-8),.2,0)):
        results[tag]=[evaluate(where,cosine,phase,False),evaluate(where,cosine,phase,True)]
    results["shallow0_shifted_quarterpixel"]=[evaluate((0,0,-14.8083564),.2,0,v,.25) for v in (False,True)]
    report={"results_baseline_candidate":results,"scope":"CPU interpretation of shipped 64-segment annuli and perspective-correct varyings at pixel centers with standard four-sample triangle coverage. No blend, quantization, vendor sample shading, or soft radiance prediction. Counts represent potential lit centers."}
    out=Path(__file__).with_name("rotor-lattice.json");out.write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(results))

