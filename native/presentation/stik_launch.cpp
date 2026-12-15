#include "stik_wreck.hpp"
#include "stik_input.hpp"

namespace shadows::stik {
using detail::check;
namespace {
using Vector = WreckLayout::Vector;
using Basis = std::array<Coord,3>;
constexpr double floorKg = .015;

Vector rotate(const Basis& basis, Vector v) {
    Vector result{};
    for (unsigned i=0; i<3; ++i)
        for (unsigned k=0; k<3; ++k) result[i] += basis[i][k]*v[k];
    return result;
}

Vector limit(Vector v, double maximum) {
    const double speed = std::hypot(v[0],v[1],v[2]);
    check(std::isfinite(speed),"invalid wreck speed");
    if (speed>maximum) for (double& x : v) x *= maximum/speed;
    return v;
}

Vector pointVelocity(Vector velocity, Vector omega, const Basis& basis, Vector from, Vector to) {
    for (unsigned i=0; i<3; ++i) to[i] -= from[i];
    const Vector arm = rotate(basis,to);
    for (unsigned i=0; i<3; ++i) {
        const unsigned j = (i+1)%3, k = (i+2)%3;
        velocity[i] += omega[j]*arm[k]-omega[k]*arm[j];
    }
    return velocity;
}

struct Distribution {
    double kg{};
    Vector moment{};
    void add(double mass, Vector first) {
        kg += mass;
        for (unsigned i=0; i<3; ++i) moment[i] += first[i];
    }
    Vector center() const {
        check(kg>0,"empty wreck body");
        return {moment[0]/kg,moment[1]/kg,moment[2]/kg};
    }
};

Box collision(Box shape) {
    for (unsigned k=0; k<3; ++k) {
        const float pad = std::max(.035f-(shape.high[k]-shape.low[k]),0.f)*.5f;
        shape.low[k] -= pad;
        shape.high[k] += pad;
    }
    return shape;
}

// Measure the oriented box before lifting it. Proximity for the initial
// rebound and penetration for the bounded lift have different thresholds.
unsigned placeBodies(const WreckLayout::Plan& plan, WreckTransform model, float groundY,
                     std::span<const unsigned> order, WreckLayout::Launch& out) {
    check(std::isfinite(groundY),"invalid wreck ground");
    const auto vertical = model.basis()[1];
    unsigned nearGround = 0;
    auto place = [&](unsigned i, const Box& shape) {
        auto& body = out.bodies[i];
        body.collision = collision(shape);
        float center = model.origin[1], extent = 0;
        for (unsigned k=0; k<3; ++k) {
            center += vertical[k]*(shape.high[k]+shape.low[k])*.5f;
            extent += std::abs(vertical[k])*std::max(.035f,shape.high[k]-shape.low[k])*.5f;
        }
        const float height = center-groundY;
        if (height<=extent+.15f) nearGround |= 1u<<i;
        body.lift = std::clamp(extent+.015f-height,0.f,.35f);
    };
    place(0,plan.coreBounds(0));
    model.origin[1] += out.bodies[0].lift;
    out.visible[0] = model;
    unsigned active = 0;
    for (unsigned i : order) {
        check(i && i<WreckLayout::count && (plan.scheduled&(1u<<i)) && !(active&(1u<<i)),
              "invalid wreck release");
        place(i,plan.bounds[i]);
        // A child retains the parent's visual offset on reparenting.
        // Its own collision body always launches relative to the core.
        const auto ancestor = plan.parent[i];
        check(ancestor<WreckLayout::count,"invalid wreck parent");
        out.visible[i] = out.visible[(active&(1u<<ancestor)) ? ancestor : 0];
        out.visible[i].origin[1] += out.bodies[i].lift;
        active |= 1u<<i;
    }
    if (active) out.bodies[0].collision = collision(plan.coreBounds(active));
    return nearGround;
}
} // namespace

Box WreckLayout::Plan::coreBounds(unsigned released) const {
    Box core = bounds[0];
    for (unsigned i=1; i<count; ++i) {
        if (carrier[i] || (released&(1u<<i))) continue;
        core.include(bounds[i].low);
        core.include(bounds[i].high);
    }
    return core;
}

WreckLayout::Transforms WreckLayout::Plan::place(WreckTransform model, float groundY,
                                                std::span<const unsigned> order) const {
    Launch result;
    placeBodies(*this,model,groundY,order,result);
    return result.visible;
}

WreckLayout::Launch WreckLayout::launch(const Plan& plan, WreckTransform model, float groundY,
                                        std::span<const unsigned> order, Coord cg, Vector velocity,
                                        Vector rates, impact::Surface surface) const {
    Launch result;
    const unsigned nearGround = placeBodies(plan,model,groundY,order,result);
    const auto matrix = model.basis();
    // Forward, right, down to model right, up, back and then to world.
    auto world = [&](Vector v) { return rotate(matrix,{v[1],-v[2],-v[0]}); };
    const auto omega = limit(world(rates),30);
    const auto incoming = limit(world(velocity),100);
    std::array<Distribution,count> sections{};
    Distribution remaining;
    for (unsigned i=0; i<count; ++i) {
        const auto& group = groups[i];
        remaining.add(group.kg,group.moment);
        if (!i) continue;
        const unsigned owner = plan.carrier[i] ? plan.carrier[i] : i;
        check(owner<count && !plan.carrier[owner],"invalid wreck carrier");
        auto& part = sections[owner];
        part.add(group.kg,group.moment);
        // The core lends the floor at the section centre. Until release
        // that loan is internal and cannot change the aggregate moment.
        if (group.kg<floorKg) {
            const auto& box = plan.bounds[i];
            Vector delta{};
            for (unsigned k=0; k<3; ++k)
                delta[k] = (box.low[k]+box.high[k])*.5*(floorKg-group.kg);
            part.add(floorKg-group.kg,delta);
        }
    }
    auto start = [&](unsigned i, const Distribution& part, Vector speed) {
        auto& body = result.bodies[i];
        body.kg = part.kg;
        body.center = part.center();
        body.angular = omega;
        body.velocity = limit(speed,120);
        auto& up = body.velocity[1];
        if ((nearGround&(1u<<i)) && up<0)
            up = std::min(-up*(surface==impact::Surface::Rough ? .08 : .06),5.);
    };
    auto& core = result.bodies[0];
    start(0,remaining,pointVelocity(incoming,omega,matrix,{cg[0],cg[1],cg[2]},remaining.center()));
    for (unsigned i : order) {
        const auto& part = sections[i];
        check(remaining.kg-part.kg>=floorKg,"infeasible stock wreck mass");
        const auto speed = pointVelocity(core.velocity,omega,matrix,core.center,part.center());
        remaining.kg -= part.kg;
        for (unsigned k=0; k<3; ++k) remaining.moment[k] -= part.moment[k];
        core.velocity = pointVelocity(core.velocity,omega,matrix,core.center,remaining.center());
        core.center = remaining.center();
        core.kg = remaining.kg;
        start(i,part,speed);
    }
    return result;
}
} // namespace shadows::stik
