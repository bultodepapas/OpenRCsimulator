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

namespace {
using namespace openrc::surface;
using Stores = std::array<double, wheels * stride>;
using Samples = std::array<double, wheels * inputs>;

double retained(const double *s) {
    return s[Tread] + s[Panel] + s[Pocket];
}

void check_configurations() {
    Stores initial{};
    Samples conditions{};
    for (int i = 0; i < wheels; ++i) conditions[i * inputs + Radius] = 0.1;
    initial[Tread] = 0.8;
    conditions[Spin] = 7.0;
    auto normal = initial, weightless = initial;
    assert(advance_all(normal.data(), conditions.data(), 9.80665, true, false));
    assert(advance_all(weightless.data(), conditions.data(), 0.0, true, false));
    assert(normal[Tread] == 0.8 && weightless[Tread] < normal[Tread]);

    conditions[Spin] = 50.0;
    auto bare = initial, shell = initial;
    assert(advance_all(bare.data(), conditions.data(), 9.80665, false, false));
    assert(advance_all(shell.data(), conditions.data(), 9.80665, true, false));
    assert(bare[Panel] > 0.0 && bare[Panel] < shell[Panel] && bare[Thrown] > shell[Thrown]);

    Stores belt{};
    constexpr int rear = 2 * stride;
    belt[rear + Pocket] = 0.2;
    conditions[Spin] = 0;
    auto *station = conditions.data() + 2 * inputs;
    station[Travel] = 3;
    station[LoadRatio] = 1;
    station[Soil] = 0.6;
    station[Dust] = 0.8;
    station[Immersion] = 0.2;
    assert(advance_all(belt.data(), conditions.data(), 9.80665, true, true));
    for (Stock k : {Tread, Film, FineDust})
        assert(belt[k] > 0 && belt[k] == belt[rear + k] && belt[stride + k] == 0);
    assert(belt[Pocket] == 0 && belt[rear + Pocket] > 0);
    double balance = 0.2;
    for (int b : {0, rear})
        balance += belt[b + Pickup] - retained(belt.data() + b)
                 - belt[b + Wiped] - belt[b + Thrown] - belt[b + Rinsed];
    assert(std::abs(balance) < 1e-12);

    const auto saved = belt;
    assert(!advance_all(belt.data(), conditions.data(), -1, true, true) && belt == saved);
    conditions[3 * inputs + Slip] = std::numeric_limits<double>::quiet_NaN();
    assert(!advance_all(belt.data(), conditions.data(), 9.80665, true, true) && belt == saved);
}
} // namespace

int main() {
    using namespace openrc::surface;
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    check_configurations();
    Stores stores{};
    Samples samples{};
    for (int tick = 0; tick < 960; ++tick) {
        const auto previous = stores;
        for (int i = 0; i < wheels; ++i) {
            const double x[inputs] = {0.1, i == 1 ? -47.0 : 47.0, 3.0, 1.7,
                i == 2 ? 0.0 : 1.0, i != 3 && tick < 240 ? 1.0 : 0.0, i == 3 ? 0.88 : 0.0,
                tick >= 480 ? 0.7 : 0.0, tick > 225 ? 1.0 : 0.0};
            std::copy_n(x, inputs, samples.data() + i * inputs);
        }
        if (!advance_all(stores.data(), samples.data(), 9.80665, true, false)) return 1;
        for (int i = 0; i < wheels; ++i) {
            const auto *s = stores.data() + i * stride;
            const double before = retained(previous.data() + i * stride);
            const double after = retained(s);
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
