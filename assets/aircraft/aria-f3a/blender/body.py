"""Aria sandwich shell, removable hatch and load paths. Stations in mm."""
from math import pi, sin, cos

from studio import DESIGN, bore, cut, box, cable, group, loft, pivot, tube


def blend(x, points):
    """Cubic Hermite interpolant with shared slopes, also at the end stations."""
    if x <= points[0][0]:
        return points[0][1:]
    if x >= points[-1][0]:
        return points[-1][1:]
    i = next(j for j in range(len(points)-1) if x <= points[j+1][0])
    p,a,b,q = (points[max(i-1,0)],points[i],points[i+1],points[min(i+2,len(points)-1)])
    h = b[0]-a[0]
    u = (x-a[0])/h
    return [a[k]+(b[k]-a[k])*u*u*(3-2*u)+h*u*(1-u)*(
            (1-u)*(b[k]-p[k])/(b[0]-p[0])-u*(q[k]-a[k])/(q[0]-a[0]))
            for k in range(1,len(a))]


def section(s):
    w,b,t,p = blend(s,DESIGN['body'])
    return w,(b+t)/2,(t-b)/2,p


def point(s,angle,offset=0):
    # Parameterising a superellipse by polar angle avoids undersampling its flats.
    w,c,h,p = section(s)
    u,v = cos(angle),sin(angle)
    m = (abs(u)**p + abs(v)**p)**(-1/p)
    return (u*m*(w+offset),s,c+v*m*(h+offset))


def sidepoint(side,s,z,off=0):
    w,c,h,p = section(s)
    return (side*(w*max(0,1-abs((z-c)/h)**p)**(1/p)+off),s,z)


def hatch_line(s):
    # Fixed red shoulders at the upper wing roots. A second, broader
    # opening aft of the wing allows access to the radio and turnbuckles.
    t = min(1,max(0,(s-205)/90),max(0,(1090-s)/119))
    half_angle, = blend(s, [(205,.88),(277,.94),(421,.63),(498,.64),
                            (687,.65),(741,.69),(873,.84),(990,.84),(1090,.72)])
    return pi/2 - half_angle*(t*(2-t))**.54


def spectrum(s):
    bottom,band,top = blend(s,[
        (119,-.60,-.25,.04), (245,-.64,-.33,.055), (510,-.65,-.46,.186),
        (740,-.81,-.55,.35), (1020,-.73,-.5,.46), (1260,-.62,-.42,.59),
        (1470,-.51,-.35,.55), (1700,-.35,-.24,.32), (1829,-.25,-.139,.18)])
    # Gold piping, red shoulder and blue-black keel converge towards the rudder.
    return [(-pi/2,'navy',15),(bottom-.082,'gold',2),(bottom-.058,'white',2),
            (bottom,'ruby',2),((bottom+band)/2,'red',3),(band,'white',19),
            (top-.065,'navy',2),(top-.02,'gold',2),(top,'red',12)]


def seat_offset(s,z):
    # A shallow moulded flat under each pad. Feather the relief into the
    # unmodified shell outside the fastener footprint.
    if z>0:
        return 0
    y,r,level = (525,37,-152.77) if s<1150 else (1770,23,-77.77)
    a = max(0,min(1,(r+29-abs(y-s))/29))
    return max(0,level-z)*a*a*(3-2*a)


def skin(side, start, end, cap, name, parent=None):
    # Preserve the same number of columns across a part. Use a moulded inner
    # surface and turn the edges back, including the canopy and cowl seams.
    count = int((end-start)/6)+4
    rows,colors = [],[]
    stations = [start+(end-start)*(.5-.5*cos(pi*i/count)) for i in range(count+1)]
    # The crown closes rapidly at the two ends. A long facet spanning an end
    # leaves a triangular notch when the painted cover is seated.
    if not cap:
        for origin,d in [(205,1),(1090,-1)]:
            if start<origin<end:
                stations = [v for v in stations if abs(v-origin)>9]
                stations.extend(origin+d*t for t in (-6,-2,0,.06,.15,.42,.91,1.65,2.8,4.5,6.5,9))
    stations.sort()
    for i,s in enumerate(stations):
        lip = hatch_line(s)
        if cap:
            bands = [(lip,'navy',1),(lip+.033*(pi/2-lip),'gold',1),
                     (lip+.049*(pi/2-lip),'cerulean',2),(lip+.091*(pi/2-lip),'smoke',23)]
            limit = pi/2
        else:
            bands = spectrum(s)
            limit = lip-min(.006,(pi/2-lip)*.045)
        angles,mats = [],[]
        for j,(a,m,k) in enumerate(bands):
            b = limit if j==len(bands)-1 else bands[j+1][0]
            assert b>a,(s,a,b)
            angles.extend(a+(b-a)*v/k for v in range(k))
            mats.extend([m]*k)
        angles.append(limit)
        row = []
        for off,params in [(0,angles),(-1.35,angles[::-1])]:
            for theta in params:
                x,y,z = point(s,theta,off)
                z += seat_offset(s,point(s,theta)[2])
                row.append((side*x,y,z))
        rows.append(row)
        if i+1<len(stations):
            colors.extend(mats+['graphite']+['carbon' if cap else 'cream']*len(mats)+['graphite'])
    return loft(name,rows,colors+['graphite']*2,parent,paired=True)


