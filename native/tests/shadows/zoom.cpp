#include "../../render/device/zoom_check.hpp"
#include "fixture.hpp"
#include "oracle.hpp"
#include <stdexcept>

using namespace shadows;

namespace {
void require(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

// Cast from the light-facing end of the addressed cell. No assumption
// about rectangle pairing, winding or the number of overlapping blockers.
bool checkTap(const Frame& frame, const lab::Draw& draw, Point p, bool far, double expected) {
    const Point light=frame.light, axis{light.y,-light.x,0};
    const float* uv=far ? draw.inset : draw.cascade;
    const double width=far ? draw.inset[2] : draw.light[2];
    const int size=far ? 512 : 1024;
    auto centre=[&](double coord, double offset) {
        const int cell=int(std::floor(((coord-offset)/width+.5)*size));
        require(cell>=0 && cell<size,"tap outside fitted grid");
        return offset+((cell+.5)/size-.5)*width;
    };
    const double u=centre(oracle::dot(p,axis),uv[0]), v=centre(p.z,uv[1]);
    const double span=draw.light[3];
    const Point origin{axis.x*u+light.x*span/2,axis.y*u+light.y*span/2,v};
    const auto hits=oracle::intersections(frame,origin,{-light.x,-light.y,0},true);
    const double depth=hits.empty() ? 1 : hits.front().first/span;
    require(std::abs(depth-expected)<1e-11,"incorrect light ray");
    return hits.empty() || origin.y-light.y*hits.front().first<=p.y+1e-10;
}
} // namespace

int main() try {
    const auto tape=sections();
    lab::ZoomSweep sweep;
    unsigned mixed[2]{}, stamp=0;
    std::array<unsigned,5> surfaces{};
    for (unsigned i=0; i<tape.frames.size(); ++i) for (unsigned view : {0u,1u}) {
        const auto& frame=tape.frames[i];
        lab::Trial trial;
        sweep.setup(frame,i,view,++stamp,"",trial);
        const auto& d=trial.draw;
        require(trial.probes.size()==lab::maxProbes,"missing zoom probes");
        for (size_t j=0; j<trial.probes.size(); ++j) {
            const auto& probe=trial.probes[j];
            const auto& sample=sweep.samples[j];
            const double x=(2*(probe.x+.5)/lab::outputWidth-1)/d.eye[2];
            const double y=(2*(probe.y+.5)/lab::outputHeight-1)/d.eye[3];
            const Point eye{d.eye[0],15.36,-4.48}, ray{x,.28*y-.96,.96*y+.28};
            const auto hits=oracle::intersections(frame,eye,ray,false);
            require(!hits.empty() && hits[0].second==unsigned(probe.id),"incorrect primary ray");
            ++surfaces.at(hits[0].second);
            const double z=hits[0].first;
            require(std::abs(eye.x+x*z-sample.point.x)<2e-6 &&
                    std::abs(eye.z+ray.z*z-sample.point.z)<2e-6,"incorrect receiver");
            const double t=std::clamp((z-d.cascade[2])/(d.cascade[3]-d.cascade[2]),0.,1.);
            const double w=t*t*(3-2*t);
            require(std::abs(w-sample.weight)<5e-6,"incorrect axial split");
            const bool nearLit=checkTap(frame,d,sample.point,false,sample.nearZ);
            const bool farLit=checkTap(frame,d,sample.point,true,sample.farZ);
            const double visibility=(1-w)*nearLit+w*farLit;
            require(std::abs(visibility-sample.visibility)<5e-6,"incorrect layer blend");
            mixed[view]+=visibility>.01 && visibility<.99;
        }
    }
    require(stamp==32 && surfaces[1] && surfaces[2] && surfaces[3],"missing primary surface");
    require(mixed[0] && mixed[1],"missing conflicting visibility in overlap");
    std::cout<<"PASS "<<stamp*lab::maxProbes<<" zoom rays mixed="<<mixed[0]<<","<<mixed[1]<<'\n';
} catch (const std::exception& e) {
    std::cerr<<"FAIL "<<e.what()<<'\n';
    return 1;
}
