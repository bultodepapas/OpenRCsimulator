#include "stik_wreck.hpp"
#include "stik_input.hpp"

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
void drift(Body& b, WreckTransform& visible, double dt) {
    const auto basis = b.pose.basis();
    V center = vector(b.pose.origin);
    for (unsigned k=0; k<3; ++k) center[k] += dot(vector(basis[k]),b.center);
    const double speed = std::sqrt(dot(b.angular,b.angular));
    const double angle = .5*speed*dt, c = std::cos(angle);
    const V d = b.angular*(speed>0 ? std::sin(angle)/speed : 0);
    auto move = [&](WreckTransform& pose) {
        const V arm = vector(pose.origin)-center;
        pose.origin = coord(center+b.velocity*dt+arm+cross(d,arm*c+cross(d,arm))*2);
        const auto [w,x,y,z] = pose.rotation;
        const V v{x,y,z};
        const double scalar = w*c-dot(d,v);
        const V xyz = v*c+d*w+cross(d,v);
        const double inv = 1/std::sqrt(scalar*scalar+dot(xyz,xyz));
        pose.rotation = {float(scalar*inv),float(xyz[0]*inv),float(xyz[1]*inv),float(xyz[2]*inv)};
    };
    move(b.pose);
    move(visible);
}

// Oriented proxy. Inertia is that of a solid box shifted to the
// inventory centre. The inverse includes the off-diagonal parallel-axis term.
struct Proxy {
    Body& b;
    WreckTransform& visible;
    V center{}, offset{}, half{}, inverse{};
    std::array<V,3> axis{};
    double denominator{};
    Proxy(Body& body, WreckTransform& visual) : b(body), visible(visual) {
        const auto basis = b.pose.basis();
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
        p = p-normal*(.5*dot(p-origin,normal));
    }
    return polygon;
}

bool collide(Proxy& a, Proxy& b) {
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
        if (penetration<depth) {
            depth = penetration;
            feature = id;
            normal = distance<0 ? n*(-1) : n;
        }
        return true;
    };
    for (unsigned k=0; k<3; ++k) if (!overlap(a.axis[k],k) || !overlap(b.axis[k],k+3)) return false;
    for (auto x : a.axis) for (auto y : b.axis) if (!overlap(cross(x,y),6)) return false;
    Patch patch;
    if (feature<3) patch = facePatch(a,feature,b,normal*(-1));
    else if (feature<6) patch = facePatch(b,feature-3,a,normal);
    if (!patch.size) {
        patch.points[0] = (a.support(normal*(-1),b.boxCenter())+b.support(normal,a.boxCenter()))*.5;
        patch.size = 1;
    }
    V center{};
    for (unsigned k=0; k<patch.size; ++k) center = center+patch.points[k];
    contact(a,&b,center*(1./patch.size),normal,0,1);
    if (patch.size>1) for (unsigned k=0; k<patch.size; ++k)
        contact(a,&b,patch.points[k],normal,0,1);
    // Initial envelopes often overlap. Correct position separately so
    // resolving an overlap at rest cannot generate a launch impulse.
    const auto shift = normal*(.2*std::max(0.,depth-.001)/(a.b.kg+b.b.kg));
    a.translate(shift*b.b.kg);
    b.translate(shift*(-a.b.kg));
    return true;
}

bool floorContact(Proxy& a, double y, impact::Surface surface) {
    constexpr V up{0,1,0};
    const auto center = a.boxCenter();
    const double penetration = y+a.radius(up)-center[1];
    if (penetration<0) return false;
    const double friction = surface==impact::Surface::Rough ? .55 :
                            surface==impact::Surface::Runway ? .40 : .45;
    const double bounce = surface==impact::Surface::Rough ? .08 : .06;
    for (unsigned c=0; c<8; ++c) {
        auto p = center;
        for (unsigned k=0; k<3; ++k) p = p+a.axis[k]*((c&(1u<<k)) ? a.half[k] : -a.half[k]);
        if (p[1]<=y+.001) contact(a,nullptr,p,up,bounce,friction);
    }
    a.translate(up*penetration);
    return true;
}

// Bound the travel of every proxy corner relative to a common quiet
// interval. Let the entire island sleep together after the last release.
bool quiet(const Body& b, const WreckTransform& anchor) {
    const auto before = anchor.basis(), now = b.pose.basis();
    if (dot(b.velocity,b.velocity)>.25*.25) return false;
    for (unsigned c=0; c<8; ++c) {
        const auto corner = vector(b.collision.corner(c));
        auto shift = vector(b.pose.origin)-vector(anchor.origin);
        for (unsigned k=0; k<3; ++k) shift[k] += dot(vector(now[k])-vector(before[k]),corner);
        if (dot(shift,shift)>.01*.01) return false;
    }
    return true;
}
} // namespace

void WreckLayout::Launch::step(float groundY, impact::Surface surface) {
    if (sleeping) return;
    constexpr double dt = 1./240;
    // Target less than half a minimum proxy edge between overlap tests.
    // The free-flight control applies drag to the incoming velocity only.
    double travel = 0;
    for (auto& b : bodies) if (b.kg) {
        b.velocity = b.velocity*(1-1.6*dt);
        b.velocity[1] -= 9.8*dt;
        b.angular = b.angular*(1-2.1*dt);
        const auto lo = vector(b.collision.low)-b.center, hi = vector(b.collision.high)-b.center;
        double radius2 = 0;
        for (unsigned k=0; k<3; ++k) radius2 += std::max(lo[k]*lo[k],hi[k]*hi[k]);
        const auto speed = std::sqrt(dot(b.velocity,b.velocity))+std::sqrt(radius2*dot(b.angular,b.angular));
        check(std::isfinite(speed),"invalid wreck motion");
        travel = std::max(travel,dt*speed);
    }
    const unsigned steps = unsigned(std::clamp(std::ceil(travel/.015),1.,64.));
    for (unsigned sub=0; sub<steps; ++sub) {
        std::array<std::optional<Proxy>,count> proxies;
        for (unsigned i=0; i<count; ++i) if (bodies[i].kg) {
            drift(bodies[i],visible[i],dt/steps);
            proxies[i].emplace(bodies[i],visible[i]);
        }
        // Resolve the stack together. A ground impulse on one box can
        // restart a closing contact with its neighbour above it.
        for (unsigned pass=0; pass<4; ++pass) {
            bool any = false;
            for (unsigned i=0; i<count; ++i) if (proxies[i]) {
                for (unsigned j=0; j<i; ++j)
                    if (proxies[j] && collide(*proxies[i],*proxies[j])) {
                        pairContacts |= (1u<<i)|(1u<<j);
                        any = true;
                    }
            }
            for (unsigned i=0; i<count; ++i)
                if (proxies[i] && floorContact(*proxies[i],groundY,surface)) {
                    groundContacts |= 1u<<i;
                    any = true;
                }
            if (!any) break;
        }
    }
    if (frame<impact::lastReleaseFrame || !groundContacts) return;
    for (unsigned i=0; i<count; ++i) if (bodies[i].kg) {
        if (!quietTicks) resting[i] = bodies[i].pose;
        else if (!quiet(bodies[i],resting[i])) {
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
