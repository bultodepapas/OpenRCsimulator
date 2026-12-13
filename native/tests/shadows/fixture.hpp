#pragma once
#include "scene_v1.hpp"
#include <utility>

namespace shadows {
inline Tape shelter() {
    Tape tape;
    auto add = [&](double s, unsigned tick, bool casts = true, bool present = true,
                   unsigned epoch = 1, bool grazing = false) {
        // Freeze the binary64 values so the tape digest is independent of libm.
        constexpr Point normal{0.7071067811865476, 0.7071067811865475, 0};
        constexpr Point low{0.9961946980917455, 0.08715574274765817, 0};
        Frame frame{epoch, tape.frames.size() + 1, tick, grazing ? low : normal, {}};
        auto quad = [&](unsigned id, bool blocks, double y, double x0, double x1, double z0, double z1) {
            Point a{x0,y,z0}, b{x0,y,z1}, c{x1,y,z1}, d{x1,y,z0};
            frame.triangles.push_back({id, blocks, a,b,c});
            frame.triangles.push_back({id, blocks, a,c,d});
        };
        quad(1, false, 0, grazing ? -48 : -12, 12, -12, 12);
        quad(2, true, 2, 1, 3, -2, 2);
        if (present) quad(3, casts, 4, 3.5, 4.5, s-1, s+1);
        quad(4, false, 0.01, -5, -4, 4, 5);
        tape.frames.push_back(std::move(frame));
    };
    add(0, 0);
    add(4, 8);
    unsigned tick = 8;
    for (double s : {0., 1.5, 2., 2.5, 4., 2.5, 2., 1.5, 0.}) add(s, ++tick);
    add(0, tick);
    add(0, tick, false);
    add(0, tick, false, false);
    add(0, 0, true, true, 2);
    add(4, 8, true, true, 2, true);
    return tape;
}

// Keep the base tape immutable. Lift the whole wing vertically on the two
// crossings, including frames with an unchanged horizontal footprint.
inline Tape sections() {
    auto tape=shelter();
    constexpr double heights[]{4.,4.02,4.10,4.50,4.50,4.50,4.10,4.02,4.};
    for (unsigned i=0; i<9; ++i)
        for (auto& t : tape.frames.at(i+2).triangles)
            if (t.id==3) t.a.y=t.b.y=t.c.y=heights[i];
    return tape;
}
} // namespace shadows
