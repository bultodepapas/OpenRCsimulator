"""Dorsal fin, hinged rudder and the in-mould Aria lettering."""
from math import cos, sin, sqrt, pi
from body import sidepoint, blend
from wings import shape, outline
from studio import DESIGN, box, cable, group, loft, mesh, pivot, strips, tube

HINGE = 1830
# Height, leading edge, hinge half width, trailing edge.
FIN = [(-68,1410,15,1890),(-61,1410,16,1961),(-50,1410,16.6,1985),
       (-33,1410,17,DESIGN['length']), (54,1404,17.2,1986),
       (83,1420,17,1982),(91,1498,16.7,1981),(108,1568,16.3,1979),
       (142,1615,15.9,1974),(206,1659,14.5,1964),(276,1703,12.8,1952),
       (307,1724,11.6,1946),(322,1743,10,1936),(327,1763,8,1918),
       (329,1802,4,1870)]


def profile(z):
    a,w,b = blend(z,FIN)
    return a,w,min(DESIGN['length'],b)


def finpoint(side,s,z,delta=0):
    a,w,b = profile(z)
    if s>HINGE:
        t = (s-HINGE)/(b-HINGE)
        radius = w*(1-.95*t**1.38)
    else:
        f = min(1,max(0,(s-a)/(HINGE-a)))
        radius = w*sqrt(max(0,1-(1-f)**4))*(1+.12*sin(pi*f))
    return (side*(radius+delta),s,z)


