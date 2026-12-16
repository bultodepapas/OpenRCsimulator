#include "stik_wreck.hpp"
#include "../../presentation/stik_input.hpp"
#include <fstream>
#include <iostream>
#include <numeric>
#include <unordered_map>

using namespace shadows::stik;
using detail::check;
namespace {
using Census = std::array<unsigned,WreckLayout::count>;
struct Sample {
    unsigned level, selected, direct;
    double age;
    Census counts;
    bool broken = false;
    std::optional<Coord> contact{};
    unsigned triangles() const { return std::accumulate(counts.begin(),counts.end(),0u); }
    unsigned active() const {
        unsigned mask = 0;
        for (unsigned i=1; i<counts.size(); ++i) if (counts[i]) mask |= 1u<<i;
        return mask;
    }
};
// Per-body counts observed independently in the prepared stock twin.
constexpr unsigned gear = 7u<<7, prop = 1u<<4, tails = 3u<<5, boom = 1u<<10;
constexpr Sample samples[] = {
    {1,0,0,0,{176364}},
    {2,1u<<11,0,.08,{175758,0,0,0,0,0,0,0,0,0,0,686}},
    {2,gear,gear,0,{171664,0,0,0,0,0,0,0,0,4700},false,Coord{0,-.15f,-.2f}},
    {3,0,0,.15,{173156,1694,1693}},
    {3,0,0,.4,{170650,1694,1693,0,0,542,1964}},
    {3,2,2,0,{174760,1694}},
    {3,tails|boom,tails,.4,{173952,0,0,0,0,0,0,0,0,0,3158}},
    {3,gear|prop,gear,.4,{156512,0,0,0,11068,0,0,48,4036,4700}},
    {4,0,0,0,{35891,1694,1693,137265}},
    {4,0,0,.08,{24823,1088,1087,137265,11068,0,0,0,0,0,0,686,686}},
    {4,0,0,.4,{13627,1088,1087,137265,11068,166,932,48,884,3124,652,686,686,456,1092,1576,1576,1576}},
    {4,0,0,.4,{24333,1088,1087,137265,0,166,932,48,884,3124,652,686,686,456,1092,1576,1576,1576},true}
};

struct Triangle {
    unsigned body, side;
    std::array<Coord,3> p;
};

// Bucket only to narrow the search. Match every ordered corner on the
// same body with identical sidedness, consuming each triangle exactly once.
using Buckets = std::unordered_multimap<std::uint64_t,Triangle>;
constexpr float tolerance = 2e-6f;
std::uint64_t bucket(Coord p) {
    std::uint64_t result = 0;
    for (float v : p) result = (result<<20) | std::uint64_t(std::floor(v*10000)+500000);
    return result;
}

Buckets read(detail::Input& in, const Sample& sample) {
    Buckets ref;
    for (;;) {
        const auto id = in.word();
        if (id==UINT32_MAX) break;
        const auto side = in.word(), n = in.word(), elements = in.word();
        check(id<18 && (side==0 || side==2) && n<=251488 && elements<=529422 && !(elements%3),
              "invalid witness surface");
        std::vector<Coord> points(n);
        for (auto& v : points) v = {in.scalar(),in.scalar(),in.scalar()};
        for (unsigned i=0; i<elements; i+=3) {
            Triangle t{id,side,{}};
            for (auto& p : t.p) p = points.at(in.word());
            ref.emplace(bucket(t.p[0]),t);
        }
    }
    check(ref.size()==sample.triangles() && in.word()==(sample.active()|1u),"wrong witness census");
    return ref;
}

bool consume(Buckets& ref,const Triangle& actual) {
    const auto key = bucket(actual.p[0]);
    auto take = [&](std::uint64_t k) {
        auto [it,end] = ref.equal_range(k);
        for (; it!=end; ++it) {
            const auto& expected = it->second;
            if (expected.body!=actual.body || expected.side!=actual.side) continue;
            bool match = true;
            for (unsigned j=0; j<3; ++j)
                for (unsigned d=0; d<3; ++d)
                    match &= std::abs(expected.p[j][d]-actual.p[j][d])<=tolerance;
            if (match) {
                ref.erase(it);
                return true;
            }
        }
        return false;
    };
    if (take(key)) return true;
    for (int x=-1; x<=1; ++x)
        for (int y=-1; y<=1; ++y)
            for (int z=-1; z<=1; ++z)
                if (take(key+x*(1LL<<40)+y*(1LL<<20)+z)) return true;
    return false;
}

template<class F> void reject(F f) {
    try { f(); } catch (const std::runtime_error&) { return; }
    throw std::runtime_error("invalid wreck accepted");
}

// Check the accelerated minimum against every drawn corner in several
// directions. Bounds alone cannot establish a point of contact.
void floorChecks(const Asset& asset, const WreckLayout& layout, const WreckLayout::Plan& plan, Pose pose) {
    auto support = WreckMesh(layout,asset,plan,0,pose,true).floor;
    // Include intermediate masks when several owners detach in one frame.
    const auto order = plan.activationOrder(shadows::impact::lastReleaseFrame);
    unsigned released = 0;
    for (size_t n=0; n<=order.size(); ++n) {
        if (n) released |= 1u<<order[n-1];
        WreckMesh mesh(layout,asset,plan,released,pose);
        std::vector<Vertex> points;
        mesh.evaluate({},points);
        for (Coord up : {Coord{0,1,0},Coord{0,-1,0},Coord{0,.8f,.6f},Coord{-.6f,0,.8f}}) {
            WreckMesh::Bounds bounds;
            std::array<Coord,WreckLayout::count> low{};
            auto height = [&](Coord p) { return p[0]*up[0]+p[1]*up[1]+p[2]*up[2]; };
            for (const auto& range : mesh.surfaces) {
                auto& box = bounds[range.owner];
                auto& best = low[range.owner];
                for (unsigned j=0; j<range.count; ++j) {
                    const auto v = points.at(mesh.indices.at(range.first+j));
                    Coord p{v.x,v.y,v.z};
                    if (box.empty() || height(p)<height(best) || (height(p)==height(best) && p<best))
                        best=p;
                    box.include(p);
                }
            }
            for (unsigned i=0; i<bounds.size(); ++i) if (!bounds[i].empty()) {
                const auto selected = support->lowest(released,i,up);
                check(selected.point==low[i] && selected.bounds==bounds[i],"wrong posed mesh support");
            }
        }
    }
    if (order.size()>1)
        reject([&]{ support->lowest(1u<<order[1],0,{0,1,0}); }); // Right count, wrong owner.
    reject([&]{ support->lowest(0,1,{0,1,0}); });
    shadows::impact::Contact hit{};
    hit.massKg = 2.8786621383897963;
    reject([&]{ layout.launch(plan,{},1,{}, {},{},{},hit,{},support); });
}

void floorMotion(const Asset& asset, const WreckLayout& layout) {
    const auto plan = layout.plan(1,false);
    auto floor = WreckMesh(layout,asset,plan,0,{},true).floor;
    shadows::impact::Contact hit{};
    hit.massKg = 2.8786621383897963;
    hit.ground = shadows::impact::Surface::Runway;
    auto state = layout.launch(plan,{},0,{},{},{},{},hit,{},floor);
    const auto axes = state.visible[0].basis();
    const auto low = floor->lowest(0,0,axes[1]);
    const auto patch = floor->patch(0,0,axes,low.point,.001f);
    Box footprint;
    for (unsigned i=0; i<patch.count; ++i) {
        const auto p = patch.points[i];
        check(p[1]>=low.point[1] && p[1]<=low.point[1]+.001f,"off-plane support vertex");
        footprint.include(p);
    }
    check(patch.count>=4 && footprint.low[0]<-.17f && footprint.high[0]>.17f &&
          footprint.high[2]-footprint.low[2]>.005f,"missing main wheel contact patch");
    auto falling = state;
    falling.bodies[0].velocity[1]=-1;
    auto verify = [&](const WreckLayout::Launch& current) {
        const auto& pose = current.visible[0];
        const auto up = pose.basis()[1];
        const auto p = floor->lowest(0,0,up).point;
        check(p[0]*up[0]+p[1]*up[1]+p[2]*up[2]+pose.origin[1]>=-2e-6f,"escaped mesh floor");
    };
    WreckLayout::advance(falling,plan,0,hit.ground,240);
    verify(falling);
    check(falling.sleeping && falling.visible[0].rotation[0]>.999f,"unstable mesh landing");
    state.bodies[0].angular={23,0,11};
    for (unsigned i=0; i<30; ++i) {
        state.step(0,hit.ground);
        verify(state);
    }
    check(state.groundContacts==1,"missed rotating mesh contact");
}

void articulationChecks(const Asset& asset, const WreckLayout& layout, bool broken) {
    Pose pose;
    pose.degrees = {8,-6,7,-9};
    pose.throttle = .8f;
    pose.propeller = .73f;
    pose.steering = -.17f;
    pose.wheelAngle = {.8f,-1.2f,.36f};
    pose.compression = {.03f,.016f,.11f};
    pose.up = {0,.8f,.6f};
    pose.broken = broken;
    std::vector<Vertex> flying, wreck;
    asset.evaluate(pose,flying);
    const auto indices = asset.indices(broken);
    const auto plan = layout.plan(4,broken);
    floorChecks(asset,layout,plan,pose);
    if (!broken) floorChecks(asset,layout,layout.plan(3,false,2),pose);
    for (auto age : {0.,.08,.35}) {
        WreckMesh mesh(layout,asset,plan,plan.at(age),pose);
        mesh.evaluate({},wreck);
        // Reparenting can duplicate vertices, but must preserve the entire
        // ordered triangle stream until an owner actually moves.
        check(mesh.indices.size()>=indices.size(),"lost aircraft surfaces");
        for (size_t i=0; i<indices.size(); ++i)
            check(flying.at(indices[i])==wreck.at(mesh.indices[i]),"articulation changed on release");
        if (age!=.35) continue;
        WreckMesh neutral(layout,asset,plan,plan.at(age));
        std::vector<Vertex> rest;
        neutral.evaluate({},rest);
        unsigned moved = 0;
        for (const auto& surface : mesh.surfaces) {
            if (surface.first<indices.size()) continue;
            // Independent installation slots for the three moving hinge tabs.
            const bool hinged = surface.slot==137 || surface.slot==141 || surface.slot==146;
            bool changed = false;
            for (unsigned i=surface.first; i<surface.first+surface.count; ++i)
                changed |= wreck.at(mesh.indices[i])!=rest.at(neutral.indices.at(i));
            check(changed==hinged,"wrong side of the fracture moved");
            moved += changed;
        }
        check(moved==3,"missing moving hinge tabs");
    }
}

void run(const Asset& asset, const WreckLayout& layout, Sample sample, detail::Input* input,
         std::optional<WreckTransform> launch = {}) {
    const auto plan = layout.plan(sample.level,sample.broken,sample.selected,sample.direct,sample.contact);
    check(plan.at(sample.age)==sample.active(),"incorrect release time");
    WreckMesh mesh(layout,asset,plan,sample.active());
    check(mesh.indices.size()==3*sample.triangles(),"wrong triangle total");
    WreckMesh::Transforms moves;
    if (launch) {
        std::vector<unsigned> order;
        unsigned released = 0;
        for (double age : {0.,sample.age}) {
            const auto next = plan.at(age);
            for (unsigned i=1; i<moves.size(); ++i)
                if ((next&~released)&(1u<<i)) order.push_back(i);
            released = next;
        }
        moves = plan.place(*launch,0,order);
        const float expected = sample.level==1 ? .2731f : .35f;
        check(std::abs(moves[0].origin[1]-expected)<=tolerance,"wrong core lift");
        if (sample.level==4) {
            const auto lower = layout.id(sample.broken ? "rudder" : "wing_left");
            check(std::abs(moves[lower].origin[1]-.7f)<=tolerance,"wrong section lift");
        }
    } else {
        for (unsigned i=1; i<moves.size(); ++i) {
            const auto x = float(i)/128;
            moves[i].origin = {x,-x,2*x};
            if (i%2) moves[i].rotation = {.70710678f,0,.70710678f,0};
        }
    }
    std::vector<Vertex> points;
    const auto boxes = mesh.evaluate(moves,points);
    auto reference = input ? read(*input,sample) : Buckets{};
    unsigned cursor = 0;
    Census observed{};
    for (size_t i=0; i<mesh.surfaces.size(); ++i) {
        const auto s = mesh.surfaces[i];
        const unsigned id = s.owner;
        check(s.first==cursor && s.count && s.count%3==0 && s.slot<152 && id<18,"missing range");
        observed[id] += s.count/3;
        for (unsigned j=0; j<s.count; j+=3) {
            Triangle t{id,s.twoSided ? 2u : 0u,{}};
            for (auto& p : t.p) {
                const auto v = points.at(mesh.indices.at(cursor++));
                p = {v.x,v.y,v.z};
                check(boxes[id].contains(p),"escaped wreck bounds");
            }
            if (input && !consume(reference,t)) {
                std::cerr << "mismatch owner=" << layout.group(id).key << " slot=" << s.slot << " index=" << cursor-3 << '\n';
                throw std::runtime_error("wrong wreck geometry");
            }
        }
    }
    check(cursor==mesh.indices.size() && observed==sample.counts && reference.empty(),"missing wreck member");
    auto held = points;
    check(mesh.evaluate(moves,points)==boxes && points==held,"unstable wreck redraw");
    moves[0].rotation[2]=1;
    reject([&]{ mesh.evaluate(moves,points); });
    check(points==held,"invalid rotation touched frame");
    std::cout << "PASS active=" << sample.active() << " triangles=" << cursor/3 << " reference=" << bool(input) << '\n';
}
// CR-AUD-06..09 with the installed inventory. Isolate release from
// contact impulses by keeping the whole aircraft ten metres clear.
void launchChecks(const WreckLayout& layout) {
    using Vector = WreckLayout::Vector;
    const auto rough = shadows::impact::Surface::Rough;
    constexpr double kg = 2.8786621383897963;
    shadows::impact::Contact contact{};
    contact.massKg = kg;
    constexpr Coord cg{0,-.004791624f,-.005607563f};
    const auto all = layout.plan(4,false);
    const auto order = all.activationOrder(42);
    check(order.size()==17,"incomplete release schedule");
    const WreckTransform roll{{},{.70710678f,0,0,.70710678f}};
    auto release = [&](const WreckLayout::Plan& plan, std::span<const unsigned> active) {
        return layout.launch(plan,roll,-10,active,cg,{4,3,2},{1,-1,2},contact,roll);
    };
    // The displayed model is rolled, but launch velocities come from
    // the identity attitude at detection. Split before checking the arm.
    const auto crossing = layout.launch(all,roll,-10,order,cg,{4,3,2},{1,-1,2},contact,{});
    for (const auto& body : crossing.bodies) {
        const double x = cg[1]-body.center[1], y = body.center[0], z = body.center[2]-cg[2];
        const Vector expected{3+y-2*z,-2-x+z,-4-y+2*x};
        const Vector angular{-1,-2,-1};
        for (unsigned k=0; k<3; ++k)
            check(std::abs(body.velocity[k]-expected[k])<2e-6 && body.angular[k]==angular[k],
                  "displayed pose replaced detected velocity frame");
    }
    const auto initial = release(all,{}).bodies[0];
    check(std::abs(initial.kg-kg)<1e-12,"pending body lost inventory");
    for (unsigned k=0; k<3; ++k)
        check(std::abs(initial.center[k]-cg[k])<1e-7,"installed inventory CG");

    // Independent frame conversion for this 90 degree roll. Check the
    // velocity at every COM as well as the aggregate after each split.
    const Vector incoming{2,3,-4}, spin{2,-1,-1};
    for (size_t n=0; n<=order.size(); ++n) {
        const auto sample = release(all,std::span(order).first(n));
        double total = 0;
        Vector first{}, momentum{};
        for (const auto& b : sample.bodies) {
            if (!b.kg) {
                check(b.collision.empty(),"inactive collision body");
                continue;
            }
            check(b.kg>=.015 && !b.collision.empty() && !b.lift,"invalid body allocation");
            total += b.kg;
            const double x = cg[1]-b.center[1], y = b.center[0], z = b.center[2]-cg[2];
            const Vector correction{y-z,-x-2*z,2*y+x};
            for (unsigned k=0; k<3; ++k) {
                check(std::abs(b.angular[k]-spin[k])<1e-6 &&
                      std::abs(b.velocity[k]-incoming[k]-correction[k])<2e-6,"wrong point velocity");
                first[k] += b.kg*b.center[k];
                momentum[k] += b.kg*b.velocity[k];
            }
        }
        check(std::abs(total-kg)<1e-12,"release created mass");
        for (unsigned k=0; k<3; ++k)
            check(std::abs(first[k]-kg*initial.center[k])<1e-12 &&
                  std::abs(momentum[k]-kg*initial.velocity[k])<1e-12,"release changed moment or momentum");
    }

    const unsigned wing = layout.id("wing_left"), aileron = layout.id("aileron_left");
    const auto carried = release(layout.plan(3,false,1u<<wing),std::array{wing});
    const auto separate = release(all,order);
    auto moving = release(all,all.activationOrder(0));
    WreckLayout::advance(moving,all,-10,rough,42);
    for (unsigned i=0; i<all.bounds.size(); ++i)
        check(moving.bodies[i].collision.low==separate.bodies[i].collision.low &&
              moving.bodies[i].collision.high==separate.bodies[i].collision.high,
              "visible offset changed a released collision box");
    check(!carried.bodies[aileron].kg && std::abs(carried.bodies[wing].kg-
          separate.bodies[wing].kg-separate.bodies[aileron].kg)<1e-12,"incorrect carried mass");
    const auto& core = carried.bodies[0].collision;
    check(core.low[0]>initial.collision.low[0] && core.high[0]==initial.collision.high[0],
          "released wing still collides with core");
    const auto broken = layout.plan(4,true);
    reject([&]{ release(broken,std::array{layout.id("propeller")}); });
    reject([&]{ release(all,std::array{wing,wing}); });
    reject([&]{ layout.launch(all,{},0,{},cg,{0,NAN,0},{},contact,{}); });
    for (auto ground : {rough,shadows::impact::Surface::Runway,shadows::impact::Surface::Mown}) {
        contact.ground = ground;
        const auto sample = layout.launch(all,{},0,{},cg,{0,0,10},{},contact,{});
        check(std::abs(sample.bodies[0].velocity[1]-(ground==rough ? .8 : .6))<1e-9,
              "surface restitution mismatch");
    }
    const auto fast = layout.launch(all,{},0,{},cg,{0,0,200},{0,0,50},contact,{});
    check(fast.bodies[0].velocity[1]==5 && fast.bodies[0].angular[1]==-30,"launch caps");

    // Simulate spin gained from a contact before the next separation.
    auto delayed = layout.plan(3,false,1u<<wing);
    delayed.due[wing] = 1./120;
    auto split = layout.launch(delayed,{},-10,{},cg,{},{},contact,{});
    split.bodies[0].angular = {0,0,40};
    WreckLayout::advance(split,delayed,-10,rough,1);
    const auto& parent = split.bodies[0];
    const auto& child = split.bodies[wing];
    const auto row = parent.pose.basis()[0];
    double dx = 0;
    for (unsigned k=0; k<3; ++k) dx += row[k]*(child.center[k]-parent.center[k]);
    check(parent.angular[2]>39 && std::abs(child.angular[2]-30)<1e-9 &&
          std::abs(dx)>.001 && std::abs(child.velocity[1]-parent.velocity[1]-parent.angular[2]*dx)<1e-9,
          "delayed spin limit changed point velocity");

    // Match the horizontal slide in test_crash_breakup.gd. Each prefix
    // must launch the same parts at the same velocities as the full order.
    contact.level = 4;
    contact.normalJ = 100;
    auto slide = [&](const WreckLayout::Plan& plan, std::span<const unsigned> active) {
        return layout.launch(plan,{},-10,active,cg,{0,14,9},{},contact,{});
    };
    const auto full = slide(all,order);
    double along = 0, across = 0, allocated = 0;
    for (size_t n=0; n<=order.size(); ++n) {
        const auto prefix = slide(all,std::span(order).first(n));
        if (n) {
            const unsigned i = order[n-1];
            const auto& b = prefix.bodies[i];
            check(b.velocity==full.bodies[i].velocity && b.allocatedJ>0,"unstable scatter");
            allocated += b.allocatedJ;
            along += b.velocity[0]-14;
            across += std::abs(b.velocity[2]);
        }
        check(prefix.usedJ<=allocated+1e-9 && !prefix.bodies[0].allocatedJ,"scatter overspend");
    }
    check(std::abs(allocated-12)<1e-9 && full.usedJ>0 && along>across,"scatter direction or budget");
    contact.level = 2;
    check(!slide(layout.plan(2,false,1u<<wing),std::array{wing}).usedJ,"C2 scatter");
    contact.level = 3;
    const auto one = slide(layout.plan(3,false,1u<<wing),std::array{wing});
    check(one.bodies[wing].allocatedJ==12 && !one.bodies[aileron].allocatedJ,"carried scatter");
    contact.level = 4;
    contact.normalJ = 1e6;
    contact.massKg = 2*kg;
    const auto capped = slide(broken,broken.activationOrder(42));
    double total = 0;
    allocated = 0;
    for (const auto& body : capped.bodies) {
        total += body.kg;
        allocated += body.allocatedJ;
        if (body.kg) check(std::hypot(body.velocity[0]-14,body.velocity[1]+9,body.velocity[2])<=14+1e-9,
                           "scatter speed limit");
    }
    check(std::abs(total-contact.massKg)<1e-12 && std::abs(allocated-600)<1e-9 &&
          capped.usedJ>0 && capped.usedJ<allocated && !capped.bodies[layout.id("propeller")].allocatedJ,
          "scaled mass, energy cap or absent blades");
    contact.massKg = .1;
    reject([&]{ slide(all,{}); }); // Unable to fund all pending section floors.
}

void motionChecks() {
    using State = WreckLayout::Launch;
    constexpr auto rough = shadows::impact::Surface::Rough;
    auto box = [](State& state, unsigned i, Coord at, double kg) {
        auto& b = state.bodies[i];
        b.kg = kg;
        b.collision = {{-.1f,-.1f,-.1f},{.1f,.1f,.1f}};
        b.pose.origin = at;
        state.visible[i] = b.pose;
    };
    State free;
    box(free,0,{},1);
    auto& b = free.bodies[0];
    b.velocity = {1,0,0};
    b.angular = {0,0,3};
    b.center = {.04,0,0};
    free.visible[0].origin = {.1f,0,0};
    free.step(-10,rough);
    const auto basis = b.pose.basis();
    check(std::abs(b.pose.origin[0]+.04*basis[0][0]-(.04+(1-1.6/240)/240))<1e-7 &&
          std::abs(b.pose.origin[1]+.04*basis[1][0]+9.8/240/240)<1e-7 &&
          std::abs(basis[1][0]-std::sin(3*(1-2.1/240)/240))<1e-7,
          "wrong free motion about centre of mass");
    for (unsigned k=0; k<3; ++k)
        check(std::abs(free.visible[0].origin[k]-b.pose.origin[k]-.1*basis[k][0])<1e-7,
              "lost carried offset during rotation");

    State pair;
    box(pair,0,{},1);
    box(pair,1,{.15f,0,0},2);
    pair.step(-10,rough);
    check(pair.contacts[0][0]==0 && pair.contacts[1][0]==2 && pair.contacts[1][1]==1,
          "missing reciprocal contact");
    check(pair.pairContacts==3 && !pair.groundContacts && pair.bodies[0].pose.origin[0]<0 &&
          pair.bodies[1].pose.origin[0]>.15 && !pair.bodies[0].velocity[0] && !pair.bodies[1].velocity[0],
          "stationary overlap created energy");
    pair.bodies[0].velocity[0] = 3;
    pair.bodies[1].velocity[0] = -1;
    pair.step(-10,rough);
    const auto x = pair.bodies[0].velocity[0], other = pair.bodies[1].velocity[0];
    check(std::abs(x-other)<1e-9 && std::abs(x+2*other-(1-1.6/240))<1e-9,
          "head-on contact lost momentum");
    pair.sleeping = true;
    pair.step(-10,rough);
    check(pair.contacts[0][0]==2 && !pair.contacts[1][0],"stale sleeping contact");
    WreckLayout::advance(pair,{},-10,rough,3);
    check(!pair.contacts[0][0] && !pair.contacts[1][0] && pair.pairContacts==3,
          "skipped interval retained a contact or lost its history");

    // Equal and opposite spin unloads two corners. A centred, inelastic
    // face impact can arrest both bodies without a rebound or net torque.
    for (unsigned left : {0u,1u}) {
        State spinning;
        box(spinning,left,{},1);
        box(spinning,1-left,{.18f,0,0},1);
        for (unsigned i : {0u,1u}) {
            const double sign = i==left ? 1 : -1;
            spinning.bodies[i].velocity[0] = sign;
            spinning.bodies[i].angular[2] = 2*sign;
        }
        spinning.step(-10,rough);
        for (unsigned i : {0u,1u}) {
            const auto& body = spinning.bodies[i];
            check(std::abs(body.velocity[0])<1e-6 && std::abs(body.angular[2])<1e-5,
                  "face impact retained a spurious impulse");
        }
    }

    // Two crossed, slightly tilted beams overlap on their broad faces.
    // Reversing enumeration must not turn the near tie into a single
    // corner correction or create kinetic energy.
    for (unsigned first : {0u,1u}) {
        State beams;
        box(beams,first,{},1);
        box(beams,1-first,{.15f,0,0},1);
        auto& a = beams.bodies[first];
        auto& b = beams.bodies[1-first];
        a.collision = {{-.1f,-.6f,-.05f},{.1f,.6f,.05f}};
        b.collision = {{-.1f,-.05f,-.6f},{.1f,.05f,.6f}};
        b.pose.rotation = {std::sqrt(1.f-2e-6f),0,.001f,.001f};
        beams.visible[1-first] = b.pose;
        beams.step(-10,rough);
        check(beams.pairContacts==3 && b.pose.origin[0]-a.pose.origin[0]>.18f &&
              a.pose.rotation[0]>.99998f && b.pose.rotation[0]>.99998f &&
              a.angular==WreckLayout::Vector{} && b.angular==WreckLayout::Vector{},
              "nearly parallel supports tipped during overlap correction");
    }

    // Both neighbours change the middle beam's slip, on contacts whose
    // tangent directions have different effective masses. Account for
    // rotational energy in the final body frame and remove common gravity.
    State sliding;
    constexpr WreckLayout::Vector half{.1,.025,.6};
    const WreckLayout::Vector velocities[] = {{3,1,.5},{-1,-.5,1},{-2,-.5,-1.5}};
    double before = 0, linear = 0, angular = 0;
    WreckLayout::Vector momentum{};
    for (unsigned i=0; i<3; ++i) {
        box(sliding,i,{.18f*i,0,0},1);
        auto& body = sliding.bodies[i];
        body.collision = {{-.1f,-.025f,-.6f},{.1f,.025f,.6f}};
        body.velocity = velocities[i];
        for (double value : body.velocity) before += value*value;
    }
    sliding.step(-10,rough);
    for (unsigned i=0; i<3; ++i) {
        const auto& body = sliding.bodies[i];
        const auto axes = body.pose.basis();
        for (unsigned k=0; k<3; ++k) {
            const double v = body.velocity[k]+(k==1 ? 9.8/240 : 0);
            momentum[k] += v;
            linear += v*v;
            double rate = 0;
            for (unsigned j=0; j<3; ++j) rate += axes[j][k]*body.angular[j];
            const double u = half[(k+1)%3], w = half[(k+2)%3];
            angular += (u*u+w*w)*rate*rate/3;
        }
    }
    check(sliding.contacts[1][1]==5 && angular>0 &&
          linear+angular<=before*(1-1.6/240)*(1-1.6/240)+1e-6 &&
          std::hypot(momentum[0],momentum[1],momentum[2])<1e-9,
          "sliding beam contacts added energy or lost momentum");

    // A separating pair has no kinetic impulse. An off-centre correction
    // turns the long box, changing inertia along its existing spin axis.
    State turning;
    box(turning,0,{},1);
    box(turning,1,{.14f,.14f,0},1);
    auto& rod = turning.bodies[0];
    rod.collision = {{-.1f,-.3f,-.05f},{.1f,.3f,.05f}};
    rod.angular = {2,2,0};
    rod.velocity = {-2,0,0};
    turning.bodies[1].velocity = {2,0,0};
    turning.step(-10,rough);
    const auto axes = rod.pose.basis();
    double spinEnergy = 0;
    constexpr double inertia[] = {(.09+.0025)/3,(.01+.0025)/3,(.01+.09)/3};
    for (unsigned k=0; k<3; ++k) {
        const double rate = rod.angular[0]*axes[0][k]+rod.angular[1]*axes[1][k];
        spinEnergy += inertia[k]*rate*rate;
    }
    const double damped = 2*(1-2.1/240);
    check(turning.pairContacts==3 && std::abs(axes[1][0])>.001 &&
          std::abs(rod.angular[0]-rod.angular[1])<1e-9 && !rod.angular[2] &&
          std::abs(spinEnergy-(inertia[0]+inertia[1])*damped*damped)<1e-6,
          "overlap correction changed spin energy");

    // An offset overlap rotates both boxes, without physical spin.
    State offset;
    box(offset,0,{},1);
    box(offset,1,{.16f,.12f,0},1);
    offset.step(-10,rough);
    for (unsigned i : {0u,1u}) {
        const auto& body = offset.bodies[i];
        check(body.pose.basis()[1][0]>.001 && body.angular==WreckLayout::Vector{} &&
              !body.velocity[0] && !body.velocity[2] && body.pose.rotation==offset.visible[i].rotation,
              "off-centre correction changed physical motion");
    }

    // The middle box can hit its neighbour through correction alone.
    State chain;
    box(chain,0,{},1);
    box(chain,1,{.1f,0,0},1);
    box(chain,2,{.301f,0,0},1);
    chain.step(-10,rough);
    const auto& end = chain.bodies[2];
    check(chain.pairContacts==7 && end.pose.origin[0]>.3011 &&
          end.pose.origin[0]-chain.bodies[1].pose.origin[0]>=.2-1e-6 &&
          std::abs(end.velocity[0])<1e-9,"correction missed a third box");

    State stack;
    box(stack,0,{0,.1f,0},1);
    box(stack,1,{0,.22f,0},1);
    stack.step(0,rough);
    check(stack.contacts[1][0]==(State::plane|2u) && stack.contacts[1][1]==1,
          "stack lost its floor or pair contact");
    check(stack.bodies[0].pose.origin[1]>=.1-1e-6 && stack.bodies[1].pose.origin[1]>.25 &&
          std::abs(stack.bodies[1].velocity[1])<.05,"stack pushed its support below ground");

    // A formerly carried part can touch down before its collision box.
    State child;
    box(child,0,{0,.4f,0},1);
    child.visible[0].origin = {0,.15f,0};
    child.bodies[0].velocity = {0,-20,0};
    child.step(0,rough);
    const auto childBasis = child.visible[0].basis();
    const auto& vertical = childBasis[1];
    const double extent = .1*(std::abs(vertical[0])+std::abs(vertical[1])+std::abs(vertical[2]));
    check(child.groundContacts==1 && child.visible[0].origin[1]>=extent-1e-6 &&
          child.bodies[0].velocity[1]>-1,"missed earlier visual support");
    for (unsigned k=0; k<3; ++k)
        check(std::abs(child.bodies[0].pose.origin[k]-child.visible[0].origin[k]-.25*childBasis[k][1])<1e-6,
              "lost visual offset at touchdown");

    State floor;
    box(floor,0,{0,.2f,0},1);
    floor.bodies[0].velocity = {3,-60,0};
    floor.step(0,rough);
    const auto& stopped = floor.bodies[0];
    const auto up = stopped.pose.basis()[1];
    check(floor.groundContacts==1 && !floor.pairContacts &&
          stopped.pose.origin[1]>=.1*(std::abs(up[0])+std::abs(up[1])+std::abs(up[2]))-1e-6 &&
          stopped.velocity[1]>-1,"ground penetration");
}
} // namespace

