#pragma once
#include "trial.hpp"

namespace shadows::lab {
// Oblique perspective over the pinned section tape. Each heading owns its
// hysteresis, even though the two views alternate in submission order.
struct ZoomSweep {
    static constexpr double c=.96, s=.28, distance=16;
    struct Sample {
        Point point;
        double nearZ, farZ, weight, visibility;
    };
    struct History {
        core::CascadeTracker tracker[2];
        Draw previous{};
    } history[2];
    std::array<Sample,maxProbes> samples{};
    unsigned mixed[2]{};

    // Read horizontal rectangles independently of camera rasterization.
    // Each triangle of these axis-aligned quads spans the full rectangle.
    static bool covers(const Triangle& t, double x, double z) {
        return x>=std::min({t.a.x,t.b.x,t.c.x}) && x<=std::max({t.a.x,t.b.x,t.c.x}) &&
               z>=std::min({t.a.z,t.b.z,t.c.z}) && z<=std::max({t.a.z,t.b.z,t.c.z});
    }

    // The diagnostic push block stores centre and span, unlike the general
    // packed rows. Recheck its actual conversion at the expanded corners.
    static void checkCoverage(const core::Slice& layer, const core::Support& support,
                              const float* centre, float span, const float* light) {
        auto check=[&](float uv) {
            const double address=uv*support.pixels;
            const double guard=support.reachTexels+support.reserveTexels;
            if (!(address>=guard && address+guard<support.pixels))
                throw std::runtime_error("zoom border outside layer");
        };
        for (auto p : layer.receivers) {
            const float u=float(p.x)*light[1]-float(p.y)*light[0];
            check(.5f+(u-centre[0])/span);
            check(.5f+(float(p.z)-centre[1])/span);
        }
    }

    void setup(const Frame& frame, unsigned index, unsigned view, unsigned stamp,
               std::string_view fault, Trial& trial) {
        if (view>=2 || index>=16) throw std::runtime_error("invalid zoom station");
        auto& h=history[view];
        auto& d=trial.draw;
        const double sign=view ? -1 : 1;
        const double x=index==15 ? 1-2*frame.light.x/frame.light.y : (int(index)-7)*.0625;
        const double width=.56+.025*std::abs(int(index)-7);
        const double height=width*outputHeight/outputWidth;
        const double n=10, f=23.75+(int(index%5)-2)*.5, lambda=view ? .75 : .5;
        const core::Lens lens{-width,width,-height,height,n,f,false};
        const core::Camera camera{{x,c*distance,-s*distance},{sign,0,0},{0,sign*s,sign*c},{0,-c,s}};
        d.eye[0]=float(x);
        d.eye[1]=outputWidth;
        d.eye[2]=float(sign/width);
        d.eye[3]=float(sign/height);
        // The triangle upload changes xyz only. Reserve w for lens clipping.
        d.vertices[0][3]=float(n);
        d.vertices[1][3]=float(f);
        d.vertices[2][3]=outputHeight;
        d.light[0]=float(frame.light.x);
        d.light[1]=float(frame.light.y);
        d.inset[3]=1;
        d.flags[1]=stamp;
        d.flags[3]=fault=="radial" ? 9u : fault=="step" ? 10u : fault=="unmixed" ? 11u : 8u;
        std::array<Point,12> bounds{};
        size_t count=0;
        for (const auto& t : frame.triangles)
            if (t.casts) for (Point p : {t.a,t.b,t.c}) bounds.at(count++)=p;
        const auto casters=std::span(bounds).first(count);
        const core::FitFrame key{{frame.epoch,1,1},stamp,index*.1};
        double extent=0;
        for (unsigned i=0; i<2; ++i) {
            const unsigned size=i ? 512 : 1024;
            const auto fit=h.tracker[i].prepare(lens,camera,frame.light,{2,lambda,f,f,{size,0,.5,.125}},
                                                casters,{},key,.25);
            if (fit.layers.count!=2 || fit.frame!=key) throw std::runtime_error("invalid zoom fit");
            const auto& layer=fit.layers.slices[i];
            extent=std::max({extent,-layer.z0,layer.z1});
            auto* centre=i ? d.inset : d.cascade;
            centre[0]=float(layer.centreU);
            centre[1]=float(layer.centreV);
            auto& span=i ? d.inset[2] : d.light[2];
            span=float(size*layer.pitch);
            if (i && fault=="border") span*=.5f;
            checkCoverage(layer,fit.layers.support,centre,span,d.light);
            d.cascade[2]=float(fit.layers.slices[1].expandedBegin);
            d.cascade[3]=float(fit.layers.slices[0].expandedEnd);
        }
        // One conservative, symmetric beam interval shared by both layers.
        d.light[3]=float(2*std::ceil(extent));
        const double split=(1-lambda)*(n+f)/2+lambda*std::sqrt(n*f);
        const double half=.05*std::min(split-n,f-split);
        // Aim at the left roof shadow and both sides of it, then intersect
        // the actual pixel-centre ray with all possible primary surfaces.
        trial.probes.clear();
        for (int row=0; row<8; ++row) {
            const double z=(row-3.5)*.5;
            const double edge=1-2*frame.light.x/frame.light.y;
            const int px=int((.5+sign*(edge-x)/(2*width*(distance+s*z)))*outputWidth);
            const int py=int((.5+sign*c*z/(2*height*(distance+s*z)))*outputHeight);
            // Keep one column through the original wing at both resolutions.
            // At low sun the wing is outside the camera.
            const int wing=int((.5+sign*(4-x)/(2*width*(distance-c*4)))*outputWidth);
            const int last=index==15 ? 460 : int(sign)*(wing-px);
            for (int offset : {-56,-12,-3,-2,-1,0,1,2,3,12,44,85,135,215,333,last}) {
                const int col=px+int(sign)*offset;
                if (col<0 || col>=outputWidth || py<0 || py>=outputHeight)
                    throw std::runtime_error("zoom probe outside camera");
                const double a=sign*(2*(col+.5)/outputWidth-1)*width;
                const double b=sign*(2*(py+.5)/outputHeight-1)*height;
                double axial=f;
                Point p{};
                int id=0;
                for (const auto& t : frame.triangles) {
                    const double hit=(camera.position.y-t.a.y)/(c-b*s);
                    const Point q{x+a*hit,t.a.y,camera.position.z+(s+b*c)*hit};
                    if (hit>=n && hit<axial && covers(t,q.x,q.z)) {
                        axial=hit;
                        p=q;
                        id=int(t.id);
                    }
                }
                if (!id) throw std::runtime_error("zoom probe misses shelter");
                const double t=std::clamp(.5+.5*(axial-split)/half,0.,1.);
                const double weight=t*t*(3-2*t);
                bool nearLit,farLit;
                auto& sample=samples.at(trial.probes.size());
                sample.point=p;
                sample.nearZ=trial.tapDepth(frame,p,false,false,&nearLit);
                sample.farZ=trial.tapDepth(frame,p,false,true,&farLit);
                sample.weight=weight;
                sample.visibility=std::lerp(double(nearLit),double(farLit),weight);
                trial.probes.push_back({col,py,id,false,false,p.y});
            }
        }
        if (index && fault=="split-lag") {
            d.cascade[2]=h.previous.cascade[2];
            d.cascade[3]=h.previous.cascade[3];
        }
        if (index && fault=="grid-lag") std::copy_n(h.previous.inset,3,d.inset);
        h.previous=d;
    }

