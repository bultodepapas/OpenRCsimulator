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

double dot(Vector a, Vector b) {
    return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
}

Vector unit(Vector v) {
    const double length = std::sqrt(dot(v,v));
    if (length>0) for (double& x : v) x /= length;
    return v;
}

// PCG32 with the stock Wreck seed and Godot's binary32 range sampling.
// Restart at the impact and consume one triple per funded activation,
// regardless of which frames reached the renderer.
class Scatter {
    std::uint64_t state{};
    std::uint32_t next() {
        const auto old = state;
        state = old*6364136223846793005ULL + (1442695040888963407ULL*2+1);
        return std::rotr(std::uint32_t(((old>>18)^old)>>27),int(old>>59));
    }
    float sample(float low, float high) {
        const auto exponent = next();
        if (!exponent) return low;
        const float value = std::ldexp(float(next()|0x80000001u),-32-std::countl_zero(exponent));
        return low + value*(high-low);
    }
public:
    Scatter() {
        next();
        state += 0x4D595DF4;
        next();
    }
    double apply(WreckLayout::Body& body, const Basis& basis, const Box& core, const Box& part) {
        Vector arm{};
        for (unsigned k=0; k<3; ++k)
            arm[k] = .5*((part.high[k]+part.low[k])-(core.high[k]+core.low[k]));
        auto lead = unit(rotate(basis,arm));
        if (dot(lead,lead)<.01) lead = {0,1,0};
        const auto before = body.velocity;
        const Vector travel{before[0],0,before[2]};
        if (dot(travel,travel)>1) {
            const auto forward = unit(travel);
            for (unsigned k=0; k<3; ++k) lead[k] = forward[k]+.35*lead[k];
            lead[1] += .25;
        }
        const auto variation = rotate(basis,{sample(-.18f,.18f),sample(-.08f,.20f),sample(-.18f,.18f)});
        for (unsigned k=0; k<3; ++k) lead[k] += variation[k];
        const auto direction = unit(lead);
        const double parallel = dot(before,direction);
        const double change = std::min(14.,std::sqrt(parallel*parallel+2*body.allocatedJ/body.kg)-parallel);
        for (unsigned k=0; k<3; ++k) body.velocity[k] += change*direction[k];
        body.velocity = limit(body.velocity,120);
        return .5*body.kg*std::max(0.,dot(body.velocity,body.velocity)-dot(before,before));
    }
};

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
                                        Vector rates, const impact::Contact& hit) const {
    check(hit.massKg>=.1 && hit.massKg<=80 && std::isfinite(hit.normalJ) && hit.normalJ>=0,
          "invalid wreck launch inputs");
    Launch result;
    const unsigned nearGround = placeBodies(plan,model,groundY,order,result);
    const auto matrix = model.basis();
    // Forward, right, down to model right, up, back and then to world.
    auto world = [&](Vector v) { return rotate(matrix,{v[1],-v[2],-v[0]}); };
    const auto omega = limit(world(rates),30);
    const auto incoming = limit(world(velocity),100);
    std::array<Distribution,count> sections{};
    std::array<double,count> weights{};
    double inventory = 0;
    for (const auto& group : groups) inventory += group.kg;
    const double scale = hit.massKg/inventory;
    Distribution remaining;
    for (unsigned i=0; i<count; ++i) {
        const auto& group = groups[i];
        const double mass = group.kg*scale;
        auto moment = group.moment;
        for (double& x : moment) x *= scale;
        remaining.add(mass,moment);
        if (!i) continue;
        const unsigned owner = plan.carrier[i] ? plan.carrier[i] : i;
        check(owner<count && !plan.carrier[owner],"invalid wreck carrier");
        auto& part = sections[owner];
        part.add(mass,moment);
        weights[owner] += group.weight;
        // The core lends the floor at the section centre. Until release
        // that loan is internal and cannot change the aggregate moment.
        if (mass<floorKg) {
            const auto& box = plan.bounds[i];
            Vector delta{};
            for (unsigned k=0; k<3; ++k)
                delta[k] = (box.low[k]+box.high[k])*.5*(floorKg-mass);
            part.add(floorKg-mass,delta);
        }
    }
    double totalWeight = 0, pendingKg = 0;
    for (unsigned i=1; i<count; ++i) if (plan.scheduled&(1u<<i)) {
        totalWeight += weights[i];
        pendingKg += sections[i].kg;
    }
    check(remaining.kg-pendingKg>=floorKg,"infeasible scheduled wreck mass");
    const double budget = hit.level>=3 ? std::min(.12*hit.normalJ,600.) : 0;
    const auto coreBounds = plan.coreBounds(0);
    Scatter scatter;
    auto start = [&](unsigned i, const Distribution& part, Vector speed) {
        auto& body = result.bodies[i];
        body.kg = part.kg;
        body.center = part.center();
        body.angular = omega;
        body.velocity = limit(speed,120);
        if (i && budget>0) {
            body.allocatedJ = budget*(weights[i]/std::max(totalWeight,.0001));
            result.usedJ += scatter.apply(body,matrix,coreBounds,plan.bounds[i]);
        }
        auto& up = body.velocity[1];
        if ((nearGround&(1u<<i)) && up<0)
            up = std::min(-up*(hit.ground==impact::Surface::Rough ? .08 : .06),5.);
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
