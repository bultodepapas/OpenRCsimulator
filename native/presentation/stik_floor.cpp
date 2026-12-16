#include "stik_wreck.hpp"
#include "stik_input.hpp"

namespace shadows::stik {
using detail::check;

WreckFloor::WreckFloor(const WreckLayout& layout, const Asset& asset, const WreckLayout::Plan& schedule,
                       Pose source) : plan(schedule), pose(source) {
    // Visit every possible fracture once. Use exactly the same compaction
    // and posed fracture tabs as the draw, including parts still attached.
    WreckMesh all(layout,asset,plan,plan.scheduled,pose,this);
    check(points.size()==all.rest.size(),"missing wreck floor vertices");
}

void WreckFloor::add(unsigned chain, unsigned trigger, std::span<const Vertex> source) {
    const unsigned first = points.size();
    for (const auto& v : source) points.push_back({v.x,v.y,v.z});
    parts.push_back({chain,trigger,build(first,unsigned(points.size()))});
}

unsigned WreckFloor::build(unsigned first, unsigned end) {
    check(first<end,"empty wreck floor part");
    Node node{{},first,end};
    for (unsigned i=first; i<end; ++i) node.box.include(points[i]);
    if (end-first>24) {
        auto extent = [&](unsigned k) { return node.box.high[k]-node.box.low[k]; };
        unsigned axis = 0;
        for (unsigned k=1; k<3; ++k) if (extent(k)>extent(axis)) axis = k;
        const auto mid = first+(end-first)/2;
        std::nth_element(points.begin()+first,points.begin()+mid,points.begin()+end,
                         [axis](Coord a, Coord b) { return a[axis]<b[axis]; });
        node.left = build(first,mid);
        node.right = build(mid,end);
    }
    nodes.push_back(node);
    return unsigned(nodes.size()-1);
}

WreckFloor::Support WreckFloor::lowest(unsigned released, unsigned group, Coord up) const {
    check(!(released&~plan.scheduled) && group<WreckLayout::count && ((released|1u)&(1u<<group)),
          "inactive wreck floor owner");
    Support best{};
    float height = Box::inf;
    const unsigned corner = (up[0]<0) | ((up[1]<0)<<1) | ((up[2]<0)<<2);
    auto y = [&](Coord p) { return up[0]*p[0]+up[1]*p[1]+up[2]*p[2]; };
    auto lower = [&](unsigned i) { return y(nodes[i].box.corner(corner)); };
    auto search = [&](auto&& self, unsigned i, float bound) -> void {
        if (bound>height) return;
        const auto& node = nodes[i];
        if (node.right) {
            auto a=node.left, b=node.right;
            auto ha=lower(a), hb=lower(b);
            if (hb<ha) { std::swap(a,b); std::swap(ha,hb); }
            self(self,a,ha);
            self(self,b,hb);
            return;
        }
        for (unsigned j=node.first; j<node.end; ++j) {
            const auto h = y(points[j]);
            // Resolve ties independently of partition order and library.
            if (h<height || (h==height && points[j]<best.point)) {
                height = h;
                best.point = points[j];
            }
        }
    };
    for (const auto& part : parts) {
        if (part.trigger && !(released&part.trigger)) continue;
        if (plan.owner(part.chain,released)!=group) continue;
        const auto& box = nodes[part.root].box;
        best.bounds.include(box.low);
        best.bounds.include(box.high);
        search(search,part.root,lower(part.root));
    }
    check(std::isfinite(height),"missing wreck floor support");
    return best;
}
bool WreckLayout::Launch::Support::operator==(const Support& other) const {
    return mesh==other.mesh || (mesh && other.mesh && mesh->sameSource(*other.mesh));
}

// Include the deepest point and the four diagonal extremes within the
// contact band. All witnesses are real vertices. A broad flat face must
// not receive the entire ground impulse at a single arbitrary corner.
WreckFloor::Patch WreckFloor::patch(unsigned released, unsigned group, const std::array<Coord,3>& axes,
                                    Coord low, float tolerance) const {
    auto dot = [](Coord a, Coord b) { return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]; };
    const auto up = axes[1];
    const float limit = dot(up,low)+tolerance;
    const unsigned corner = (up[0]<0) | ((up[1]<0)<<1) | ((up[2]<0)<<2);
    std::array<float,4> scores{-Box::inf,-Box::inf,-Box::inf,-Box::inf};
    std::array<Coord,4> extreme{};
    auto search = [&](auto&& self, unsigned i) -> void {
        const auto& node = nodes[i];
        if (dot(up,node.box.corner(corner))>limit) return;
        if (node.right) {
            self(self,node.left);
            self(self,node.right);
            return;
        }
        for (unsigned j=node.first; j<node.end; ++j) {
            const auto p = points[j];
            if (dot(up,p)>limit) continue;
            const float x = dot(axes[0],p), z = dot(axes[2],p);
            const std::array value{x+z,-x-z,x-z,z-x};
            for (unsigned k=0; k<4; ++k)
                if (value[k]>scores[k] || (value[k]==scores[k] && p<extreme[k])) {
                    scores[k] = value[k];
                    extreme[k] = p;
                }
        }
    };
    for (const auto& part : parts) {
        if (part.trigger && !(released&part.trigger)) continue;
        if (plan.owner(part.chain,released)==group) search(search,part.root);
    }
    check(std::isfinite(scores[0]),"empty wreck contact patch");
    Patch result;
    result.points[result.count++] = low;
    for (const auto& p : extreme) {
        const auto end = result.points.begin()+result.count;
        if (std::find(result.points.begin(),end,p)==end) result.points[result.count++] = p;
    }
    return result;
}
} // namespace shadows::stik