def empennage():
    group('09  ·  Fin post and rudder fittings')
    hinge = pivot('rudder_hinge',(0,HINGE,0))
    for s in (1823,1840):
        box('Fin shear web',(0,s,126),(15,4,385),'cream',.6,hinge if s>1830 else None)
        for side in (-1,1):
            tube('Post cap',(side*8,s,-65),(side*8,s,318),1.65,'carbon',14,
                 parent=hinge if s>1830 else None)
    # Close the aft fuselage against the fixed post. Nest the edges in the
    # shell laminate and leave its end face just proud of the bonded cap.
    cap = []
    for i in range(41):
        z = 4.5-73.5*cos(pi*i/40)
        cap.append([sidepoint(side,s,z,-.72) for side,s in
                    [(-1,1824.75),(1,1824.75),(1,1828.8),(-1,1828.8)]])
    loft('Fixed post closeout',cap,'navy')
    for z in (-40,30,99,164,225,282,312):
        a,w,b = profile(z)
        for moving in (False,True):
            if z<70 and not moving:
                continue
            s0,s1 = (1839,b-10) if moving else (a+11,1825)
            sections = []
            for i in range(21):
                s = s0+(s1-s0)*i/20
                width = max(.8,min(finpoint(1,s,k)[0] for k in (z-1.4,z+1.4))-1.4)
                if moving:
                    # Stay inside the double bevel in front of the moving post.
                    width = min(width,(s-HINGE-.4)/.70-1.4)
                sections.append([(x,s,z+dz) for x,dz in
                                 [(-width,-1.3),(width,-1.3),(width,1.3),(-width,1.3)]])
            loft('Rudder rib' if moving else 'Fixed fin rib',sections,'cream',hinge if moving else None)
    cable('Dorsal stringer',[(0,profile(z)[0]+14,z) for z in range(96,323,2)],2.36,'carbon')
    cable('Rudder trailing strip',[(0,profile(z)[2]-10,z) for z in range(-46,321,2)],1.08,'carbon',hinge)
    for z1,z2 in ((-40,30),(99,164),(225,282)):
        for p,q in [(z1,z2),(z2,z1)]:
            tube('Diagonal tow',(0,1840,p),(0,profile(q)[2]-15,q),1.2,'foam',10,parent=hinge)
    for z in (-39,60,159,262,303):
        # The pin seats in the forward knuckle. The aft knuckle runs free.
        tube('Hinge spool',(0,HINGE,z-7),(0,HINGE,z+7),.65,'steel')
        for sign,owner,bore in ((-1,None,.635),(1,hinge,.70)):
            label = 'Rudder hinge' + (' moving' if owner else '')
            h = z+sign*3
            box(label,(0,HINGE+sign*6.9,h),(1.4,12.2,5.5),'carbon',.12,owner)
            loft(label+' knuckle',[[(r*cos(pi*j/12),HINGE+r*sin(pi*j/12),h+dz)
                 for j in range(24)] for dz,r in [(-2.75,bore),(-2.75,.93),(2.75,.93),(2.75,bore)]],
                 'graphite',owner,loop=True)
    for side in (-1,1):
        profile_pts = [(side*x,s) for x,s in [(6,1839),(17,1842),(22,1842),
                      (39,1826),(45,1826),(46,1832),(6,1859)]]
        loft('Rudder horn',[[(x,s,z) for x,s in profile_pts] for z in (-35,-32)],'carbon',hinge,False,.5)
        tube('Clevis pivot',(side*42,1830,-36.5),(side*42,1830,-25),1.35,'steel',16,.18,hinge)
        tube('Swage collar',(side*41.85,1805,-28.36),(side*42,1829,-29),1.24,'gold',16,.15)
        tube('Ball eye',(side*42,1830,-31.3),(side*42,1830,-27),2.81,'graphite',20,.35,hinge)
    group('13  ·  Vertical tail')
    for moving in (False,True):
        rows,colors = [],[]
        lo = -68 if moving else 69
        zs = sorted(set([lo,329]+list(range(lo,320,3))+[k[0] for k in FIN if k[0]>=lo]))
        for z in zs:
            a,w,b = profile(z)
            row = []
            marks = []
            if moving:
                # Paired gold and white bows on the blue rudder.
                p = min(1,max(0,(z-32)/265))
                edge = .038+.855*(1-p)**1.65
                segs = [(0,'navy',8),(edge,'gold',2),(edge+.04,'white',7),
                        (edge+.075,'red',9)]
            else:
                # Fair the piping in side elevation, independent of the abrupt
                # change of chord where the dorsal fillet joins the fuselage.
                station, = blend(z, [(69,1758),(87,1726),(108,1705),(142,1683),
                                    (160,1680),(180,1686),(206,1698),(276,1732),
                                    (307,1748),(322,1763),(327,1778),(329,1809)])
                edge = (station-a)/(1829-a)
                unit = min(.007,1/(1829-a))
                segs = [(0,'red',14),(edge-9*unit,'vermillion',3),(edge,'gold',2),
                        (edge+6*unit,'white',3),(edge+15*unit,'navy',18)]
            for j,(st,m,n) in enumerate(segs):
                end = 1 if j==len(segs)-1 else segs[j+1][0]
                for k in range(n):
                    t = st+(end-st)*((k/n)**2 if j==0 else k/n)
                    s = (1831+(b-1831)*t) if moving else (a+(1829-a)*t)
                    if moving:
                        s += .63*w*(1-t)**2
                    row.append(finpoint(1,s,z))
                    marks.append(m if z<318 else 'red')
            row.append(finpoint(1,b if moving else 1829,z))
            row += [(-x,s,zz) for x,s,zz in reversed(row if moving else row[1:])]
            if moving:
                row.append((0,HINGE+1.1,z))
            rows.append(row)
            if z<329:
                colors.extend(marks+['navy']+marks[::-1]+(['navy','navy'] if moving else []))
        shell('Rudder' if moving else 'Swept fin',rows,colors,hinge if moving else None)
    return hinge


def shell(name,rows,colors,parent):
    """A returned lower socket, closed crown and tapered composite lining."""
    moving = parent is not None
    n = len(rows[0])
    inside = []
    for row in rows:
        z = row[0][2]
        start,end = min(p[1] for p in row),max(p[1] for p in row)
        for x,s,_ in row:
            # Carry the full sheet around the nose. Thin it at the trailing edge.
            fraction = (s-start)/(end-start)
            width = abs(x)
            inset = min(.85,width*.35)
            inner_x = x-inset if x>0 else x+inset
            inner_s = s + (1-2*fraction)*1.1
            inner_z = z - .85*max(0,(z-321)/8)**2
            inside.append((inner_x,inner_s,inner_z))
    outer = [p for row in rows for p in row]
    count = len(outer)
    faces = strips(n,len(rows))
    colors += ['cream']*len(faces)
    faces += [tuple(count+i for i in reversed(face)) for face in faces]
    for i in range(n):
        j = (i+1)%n
        faces.append((i,j,j+count,i+count))
        colors.append('graphite')
    # Bridge opposite sides across each cap. Avoid long, nearly collinear
    # triangulations on the last section of the curved profile.
    for base,material in ((count-n,'red'),(2*count-n,'cream')):
        tip = base+n-1 if moving else base
        a,b = (base,base+n-2) if moving else (base+1,base+n-1)
        faces.append((tip,a,b))
        colors.append(material)
        while b-a>1:
            faces.append((a,a+1,b-1,b))
            colors.append(material)
            a,b = a+1,b-1
    mesh(name,outer+inside,faces,colors,parent)