def inlet(side,cover):
    # Bonded NACA-style cheek scoop with a rolled lip and a recessed throat.
    def contour(s,height,width,offset):
        return [sidepoint(side,s,-29+height*sin(i*pi/20),offset+width*cos(i*pi/20)) for i in range(40)]
    params = [(166,11,4,4),(169,15,6,5),(183,17,7,5),(215,14,6,5),
              (253,8,3,2.5),(283,.65,.5,0),(253,6,1,1),(212,11,4,4),
              (180,14,5,5),(169,12,4.5,5),(166.5,10.6,3.4,4)]
    duct = loft('Cheek duct', [contour(*v) for v in params],
         [m for m in ('gold','navy','navy','navy','navy','carbon','carbon','carbon','carbon','gold','gold') for _ in range(40)],loop=True)
    throat = loft('Duct throat', [[(side*x,219+30*cos(j*pi/24),-29+8.7*sin(j*pi/24))
                  for j in range(48)] for x in (44,75)],'ink')
    cut(cover,throat)
    # Open through the inner wall only. This aperture enters the cavity
    # upstream of the taper, leaving the curved outer cheek intact.
    cut(duct,loft('Inlet window',[[sidepoint(side,216+16*cos(t*pi/24),
                   -29+6.2*sin(t*pi/24),d) for t in range(48)]
                   for d in (-5,3.5)],'ink'))
    for z in (-36,-29,-22):
        tube('Intake vane',sidepoint(side,171,z,0),sidepoint(side,171,z,9.6),.55,'steel',10)


