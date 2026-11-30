"""Independent scalar reconstruction of default hedges and camera-facing atlas extents."""
import json, math
from pathlib import Path
from PIL import Image
base=Path("app/assets/landscape/vegetation/impostors")
name="bush_common_flowers_4view"
atlas=json.loads((base/(name+".json")).read_text())
im=Image.open(base/(name+".png")).convert("RGBA")
px=im.width//4
half_ratio=0.5*atlas["frame_world_size_m"][0]/atlas["source_height_m"]
alpha=im.getchannel("A").point(lambda x: 255 if x>=math.ceil(0.32*255) else 0)
print("atlas frame alpha regions", [alpha.crop((i*px,0,(i+1)*px,im.height)).getbbox() for i in range(4)])
def h(a,b,c):
    x=(a*73856093)^(b*19349663)^(c*83492791)
    x=(x^(x>>13))*1274126177
    x=x^(x>>16)
    return (x&0xffff)/65536
def seed(s):
    a=2166136261
    for b in s.encode(): a=((a^b)*16777619)&0xffffffff
    return a
for g in json.load(open("app/data/scenery/default.json"))["groups"]:
    if g["type"]!="hedge":continue
    id=g["id"]; k=seed(id); pts=[(e,-n) for n,e in g["points"]["value"]]; cand=[]
    for (x,z),(x2,z2) in zip(pts,pts[1:]):
        dx,dz=x2-x,z2-z; length=math.hypot(dx,dz); dx,dz=dx/length,dz/length
        for step in range(math.floor(length/1.35)):
            i=len(cand); along=1.35*(step+0.5)
            along+=(h(k,i,41)*2-1)*max(0,min(0.18,along-.1,length-along-.1))
            lat=(h(k,i,43)-.5)*min(g["width"]["value"]*.7,1)
            yaw=math.atan2(-dz,dx)+(h(k,i,47)-.5)*.28
            height=g["height"]["value"]*(.82+.30*h(k,i,53))
            cand.append((i,h(k,i,59),x+dx*along-dz*lat,z+dz*along+dx*lat,yaw,height*half_ratio))
    for quality,(rank,cap) in {"low":(.45,64),"balanced":(.74,128),"high":(1.,256)}.items():
        inst=sorted((p for p in cand if p[1]<=rank),key=lambda p:(p[1],p[0]))[:cap]
        src=max((p[3]+abs(math.sin(p[4]))*p[5],p[0]) for p in inst)
        # Camera faces due west from east of the hedge, so right points -Z.
        draw=[]
        for i,rank,x,z,yaw,hr in inst:
            frame=math.floor(((-yaw)%(2*math.pi))/(math.pi*.5)+.5)%4
            left,_,_,_=alpha.crop((frame*px,0,(frame+1)*px,im.height)).getbbox()
            # At centre of leftmost atlas texel strictly above the shader threshold.
            draw.append((z+(1-2*(left+.5)/px)*hr,i,frame,left))
        obs=max(draw)
        print(id,quality,"staticMaxZ",src,"alphaMaxZ",obs,"outside metres",round(obs[0]-src[0],5))
