"""Tapered symmetrical flying surfaces, removable struts and control installation."""
from math import cos, sin, sqrt, pi, atan
from mathutils import Matrix

from body import blend, sidepoint
from studio import DESIGN, bore, cut, box, cable, group, loft, pivot, tube

PLANS = DESIGN['wings']
BASE = {'upper':84,'lower':85,'tail':40}
MOVING = {'upper':92,'lower':94,'tail':45}
SOCKET = {'upper':(518,164,81,7),'lower':(685,-107,83,7),'tail':(1598,30,36,4)}
PLUG = {'upper':(90,580,164),'lower':(91,720,-107),'tail':(59,1625,30)}


def installation(key):
    x = 131 if key=='tail' else 381.5
    return x,outline(key,x)[1]-(49 if key=='tail' else 71)



def outline(key,x):
    span,front,line,back,z,sweep,axis,rake,ratio = PLANS[key]
    k = max(0,1-(span-x)/56)
    tip = 1-sqrt(max(0,1-k*k))
    return (front+sweep*x+43*tip, line+axis*x, back+rake*x-22*tip,z,ratio*(1-.64*tip))


def foil(f,ratio):
    return 5*ratio*(.2969*sqrt(f)-.126*f-.3516*f*f+.2843*f**3-.1015*f**4)


def thickness(plan,s):
    a,_,b,_,r = plan
    return (b-a)*foil(min(1,max(0,(s-a)/(b-a))),r)


def shape(key,x,s,zsign,offset=0):
    plan = outline(key,abs(x))
    return (x,s,plan[3]+zsign*(thickness(plan,s)+offset))


def artwork(t,moving):
    # Chord fractions in each panel. The narrow gold spine and white blade
    # accelerate outboard towards the flared red tip.
    if moving:
        u = min(1,max(0,(t-.42)/.55))
        return [(0,'white',4),(.91-.86*u,'gold',2),(.942-.86*u,'navy',4),
                (.981-.82*u**2,'red',5)]
    a,b,c = blend(t,[(0,.062,.11,.91),(.19,.085,.156,.94),
                       (.40,.12,.249,.95),(.65,.187,.427,.935),
                       (.79,.27,.636,.905),(.9,.39,.76,.835),
                       (1,.73,.85,.933)])
    return [(0,'red',10),(a*.83,'vermillion',3),(a,'white',2),(a+.024,'navy',9),
            (b,'gold',2),(b+.026,'white',12),(c,'navy',3),(c+.026,'red',4)]


def row(key,side,x,moving,under):
    a,h,b,z,r = p = outline(key,x)
    start,end = (h+.96,b) if moving else (a,h-.87)
    top, bottom, colors = [],[],[]
    bands = artwork(x/PLANS[key][0],moving)
    for j,(lo,col,n) in enumerate(bands):
        hi = bands[j+1][0] if j+1<len(bands) else 1
        for i in range(n):
            u = (i/n)**2 if j==0 else i/n
            s = start+(end-start)*(lo+u*(hi-lo))
            top.append((side*x,s,z+thickness(p,s)))
            colors.append(col)
    top.append((side*x,end,z+thickness(p,end)))
    # The moving surface has a double bevel at the hinge.
    if moving:
        nose = [(side*x,h+.9,z)]
        top = [(xx,ss+max(0,1-(ss-start)/15)*thickness(p,ss)*.41,zz) for xx,ss,zz in top]
    else:
        nose = []
    bottom = [(xx,ss,2*z-zz) for xx,ss,zz in reversed(top if moving else top[1:])]
    marks = [under]*len(colors)
    if not moving:
        marks[:10] = ['red']*10
        marks[10:13] = ['gold']*3
    return (top+bottom+nose,
            colors+['graphite' if not moving else 'navy']+marks[::-1]+(['carbon','carbon'] if moving else []))


