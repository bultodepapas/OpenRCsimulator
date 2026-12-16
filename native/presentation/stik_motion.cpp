#include "stik_wreck.hpp"
#include "stik_input.hpp"
#include <numbers>

namespace shadows::stik {
namespace {
using V = WreckLayout::Vector;
using Body = WreckLayout::Body;
using detail::check;

V operator+(V a, V b) { return {a[0]+b[0],a[1]+b[1],a[2]+b[2]}; }
V operator-(V a, V b) { return {a[0]-b[0],a[1]-b[1],a[2]-b[2]}; }
V operator*(V a, double k) { return {a[0]*k,a[1]*k,a[2]*k}; }
double dot(V a, V b) { return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]; }
V cross(V a, V b) {
    return {a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]};
}
V vector(Coord p) { return {p[0],p[1],p[2]}; }
Coord coord(V p) { return {float(p[0]),float(p[1]),float(p[2])}; }

// The visible member may have been carried by a different body. Apply
// exactly the same world-space rigid displacement to it and the proxy.
void drift(Body& b, WreckTransform& visible, double dt, V velocity, V angular) {
    const auto basis = b.pose.basis();
    V center = vector(b.pose.origin);
    for (unsigned k=0; k<3; ++k) center[k] += dot(vector(basis[k]),b.center);
    const double speed = std::sqrt(dot(angular,angular));
    const double angle = .5*speed*dt, c = std::cos(angle);
    const V d = angular*(speed>0 ? std::sin(angle)/speed : 0);
    auto move = [&](WreckTransform& pose) {
        const V arm = vector(pose.origin)-center;
        pose.origin = coord(center+velocity*dt+arm+cross(d,arm*c+cross(d,arm))*2);
        const auto [w,x,y,z] = pose.rotation;
        const V v{x,y,z};
        const double scalar = w*c-dot(d,v);
        const V xyz = v*c+d*w+cross(d,v);
        const double inv = 1/std::sqrt(scalar*scalar+dot(xyz,xyz));
        pose.rotation = {float(scalar*inv),float(xyz[0]*inv),float(xyz[1]*inv),float(xyz[2]*inv)};
    };
    move(b.pose);
    move(visible);

    // Turning an anisotropic box to remove overlap changes its inertia
    // along the world spin axis. Keep the axis and rotational energy
    // fixed across that correction. Pure drift already turns about spin.
    if (b.angular!=angular && dot(b.angular,b.angular)>0) {
        const auto lo = vector(b.collision.low), hi = vector(b.collision.high);
        const auto half = (hi-lo)*.5, offset = (hi+lo)*.5-b.center;
        auto spinEnergy = [&](const auto& axes) {
            V local{};
            for (unsigned k=0; k<3; ++k)
                for (unsigned j=0; j<3; ++j) local[k] += axes[j][k]*b.angular[j];
            const V shift = cross(local,offset);
            double sum = dot(shift,shift);
            for (unsigned k=0; k<3; ++k)
                sum += local[k]*local[k]*(dot(half,half)-half[k]*half[k])/3;
            return sum; // Twice kinetic energy per kilogram.
        };
        const double before = spinEnergy(basis), after = spinEnergy(b.pose.basis());
        if (before>0 && after>0) b.angular = b.angular*std::sqrt(before/after);
    }
}

constexpr double patchTolerance = .001;