def frames():
    group('05  ·  Sandwich formers and sill beams')
    # Large apertures leave the centre free for the electronics sled.
    for i,s in enumerate((310,518,740,875,1010,1205,1395,1575,1700,1817)):
        w,c,h,p = section(s)
        def outline(y,off):
            return [point(y,2*pi*j/80,off-.65*max(0,sin(2*pi*j/80))) for j in range(80)]
        a,b = s-2,s+2
        strip = 11 if i<5 else 7
        former = loft('F%02d  |  carbon sandwich'%i,
             [outline(a,-1.28),outline(b,-1.28),outline(b,-strip),outline(a,-strip)],
             [m for m in ('foam','carbon','foam','carbon') for _ in range(80)],loop=True)
        if 205<s<1090:
            # Open the former only where it lies beneath the hatch.
            x,_,height = point(s,hatch_line(s)-.012)
            cut(former,box('Access',(0,s,height+64),(2*x,12,196),'carbon'))
        if i==1:
            cut(former,tube('Carry through',(-106,s,164),(106,s,164),10.08,'carbon',40))
        if i<5:
            for side in (-1,1):
                box('Sled tenon',(side*(w+41)*.5,s,-36),(w-48,7,9),'cream',1)
                box('Rail keeper',(side*51,s,-34),(13,11,4),'carbon',.55)
        if i == 0:
            # Radial mount with four lands, leaving access for the motor phases.
            for sign in (-1,1):
                box('Firewall upright',(sign*33,310,9),(17,3.7,222),'carbon',1)
                box('Firewall web',(0,310,sign*42),(132,3.5,12),'carbon',1.1)
            loft('Motor mount plate', [[(r*cos(j*pi/40),station,z+r*sin(j*pi/40))
                 for j in range(80)] for station,z,r in
                 [(308,0,50),(312,0,50),(312,-20,14),(308,-20,14)]],'carbon',loop=True)
    for side in (-1,1):
        for a in (-.72,.39):
            # Divert each longeron around a reinforced port as a continuous
            # laminate, rather than cutting the joiner or signal lead into it.
            def run(i):
                delta = blend(i,[(310,0),(535,0),(645,.215),(770,.23),(895,0),
                                 (1440,0),(1550,-.29),(1675,-.29),(1780,0),(1820,0)])[0]
                if (a>0)==(i<1200):
                    delta = 0
                return point(i,a+delta,-3.42)
            cable('Longitudinal carbon tape',[(side*x,y,z) for x,y,z in
                  (run(i) for i in range(310,1821,5))],2.15,'carbon')
    for s,z,half,r,rod in ((518,164,81,10,7),(685,-107,83,10,7),(1598,30,36,6,4)):
        bore('Root socket',-half,half,s,z,rod+.12,r)
        tube('Floating joiner',(-2*half,s,z),(2*half,s,z),rod,'carbon',40)
        for side in (-1,1):
            # Short end bushings support the removable rod on both sides.
            bore('Joiner bearing',side*(half-6),side*(half-1),s,z,rod,rod+.33,'gold')
            x = abs(sidepoint(1,s,z)[0])
            bore('Root reinforcement',side*(x-9),side*x,s,z,r-.2,r+2,'cream')
    # Mill the backing and fair the exposed perimeter to the shell at
    # every section. The lower face of the external fillet is a flat seat.
    for is_tail,st,l,w,base in [(False,525,30,47,-153),(True,1770,19.5,11,-78)]:
        def floor(x,y):
            width,center,height,power = section(y)
            z = center-height*(1-abs(x/width)**power)**(1/power)
            return z+seat_offset(y,z)
        def contour(i,outer):
            y = st+(l+2)*i/10
            row = []
            for j in range(-16,17):
                x = w*j/16
                z = floor(x,y)
                row.append((x,y,max(z+.93,base+.4) if not outer else base-.12))
            for j in range(16,-17,-1):
                x = w*j/16
                z = floor(x,y)
                row.append((x,y,max(z+2,base+.65) if outer else max(z+8.5,base+(12 if is_tail else 13))))
            return row
        loft('Tailwheel ply doubler' if is_tail else 'Gear pad',
             [contour(i,False) for i in range(-10,11)],'cream' if is_tail else 'carbon',paired=True)
        group('52  ·  Gear fairings' if is_tail else '50  ·  Gear fairings')
        loft('Tail saddle transition' if is_tail else 'Gear saddle transition',
             [contour(i,True) for i in range(-10,11)],'navy',paired=True)
        group('05  ·  Sandwich formers and sill beams')
    for side in (-1,1):
        box('Gear attachment angle',(side*38,525,-135),(12,58,15),'cream',1.5)
        tube('Gear compression post',(side*38,539,-138),(side*66,518,-36),5,'carbon')