def saddle(key,side):
    # The bonded fixed root follows the shell. Only the key and the socket
    # hardware enter the fuselage. Leave a narrow demounting line.
    x = BASE[key]
    a,h,b,z,r = plan = outline(key,x)
    contour = []
    for j in range(120):
        u = .5-.5*cos(2*pi*j/120)
        st = a+(b-a)*u
        rise = thickness(plan,st)*(1 if j<=60 else -1)
        contour.append((st,rise))
    profile = []
    colors = []
    for t,scale,col in [(0,1.14,'red'),(.12,1.065,'red'),(.4,1.026,'red'),
                        (.73,1.009,'red'),(.84,1.006,'gold'),(.91,1.002,'navy'),
                        (1,1.,'graphite'),(1,.87,'carbon'),(0,.87,'cream')]:
        ring = []
        for st,d in contour:
            ss = (a+b)*.5+(st-(a+b)*.5)*(1+.12*(scale-1))
            height = z+d*scale
            start = abs(sidepoint(1,ss,height)[0])-.65
            ring.append((side*((1-t)*start+t*(x-.23)),ss,height))
        profile.append(ring)
        colors.extend([col]*len(ring))
    loft(key.title()+' root saddle',profile,colors,loop=True)


def skin(key,side,moving,parent):
    span = PLANS[key][0]
    base = BASE[key]
    if moving:
        base = MOVING[key]
    radius = 56
    knots = [base,span]+[span*t for t in (.185,.39,.635,.878,.943,.965)]
    knots += [i for i in range(base+9,span-radius,10)]
    knots += [span-radius+radius*sin(pi*i/40) for i in range(21)]
    xs = sorted(set(round(v,4) for v in knots))
    rows, colors = [],[]
    for x,nxt in zip(xs,xs[1:]+[span]):
        f = (x+nxt)*.5/span
        under = ('red' if f<.185 or f>.943 else 'navy' if f<.39 or .635<f<.878 else 'white')
        vertices,mats = row(key,side,x,moving,under)
        rows.append(vertices)
        if x<span:
            colors.extend(mats if f<.965 else ['red']*len(mats))
    # Return at the inboard lip and close both sides of the tip. Leave
    # access to the spar and servo from the root. Thin the skins at the TE.
    lining = []
    for x,section in zip(xs, rows):
        a,h,b,z,r = outline(key,x)
        middle = (h+b)*.5 if moving else (a+h)*.5
        inset = []
        for xx,s,zz in section:
            rise = zz-z
            y = s+(middle-s)*(.019 if moving else .009)
            inner = rise*(1-min(.25,.68/max(.1,abs(rise))))
            inset.append((xx*(1-.002*(x/span)**6),y,z+inner))
        lining.append(inset)
    colors = [k for start in reversed(range(0,len(colors),len(rows[0])))
              for k in colors[start:start+len(rows[0])]]
    colors += ['carbon']*len(rows[0])+['cream']*((len(lining)-1)*len(rows[0]))
    panel = loft(key.title()+(' • moving foil' if moving else ' • D-box'),rows[::-1]+lining,
         colors+['red','cream'],parent,section_end='aft' if moving else 'fore')
    if not moving:
        saddle(key,side)
        x,st = installation(key)
        cut(panel,box('Access pocket',(side*x,st,z-15),(38.6,36.6,26),'graphite'))
        k = {'upper':619,'lower':763,'tail':1662}[key]
        lock_x = side*(base+10)
        cut(panel,tube('Latch clearance',(lock_x,k,z-25),(lock_x,k,z),1.68,'ink',24))
        if key!='tail':
            ux,us,sign = (647,620,-1) if key=='upper' else (612,770,1)
            for ds in (-14,0,14):
                cut(panel,tube('Strut drilling',(side*ux,us+ds,z-(0 if ds else 24)*sign),(side*ux,us+ds,z+24*sign),
                               2.12 if ds else 3.12,'ink',32))
        st,z,_,rod = SOCKET[key]
        cut(panel,tube('Root port',(side*(base-4),st,z),(side*(base+4),st,z),rod+3.2,'cream'))
    if moving:
        # Fixed fillet between root rib and first hinge.
        end = base-1.05
        root = BASE[key]
        rows = [row(key,side,x,True,'red')[0] for x in (root-.54,end)]
        loft('Inboard closeout',rows,'white',section_end='aft')