// Oriented proxy. Inertia is that of a solid box shifted to the
// inventory centre. The inverse includes the off-diagonal parallel-axis term.
struct Proxy {
    Body& b;
    WreckTransform& visible;
    V bias{}, turn{}, center{}, offset{}, half{}, inverse{};
    std::array<V,3> axis{};
    bool offsetVisual{};
    std::array<Coord,3> visualBasis{};
    double denominator{};
    std::optional<WreckFloor::Support> mesh;
    const WreckFloor* floor;
    unsigned released, owner;
    WreckFloor::Patch patch;
    Proxy(Body& body, WreckTransform& visual, const WreckFloor* support, unsigned mask, unsigned group)
        : b(body), visible(visual), floor(support), released(mask), owner(group) {
        const auto basis = b.pose.basis();
        offsetVisual = b.pose.origin!=visible.origin || b.pose.rotation!=visible.rotation;
        if (offsetVisual || floor) visualBasis = visible.basis();
        if (floor) mesh = floor->lowest(released,owner,visualBasis[1]);
        center = vector(b.pose.origin);
        const auto lo = vector(b.collision.low), hi = vector(b.collision.high);
        half = (hi-lo)*.5;
        offset = (hi+lo)*.5-b.center;
        const double shift = dot(offset,offset);
        denominator = 1;
        for (unsigned k=0; k<3; ++k) {
            axis[k] = {basis[0][k],basis[1][k],basis[2][k]};
            center = center+axis[k]*b.center[k];
            inverse[k] = 1/((dot(half,half)-half[k]*half[k])/3+shift);
            denominator -= inverse[k]*offset[k]*offset[k];
        }
    }
    // Reparenting can leave a mesh outside its collider. Use its own
    // support against the floor without modifying mass, inertia or the
    // box used for contacts with other bodies.
    // A sweep often clears the plane. Only gather the full patch for
    // an initial bias constraint or an actual contact. Translations within
    // this substep leave the local extremal points unchanged.
    std::span<const Coord> floorPatch() {
        if (!patch.count) patch = floor->patch(released,owner,visualBasis,mesh->point,float(patchTolerance));
        return std::span(patch.points).first(patch.count);
    }
    V visualPoint(Coord local) const {
        const auto p = vector(local);
        auto position = vector(visible.origin);
        for (unsigned k=0; k<3; ++k) position[k] += dot(vector(visualBasis[k]),p);
        return position;
    }
    V visualCorner(unsigned c) const {
        return visualPoint((mesh ? mesh->bounds : b.collision).corner(c));
    }
    V boxCenter() const {
        return center+axis[0]*offset[0]+axis[1]*offset[1]+axis[2]*offset[2];
    }
    double radius(V n) const {
        double r = 0;
        for (unsigned k=0; k<3; ++k) r += std::abs(dot(axis[k],n))*half[k];
        return r;
    }
    V support(V normal, V target) const {
        auto p = boxCenter();
        const auto delta = target-p;
        for (unsigned k=0; k<3; ++k) {
            const double alignment = dot(normal,axis[k]);
            const double distance = std::abs(alignment)<1e-6 ?
                std::clamp(dot(delta,axis[k]),-half[k],half[k]) : std::copysign(half[k],alignment);
            p = p+axis[k]*distance;
        }
        return p;
    }
    V inertia(V torque) const {
        V local{};
        for (unsigned k=0; k<3; ++k) local[k] = dot(torque,axis[k])*inverse[k];
        const double shift = dot(offset,local)/denominator;
        V spin{};
        for (unsigned k=0; k<3; ++k)
            spin = spin+axis[k]*(local[k]+inverse[k]*offset[k]*shift);
        return spin*(1/b.kg);
    }
    void translate(V shift) {
        center = center+shift;
        b.pose.origin = coord(vector(b.pose.origin)+shift);
        visible.origin = coord(vector(visible.origin)+shift);
    }
    V speed(V p) const { return b.velocity+cross(b.angular,p-center); }
    double mobility(V p, V n) const {
        const V torque = cross(p-center,n);
        return 1/b.kg+dot(torque,inertia(torque));
    }
    void push(V p, V impulse) {
        b.velocity = b.velocity+impulse*(1/b.kg);
        b.angular = b.angular+inertia(cross(p-center,impulse));
    }
};

// Normal points towards a. Resolve closing speed at the common point
// first, then limit tangential impulse by the Coulomb cone.
void contact(Proxy& a, Proxy* b, V p, V normal, double bounce, double friction) {
    auto speed = [&] { return b ? a.speed(p)-b->speed(p) : a.speed(p); };
    auto mobility = [&](V n) { return a.mobility(p,n)+(b ? b->mobility(p,n) : 0); };
    auto push = [&](V impulse) {
        a.push(p,impulse);
        if (b) b->push(p,impulse*(-1));
    };
    const double closing = -dot(speed(),normal);
    if (closing<=0) return;
    const double impulse = (1+bounce)*closing/mobility(normal);
    push(normal*impulse);
    const auto relative = speed();
    const auto tangent = relative-normal*dot(relative,normal);
    const double slip = std::sqrt(dot(tangent,tangent));
    if (slip<1e-9) return;
    const V t = tangent*(1/slip);
    push(t*(-std::min(friction*impulse,slip/mobility(t))));
}

