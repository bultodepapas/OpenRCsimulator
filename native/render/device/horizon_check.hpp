#pragma once
#include "trial.hpp"
#include <numbers>

namespace shadows::lab {
// A flexed triangle, viewed from +Y. Mirroring its X transform also mirrors
// the source. Every sample uses final world edges in the fragment shader.
struct HorizonCheck {
    static constexpr double rad = std::numbers::pi/180.;
    static constexpr double alpha = .265*rad;
    struct Case {
        double beta, tilt;
        float strength=1, fade=0, edge=0, actor=1;
        bool reverse=false, twoSided=false;
    };
    Frame face{};
    Case test{};
    void setup(const Frame& source, unsigned index, unsigned view, unsigned stamp,
               std::string_view fault, Trial& trial) {
        static constexpr Case cases[] = {
            {-1,30}, {0,30}, {1,30}, {.265,-.265}, {0,67.5},
            {0,30,1,0,1}, {0,30,1,0,-1}, {-1,30,0,0,1}, {-1,30,1,1,-1},
            {1,30,1,1,-1,0}, {1,30,0,0,-1,0}, {1,30,1,0,0,1,true,false},
            {1,30,1,0,0,1,true,true}, {1,30,1,0,0,0}, {1,30,1,1,-1}, {1,-2},
            {-.266,0}, {-.265,0}, {-.264,0}, {0,0}, {.264,0}, {.265,0}, {.266,0}, {1,0}
        };
        test = cases[index+(view>=2 ? 16 : 0)];
        const float parity = view%2 ? -1 : 1;
        const auto slope = test.beta==0 ? 1. : std::tan((45-test.beta)*rad);
        face = {source.epoch,source.sequence,source.tick,{parity*std::sqrt(.5),std::sqrt(.5),0},{}};
        // Use the centre of the shelter wing as the flex pivot.
        const double pivot = 4;
        Triangle strap{3,false,{-parity*.5,pivot-.5*slope,-.5},{0,pivot,.5},{parity*.5,pivot+.5*slope,-.5}};
        if (test.reverse) std::swap(strap.b,strap.c);
        face.triangles.push_back(strap);
        auto& d = trial.draw;
        d.light[2] = parity;
        d.flags[1] = stamp;
        d.flags[2] = test.twoSided;
        d.flags[3] = fault=="shading" ? 1u : fault=="centre" ? 2u : fault=="tangent" ? 3u : 0u;
        d.eye[2] = 24.f/outputWidth;
        d.eye[3] = 24.f/outputHeight;
        d.inset[0] = test.strength;
        d.inset[1] = test.fade;
        d.inset[2] = test.edge;
        d.inset[3] = test.actor;
        d.cascade[0] = float(std::cos(test.tilt*rad));
        d.cascade[1] = float(std::sin(test.tilt*rad));
        constexpr double incidence[]{.001,.019,.020,.021};
        const double q = incidence[index%4];
        d.cascade[2] = float(q);
        d.cascade[3] = float(.5+parity*.0009*std::sqrt(1-q*q)/(4*q));
        trial.probes.push_back({outputWidth/2,outputHeight/2,3,false});
    }

    // Coplanar straight-edge moment from research/native-shadows/grazing.cpp.
    // This oracle never visits the angular grid or uses its normalization.
    double exactDiffuse() const {
        const double shade = (test.beta+test.tilt)*rad;
        const double s = std::sin(alpha), c = std::cos(alpha);
        const double limit = std::max(-std::tan(test.beta*rad),-std::tan(shade))/std::tan(alpha);
        auto tail = [&](double t) {
            if (t<=-1) return std::sin(shade);
            if (t>=1) return 0.;
            const double q=std::acos(t), y=s*std::sin(q), h=std::hypot(c,s*t);
            const double d=std::atan2(y,h)/h;
            return ((s*s*q-s*t*d)*std::sin(shade)+c*(d-y)*std::cos(shade))/(std::numbers::pi*s*s);
        };
        const double all=tail(limit), upper=tail(std::max(0.,limit));
        const double visible=test.edge==0 ? all : test.edge>0 ? upper : all-upper;
        return (1-test.strength)*all+test.strength*test.actor*((1-test.fade)*visible+test.fade*all);
    }

    // Independent double-precision Cartesian integration. Compare each lobe
    // to both the same quadrature and an 8x denser radial/azimuthal rule.
    std::array<double,2> integrate(int rings) const {
        const double shade = (test.beta+test.tilt)*rad;
        const double ng = (test.beta-45)*rad, ns = shade-45*rad;
        const double s = std::sin(alpha/2);
        const int samples = rings ? rings*8 : 1;
        std::array<double,2> lobes{};
        for (int i=0; i<std::max(rings,1); ++i) {
            const double axial = rings ? 1.-2*s*s*(i+.5)/rings : 1;
            const double radius = std::sqrt(1.-axial*axial);
            for (int j=0; j<samples; ++j) {
                const double across = radius*std::cos(2*std::numbers::pi*(j+.5)/samples);
                const double x = (axial-across)*std::sqrt(.5), y = (axial+across)*std::sqrt(.5);
                if (!rings ? test.beta<=0 : x*std::sin(ng)+y*std::cos(ng)<=0) continue;
                const auto incident = std::max(0.,x*std::sin(ns)+y*std::cos(ns));
                const auto half = (x*std::sin(ns)+(1+y)*std::cos(ns))/std::sqrt(2+2*y);
                const double world = test.edge==0 || test.edge*across>0;
                const double joined = std::lerp(1.,test.actor*std::lerp(world,1.,test.fade),test.strength);
                lobes[0] += incident*joined;
                lobes[1] += incident*joined*std::pow(std::max(0.,half),16);
            }
        }
        if (rings) for (auto& v : lobes) v /= samples*rings*(1-s*s);
        return lobes;
    }

    void compare(const float* p, unsigned stamp) const {
        if (test.reverse && !test.twoSided) {
            if (p[3]!=0) throw std::runtime_error("one-sided back face");
            std::cout << " culled=1\n";
            return;
        }
        if (p[4]==-2) throw std::runtime_error("grazing depth mismatch");
        const auto hard=integrate(0), coarse=integrate(16), fine=integrate(128);
        if (p[3]!=16*stamp+3 || !(std::abs(p[4]-std::sin(test.beta*rad))<2e-6))
            throw std::runtime_error("wrong oriented face");
        std::cout << " beta=" << test.beta << " hard=" << p[0] << "," << p[5]
                  << " disc=" << p[1] << "," << p[2] << '\n';
        for (unsigned j=0; j<2; ++j) {
            if (!(std::abs(p[j ? 5 : 0]-hard[j])<5e-6)) throw std::runtime_error("hard horizon mismatch");
            if (!(std::abs(p[1+j]-coarse[j])<8e-6 && std::abs(coarse[j]-fine[j])<8e-6))
                throw std::runtime_error("disc horizon mismatch");
        }
        if (!(std::abs(p[1]-exactDiffuse())<8e-6)) throw std::runtime_error("disc moment mismatch");
    }
};
} // namespace shadows::lab