def truss(key,side,parent):
    span = PLANS[key][0]
    root = BASE[key]+1
    moving_root = MOVING[key]+2
    join,z0,start,r = SOCKET[key]
    end = 115 if key=='tail' else 330
    # Socket, bearing, panel sleeve and rod are separate concentric parts.
    bore('Joiner sleeve',side*(start+.6),side*end,join,z0,r+.12,r+1.9)
    bore('Joiner landing',side*(start+8),side*(start+17),join,z0,r-.02,r+.33,'gold')
    # Secondary register and visible captive release beside the root.
    key_s = {'upper':619,'lower':763,'tail':1662}[key]
    half = BASE[key]-5
    x = side*(half+15)
    collar = bore('Incidence collar',side*(root-1),side*(half+24),key_s,z0,3.11,5.4,'cream')
    bore('Incidence foot',side*(root-.6),side*(root+2.7),key_s,z0,5.19,6.65,'cream')
    stud = tube('Root key',(side*(half-26),key_s,z0),(side*(half+22),key_s,z0),3,'carbon')
    a,b,c = shape(key,x,key_s,-1,.18)
    group('17  ·  Panel and hinge fittings')
    drill = tube('Register drill',(a,b,c-1),(a,b,z0+2),1.66,'steel',24)
    cut(collar,drill)
    cut(stud,drill)
    tube('Root lock',(a,b,c),(a,b,z0+1.6),1.55,'steel',16)
    group('05  ·  Sandwich formers and sill beams')
    bore('Register bush',side*(half-23),side*(half-4),key_s,z0,2.95,4.2,'gold')
    bore('Key seat',side*(half-9),side*half,key_s,z0,3.16,6.4,'carbon')
    group('17  ·  Panel and hinge fittings')
    tube('Lock surround',(a,b,c+1),(a,b,c-.35),4.5,'navy',24,.2)
    tube('Quarter turn',(a,b,c-.3),(a,b,c-.89),3.1,'gold',24,.14)
    box('Alignment mark',(a,b,c-.91),(4.5,.7,.18),'ink',.06)
    group('0'+str(6+list(PLANS).index(key))+'  ·  '+key.title()+' structure')
    key_tool = tube('Key recess',(side*(root-5),key_s,z0),(side*(half+25),key_s,z0),5.45,'cream',32)
    tool = tube('Spar bore',(side*(root-6),join,z0),(side*(end+1),join,z0),r+1.95,'carbon',40)
    lead = PLUG[key]
    sx,sy = installation(key)
    route = [(side*lead[0],lead[1],lead[2]),(side*(sx-27),sy-9,z0)]
    wiring = tube('Cable pass',*route,2.4,'graphite',16)
    port = tube('Socket seat',(side*(root-5),lead[1],z0),
                (side*(lead[0]+6),lead[1],z0),4.5,'graphite',24)
    entry_z = z0-thickness(outline(key,sx),sy)+6
    entry = tube('Servo entry',(side*(sx-24),sy-8,entry_z),
                 (side*(sx-11),sy-8,entry_z),2.23,'graphite',24)
    ribs = list(range(21 if key=='tail' else 46,span-32,44 if key=='tail' else 61))
    ribs[0] = root+1
    def clearance(part, x):
        if x<=end:
            cut(part,tool)
        if x<=BASE[key]+19:
            cut(part,key_tool)
        if x<lead[0]+6:
            cut(part,port)
        if sx-29<x<sx-7:
            cut(part,entry)
        if lead[0]<x<sx-25:
            cut(part,wiring)
    spar = .292
    def offsets(x):
        a,h,b,z,r = outline(key,x)
        return a+spar*(b-a),h,z
    for x in ribs:
        a,h,b,z,r = plan = outline(key,x)
        if start+.6<x<=end:
            # Each bonded annular shoe bridges the sleeve to a full-depth rib.
            bore('Joiner rib shoe',side*(x-2.4),side*(x+2.4),join,z0,SOCKET[key][3]+1.78,SOCKET[key][3]+3.5,'cream')
        # Light sandwich ribs, cap strips and three open bays between the webs.
        for index,(lo,hi) in enumerate(((.04,.294),(.29,.487),(.483,.65),(.76,.9))):
            u,v = a+(b-a)*lo,a+(b-a)*hi
            if index==2:
                v = min(v,h-6)
            if index==3:
                if x<moving_root:
                    continue
                u = h+7.35
                v = h+.785*(b-h)
                if v-u < 3:
                    continue
            def contour(shift):
                p = [(u+(v-u)*i/9,1) for i in range(10)]
                p.extend([(u+(v-u)*i/9,-1) for i in reversed(range(10))])
                return [(side*(x+shift),s,z+k*max(.8,thickness(plan,s)-.75)) for s,k in p]
            ring = [contour(-1.1),contour(1.1)]
            for shift in (1.1,-1.1):
                ring.append([(side*(x+shift),(u+v)*.5+(s-(u+v)*.5)*.78,z+(zz-z)*.65)
                             for _,s,zz in contour(shift)])
            rib = loft(key+' • core rib',ring,'cream',parent if index==3 else None,loop=True)
            if index<3:
                clearance(rib,x)
        for d in (-1,1):
            cable('Rib cap',[(side*x,a+(h-4-a)*i/14,z+d*(thickness(plan,a+(h-4-a)*i/14)-1.05))
                             for i in range(1,15)],.55,'foam')
    for f in (.055,.292,.611,.81,.92):
        rows = []
        for x in range(moving_root if f>.7 else root,span-11,18):
            a,h,b,z,r = p = outline(key,x)
            s = a+f*(b-a)
            if f==.611:
                s = h-6
            if f==.81:
                s = h+8
            if f==.92:
                s = h+.78*(b-h)
            half = max(.22,thickness(p,s)-(2.05 if f==.92 else 1.68))
            rows.append([(side*x,s+u,z+v*half) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]])
        web = loft('Shear web',rows,'foam',parent if f>.7 else None)
        if f==.292:
            clearance(web,root)
            cut(web,wiring)
        for corner in (0,2):
            cable('Pultruded spar cap',[section[corner] for section in rows],.65 if f==.92 else .89,
                  'carbon',parent if f>.7 else None)
    # Laminate the leading and trailing edges over the final ribs.
    for moving in (False,True):
        samples = []
        for x in list(range(moving_root if moving else root,span-44,24))+[span-42,span-30,span-22,span-16]:
            a,h,b,z,r = outline(key,x)
            samples.append((side*x,b-10 if moving else a+3,z))
        cable('Carbon edge tape',samples,.76 if moving else (1.28 if key=='tail' else 1.54),'carbon',parent if moving else None)
        for x in ribs:
            if moving and x<moving_root:
                continue
            a,h,b,z,r = outline(key,x)
            u,v = (h+8,b-10) if moving else (a+3,h-6)
            spine = tube('Rib spine',(side*x,u,z),(side*x,v,z),.84,'foam',10,parent=parent if moving else None)
            if not moving:
                clearance(spine,x)
    x = span-16
    a,h,b,z,r = p = outline(key,x)
    for moving in (False,True):
        u,v = (h+7,b-9) if moving else (a+2,h-6)
        sections = []
        for i in range(25):
            s = u+(v-u)*i/24
            depth = max(.35,thickness(p,s)-1.09)
            sections.append([(side*(x+y),s,z+k*depth) for y,k in [(-1,-1),(1,-1),(1,1),(-1,1)]])
        loft('Tip closeout',sections,'cream',parent if moving else None)
    group('17  ·  Panel and hinge fittings')
    for t in (.2,.46,.69,.902):
        x = span*t
        _,h,z = offsets(x)
        slope = PLANS[key][6]
        tube('Hinge dowel',(side*(x-11),h-11*slope,z),(side*(x+11),h+11*slope,z),.53,'steel',20)
        for sign,owner in ((-1,None),(1,parent)):
            # Interleaved knuckles end at the pin instead of crossing it.
            dx = 4.3*sign
            y = h+side*slope*dx
            loft('Hinge leaf',[[(side*x+dx+i,y+side*slope*i+sign*u,z+v)
                 for u,v in [(.62,-.49),(8.7,-.49),(8.7,.49),(.62,.49)]]
                 for i in (-3.85,3.85)],'carbon',owner,False,.08)
            inside = .51 if sign<0 else .59
            loft('Hinge barrel',[[(side*x+dx+i,y+side*slope*i+r*cos(j*pi/12),z+r*sin(j*pi/12))
                  for j in range(24)] for i,r in [(-3.9,inside),(-3.9,.77),(3.9,.77),(3.9,inside)]],
                  'graphite',owner,loop=True)


    return entry