// For face contact, clip the incident face to the reference rectangle.
// A midpoint between opposite support vertices can be outside both boxes,
// especially for the long wing supporting a much narrower fuselage.
struct Patch {
    std::array<V,12> points{};
    unsigned size{};
    std::array<double,12> depth{};

    void clip(V origin, V normal, double limit) {
        if (!size) return;
        Patch result;
        auto a = points[size-1];
        double from = dot(a-origin,normal)-limit;
        for (unsigned i=0; i<size; ++i) {
            const auto b = points[i];
            const double to = dot(b-origin,normal)-limit;
            if ((from<0 && to>0) || (from>0 && to<0))
                result.points.at(result.size++) = a+(b-a)*(from/(from-to));
            if (to<=0) result.points.at(result.size++) = b;
            from = to;
            a = b;
        }
        *this = result;
    }
};

Patch facePatch(const Proxy& reference, unsigned face, const Proxy& incident, V normal) {
    const auto origin = reference.boxCenter()+normal*reference.half[face];
    unsigned axis = 0;
    for (unsigned k=1; k<3; ++k)
        if (std::abs(dot(incident.axis[k],normal))>std::abs(dot(incident.axis[axis],normal))) axis=k;
    const auto center = incident.boxCenter()-incident.axis[axis]*
        std::copysign(incident.half[axis],dot(incident.axis[axis],normal));
    const unsigned x = (axis+1)%3, y = (axis+2)%3;
    const V u = incident.axis[x]*incident.half[x], v = incident.axis[y]*incident.half[y];
    Patch polygon{{center-u-v,center+u-v,center+u+v,center-u+v},4};
    for (unsigned k=0; k<3; ++k) if (k!=face) {
        polygon.clip(origin,reference.axis[k],reference.half[k]);
        polygon.clip(origin,reference.axis[k]*(-1),reference.half[k]);
    }
    polygon.clip(origin,normal,0);
    for (unsigned k=0; k<polygon.size; ++k) {
        auto& p = polygon.points[k];
        polygon.depth[k] = -dot(p-origin,normal);
        p = p+normal*(.5*polygon.depth[k]);
    }
    return polygon;
}

constexpr double overlapSlop = .01;

// Use one constraint per point of the initial manifold. A stack may
// press a body into the runway while separating it from another group.
struct Constraint {
    Proxy& a;
    Proxy* b;
    V point, normal, armA, armB, turnA, turnB;
    V friction{};
    double load{}, tangentMass{};
    double target, inverse, invMass, impulse{}, slide{};

    Constraint(Proxy& first, Proxy* second, V p, V n, double depth) :
            a(first), b(second), point(p), normal(n), armA(cross(point-a.center,n)),
            armB(b ? cross(point-b->center,n) : V{}),
            turnA(a.inertia(armA)), turnB(b ? b->inertia(armB) : V{}) {
        target = b ? .8*std::max(0.,depth-overlapSlop) : depth;
        invMass = 1/a.b.kg+(b ? 1/b->b.kg : 0.);
        inverse = 1/(invMass+dot(armA,turnA)+dot(armB,turnB));
        if (b) {
            // The tangent-plane trace bounds mobility in *every* slip
            // direction, even if another contact rotates the slip between
            // iterations. Subtract the normal component from the 3D trace.
            double trace = 0;
            for (unsigned k=0; k<3; ++k) {
                V axis{};
                axis[k] = 1;
                trace += a.mobility(point,axis)+b->mobility(point,axis);
            }
            tangentMass = 1/(trace-1/inverse);
        }
    }

