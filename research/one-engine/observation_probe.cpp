// SPDX-License-Identifier: MIT
// Run from the repository root. See docs/research/one-engine-boundaries-2026-12-11.md.
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <vector>

#include "../native-kernel/src/nk_tick.hpp"

namespace {
using State = std::array<nk::R, nk::kTickBody>;

void check(bool ok, const char *message) {
    if (!ok) throw std::runtime_error(message);
}
void near(double actual, double expected, const char *message) {
    check(std::isfinite(actual) && std::abs(actual - expected) <= 1e-14, message);
}

struct Sample {
    double t, position, speed, force;
};

// A unit mass initially at rest in an inertial frame with F(t) = 2 + 240t N.
struct Ramp {
    std::vector<Sample> samples;
    int reject_at = 0;

    bool operator()(const nk::R *s, nk::R t, nk::R *out) {
        const nk::R inertia[6] = {1, 1, 1, 0, 0, 0};
        const nk::R loads[6] = {2.0 + 240.0 * t, 0, 0, 0, 0, 0};
        samples.push_back({t, s[0], s[3], loads[0]});
        if (int(samples.size()) == reject_at) return false;
        nk::tick_rb_derivative(s, 1., inertia, inertia, loads, 0., nullptr, out);
        return true;
    }
};

void trial(int pieces, int reject_at) {
    State start{}, first{};
    start[6] = 1;
    const nk::R dt = 1. / 240.;
    nk::TickRk4Scratch scratch;
    scratch.size(nk::kTickBody);
    Ramp ramp;
    ramp.reject_at = reject_at;
    check(ramp(start.data(), 0., first.data()), "initial derivative rejected");
    std::vector<nk::R> candidate;
    const auto status = nk::tick_rk4_substeps(start.data(), nk::kTickBody, 0., dt, ramp, first.data(),
                                                pieces, candidate, scratch);
    const auto &samples = ramp.samples;
    if (reject_at) {
        check(status == nk::TickStatus::Abort && int(samples.size()) == reject_at, "stage refusal");
        // A successful first piece may leave a plausible partial result in scratch storage.
        // Characterize this specific implementation. A caller must discard all output on Abort.
        check(pieces == 2 && reject_at == 6 && candidate.size() == start.size(), "refusal fixture");
        near(candidate[3], 2.25 / 480., "first piece velocity");
        std::cout << "aborted on evaluation 6, partial speed=" << candidate[3] << " m/s\n";
        return;
    }
    check(status == nk::TickStatus::Ok && candidate.size() == start.size(), "native step");
    check(int(samples.size()) == 4 * pieces, "wrong evaluation count");
    near(samples.front().force, 2., "initial force");
    near(samples.back().force, 3., "force at final stage time");
    near(candidate[3], 2.5 / 240., "integrated velocity");
    near(candidate[0], (1. + 1. / 6.) / (240. * 240.), "integrated position");
    // These are distinct states even when a clock and a model are shared.
    for (int p = 0; p < pieces; ++p) {
        const auto &k2 = samples[4 * p + 1], &k3 = samples[4 * p + 2];
        check(k2.t == k3.t && k2.speed != k3.speed, "middle stages aliased");
    }
    if (pieces == 2) {
        check(samples[3].t == samples[4].t && samples[3].position != samples[4].position,
              "piece boundary lost the trial/accepted distinction");
    }
    const double estimate = samples.front().force * dt;
    const double error = (estimate - candidate[3]) / candidate[3];
    near(error, -0.2, "left sample impulse bias");
    std::cout << "pieces=" << pieces << ", evaluations=" << samples.size()
              << ", delta_v=" << candidate[3] << " m/s, left-sample impulse error=" << 100 * error << "%\n";
}

void clock_witness() {
    const nk::R dt = 1. / 240.;
    const nk::R transition = 5. * dt + dt;
    const nk::R published = 6. * dt;
    check(std::nextafter(transition.v, published.v) == published.v && transition != published,
          "expected adjacent representable times");
    std::cout << std::setprecision(17) << "tick 6 transition=" << transition
              << ", publication=" << published << " s\n";
}
} // namespace

int main() {
    try {
        trial(1, 0);
        trial(2, 0);
        trial(2, 6);
        clock_witness();
    } catch (const std::exception &error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
}