def rigid_link(axle,hinge,rod,mount,length,depth,sweep,aft,radius):
    """Close the ball linkage at constant length in the servo crank plane.

    Evaluate the horn displacement in the plane normal to its swept axis.
    The rod then describes a sphere about the horn. Intersect its section
    with the servo circle and use the branch passing through neutral.
    Dimensions are millimetres, angles are radians. Native simple drivers
    keep the result independent of the world pose and script permissions.
    """
    def drive(channel,variables,expression,axis=None):
        curve = axle.driver_add(channel,axis) if axis is not None else axle.driver_add(channel)
        driver = curve.driver
        for name,target,path in variables:
            var = driver.variables.new()
            var.name = name
            var.type = 'SINGLE_PROP'
            var.targets[0].id = target
            var.targets[0].data_path = path
        driver.expression = expression
        assert driver.is_simple_expression,expression

    c = 1/sqrt(1+sweep*sweep)
    u = -aft*c
    angle = [('a',hinge,'rotation_euler[0]')]
    axle['travel_mm'] = 0.
    axle['drop_mm'] = radius
    drive('["travel_mm"]',angle,f'{c:.12g}*({u:.12g}*(cos(a)-1)+{depth:.12g}*sin(a))')
    drive('["drop_mm"]',angle,f'{radius:.12g}+{depth:.12g}*(cos(a)-1)-({u:.12g})*sin(a)')
    # d is the longitudinal separation, h the depth, and sweep*t the
    # out-of-plane offset. Clamp only beyond the reachable crank envelope.
    d = f'({length:.12g}-t)'
    den = f'({d}*{d}+h*h)'
    numer = f'({den}+{sweep*sweep:.12g}*t*t+{radius**2-length**2:.12g})'
    drive('rotation_euler',[('t',axle,'["travel_mm"]'),('h',axle,'["drop_mm"]')],
          f'atan2(h,{d})-asin(max(-1,min(1,{numer}/({2*radius:.12g}*sqrt({den})))))',0)
    rod['length_mm'] = length
    track = rod.constraints.new('DAMPED_TRACK')
    track.track_axis = 'TRACK_Y'
    track.target = mount