    // Accumulate over this tick's iterations only. A neighbouring contact
    // can unload a corner, reducing both normal impulse and friction.
    void solveVelocity() {
        if (!b) return;
        auto speed = [&] { return a.speed(point)-b->speed(point); };
        auto push = [&](V change) {
            a.push(point,change);
            b->push(point,change*(-1));
        };
        const double change = std::max(-load,-dot(speed(),normal)*inverse);
        if (!load && !change) return;
        push(normal*change);
        load += change;
        const auto relative = speed();
        const auto slip = relative-normal*dot(relative,normal);
        V next = friction-slip*tangentMass;
        const double magnitude = std::sqrt(dot(next,next));
        if (magnitude>load) next = next*(load/magnitude); // Unit debris friction.
        push(next-friction);
        friction = next;
    }

    double residual() const {
        double delta = dot(a.bias,normal)+dot(a.turn,armA);
        if (b) delta -= dot(b->bias,normal)+dot(b->turn,armB);
        return target-delta;
    }

    void translate(double change) {
        a.bias = a.bias+normal*(change/a.b.kg);
        if (b) b->bias = b->bias-normal*(change/b->b.kg);
    }

    void solveBias() {
        auto capped = [](V turn) {
            constexpr double limit = std::numbers::pi/8;
            const double length = std::sqrt(dot(turn,turn));
            return length>limit ? turn*(limit/length) : turn;
        };
        const double change = std::max(-impulse,residual()*inverse);
        impulse += change;
        translate(change);
        a.turn = a.turn+capped(turnA*change);
        if (b) b->turn = b->turn-capped(turnB*change);
        // Remove residual overlap along the centres without extra torque.
        const double extra = std::max(-slide,residual()/invMass);
        slide += extra;
        translate(extra);
    }
};

bool collide(Proxy& a, Proxy& b, std::vector<Constraint>* initial, bool project) {
    const V delta = a.boxCenter()-b.boxCenter();
    if (dot(delta,delta)>2*(dot(a.half,a.half)+dot(b.half,b.half))) return false;
    double depth = std::numeric_limits<double>::infinity();
    V normal{};
    unsigned feature = 0;
    auto overlap = [&](V n, unsigned id) {
        const double square = dot(n,n);
        if (square<1e-12) return true;
        n = n*(1/std::sqrt(square));
        const double distance = dot(delta,n);
        const double penetration = a.radius(n)+b.radius(n)-std::abs(distance);
        if (penetration<=0) return false;
        // Favour the first face over a numerically tied edge axis.
        // A single edge witness cannot support the whole contact patch.
        if (penetration < depth-1e-6) {
            depth = penetration;
            feature = id;
            normal = distance<0 ? n*(-1) : n;
        }
        return true;
    };
    for (unsigned k=0; k<3; ++k) if (!overlap(b.axis[k],k+3) || !overlap(a.axis[k],k)) return false;
    const unsigned face = feature;
    const V faceNormal = normal;
    for (auto x : a.axis) for (auto y : b.axis) if (!overlap(cross(x,y),6)) return false;

    Patch patch;
    // A nearly parallel edge can win the axis test by a fraction of a
    // millimetre. Use the full face only when every clipped corner agrees
    // with the edge depth. Always test separation on every axis first.
    const bool nearFace = initial && depth>overlapSlop &&
                          dot(faceNormal,normal)>=std::cos(std::numbers::pi/180);
    if (feature<6 || nearFace) {
        patch = face<3 ? facePatch(a,face,b,faceNormal*(-1)) : facePatch(b,face-3,a,faceNormal);
        if (feature>=6) {
            bool valid = patch.size>=3;
            for (unsigned i=0; i<patch.size; ++i)
                if (std::abs(patch.depth[i]-depth)>patchTolerance) valid = false;
            if (valid) normal = faceNormal;
            else patch.size = 0;
        }
    }
    if (!patch.size) {
        patch.points[0] = (a.support(normal*(-1),b.boxCenter())+b.support(normal,a.boxCenter()))*.5;
        patch.size = 1;
        patch.depth[0] = depth;
    }
    if (initial) {
        for (unsigned i=0; i<patch.size; ++i)
            initial->emplace_back(a,&b,patch.points[i],normal,patch.depth[i]);
        return true;
    }
    // Lead a swept strike with the centre to avoid winding-order spin.
    V center{};
    for (unsigned k=0; k<patch.size; ++k) center = center+patch.points[k];
    contact(a,&b,center*(1./patch.size),normal,0,1);
    if (patch.size>1) for (unsigned k=0; k<patch.size; ++k)
        contact(a,&b,patch.points[k],normal,0,1);
    if (project) {
        const auto offset = normal*(depth/(a.b.kg+b.b.kg));
        a.translate(offset*b.b.kg);
        b.translate(offset*(-a.b.kg));
    }
    return true;
}

