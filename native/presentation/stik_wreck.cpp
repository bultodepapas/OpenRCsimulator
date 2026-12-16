#include "stik_wreck.hpp"
#include "stik_input.hpp"
#include <fstream>

namespace shadows::stik {
using detail::check;

WreckLayout::WreckLayout(const std::filesystem::path& path) {
    std::ifstream file(path,std::ios::binary|std::ios::ate);
    constexpr size_t size = 48389;
    check(file.tellg()==std::streampos(size),"invalid Stik wreck size");
    Bytes bytes(size);
    check(file.seekg(0).read(reinterpret_cast<char*>(bytes.data()),size) && file.peek()==EOF &&
          sha256(bytes)==digest,"unreviewed Stik wreck");
    check(std::equal(bytes.begin(),bytes.begin()+8,"ORCWRCK3"),"invalid wreck layout");
    constexpr char hex[] = "0123456789abcdef";
    for (unsigned i=0; i<32; ++i) {
        const auto v = bytes[8+i];
        check(hex[v>>4]==Asset::digest[2*i] && hex[v&15]==Asset::digest[2*i+1],"wreck asset mismatch");
    }
    // Wreck, splitter, aircraft, visual datum, director and frame conversion.
    detail::Input in{View(bytes).subspan(40+6*32)};
    struct Item { double kg; Coord center, size; };
    std::array<Item,20> inventory;
    check(in.word()==inventory.size(),"invalid Stik inventory");
    for (auto& item : inventory) {
        item.kg = in.real();
        check(item.kg>=0,"invalid item mass");
        for (auto& x : item.center) x = in.scalar();
        for (auto& x : item.size) {
            x = in.scalar();
            check(x>=0,"negative inventory dimension");
        }
    }
    std::array<std::vector<Box>,count> regions;
    check(in.word()==count,"invalid Stik group count");
    for (unsigned index=0; index<count; ++index) {
        auto& group = groups[index];
        const auto n = in.word();
        check(n && n<=32 && n<=in.bytes.size(),"invalid wreck key");
        group.key.assign(in.bytes.begin(),in.bytes.begin()+n);
        in.bytes = in.bytes.subspan(n);
        group.delay = in.real();
        group.weight = in.real();
        check(group.weight>0 && group.weight<=1,"invalid wreck weight");
        check(group.delay>=0 && group.delay<=.35,"invalid wreck delay");
        for (auto& x : group.bounds.low) x = in.scalar();
        for (auto& x : group.bounds.high) x = in.scalar();
        for (unsigned i=0; i<3; ++i)
            check(group.bounds.low[i]<=group.bounds.high[i],"inverted wreck bounds");
        const auto members = in.word();
        check(members<=137 && bool(members)==bool(index),"invalid wreck regions");
        for (unsigned j=0; j<members; ++j) {
            auto& box = regions[index].emplace_back();
            for (float& v : box.low) v = in.scalar();
            for (unsigned k=0; k<3; ++k) {
                const float size = in.scalar();
                check(size>=0,"negative member dimension");
                const double pad = std::max(.01,(.06-size)*.5);
                box.low[k] -= pad;
                box.high[k] = box.low[k]+float(size+2*pad);
            }
        }
    }
    // Each item can touch several members and several groups. Cap a
    // group's share first, then normalize overlaps across groups once.
    for (const auto& item : inventory) {
        std::array<double,count> share{};
        double assigned = 0;
        for (unsigned i=1; i<count; ++i) {
            for (const auto& box : regions[i]) {
                double f = 1;
                for (unsigned k=0; k<3; ++k) {
                    const double c = item.center[k], d = item.size[k];
                    const double lo = box.low[k], hi = box.high[k];
                    f *= d<=1e-6 ? double(lo<=c && c<=hi) :
                         std::clamp((std::min(c+d*.5,hi)-std::max(c-d*.5,lo))/d,0.,1.);
                }
                share[i] += f;
            }
            share[i] = std::min(share[i],1.);
            assigned += share[i];
        }
        share[0] = std::max(0.,1-assigned);
        for (unsigned i=0; i<count; ++i) {
            const double mass = item.kg*share[i]/std::max(assigned,1.);
            groups[i].kg += mass;
            for (unsigned k=0; k<3; ++k) groups[i].moment[k] += item.center[k]*mass;
        }
    }
    for (unsigned i=0; i<count; ++i) check(id(groups[i].key)==i,"duplicate wreck key");
    check(groups[0].key=="core" && in.word()==surfaces.size(),"wrong wreck installation");
    unsigned assigned = 0;
    auto chain = [&] {
        const auto path = in.word();
        unsigned seen = 0;
        for (auto item=path; item; item>>=5) {
            const auto group = item&31u;
            check(group && group<count && !(seen&(1u<<group)),"invalid wreck member");
            const auto ancestor = (item>>5)&31u;
            check(!(assigned&(1u<<group)) || parent[group]==ancestor,"inconsistent wreck parent");
            parent[group] = ancestor;
            assigned |= 1u<<group;
            seen |= 1u<<group;
        }
        return path;
    };
    for (auto& ranges : surfaces) {
        const auto n = in.word();
        check(n && n<=16,"invalid Stik section runs");
        for (unsigned i=0; i<n; ++i) {
            const auto path = chain(), triangles = in.word();
            check(triangles && triangles<=176474,"invalid Stik section");
            ranges.push_back({path,3*triangles});
        }
    }
    const auto extras = in.word();
    check(extras==15,"missing Stik fracture faces");
    for (unsigned i=0; i<extras; ++i) {
        const auto path = chain(), trigger = in.word(), cull = in.word(), n = in.word();
        check(trigger && !(trigger&~all) && (cull==0 || cull==2) && n && !(n%3) &&
              n<=in.bytes.size()/12,"invalid Stik reveal");
        auto& surface = reveals.emplace_back(Reveal{path,trigger,cull==2,{}});
        for (unsigned j=0; j<n; ++j)
            surface.vertices.push_back({in.scalar(),in.scalar(),in.scalar(),0});
    }
    check(in.bytes.empty(),"trailing Stik wreck data");
}

unsigned WreckLayout::id(std::string_view key) const {
    for (unsigned i=0; i<count; ++i) if (key==groups[i].key) return i;
    throw std::runtime_error("unknown wreck group");
}

unsigned WreckLayout::Plan::at(double age) const {
    check(std::isfinite(age) && age>=0,"invalid wreck age");
    unsigned mask = 0;
    for (unsigned i=1; i<count; ++i)
        if (age>=due[i]) mask |= scheduled&(1u<<i);
    return mask;
}

// Reconstruct each visual update even when the renderer missed it.
// Groups due in one update leave in installation order, as in Wreck._process.
std::vector<unsigned> WreckLayout::Plan::activationOrder(unsigned visualFrame) const {
    check(visualFrame<=impact::lastReleaseFrame,"invalid release frame");
    std::vector<unsigned> order;
    unsigned active = 0;
    for (unsigned frame=0; frame<=visualFrame; ++frame) {
        const auto next = at(double(frame)/impact::visualHz);
        for (unsigned i=1; i<count; ++i)
            if ((next&~active)&(1u<<i)) order.push_back(i);
        active = next;
        if (active==scheduled) break;
    }
    return order;
}

// Stock crash_hull_components in installation order. The selected
// point names the struck component even when another crossed first.
WreckLayout::Plan WreckLayout::resolve(const impact::Contact& hit, bool broken, Coord local) const {
    auto bit = [&](std::string_view key) { return 1u<<id(key); };
    unsigned selected = 0, direct = 0;
    const auto p = hit.point;
    if (p<12) direct = bit(p%2 ? "wing_right" : "wing_left");
    else if (p<14) direct = bit("horizontal_tail");
    else if (p<16) direct = bit("vertical_tail");
    else if (p<19) direct = bit("horizontal_tail") | bit("vertical_tail");
    else if (p>=21 && p<25) direct = bit("engine");
    else if (p==25) direct = bit("propeller");
    else if (hit.gear()) direct = bit("gear") | bit("gear#1") | bit("gear#2");
    if (hit.level==2) {
        if (hit.gear() || (p>=12 && p<16)) selected = direct;
        else if (p==19 || p==20 || p==25) selected = bit("propeller");
    } else if (hit.level==3) {
        if (p<12) selected = direct;
        else if (p<19) selected = bit("horizontal_tail") | bit("vertical_tail") | bit("tail_boom");
        else selected = bit("propeller") | (hit.gear() ? direct : bit("engine"));
    }
    return plan(hit.level,broken,selected,direct,local);
}

WreckLayout::Plan WreckLayout::plan(unsigned level, bool broken, unsigned selected, unsigned direct,
                                    std::optional<Coord> contact) const {
    check(level<=4 && !(selected&~all) && !(direct&~all) &&
          (!selected || level==2 || level==3),"invalid wreck selection");
    if (contact) for (float x : *contact) check(std::isfinite(x),"invalid impact point");
    if (level==4) selected = all;
    if (level==3 && !selected) {
        for (auto key : {"wing_left","wing_right","horizontal_tail","vertical_tail"})
            selected |= 1u<<id(key);
    }
    if (broken) selected &= ~(1u<<id("propeller"));
    Plan result;
    result.broken = broken;
    result.parent = parent;
    for (unsigned i=0; i<count; ++i) result.bounds[i] = groups[i].bounds;
    // In Wreck._carry_attached precedence and the initial carrier box
    // matter. A just-absorbed neighbour must not extend its 30 mm reach.
    auto kind = [&](unsigned i) {
        auto key = std::string_view(groups[i].key);
        return key.substr(0,key.find('#'));
    };
    auto distance = [&](const Box& box) {
        double sum = 0;
        for (unsigned k=0; k<3; ++k) {
            const double d = (box.low[k]+box.high[k])*.5-(*contact)[k];
            sum += d*d;
        }
        return std::sqrt(sum);
    };
    // A C2 hit only releases the nearest section of each selected
    // kind. Ties retain the first prepared section, before carriage.
    if (level==2 && contact) {
        for (unsigned i=1; i<count; ++i) {
            if (!(selected&(1u<<i))) continue;
            unsigned nearest = i;
            for (unsigned j=i+1; j<count; ++j) {
                if (!(selected&(1u<<j)) || kind(j)!=kind(i)) continue;
                if (distance(groups[j].bounds)<distance(groups[nearest].bounds)) nearest = j;
                selected &= ~(1u<<j);
            }
            selected = (selected&~(1u<<i)) | (1u<<nearest);
        }
    }
    result.scheduled = selected;
    auto carry = [&](std::string_view parent,std::initializer_list<std::string_view> children) {
        for (unsigned i=1; i<count; ++i) {
            if (kind(i)!=parent || !(result.scheduled&(1u<<i))) continue;
            const Box reach = result.bounds[i];
            for (unsigned j=1; j<count; ++j) {
                if (result.carrier[j] || std::find(children.begin(),children.end(),kind(j))==children.end()) continue;
                const Box part = result.bounds[j];
                bool touches = true;
                for (unsigned k=0; k<3; ++k)
                    touches &= reach.low[k]-.03f<part.high[k] && reach.high[k]+.03f>part.low[k];
                if (!touches) continue;
                result.carrier[j] = i;
                result.scheduled &= ~(1u<<j);
                result.bounds[i].include(part.low);
                result.bounds[i].include(part.high);
            }
        }
    };
    if (level<4) {
        carry("tail_boom",{"horizontal_tail","vertical_tail","elevator","rudder"});
        carry("horizontal_tail",{"elevator"});
        carry("vertical_tail",{"rudder"});
        carry("wing_left",{"aileron_left"});
        carry("wing_right",{"aileron_right"});
        carry("gear",{"wheel"});
    }
    for (unsigned i=1; i<count; ++i) {
        if (!(result.scheduled&(1u<<i)) || direct&(1u<<i)) continue;
        if (contact) result.due[i] = std::clamp(distance(result.bounds[i])/15,.02,.35);
        else if (level==3) result.due[i] = kind(i).starts_with("wing_") ? .14 : .32;
        else result.due[i] = groups[i].delay;
    }
    return result;
}

unsigned WreckLayout::Plan::owner(unsigned chain, unsigned released) const {
    for (; chain; chain>>=5) {
        const auto group = chain&31u;
        const auto carried = carrier.at(group);
        check(!carried || (carried<count && (scheduled&(1u<<carried)) &&
              !(scheduled&(1u<<group))),"invalid wreck carrier");
        const auto effective = carried ? carried : group;
        if (!effective || (released&(1u<<effective))) return effective;
    }
    return 0;
}

WreckMesh::WreckMesh(const WreckLayout& layout, const Asset& asset,
                     const WreckLayout::Plan& plan, unsigned released, Pose pose, bool freezeFloor)
    : active(released|1u) {
    pose.broken = plan.broken;
    check(!(plan.scheduled&~WreckLayout::all) && !(released&~plan.scheduled) &&
          !(pose.broken && (plan.scheduled&(1u<<layout.id("propeller")))),"invalid wreck activation");
    auto append = [&](unsigned id, Vertex v) {
        local[id].include({v.x,v.y,v.z});
        body.push_back(id);
        rest.push_back(v);
    };
    std::vector<Vertex> posed;
    asset.evaluate(pose,posed);
    const auto source = asset.indices(pose.broken);
    // Do not weld opposite sides of the same cut. Two triangles can
    // reference the same source vertex and subsequently move apart.
    std::vector<unsigned> remap(posed.size(),UINT32_MAX);
    indices.reserve(source.size()+4096);
    rest.reserve(posed.size()+4096);
    body.reserve(rest.capacity());
    std::unique_ptr<WreckFloor> support;
    if (freezeFloor) support.reset(new WreckFloor(plan,pose,rest.capacity()));
    for (const auto& surface : asset.surfaces(pose.broken)) {
        auto remaining = source.subspan(surface.first,surface.count);
        for (auto range : layout.surfaces.at(surface.slot)) {
            check(range.elements<=remaining.size(),"overlapping wreck sections");
            const auto id = plan.owner(range.chain,released);
            surfaces.push_back({unsigned(indices.size()),range.elements,surface.twoSided,surface.slot,std::uint8_t(id)});
            const auto first = rest.size();
            for (auto v : remaining.first(range.elements)) {
                auto& dest = remap.at(v);
                if (dest==UINT32_MAX || dest<first) {
                    dest = unsigned(rest.size());
                    append(id,posed[v]);
                }
                indices.push_back(dest);
            }
            if (support) support->add(range.chain,0,std::span(rest).subspan(first));
            remaining = remaining.subspan(range.elements);
        }
        check(remaining.empty(),"incomplete wreck sections");
    }
    for (unsigned i=0; i<layout.reveals.size(); ++i) {
        const auto& face = layout.reveals[i];
        const bool visible = released&face.trigger;
        if (!visible && !(support && (plan.scheduled&face.trigger))) continue;
        const auto id = plan.owner(face.chain,released);
        if (visible) surfaces.push_back({unsigned(indices.size()),unsigned(face.vertices.size()),face.twoSided,
                                        std::uint16_t(layout.surfaces.size()+i),std::uint8_t(id)});
        // The trigger reveals both sides. Only the side attached to the
        // moving surface rotates, even if another body still carries it.
        constexpr std::array hinges{"aileron_right","aileron_left","elevator","rudder"};
        const auto& key = layout.group(face.chain&31u).key;
        const auto hinge = std::find(hinges.begin(),hinges.end(),key);
        const auto first = rest.size();
        for (auto v : face.vertices) {
            if (hinge!=hinges.end()) v = asset.hingeTab(v,unsigned(hinge-hinges.begin()),pose);
            if (visible) {
                indices.push_back(unsigned(rest.size()));
                append(id,v);
            } else {
                rest.push_back(v); // Temporary span for a later release only.
            }
        }
        if (support) support->add(face.chain,face.trigger,std::span(rest).subspan(first));
        if (!visible) rest.resize(first);
    }
    floor = std::move(support);
}

std::array<Coord,3> WreckTransform::basis() const {
    const auto [w,x,y,z] = rotation;
    check(std::abs(w*w+x*x+y*y+z*z-1)<1e-5f,"invalid wreck rotation");
    for (float t : origin) check(std::abs(t)<1e6f,"invalid wreck origin");
    return {{{1-2*(y*y+z*z),2*(x*y-w*z),2*(x*z+w*y)},
             {2*(x*y+w*z),1-2*(x*x+z*z),2*(y*z-w*x)},
             {2*(x*z-w*y),2*(y*z+w*x),1-2*(x*x+y*y)}}};
}

WreckMesh::Bounds WreckMesh::evaluate(const Transforms& transforms, std::vector<Vertex>& output) const {
    Bounds result;
    std::array<std::array<Coord,3>,WreckLayout::count> matrix;
    auto move = [&](unsigned id,Coord p) {
        Coord q;
        for (unsigned i=0; i<3; ++i) {
            const auto& row = matrix[id][i];
            q[i] = row[0]*p[0]+row[1]*p[1]+row[2]*p[2]+transforms[id].origin[i];
        }
        return q;
    };
    for (unsigned i=0; i<transforms.size(); ++i) {
        if (!(active&(1u<<i))) continue;
        matrix[i] = transforms[i].basis();
        result[i] = local[i].transformed([&](Coord p) { return move(i,p); });
    }
    output.resize(rest.size());
    for (size_t i=0; i<rest.size(); ++i) {
        const auto v = rest[i];
        const auto q = move(body[i],{v.x,v.y,v.z});
        output[i] = {q[0],q[1],q[2],v.role};
    }
    return result;
}
} // namespace shadows::stik