def build():
    group('02  ·  Hood and locking fittings')
    hatch = pivot('canopy_hatch',(0,950,145))
    for tip in (205,1090):
        # Short bonded lips under the two pointed ends of the opening.
        rows = [[point(tip+k*.5,pi/2+j*.015,d) for d,steps in
                 [(-1.5 if (tip==205)==(k>0) else -1.21,range(-13,14)),(-2.14,range(13,-14,-1))]
                 for j in steps] for k in range(-7,8)]
        loft('Hatch end return',rows,'red',paired=True)
    for side,suffix in [(-1,'L'),(1,'R')]:
        group('01  ·  Moulded fuselage')
        shell = skin(side,310.5,1829,False,'Shell '+suffix)
        tess = shell.modifiers.new('Form tool datum','TRIANGULATE')
        tess.quad_method = 'BEAUTY'
        def exit_point(s):
            t = (s-930)/900
            return (side*(38+4*t),s,-6-23*t)
        cut(shell,tube('Fairlead bore',exit_point(1450),exit_point(1580),1.37,'ink',32))
        for st,z,r in ((518,164,10.12),(685,-107,10.25),(1598,30,6.12),
                       (580,164,4.35),(720,-107,4.35),(1625,30,4.35),
                       (619,164,3.29),(763,-107,3.29),(1662,30,3.29)):
            cut(shell,tube('Wing port',(side*12,st,z),(side*108,st,z),r,'ink',40))
        # Three tapered exhaust ports on each side of the dark keel.
        for i in range(3):
            s = 897+29*i
            cut(shell,loft('Cooling outlet',[[(side*(27.6+16*cos(t*pi/24)),
                           s+5*sin(t*pi/24)+5*cos(t*pi/24),z)
                           for t in range(48)] for z in (-190,-108)],'ink'))

        group('02  ·  Hood and locking fittings')
        skin(side,205.06,1089.94,True,'Petrol blue canopy '+suffix,hatch)
        cable('Canopy reveal '+suffix,[(side*x,y,z) for x,y,z in
              (point(s,hatch_line(s)+.016,-.25) for s in range(210,1086,1))],.5,'navy',hatch)
        # A dark return flange and two tongues register the removable shell.
        sill = []
        for st in range(215,1084,4):
            sill.append([(side*x,y,z) for a,d in [(-.027,-1),(.029,-1.9),(.029,-3.1),(-.027,-2.35)]
                         for x,y,z in [point(st,hatch_line(st)+a,d)]])
        loft('Hatch return',sill,'carbon')
        for st in (343,855):
            x,y,z = point(st,hatch_line(st)+.075,-1.1)
            tube('Locating peg',(side*x,y,z),(side*x,y,z-14),1.27,'steel',16,.12,hatch)
            # Bridge the lip to a vertical guide without filling the pin bore.
            loft('Guide bush',[[(side*x+r*cos(t*pi/16),y+r*sin(t*pi/16),z+dz)
                  for t in range(32)] for dz,r in [(-14,1.44),(-14,3.4),(-10,3.4),(-10,1.44)]],
                  'graphite',loop=True)
            wall = sidepoint(1,y,z-12)[0]-1.13
            loft('Bush land',[[(side*u,y+dy,z-12+dz) for dy,dz in
                  [(-2.6,-1.35),(2.6,-1.35),(2.6,1.35),(-2.6,1.35)]] for u in (x+2.5,wall-2.6)],
                  'carbon',bevel=.22)
            cable('Sill stay',[(side*(wall-2.85),y,z-12),
                  (side*(wall-2.85),y,z-19),(side*(sidepoint(1,y,z-24)[0]-1.5),y,z-24)],1,'carbon')
        for s in (331,842,990):
            x,y,z = point(s,hatch_line(s)-.045)
            # A removable transverse screw captures a drilled tongue
            # moulded into the hatch. Withdrawal along local X releases it.
            a,_,b = point(s,hatch_line(s)+.085,-.8)
            tongue = box('Canopy tongue',(side*a,s,(z-3+b)/2),(2.5,5.1,b-z+3),
                         'carbon',.46,hatch)
            # The cutter is static until the neutral-state Boolean is baked.
            drill = tube('Tongue bore',(side*(a-4),s,z),(side*(x+4),s,z),1.23,'ink',24)
            cut(tongue,drill)
            cut(shell,drill)
            bore('Latch bushing',side*(x-3.5),side*(x+.5),s,z,1.17,2.45,'graphite')
            group('16  ·  Hood release screws')
            tube('Latch plunger',(side*(a-1.6),s,z),(side*x,s,z),1.07,'steel',20)
            tube('Latch washer',(side*(x-.4),s,z),(side*(x+1),s,z),3.3,'steel',20,.18)
            tube('Flush socket',(side*(x+.9),s,z),(side*(x+1.12),s,z),1.41,'ink',6)
            group('02  ·  Hood and locking fittings')
        group('03  ·  Removable nose panels')
        cover = skin(side,119,309.75,False,'Engine cover '+suffix)
        inlet(side,cover)
        cable('Cowl gasket',[(side*x,y,z) for x,y,z in
              (point(310,-pi/2+(hatch_line(310)-.021+pi/2)*i/60,-.8) for i in range(61))],1.05,'graphite')
        for z in (-74,12,89):
            loft('Cowl anchor',[[sidepoint(side,y,z+v,d)
                    for v,d in [(-4,-5.4),(4,-5.4),(4,-1.16),(-4,-1.16)]]
                    for y in (296,300,305,309,311)],'carbon',bevel=.35)
            tube('Cowl stud',sidepoint(side,300,z,-5.1),sidepoint(side,300,z,-1),1.23,'steel',16)
            tube('Cowl lock',sidepoint(side,300,z,-1.5),sidepoint(side,300,z,1),2.85,'alloy',20,.3)
            tube('Cowl lock socket',sidepoint(side,300,z,.88),sidepoint(side,300,z,1.12),1.35,'ink',6)
    loft('Annular nose former', [[(r*cos(t*pi/48),s,r*sin(t*pi/48)) for t in range(96)]
         for s,r in [(119,43.45),(122,43.52),(122,11),(119,11)]],'carbon',loop=True)
    frames()