def stroke(name,mapping,pairs,mat):
    """Drape a continuous ribbon through paired outer and inner mitres."""
    def along(p,q,t):
        return tuple(v+(w-v)*t for v,w in zip(p,q))
    rows = []
    for i,((a,b),(d,c)) in enumerate(zip(pairs,pairs[1:])):
        steps = 10 if max(abs(u-v) for p,q in ((a,d),(b,c)) for u,v in zip(p,q))>.5 else 5
        for k in range(int(i>0),steps+1):
            p,q = along(a,d,k/steps),along(b,c,k/steps)
            rows.append([mapping(*along(p,q,j/5),depth) for depth,js in
                         ((.32,range(6)),(-.31,range(5,-1,-1))) for j in js])
    loft(name,rows,mat,paired=True)


def wordmark(mapping,color='navy',highlight='gold'):
    def draw(*pairs,key=color):
        stroke('ARIA  •  enamel',mapping,pairs,key)
    for l in (0,3.49):
        draw(((l,0),(l+.31,0)),((l+.62,1),(l+.737,.676)),
             ((l+.92,1),(l+.831,.676)),((l+1.285,0),(l+.97,0)))
        draw(((l+.485,.235),(l+.896,.235)),((l+.592,.407),(l+.855,.407)),key=highlight)
    # The bowl and stem are one ribbon. A narrow stencil break frees the leg.
    draw(((1.44,0),(1.728,0)),((1.605,1),(1.86,.795)),
         ((2.58,1),(2.39,.795)),((2.72,.865),(2.43,.75)),
         ((2.66,.49),(2.4,.59)),((2.48,.354),(2.34,.55)),
         ((1.833,.354),(1.867,.55)))
    draw(((2.425,0),(2.775,0)),((2.14,.33),(2.475,.33)))
    draw(((2.96,0),(3.261,0)),((3.124,1),(3.425,1)))


def crest(mapping,mat='white'):
    stroke('A  •  swallow',mapping,[
        ((0,0),(.22,.04)),((.64,1),(.689,.81)),
        ((.81,1),(.772,.81)),((1.21,0),(1,0))],mat)
    for pairs in [
            [((.325,.167),(.84,.358)),((.436,.358),(.78,.49))],
            [((.28,.027),(.7,.166)),((.35,.156),(.75,.277))]]:
        stroke('A  •  swallow',mapping,pairs,'gold')


def numerals(mapping,mat):
    stroke('Hull number',mapping,[
        ((0,.79),(.04,1)),((.40,.79),(.65,1)),((.38,.68),(.60,.565)),
        ((.025,.419),(.25,.315)),((0,0),(.244,.207)),((.52,0),(.55,.207))],mat)
    stroke('Hull number',mapping,[
        ((.773,.79),(.804,1)),((1.067,.79),(1.394,1)),((.752,0),(1.014,0))],mat)


def finish():
    empennage()
    group('04  ·  Signature and race markings')
    for side in (-1,1):
        def write(u,v,depth):
            s = 1199-side*(u-2.39)*75
            return sidepoint(side,s,(v-.5)*55.5+.018*(s-1199)-6,depth)
        wordmark(write)
        def number(u,v,depth):
            s = (1449 if side<0 else 950)-side*(u-.69)*34
            return sidepoint(side,s,(v-.5)*34+.018*(s-1199)+3.4,depth)
        numerals(number,'burnished gold')
        def nose(u,v,depth):
            return sidepoint(side,418-side*(u-.605)*51,64+v*39,depth)
        crest(nose)
        def badge(u,v,depth):
            return finpoint(side,1775-side*(u-.604)*71,168+v*94,depth)
        crest(badge)
        def wing(u,v,depth):
            x = side*323+(u-2.387)*68
            a,h,_,_,_ = outline('upper',abs(x))
            return shape('upper',x,a+(h-a)*.641-(v-.5)*48,1,depth)
        if side<0:
            wordmark(wing)
        else:
            def reg(u,v,depth):
                x = 361+(u-.695)*80
                a,h,_,_,_ = outline('upper',x)
                return shape('upper',x,a+(h-a)*.624-(v-.5)*78,1,depth)
            numerals(reg,'navy')