bool floorContact(Proxy& a, double y, impact::Surface surface, bool project) {
    constexpr V up{0,1,0};
    const double friction = surface==impact::Surface::Rough ? .55 :
                            surface==impact::Surface::Runway ? .40 : .45;
    const double bounce = surface==impact::Surface::Rough ? .08 : .06;
    if (a.mesh) {
        const auto p = a.visualPoint(a.mesh->point);
        if (p[1]>y) return false;
        for (auto local : a.floorPatch()) {
            const auto point = a.visualPoint(local);
            if (point[1]<=y+patchTolerance) contact(a,nullptr,point,up,bounce,friction);
        }
        if (project) a.translate(up*(y-p[1]));
        return true;
    }
    const auto center = a.boxCenter();
    const double penetration = y+a.radius(up)-center[1];
    double visualDepth = -std::numeric_limits<double>::infinity();
    if (a.offsetVisual) for (unsigned c=0; c<8; ++c)
        visualDepth = std::max(visualDepth,y-a.visualCorner(c)[1]);
    if (penetration<0 && visualDepth<0) return false;
    if (penetration>=0) for (unsigned c=0; c<8; ++c) {
        auto p = center;
        for (unsigned k=0; k<3; ++k) p = p+a.axis[k]*((c&(1u<<k)) ? a.half[k] : -a.half[k]);
        if (p[1]<=y+patchTolerance) contact(a,nullptr,p,up,bounce,friction);
    }
    if (visualDepth>=0) for (unsigned c=0; c<8; ++c) {
        const auto p = a.visualCorner(c);
        if (p[1]<=y+patchTolerance) contact(a,nullptr,p,up,bounce,friction);
    }
    if (project) a.translate(up*std::max(penetration,visualDepth));
    return true;
}

// Bound the travel of every proxy corner relative to a common quiet
// interval. Let the entire island sleep together after the last release.
bool quiet(const Box& box, const WreckTransform& pose, const WreckTransform& anchor) {
    const auto before = anchor.basis(), now = pose.basis();
    for (unsigned c=0; c<8; ++c) {
        const auto corner = vector(box.corner(c));
        auto shift = vector(pose.origin)-vector(anchor.origin);
        for (unsigned k=0; k<3; ++k) shift[k] += dot(vector(now[k])-vector(before[k]),corner);
        if (dot(shift,shift)>.01*.01) return false;
    }
    return true;
}
} // namespace

