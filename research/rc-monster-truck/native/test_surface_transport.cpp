// SPDX-License-Identifier: MIT
// Four wheel stations. Write the per-tick double trace to stdout for the
// independent Godot reference in app/tests/test_rcv_surface_transport.gd.
#include "src/surface_transport.hpp"
#include <array>
#include <cassert>
#include <cstdio>
#include <limits>
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

int main() {
    using namespace openrc::surface;
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    std::array<double, wheels * stride> stores{};
    for (int tick = 0; tick < 960; ++tick) {
        for (int i = 0; i < wheels; ++i) {
            const double x[inputs] = {0.1, i == 1 ? -47.0 : 47.0, 3.0, 1.7,
                i == 2 ? 0.0 : 1.0, i != 3 && tick < 240 ? 1.0 : 0.0, i == 3 ? 0.88 : 0.0,
                tick >= 480 ? 0.7 : 0.0, tick > 225 ? 1.0 : 0.0};
            auto *s = stores.data() + i * stride;
            const double before = s[Tread] + s[Panel] + s[Pocket];
            if (!advance(s, x)) return 1;
            const double after = s[Tread] + s[Panel] + s[Pocket];
            assert(std::abs(before + s[Pickup] - after - s[Thrown] - s[Wiped] - s[Rinsed]) < 1e-12);
            assert(s[ReversePanel] == (i == 1 ? s[Panel] : 0.0));
            if (i == 3 && tick == 320) assert(s[FineDust] > 0.0 && s[Thrown] == 0.0);
            if (i >= 2) assert(after == 0.0);
        }
        if (std::fwrite(stores.data(), sizeof(double), stores.size(), stdout) != stores.size()) return 2;
    }
    double x[inputs] = {0.1, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0};
    double parked[stride]{};
    assert(advance(parked, x) && parked[Pickup] == 0);
    x[Slip] = std::numeric_limits<double>::quiet_NaN();
    assert(!advance(parked, x));
    return std::fflush(stdout) != 0;
}
