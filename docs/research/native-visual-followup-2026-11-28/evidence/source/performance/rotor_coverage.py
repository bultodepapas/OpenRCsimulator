"""Independent center-evaluated triangle/phase support. No Godot, GL or image rendering."""
import math, hashlib, json,zipfile
from pathlib import Path
import numpy as np
from PIL import Image
root=Path.cwd()
output=root/'tmp/native-visual-audit/phase2/performance'
source=root/'tmp/native-visual-audit/phase2/hosted'
focal=540/math.tan(math.radians(25))
def perspective(xyz):
    return np.array([960,-540]) + focal * xyz[:2]/(-xyz[2])
def support(row, candidate):
    c=row['controls']; axis=c['axis_cosine']; phase=c['phase_rad']
    s=math.sqrt(1-axis**2); rotation=np.array([[1,0,0],[0,axis,-s],[0,s,axis]])
    scale=np.array(c['scale'])
    # Each production ring has two coincident vertices per angular station,
    # expanded in opposite radial directions by the production vertex shader.
    T=rotation@np.diag(scale); margin_best=0.; supported=set(); strongest=0.
    for side in [1,-1]:
      # x/y centerline coordinates use author units, and the thin package sits
      # on either side of the blade plane. Both are the production values.
      for frac in [.66,.93]:
        radius=c['radius_local_m']*frac
        vertices=[]
        for k in range(65):
          a=2*math.pi*k/64
          cs,ss=math.cos(a),math.sin(a)
          local=radius*np.array([cs,ss])
          center=np.array(c['mount_position'])+T@np.array([*local,side*.0015])
          norm=T@np.array([cs,ss,0]);norm/=np.linalg.norm(norm)
          mpp=-center[2]/focal
          projected_radius=np.linalg.norm((T@np.array([*local,0]))[:2])/mpp
          tangent=T@np.array([-local[1],local[0],0])
          projected_tangent=focal*(tangent[:2]*(-center[2])+center[:2]*tangent[2])/center[2]**2
          speed=max(np.linalg.norm(projected_tangent) if candidate else projected_radius,1)
          radial_projection=max(np.linalg.norm(norm[:2]),.06)
          world_width=max(c['width_m'],c['min_px']*mpp/radial_projection)
          facing=side*np.dot(rotation[:,2],-center/np.linalg.norm(center))
          for uv in (-1,1):
            vertex=center+norm*uv*world_width*1.5
            uv_px=perspective(vertex)*np.array([1,-1])
            vertices.append((uv_px, -vertex[2], np.array([*local, speed,facing,uv])))
        for k in range(64):
          for indices in ((2*k,2*k+1,2*k+2),(2*k+1,2*k+3,2*k+2)):
            V=np.array([vertices[i][0] for i in indices]); depths=np.array([vertices[i][1] for i in indices])
            vals=np.array([vertices[i][2] for i in indices])
            matrix=np.array([V[1]-V[0],V[2]-V[0]]).T
            if abs(np.linalg.det(matrix))<1e-12: continue
            xmin,ymin=np.floor(np.min(V,axis=0)-.5).astype(int)
            xmax,ymax=np.ceil(np.max(V,axis=0)-.5).astype(int)
            grid=np.mgrid[xmin:xmax+1,ymin:ymax+1].reshape(2,-1).T+.5
            uv=(grid-V[0])@np.linalg.inv(matrix).T
            weights=np.column_stack([1-uv.sum(axis=1),uv])
            inside=(weights>=-1e-8).all(axis=1)
            weights=weights[inside]/depths
            if not len(weights):continue
            values=(weights@vals)/weights.sum(axis=1)[:,None]
            angle=np.arctan2(values[:,1],values[:,0])
            # angular distance to the nearer of two opposite stopped point sources.
            dist=abs((angle-phase+np.pi*.5)%np.pi-np.pi*.5)
            edge=np.maximum(.5*c['width_m']/radius,.5*c['min_px']/values[:,2])
            facing=values[:,3]>0
            if facing.any():
              margin_best=max(margin_best,float((edge[facing]/np.maximum(dist[facing],1e-12)).max()))
            for xy,ratio in zip(grid[inside][facing],(dist[facing]/edge[facing])):
              if ratio<1:supported.add(tuple(xy))
    bbox=None if not supported else [int(op(v[i] for v in supported)) for op,i in [(min,0),(min,1),(max,0),(max,1)]]
    return dict(supported_pixel_centers=len(supported),maximum_half_width_over_distance=margin_best,pixel_index_bounds=bbox)
results={}
for p in source.glob('*rotor.zip'):
    with zipfile.ZipFile(p) as z:
        r=json.loads(z.read('1-baseline/images/capture.json'))
        result={}
        for row in r['records']:
            if row['controls']['omega_rad_s']!=0:continue
            name=row['view']
            with z.open('1-baseline/images/'+name+'.png') as member:
                img=np.asarray(Image.open(member).convert('RGB'))
            result[name]=dict(observed_nonbackground=int((img!=img[0,0]).any(axis=2).sum()),baseline=support(row,False),candidate=support(row,True))
    results[p.stem]=result
data=dict(description='Independent projected CPU triangle center coverage. Perspective-correct interpolation, held stationary phases, stock ring inner/outer radius, fit scale, both sides, two triangles per station. Counts represent angular support at pixel centers on face-visible triangle interiors; ignores MSAA partial cover, edge-quad helper execution and output quantization. Actual baseline PNG nonbackground counts are independent measurements. Candidate is a prediction only.',results=results)
(output/'rotor-blank-diagnosis.json').write_text(json.dumps(data,indent=2)+'\n')
print(json.dumps(results,indent=1))