int main(int argc, char** argv) try {
    if (argc<3 || argc>4) return 2;
    Asset asset(argv[1]);
    WreckLayout layout(argv[2]);
    floorMotion(asset,layout);
    articulationChecks(asset,layout,false);
    articulationChecks(asset,layout,true);
    launchChecks(layout);
    motionChecks();
    reject([&]{ WreckLayout invalid(argv[1]); });
    reject([&]{ layout.id("wheel#3"); });
    reject([&]{ layout.plan(1,false,2); });
    reject([&]{ WreckMesh mesh(layout,asset,layout.plan(3,false,2),4); });
    reject([&]{ WreckMesh mesh(layout,asset,layout.plan(4,true),prop); });
    const auto wing = layout.plan(3,false,2);
    reject([&]{ wing.at(NAN); });
    reject([&]{ wing.place({},0,std::array{2u}); });
    reject([&]{ wing.place({},0,std::array{1u,1u}); });
    reject([&]{ wing.place({},NAN,{}); });
    check(wing.place({},-1,{})[0].origin[1]==0,"lifted clear aircraft");
    check(std::abs(wing.place({},.05f,{})[0].origin[1]-.3231f)<=tolerance,"wrong ground datum");
    const WreckTransform rolled{{},{.70710678f,0,0,.70710678f}};
    const auto left = layout.id("wing_left"), aileron = layout.id("aileron_left");
    const auto destroyed = layout.plan(4,false);
    auto delayed = destroyed;
    delayed.scheduled = (1u<<left)|(1u<<aileron);
    delayed.due[left] = .03;
    delayed.due[aileron] = .02;
    check(delayed.activationOrder(3)==std::vector{aileron} &&
          delayed.activationOrder(4)==std::vector{aileron,left},"skipped child release");
    delayed.due[left] = .024;
    check(delayed.activationOrder(3)==std::vector{left,aileron},"same frame release order");
    const auto parentFirst = destroyed.place(rolled,0,std::array{left,aileron});
    const auto childFirst = destroyed.place(rolled,0,std::array{aileron,left});
    check(std::abs(parentFirst[aileron].origin[1]-1.05f)<=tolerance &&
          std::abs(childFirst[aileron].origin[1]-.70f)<=tolerance,"lost release order");
    const auto contact = layout.plan(4,false,0,2,Coord{0,0,0});
    check(contact.at(0)==2 && contact.at(.019)==2 && contact.at(.35)==WreckLayout::all,"contact ordering");
    check(wing.carrier[aileron]==left,"lost aileron");
    shadows::Bytes data;
    if (argc==4) {
        std::ifstream file(argv[3],std::ios::binary|std::ios::ate);
        check(file.tellg()>156 && file.tellg()<100000000,"wrong comparison length");
        data.resize(size_t(file.tellg()));
        check(file.seekg(0).read(reinterpret_cast<char*>(data.data()),data.size()) &&
              std::equal(data.begin(),data.begin()+8,"ORCWRFX2"),"wrong comparison");
        // Includes the engine commit and model, wreck, splitter and observer hashes.
        check(shadows::sha256(data)=="779a74b9b0b7f8cd7ff63094ebcfebaee59521df0b5cffbcbd4f85616bec95e9",
              "unreviewed Stik comparison");
    }
    detail::Input input{shadows::View(data).subspan(data.empty() ? 0 : 8+20+4*32)};
    auto* comparison = argc==4 ? &input : nullptr;
    for (auto sample : samples) run(asset,layout,sample,comparison);
    // Repeat the same rosters with the stock flat-ground launch placement.
    run(asset,layout,samples[0],comparison,WreckTransform{});
    run(asset,layout,samples[6],comparison,WreckTransform{{},{.96592583f,.25881905f,0,0}});
    run(asset,layout,samples[10],comparison,rolled);
    run(asset,layout,samples[11],comparison,WreckTransform{{},{.70710678f,.70710678f,0,0}});
    check(input.bytes.empty(),"unexpected extra comparison");
    return 0;
} catch (const std::exception& e) {
    std::cerr << "FAIL " << e.what() << '\n';
    return 1;
}
