#include "../../render/device/camera_probe.hpp"
#include <limits>

using shadows::lab::CameraProbe;
using shadows::stik::EyePlane;

namespace {
void require(bool ok) {
    if (!ok) throw std::runtime_error("wrong camera depth classification");
}

template<class Check>
void reject(Check check) {
    try {
        check();
    } catch (const std::runtime_error&) {
        return;
    }
    throw std::runtime_error("accepted invalid camera depth probe");
}
}

int main() {
    // At a 45 degree azimuth both horizontal components fit the old
    // 2.5 m square yet the projected corner falls outside the 8x tile.
    using shadows::lab::stationRate;
    shadows::stik::Fixture::Camera lens{};
    lens.north=lens.east=.70710678f;
    lens.horizontal=1;
    lens.distance=20;
    lens.width=shadows::lab::outputWidth*.020f;
    shadows::stik::Box box;
    require(stationRate(lens,box)==1);
    box.include({.97f,0,0});
    require(stationRate(lens,box)==8);
    box.include({.97f,0,-.97f});
    require(stationRate(lens,box)==4);
    lens.width*=.5f;
    require(stationRate(lens,box)==2);
    lens.width*=.5f;
    require(stationRate(lens,box)==1);
    box.include({30,0,30});
    reject([&]{ stationRate(lens,box); });

    for (unsigned bits : {8,9,10}) {
        const CameraProbe probe(bits);
        // Independent barycentric interpolation at the four interior pixels.
        std::array<float,2*CameraProbe::pixels> original{}, snapped{};
        const auto& vertices = probe.geometry.frames.at(0);
        for (unsigned i=0; i<4; ++i) {
            auto point = [&](unsigned k) { return vertices.at(probe.geometry.indices.at(3*i+k)); };
            const auto a = point(0), b = point(1), c = point(2);
            const double u = (16.5+4*i-a.x)/(b.x-a.x), v = (.5-a.z)/(c.z-a.z);
            require(u>0 && v>0 && u+v<1 && a.role==b.role && b.role==c.role);
            original[8*i] = snapped[8*i] = 16+a.role;
            original[8*i+1] = float(.5-((1-u-v)*a.y+u*b.y+v*c.y)/4);
            snapped[8*i+1] = i%2 ? .5625f : .4375f;
        }
        require(probe.classify(original)==EyePlane::Projected);
        require(probe.classify(snapped)==EyePlane::Snapped);
        for (unsigned i=0; i<4; ++i) {
            auto bad = original;
            bad[8*i+1] = snapped[8*i+1];
            reject([&]{ probe.classify(bad); });
            bad[8*i+1] = std::numeric_limits<float>::quiet_NaN();
            reject([&]{ probe.classify(bad); });
            bad = snapped;
            bad[8*i] += 16;
            reject([&]{ probe.classify(bad); });
        }
        reject([&]{ probe.classify({}); });
    }
    for (unsigned bits : {11,12,19,24,32}) {
        require(!CameraProbe::distinguishable(bits));
        reject([&]{ CameraProbe probe(bits); });
    }
}
