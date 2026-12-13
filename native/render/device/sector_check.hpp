#pragma once
#include "trial.hpp"
#include "../shadows/core/sectors.hpp"

namespace shadows::lab {

// Compare all camera pixels. Unaddressed texels of the two maps can differ.
struct SectorCheck {
    static constexpr double pitch = 32./1024;
    static constexpr size_t pixels = outputWidth * outputHeight;
    Frame eye{}, selected{};
    std::vector<float> brute;
    unsigned required{};
    bool cut{};

    // Place two upstream sectors over the unused south end of the runway.
    // One covers a hard tap outside the continuous crop. The other lies
    // behind the camera's near plane even when the beam is only 5 degrees up.
    void arrange(const Tape& tape, unsigned index) {
        eye = tape.frames.at(index);
        if (index==14) eye.light = tape.frames.back().light;
        const double sign = index%2 ? -1. : 1.;
        eye.light.x *= sign;
        const auto l = eye.light;
        auto quad = [&](unsigned id, double y, double u0, double u1, double v0, double v1) {
            auto point = [&](double u, double v) { return Point{(sign*u+y*l.x)/l.y,y,v}; };
            auto a = point(u0,v0), b = point(u0,v1), c = point(u1,v1), d = point(u1,v0);
            eye.triangles.push_back({id,true,a,b,c});
            eye.triangles.push_back({id,true,a,c,d});
        };
        // Follow the missing wing and its reset with an empty sector.
        cut = index==13;
        if (cut) return;
        const double shift = (int(index/2)-3)*.03125;
        quad(5,2,.4*pitch,.6*pitch,-6.75+shift,-6.25+shift);
        quad(6,17,-3.8*l.y,-2.2*l.y,-5.75-shift,-5.25-shift);
    }

    const Frame& plan(Draw& draw, unsigned view, unsigned stamp, std::string_view fault) {
        const auto l = eye.light;
        const double sign = l.x>0 ? 1. : -1.;
        // Last pixel centre maps to ±0.01 texels from U=0.
        draw.eye[0] = float(sign*(.01*pitch/l.y-2+2./outputWidth));
        draw.eye[1] = -6;
        draw.eye[2] = float(sign*.25);
        draw.eye[3] = .25f*outputWidth/outputHeight;
        draw.light[0] = float(l.x);
        draw.light[1] = float(l.y);
        draw.light[2] = 32;
        draw.light[3] = 1024;
        draw.flags[1] = stamp;
        draw.inset[3] = 1;
        required = 0;
        if (!view) {
            for (const auto& tri : eye.triangles) required += tri.casts;
            return eye;
        }
        const double x = draw.eye[0], h = .5/draw.eye[3];
        const auto z0 = -(x-2)*l.x, z1 = -(x+2)*l.x;
        // The binary32 budget includes coordinate conversion and the
        // raster grid for this fixed 32 m map and the bounded fixture.
        const core::Crop crop{{{l.y,-l.x,0},{0,0,1},{-l.x,-l.y,0}},
            {{(x-2)*l.y,-6-h,std::min(z0,z1)},{(x+2)*l.y,-6+h,std::max(z0,z1)}},
            {1024,.002,.5,0},pitch,.004+(.5*pitch+.002)*std::abs(l.x/l.y)};
        selected.triangles.clear();
        // Each immutable rectangular sector owns two consecutive triangles.
        for (size_t i=0; i<eye.triangles.size(); i+=2) {
            const auto& a = eye.triangles.at(i);
            const auto& b = eye.triangles.at(i+1);
            if (a.id!=b.id || a.casts!=b.casts) throw std::runtime_error("broken sector");
            if (!a.casts) continue;
            core::Bounds box{a.a,a.a};
            for (auto p : {a.a,a.b,a.c,b.a,b.b,b.c}) {
                auto& [lo,hi] = box;
                lo = {std::min(lo.x,p.x),std::min(lo.y,p.y),std::min(lo.z,p.z)};
                hi = {std::max(hi.x,p.x),std::max(hi.y,p.y),std::max(hi.z,p.z)};
            }
            if (!core::submit(crop,2,box)) continue;
            if ((fault=="tap" && a.id==5) || (fault=="behind" && a.id==6)) continue;
            selected.triangles.push_back(a);
            selected.triangles.push_back(b);
        }
        required = cut ? 0 : fault.empty() ? 4 : 2;
        return selected;
    }

    void compare(unsigned view, unsigned stamp, const float* diagnostic, const float* linear) {
        if (!view) brute.resize(2*pixels);
        unsigned blocked = 0;
        for (size_t i=0; i<pixels; ++i) {
            const float depth = diagnostic[2*i], visibility = diagnostic[2*i+1];
            const float light = .125f+visibility;
            if (!(depth>=0 && depth<=1) || (visibility!=0 && visibility!=1) ||
                linear[4*i]!=light || linear[4*i+1]!=light || linear[4*i+2]!=light ||
                linear[4*i+3]!=float(16*stamp+1))
                throw std::runtime_error("invalid sector receiver");
            if (!view) {
                brute[2*i] = depth;
                brute[2*i+1] = visibility;
            } else if (visibility!=brute[2*i+1] || depth!=brute[2*i]) {
                throw std::runtime_error("sector missed blocker");
            }
            blocked += visibility==0;
        }
        auto shadow = [&](unsigned x, unsigned y) { return diagnostic[2*(y*outputWidth+x)+1]==0; };
        const auto delta = outputWidth/8;
        if (shadow(outputWidth-1,outputHeight/2-delta)==cut || shadow(outputWidth/4,outputHeight/2+delta)==cut ||
            shadow(outputWidth/2,outputHeight/2) || (cut && blocked))
            throw std::runtime_error("missing brute sector control");
        std::cout << " sector_draws=" << required << " receivers=" << pixels << " blocked=" << blocked << '\n';
    }
};
} // namespace shadows::lab