void WreckLayout::Launch::step(float groundY, impact::Surface surface) {
    const auto& floor = support.mesh;
    contacts[0] = contacts[1];
    auto& partners = contacts[1];
    partners = {};
    if (sleeping) return;
    constexpr double dt = 1./240;
    // The free-flight control applies drag to the incoming velocity only.
    for (auto& b : bodies) if (b.kg) {
        b.velocity = b.velocity*(1-1.6*dt);
        b.velocity[1] -= 9.8*dt;
        b.angular = b.angular*(1-2.1*dt);
    }

    // At the start of a tick, solve the existing contacts together.
    // Then sweep both physical travel and overlap correction. A previously
    // separated neighbour must be able to intercept either displacement.
    unsigned steps = 1;
    std::array<unsigned,count> overlapping{};
    std::array<V,count> bias{}, turn{};
    for (unsigned sub=0; sub<=steps; ++sub) {
        std::array<std::optional<Proxy>,count> proxies;
        std::vector<Constraint> constraints;
        for (unsigned i=0; i<count; ++i) if (bodies[i].kg) {
            auto& b = bodies[i];
            if (sub) drift(b,visible[i],dt/steps,b.velocity+bias[i]*(1/dt),b.angular+turn[i]*(1/dt));
            proxies[i].emplace(b,visible[i],floor.get(),active,i);
        }
        // Include the floor even across a small gap. A neighbouring
        // body can use up that clearance during the correction.
        if (!sub) for (auto& p : proxies) if (p) {
            constexpr V up{0,1,0};
            if (p->mesh) {
                for (auto local : p->floorPatch()) {
                    const auto point = p->visualPoint(local);
                    constraints.emplace_back(*p,nullptr,point,up,groundY-point[1]);
                }
                continue;
            }
            const auto low = p->support(up*(-1),p->boxCenter());
            constraints.emplace_back(*p,nullptr,low,up,groundY-low[1]);
            if (p->offsetVisual) {
                auto bottom = p->visualCorner(0);
                for (unsigned c=1; c<8; ++c) {
                    const auto point = p->visualCorner(c);
                    if (point[1]<bottom[1]) bottom = point;
                }
                constraints.emplace_back(*p,nullptr,bottom,up,groundY-bottom[1]);
            }
        }
        // Resolve the stack together. A ground impulse on one box can
        // restart a closing contact with its neighbour above it.
        constexpr unsigned sweepPasses = 4;
        for (unsigned pass=0; pass<(sub ? sweepPasses : 1u); ++pass) {
            bool any = false;
            for (unsigned i=0; i<count; ++i) if (proxies[i]) {
                for (unsigned j=0; j<i; ++j) if (proxies[j]) {
                    const auto mask = 1u<<j;
                    const bool project = sub && !(overlapping[i]&mask);
                    if (!collide(*proxies[i],*proxies[j],sub ? nullptr : &constraints,project))
                        continue;
                    if (!sub) overlapping[i] |= mask;
                    partners[i] |= mask;
                    partners[j] |= 1u<<i;
                    pairContacts |= (1u<<i)|mask;
                    any = true;
                }
            }
            for (unsigned i=0; i<count; ++i)
                if (proxies[i] && floorContact(*proxies[i],groundY,surface,sub!=0)) {
                    partners[i] |= plane;
                    groundContacts |= 1u<<i;
                    any = true;
                }
            if (!any) break;
        }
        if (!sub) {
            // Match the reference iteration count. Bound projected travel
            // by the farthest possible corner from the inventory centre.
            double travel = 0;
            auto norm = [](V v) { return std::sqrt(dot(v,v)); };
            for (unsigned pass=0; pass<16; ++pass) {
                for (auto& c : constraints) c.solveVelocity();
                // Isolated floor contacts already had the first sweep pass.
                for (unsigned i=0; i<count; ++i) if (partners[i]&plane) {
                    if (partners[i]!=plane || pass+1<sweepPasses)
                        floorContact(*proxies[i],groundY,surface,false);
                }
                for (auto& c : constraints) c.solveBias();
            }
            for (unsigned i=0; i<count; ++i) if (proxies[i]) {
                bias[i] = proxies[i]->bias;
                turn[i] = proxies[i]->turn;
                const auto& a = *proxies[i];
                double radius = norm(a.half)+norm(a.offset);
                if (a.offsetVisual || a.mesh) for (unsigned c=0; c<8; ++c)
                    radius = std::max(radius,norm(a.visualCorner(c)-a.center));
                const double distance = dt*norm(a.b.velocity)+norm(a.bias)+
                                        radius*(dt*norm(a.b.angular)+norm(a.turn));
                check(std::isfinite(distance),"invalid wreck motion");
                travel = std::max(travel,distance);
            }
            steps = unsigned(std::clamp(std::ceil(travel/.015),1.,64.));
        }
    }
    if (frame<impact::lastReleaseFrame || !groundContacts) return;
    for (unsigned i=0; i<count; ++i) if (bodies[i].kg) {
        const auto& b = bodies[i];
        if (!quietTicks) {
            resting[i] = b.pose;
            if (floor) restingVisual[i] = visible[i];
        } else if (dot(b.velocity,b.velocity)>.25*.25 || !quiet(b.collision,b.pose,resting[i]) ||
                   (floor && !quiet(floor->lowest(active,i,visible[i].basis()[1]).bounds,
                                    visible[i],restingVisual[i]))) {
            quietTicks = 0;
            return;
        }
    }
    if (++quietTicks>60) {
        sleeping = true;
        for (auto& b : bodies) b.velocity = b.angular = {};
    }
}
} // namespace shadows::stik
