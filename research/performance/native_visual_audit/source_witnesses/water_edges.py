"""Read the shipped Godot RSCC resource, classify hanging edges, evaluate its shader waves."""
from collections import defaultdict, Counter
from pathlib import Path
import ctypes, ctypes.util, json, math, struct, hashlib

asset = Path("app/assets/landscape/lake/default_geometry.res")
packed = asset.read_bytes()
mode, block_size, length = struct.unpack_from("<3I", packed, 4)
assert packed[:4] == b"RSCC" and mode == 2
num_blocks = length // block_size + 1
sizes = struct.unpack_from(f"<{num_blocks}I", packed, 16)
offset = 16 + 4 * num_blocks
z = ctypes.CDLL(ctypes.util.find_library("zstd"))
z.ZSTD_decompress.restype = ctypes.c_size_t
buf = ctypes.create_string_buffer(block_size)
raw = bytearray()
for size in sizes:
    n = z.ZSTD_decompress(buf, block_size, packed[offset:offset+size], size)
    assert n <= block_size
    raw.extend(buf.raw[:n])
    offset += size
assert len(raw) == length and raw[-4:] == b"RSRC"
# metadata/water_arrays is indexed 10 in this file. ARRAY=30, PackedVector3Array=35.
marker = struct.pack("<4I", 10, 30, 13, 35)
assert raw.count(marker) == 1
offset = raw.index(marker) + 12
arrays = {}
for i in range(13):
    typ = struct.unpack_from("<I", raw, offset)[0]
    offset += 4
    if typ == 1:
        continue
    assert typ in [35, 37]
    count = struct.unpack_from("<I", raw, offset)[0]
    offset += 4
    fmt = "<3f" if typ == 35 else "<2f"
    size = struct.calcsize(fmt) * count
    arrays[i] = list(struct.iter_unpack(fmt, raw[offset:offset+size]))
    offset += size
assert len(arrays[0]) == len(arrays[5]) and len(arrays[0]) % 3 == 0
lake = json.loads(Path("app/data/fields/lake.json").read_text())
waves = lake["waves"]["components"]
fade_m = lake["waves"]["shore_fade_m"]
shore = {}
pos = []
for (x,y,zpos), (distance, zero) in zip(arrays[0],arrays[5]):
    assert y == zero == 0.0
    p = (round(x*4096),round(zpos*4096))
    assert p[0]/4096 == x and p[1]/4096 == zpos
    assert shore.get(p,distance) == distance
    shore[p] = distance
    pos.append(p)
edges = Counter()
for i in range(0,len(pos),3):
    a,b,c = pos[i:i+3]
    for u,v in [(a,b),(b,c),(c,a)]:
        edges[u,v] += 1
unpaired = [(a,b) for (a,b) in edges if not edges[b,a]]
groups = defaultdict(list)
for a,b in unpaired:
    dx,dz = (b[0]-a[0],b[1]-a[1])
    g = math.gcd(dx,dz)
    ux,uz = dx//g,dz//g
    if ux < 0 or (ux==0 and uz<0): ux,uz = -ux,-uz
    groups[(ux,uz,ux*a[1]-uz*a[0])].append((a,b))
junctions = []
for (ux,uz,_), segments in groups.items():
    dot = lambda p: p[0]*ux + p[1]*uz
    for a,b in segments:
        la,lb=dot(a),dot(b)
        direction = 1 if lb>la else -1
        reverse = [(u,v) for u,v in segments if (dot(v)-dot(u))*direction<0
                   and min(la,lb)<=min(dot(u),dot(v))<max(dot(u),dot(v))<=max(la,lb)]
        if not reverse:
            continue
        assert abs(lb-la) == sum(abs(dot(u)-dot(v)) for u,v in reverse)
        for m in {p for edge in reverse for p in edge} - {a,b}:
            junctions.append((a,m,b,(dot(m)-la)/(lb-la)))
def h(p,t):
    e,zpos = p[0]/4096,p[1]/4096
    f=min(1., max(0.,shore[p]/fade_m))
    return f*f*(3-2*f)*sum(w["amplitude_m"]*math.sin(math.tau / w["wavelength_m"]*
        (-zpos*math.cos(w["heading_rad"])+e*math.sin(w["heading_rad"]))
        -math.tau*t/w["period_s"]+w["phase_rad"]) for w in waves)
def xyz(p):
    return [p[0]/4096,p[1]/4096]
best=None
for tick in range(960):
    t=tick/240
    for a,m,b,ratio in junctions:
        actual=h(m,t)
        interpolated=(1-ratio)*h(a,t)+ratio*h(b,t)
        gap=abs(actual-interpolated)
        if best is None or gap>best["gap_m"]:
            best=dict(gap_m=gap,tick=tick,t_s=t,a_xz=xyz(a),m_xz=xyz(m),b_xz=xyz(b),ratio=ratio,
                fine_y_offset_m=actual,coarse_y_offset_m=interpolated,shore_m=shore[m])
if __name__=="__main__":
    print(json.dumps(dict(resource_sha256=hashlib.sha256(packed).hexdigest(),
        triangles=len(pos)//3,vertices=len(pos),hanging_vertices=len({j[1] for j in junctions}),
        coarse_segments=len({(j[0],j[2]) for j in junctions}),worst_sample=best),indent=2))