def servo(key,side,parent,entry):
    """Flush servo cover, case, link and adjustment pin at neutral."""
    x,s = installation(key)
    x *= side
    p = outline(key,abs(x))
    a,h,b,z,r = p
    skin = z-thickness(p,s)
    # A compact horizontal servo uses the available depth under the spar.
    group('19  ·  Servos and linkages')
    case = box(key+' • digital servo',(x-side*3,s,skin+8.9),(24,29,15),'graphite',1)
    for d in (-1,1):
        bearer = box('Servo bearer',(x+18*d,s,skin+5.5),(4.5,40,9),'cream',.7)
        if d==-side:
            cut(bearer,entry)
        # Removable servo ears tie the case to both bearers. The forward
        # pair is staggered away from the wiring grommet.
        for d_st in (-12.2,12.1):
            edge = -14.8 if d==-side else 8.8
            pad = -17.4 if d==-side else 17.4
            a0,a1 = sorted((side*edge,side*pad))
            cut(bearer,box('Ear clearance',(x+18*d,s+d_st,skin+.75),
                           (6,3.1,8.5),'cream'))
            box('Case ear',(x+(a0+a1)*.5,s+d_st,skin+4.25),
                (a1-a0+.32,2.5,1.7),'graphite',.27)
            tube('Ear insert',(x+side*pad,s+d_st,skin+3.1),
                 (x+side*pad,s+d_st,skin+9.76),.82,'alloy',16,.13)
            tube('Ear screw',(x+side*pad,s+d_st,skin+2.77),
                 (x+side*pad,s+d_st,skin+3.52),1.31,'steel',16,.13)
            tube('Ear socket',(x+side*pad,s+d_st,skin+2.71),
                 (x+side*pad,s+d_st,skin+2.89),.63,'ink',6)
        for sign in (-1,1):
            tube('Threaded insert',shape(key,x+19.1*d,s+17*sign,-1,.19),
                 (x+19.1*d,s+17*sign,skin+6),1.45,'gold',16)
    housing = box('Gearcase',(x+side*8,s+5,skin+8.7),(5,17,14),'black',1.1)
    lead = PLUG[key]
    plug = (side*lead[0],lead[1],lead[2])
    box('Panel connector',plug,(9,5.6,5),'graphite',.65)
    box('Connector key',(plug[0]+side*2.5,*plug[1:]),(1,5.9,5.3),'gold',.28)
    cable('PWM lead',[plug,(x-side*27,s-9,z),(x-side*22,s-8,skin+6),
                      (x-side*17,s-8,skin+6)],1.36,'graphite')
    # A flush contact at the case allows vertical withdrawal. The wire
    # and spring ferrule remain with the inboard bearer.
    tube('PWM ferrule',(x-side*19,s-8,skin+6),(x-side*15.37,s-8,skin+6),2.26,'graphite',24)
    tube('PWM pickup',(x-side*15.39,s-8,skin+6),(x-side*14.7,s-8,skin+6),1.69,'gold',24)
    for k in (-1,1):
        for d in (-1,1):
            pos = shape(key,x+k*19.1,s+d*17,-1,.9)
            tube('Hatch screw',(pos[0],pos[1],pos[2]+1),(pos[0],pos[1],pos[2]-1),1.9,'alloy',16,.18)
            tube('Hatch slot',(pos[0],pos[1],pos[2]-.97),(pos[0],pos[1],pos[2]-1.1),.89,'ink',6)
    xx = x+side*12.4
    def plate(off,width,length,slot):
        # A return lip follows the curvature of the panel around the arm slot.
        perimeter = []
        for a,b in [((-1,-1),(1,-1)),((1,-1),(1,1)),((1,1),(-1,1)),((-1,1),(-1,-1))]:
            perimeter += [(a[0]+(b[0]-a[0])*j/12,a[1]+(b[1]-a[1])*j/12) for j in range(12)]
        edges = []
        for depth,inside in [(-.58,False),(0,False),(0,True),(-.58,True)]:
            contour = []
            for u,v in perimeter:
                if inside:
                    scale = (abs(u)**4+abs(v)**4)**(-.25)
                    px,ps = xx+slot*u*scale,s+4+(10+slot)*v*scale
                else:
                    px,ps = x+u*width,s+v*length
                contour.append(shape(key,px,ps,-1,off+depth))
            edges.append(contour)
        return edges
    loft('Inspection seal',plate(.51,22.5,21.8,2.5),'navy',loop=True)
    loft('Servo access',plate(.98,21.5,20.8,3.6),'white',loop=True)
    loft('Flexible boot',plate(.91,0,0,2.78)[2:]+plate(.91,0,0,2.04)[2:][::-1],
         'rubber',loop=True)
    zz = skin-13.5
    stem = key+' '+('L' if side<0 else 'R')
    axle = pivot(stem+' servo output',(xx,s+7,skin+4))
    spindle = tube('Servo bore',(x+side*6,s+7,skin+4),(xx,s+7,skin+4),2.56,'ink',32)
    cut(case,spindle)
    cut(housing,spindle)
    tube('Output spline',(x+side*6.3,s+7,skin+4),(xx,s+7,skin+4),2.44,'gold',24,.25,axle)
    bore('Servo gland',x+side*8.1,x+side*9,s+7,skin+4,2.42,2.73,'rubber',32)
    box('Servo arm',(xx,s+7,skin-5),(3,5,21),'graphite',1,axle)
    # Set the tab back from the hinge. The lower ball stud projects forward.
    station = h+side*(xx-x)*PLANS[key][6]
    points = [(station+11,z-2),(station+25,z-2),(station+6,zz-3),(station-.8,zz-3)]
    loft('Control horn',[[(xx+i,yy,t) for yy,t in points] for i in (-1.15,1.15)],'carbon',parent,False,.32)
    link = xx+side*3.1
    first,last = (link,s+7,zz),(link,station+2,zz)
    mount = pivot(stem+' ball',first,axle)
    rod = pivot(stem+' track',last,parent)
    rigid_link(axle,parent,rod,mount,last[1]-first[1],z-zz,PLANS[key][6],
               last[1]-outline(key,abs(link))[1],skin+4-zz)
    tube('Pushrod',first,last,1.05,'steel',16,.16,rod)
    for st,sign,owner in [(first[1],1,axle),(last[1],-1,parent)]:
        tube('M2 threaded end',(link,st,zz),(link,st+sign*10,zz),1.65,'gold',12,.18,rod)
        tube('Ball link',(link-1.65,st,zz),(link+1.65,st,zz),3,'black',20,.4,owner)
        tube('Pivot pin',(xx-side*2,st,zz),(link+side*2,st,zz),1.36,'alloy',16,.12,owner)
    tube('Locknut',(link,s+18,zz),(link,s+21,zz),2,'alloy',6,parent=rod)