    void compare(const Trial& trial, const float* pixels, unsigned index, unsigned view) {
        unsigned partial=0, edges=0;
        if (trial.probes.size()!=maxProbes) throw std::runtime_error("missing zoom probes");
        auto matches=[](float value, double reference) {
            return reference==0 || reference==1 ? value==reference : std::abs(value-reference)<1e-5;
        };
        for (size_t i=0; i<trial.probes.size(); ++i,pixels+=8) {
            const auto& p=trial.probes[i];
            const auto& expected=samples[i];
            if (pixels[3]!=float(16*trial.draw.flags[1]+p.id))
                throw std::runtime_error("zoom surface mismatch");
            if (!(std::abs(pixels[4]-expected.nearZ)<2e-6))
                throw std::runtime_error("zoom near depth mismatch");
            if (!(std::abs(pixels[1]-expected.farZ)<2e-6))
                throw std::runtime_error("zoom far depth mismatch");
            if (!matches(pixels[2],expected.weight))
                throw std::runtime_error("zoom axial weight mismatch");
            if (!matches(pixels[5],expected.visibility) ||
                !(std::abs(pixels[0]-(.125+expected.visibility))<1e-5))
                throw std::runtime_error("zoom visibility mismatch");
            partial+=expected.weight>.01 && expected.weight<.99;
            edges+=expected.visibility>.01 && expected.visibility<.99;
        }
        mixed[view]+=edges;
        const auto& d=trial.draw;
        std::cout<<" zoom="<<index<<" near_pitch="<<d.light[2]/1024<<" far_pitch="<<d.inset[2]/512
                 <<" range="<<d.light[3]<<" partial="<<partial<<" mixed="<<edges<<'\n';
        if (index==15 && !mixed[view])
            throw std::runtime_error("missing zoom transition");
    }
};
} // namespace shadows::lab
