#include "stik_wreck.hpp"
#include "stik_input.hpp"

namespace shadows::stik {
using detail::check;
namespace {
using Vector = WreckLayout::Vector;
using Basis = std::array<Coord,3>;
constexpr double floorKg = .015;
constexpr double maxLaunchSpin = 30; // rad/s, Wreck._apply_launch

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
    std::uint64_t& state;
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
    explicit Scatter(std::uint64_t& seed) : state(seed) {}
    void reset() {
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

using Launch = WreckLayout::Launch;
using Plan = WreckLayout::Plan;

// A child retains the parent's visual transform on reparenting, but
// its own collision body starts at the current pose of the core.
bool place(const Plan& plan, Launch& out, unsigned i, WreckTransform model, float groundY) {
    check(std::isfinite(groundY),"invalid wreck ground");
    auto& body = out.bodies[i];
    const auto shape = i ? plan.bounds[i] : plan.coreBounds(0);
    body.collision = collision(shape);
    const auto vertical = model.basis()[1];
    float center = model.origin[1], extent = 0;
    for (unsigned k=0; k<3; ++k) {
        center += vertical[k]*(shape.high[k]+shape.low[k])*.5f;
        extent += std::abs(vertical[k])*std::max(.035f,shape.high[k]-shape.low[k])*.5f;
    }
    const float height = center-groundY;
    const auto ancestor = plan.parent[i];
    check(ancestor<WreckLayout::count,"invalid wreck parent");
    out.visible[i] = out.active&(1u<<ancestor) ? out.visible[ancestor] : model;
    float gap = height-extent;
    if (out.support.mesh) {
        const auto& visual = out.visible[i];
        const auto up = visual.basis()[1];
        const auto p = out.support.mesh->lowest(out.active|(i ? 1u<<i : 0u),i,up).point;
        gap = up[0]*p[0]+up[1]*p[1]+up[2]*p[2]+visual.origin[1]-groundY;
        // Do not add the prepared box's 15 mm clearance to real geometry.
        body.lift = std::max(0.f,-gap);
        check(body.lift<=.35f,"wreck mesh launch exceeds lift limit");
    } else {
        body.lift = std::clamp(extent+.015f-height,0.f,.35f);
    }
    out.visible[i].origin[1] += body.lift;
    body.pose = model;
    body.pose.origin[1] += body.lift;
    if (i) out.active |= 1u<<i;
    return out.support.mesh ? gap<=.15f : height<=extent+.15f;
}

void rebound(WreckLayout::Body& body, impact::Surface surface) {
    auto& up = body.velocity[1];
    if (up<0) up = std::min(-up*(surface==impact::Surface::Rough ? .08 : .06),5.);
}

void validateRelease(const Plan& plan, const Launch& out, unsigned i) {
    check(i && i<WreckLayout::count && (plan.scheduled&(1u<<i)) && !(out.active&(1u<<i)),
          "invalid wreck release");
}

void release(Launch& out, const Plan& plan, unsigned i, float groundY, impact::Surface surface) {
    validateRelease(plan,out,i);
    auto& core = out.bodies[0];
    const auto matrix = core.pose.basis();
    const auto& part = out.pending[i];
    auto& body = out.bodies[i];
    const bool near = place(plan,out,i,core.pose,groundY);
    body.kg = part.kg;
    body.center = Distribution{part.kg,part.moment}.center();
    // Contact may have spun up the core since impact. Limit the new
    // body's spin only. Both point velocities use the full core rate.
    body.angular = limit(core.angular,maxLaunchSpin);
    body.velocity = limit(pointVelocity(core.velocity,core.angular,matrix,core.center,body.center),120);

    core.kg -= part.kg;
    check(core.kg>=floorKg,"infeasible stock wreck mass");
    for (unsigned k=0; k<3; ++k) out.coreMoment[k] -= part.moment[k];
    const auto center = Distribution{core.kg,out.coreMoment}.center();
    core.velocity = pointVelocity(core.velocity,core.angular,matrix,core.center,center);
    core.center = center;
    core.collision = collision(plan.coreBounds(out.active));
    body.allocatedJ = part.allocatedJ;
    if (body.allocatedJ>0)
        out.usedJ += Scatter(out.randomState).apply(body,matrix,plan.coreBounds(0),plan.bounds[i]);
    if (near) rebound(body,surface);
    // The other side of a fracture may be new on the parent or a
    // previously released owner. Correct that pose before publishing it.
    if (out.support.mesh) for (unsigned j=0; j<WreckLayout::count; ++j) {
        if (j==i || !out.bodies[j].kg) continue;
        auto& pose = out.visible[j];
        const auto up = pose.basis()[1];
        const auto p = out.support.mesh->lowest(out.active,j,up).point;
        const float y = up[0]*p[0]+up[1]*p[1]+up[2]*p[2]+pose.origin[1];
        if (y<groundY) {
            const float delta = groundY-y;
            check(delta<=.35f,"wreck reveal exceeds lift limit");
            pose.origin[1] += delta;
            out.bodies[j].pose.origin[1] += delta;
        }
    }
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
    stik::place(*this,result,0,model,groundY);
    for (unsigned i : order) {
        validateRelease(*this,result,i);
        stik::place(*this,result,i,result.visible[0],groundY);
    }
    return result.visible;
}

WreckLayout::Launch WreckLayout::launch(const Plan& plan, WreckTransform model, float groundY,
                                        std::span<const unsigned> order, Coord cg, Vector velocity,
                                        Vector rates, const impact::Contact& hit, const WreckTransform& detected,
                                        std::shared_ptr<const WreckFloor> floor) const {
    check(hit.massKg>=.1 && hit.massKg<=80 && std::isfinite(hit.normalJ) && hit.normalJ>=0,
          "invalid wreck launch inputs");
    Launch result;
    result.support.mesh = std::move(floor);
    const bool near = place(plan,result,0,model,groundY);
    const auto matrix = model.basis();
    // Forward, right, down to model right, up, back and then to world.
    const auto observed = detected.basis();
    auto world = [&](Vector v) { return rotate(observed,{v[1],-v[2],-v[0]}); };
    const auto omega = limit(world(rates),maxLaunchSpin);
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
    for (unsigned i=1; i<count; ++i) if (plan.scheduled&(1u<<i)) {
        const double share = budget*(weights[i]/std::max(totalWeight,.0001));
        result.pending[i] = {sections[i].kg,share,sections[i].moment};
    }
    Scatter(result.randomState).reset();
    auto& core = result.bodies[0];
    core.kg = remaining.kg;
    result.coreMoment = remaining.moment;
    core.center = remaining.center();
    core.angular = omega;
    core.velocity = limit(pointVelocity(incoming,omega,matrix,{cg[0],cg[1],cg[2]},core.center),120);
    if (near) rebound(core,hit.ground);
    for (unsigned i : order) release(result,plan,i,groundY,hit.ground);
    return result;
}

void WreckLayout::advance(Launch& out, const Plan& plan, float groundY, impact::Surface surface,
                          unsigned frame) {
    static_assert(impact::visualHz*2==240);
    check(out.frame<=frame && frame<=impact::lastMotionFrame,"invalid wreck motion frame");
    // Reparenting keeps the visible offset. The collision box and
    // inertia stay in the section's own frame, as in Wreck._activate_group.
    while (out.frame<frame && !out.sleeping) {
        out.step(groundY,surface);
        out.step(groundY,surface);
        const auto due = plan.at(double(++out.frame)/impact::visualHz)&~out.active;
        for (unsigned i=1; i<count; ++i) if (due&(1u<<i))
            release(out,plan,i,groundY,surface);
    }
    if (out.frame<frame) out.contacts = {}; // Skipped sleeping intervals.
    out.frame = frame;
}
} // namespace shadows::stik