def strut(side):
    group('18  ·  Interplane blades')
    # Airfoil-section struts, socket lands and radial fillets.
    rows = []
    for i in range(45):
        u = i/44
        x = side*(612+35*u)
        center = 770-150*u
        flare = abs(2*u-1)**8
        chord = 57+49*flare-9*sin(pi*u)
        row = []
        for j in range(36):
            f = (1-cos(2*pi*(j+.5)/36))*.5
            r = foil(f,.157)*(1+.27*flare)*chord
            xx,st = x+side*(r if j<18 else -r),center+chord*(f-.5)
            lo,hi = (shape(key,xx,st,k,.5)[2] for key,k in [('lower',1),('upper',-1)])
            row.append((xx,st,lo+(hi-lo)*u))
        rows.append(row)
    blade = loft('Swept interplane blade',rows,[('gold' if j in (4,39) else
         'navy' if j<4 or j>=40 or k in (0,1,34,35) else 'white')
          for j in range(44) for k in range(36)]+['navy','navy'],paired=True)
    for x,s,z,sign in [(612,770,-107,1),(647,620,164,-1)]:
        key = 'lower' if sign>0 else 'upper'
        contact = rows[0 if sign>0 else -1]
        pad = loft('Strut gasket',[[(xx,st,zz+sign*dz) for xx,st,zz in contact]
                    for dz in (-.83,.19)],'navy',paired=True)
        # Sandwich insert follows the local section. The two short locating
        # pins are bonded to the insert, the bolt removes from the far side.
        support = loft('Strut hard point',[
            [shape(key,side*x+dx,s+dy,k,-.46) for k,steps in
             [(1,range(-19,20)),(-1,range(19,-20,-1))] for dy in steps]
             for dx in (-7,7)],'cream',paired=True)
        head = shape(key,side*x,s,-sign,.25)
        tube('Strut retention',head,shape(key,side*x,s,sign,7),3,'steel')
        for ds in (-14,0,14):
            anchor = shape(key,side*x,s+ds,sign,6.6)
            tool = tube('Blade socket',(side*x,s+ds,z-24*sign),anchor,2.11 if ds else 3.09,'ink',32)
            cut(pad,tool)
            cut(blade,tool)
            if ds:
                tube('Incidence dowel',(side*x,s+ds,z),shape(key,side*x,s+ds,sign,6.2),2,'carbon')
            else:
                cut(support,tool)
        a,b,c = head
        tube('Strut bezel',(a,b,c+sign*1.5),(a,b,c-sign*.6),5.5,'gold',24,.35)
        tube('Strut cap',(a,b,c),(a,b,c-sign*1.3),4,'steel',24,.4)
        tube('Strut hex',(a,b,c-sign*1.2),(a,b,c-sign*1.35),2,'ink',6)



def build():
    for side,tag in [(-1,'left'),(1,'right')]:
        for i,key in enumerate(PLANS):
            name = ('aileron_' if i==0 else 'lower_aileron_' if i==1 else 'elevator_')+tag+'_hinge'
            x = MOVING[key]
            _,h,_,z,_ = outline(key,x)
            group('00  ·  ARIA  /  27')
            parent = pivot(name,(side*x,h,z))
            parent['axis_xyz'] = [1.,-side*PLANS[key][6],0.]
            group('0'+str(6+i)+'  ·  '+key.title()+' structure')
            entry = truss(key,side,parent)
            group(str(10+i)+'  ·  '+key.title()+' outer panels')
            skin(key,side,False,None)
            skin(key,side,True,parent)
            servo(key,side,parent,entry)
            # Local X follows the hinge. Preserve the neutral pose of every child.
            basis = Matrix.Rotation(atan(-side*PLANS[key][6]),4,'Z')
            parent.rotation_euler = basis.to_euler()
            for obj in parent.children:
                obj.matrix_parent_inverse = basis.inverted()
        strut(side)
    from markings import finish
    finish()
