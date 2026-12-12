// Run with C++17, no engine or third-party test framework required.
#include "effect_reference.hpp"
#include <iostream>
#include <limits>
#include <utility>
#include <vector>

namespace {
using namespace effects;

void require(bool ok, const char *message) {
    if (!ok) throw std::runtime_error(message);
}
bool near(double a, double b, double eps = 1e-10) { return std::abs(a - b) <= eps; }

void check_lens() {
    for (int i = 0; i < 15000; ++i) {
        const double r = 1 + i / 10000.0;
        require(wider_echo(r + 0.0001) > wider_echo(r), "nonmonotonic warp");
        if (r < 2) {
            const auto predicted = echo_radius(-source_radius(r));
            require(predicted && near(*predicted, r), "signed inverse");
        }
    }
    require(!echo_radius(14.401) && !echo_radius(-1), "radial extent");
    require(near(wider_echo(1.15), -10.4) && near(wider_echo(1.45), -8), "trial knots");
    for (double r : {1.15, 1.45, 2.0, 2.5})
        require(near((wider_echo(r) - wider_echo(r - 1e-6)) / 1e-6,
                     (wider_echo(r + 1e-6) - wider_echo(r)) / 1e-6, 5e-4), "join");
    require(near(minor_radius(30, 10, 10, 30), 20), "singular value");
    require(near(minor_radius(1, 2, 2, 4), 0), "edge on");
    bool on = false;
    for (const auto &p : {std::pair<double,bool>{31.99, false}, {32, true},
                          {24, true}, {23.99, false}, {30, false}}) {
        on = lens_enabled(p.first, on, true);
        require(on == p.second, "tier transition");
    }
    require(!lens_enabled(96, true, false), "camera cut");
    std::cout << "E1 15000 lens intervals, joins, inverse and tier changes passed\n";
}

void check_bay() {
    // Unit cube. Axis cut, triangular prism, tetrahedron and unequal spans.
    require(near(BoxCut({0,0,1}).fraction(0.1), 0.6), "axis cut");
    require(near(BoxCut({1,0,1}).fraction(-0.5), 0.125), "prism");
    require(near(BoxCut({1,1,1}).fraction(-0.5), 1.0/6), "tetrahedron");
    require(near(BoxCut({2,3,1}).fraction(-2), 1.0/36), "unequal spans");
    require(near(BoxCut({1,2,4}).fraction(-2), 13.0/192), "intermediate section");
    require(near(BoxCut({1,2,4}).fraction(-1), 97.0/384), "upper tail");
    require(near(BoxCut({1,1,1}).fraction(-0.25), 61.0/192), "two partial cuts");
    for (int i = 0; i < 360; ++i) {
        const double a = i * 3.141592653589793 / 180;
        const BoxCut cut({0.168 * std::abs(std::cos(a)), 0.120 * std::abs(std::sin(a)),
                          0.360 * std::abs(std::sin(3*a))});
        double previous = -1;
        for (double fill : {0.0, 0.01, 0.1, 0.5, 0.6, 0.9, 0.99, 1.0}) {
            const double h = cut.solve(fill);
            require(h > previous && near(cut.fraction(h), fill), "nonconserving fill");
            previous = h;
        }
    }
    Surge fast, gentle;
    int wet_ticks = 0, crossed = 0;
    double peak = 0, gentle_peak = 0;
    for (int t = 1; t <= 480; ++t) {
        const double rise = fast.step(t <= 120 ? 0.30 : 0);
        peak = std::max(peak, rise);
        gentle_peak = std::max(gentle_peak, gentle.step(t <= 120 ? 0.25 : 0));
        require((rise >= 0.060) == (t >= 84 && t <= 142), "roof contact interval");
        if (rise >= 0.060) ++wet_ticks;
        if (rise < 0 && !crossed) crossed = t;
    }
    require(crossed == 197 && near(peak, 0.07208, 1e-5) &&
            near(gentle_peak, 0.05966, 1e-5), "braking and rebound");
    std::cout << "E2 2880 box round trips, wet ticks " << wet_ticks << ", peaks (mm) "
              << peak * 1000 << " / " << gentle_peak * 1000 << '\n';
}

void check_flock() {
    constexpr double radians = 3.141592653589793 / 180;
    require(high_wing(-std::sin(40*radians), -std::cos(40*radians)) == -1, "left high");
    require(high_wing(std::sin(40*radians), -std::cos(40*radians)) == 1, "right high");
    require(!high_wing(0.7, 0.7) && !high_wing(0.11, -0.1), "invalid attitude");
    Flock flock;
    using Phase = Flock::Phase;
    for (int i = 0; i < 48; ++i) flock.step(35, true);
    require(flock.phase == Phase::gather && !flock.count, "threshold equality");
    for (int i = 0; i < 47; ++i) flock.step(-40, true);
    for (int i = 0; i < 47; ++i) flock.step(40, true);
    require(flock.phase == Phase::gather, "mixed sides counted");
    flock.step(40, true);
    require(flock.phase == Phase::out && flock.side == -1, "launch side");
    Flock held = flock;
    for (int i = 0; i < 359; ++i) held.step(40, true);
    require(held.phase == Phase::out, "premature dive");
    held.step(40, true);
    require(held.phase == Phase::returning && held.turn_age == 360, "timeout");
    flock.step(-40, true);
    require(flock.phase == Phase::returning && flock.side == -1, "reversal switched sides");
    flock.step(-40, true);
    for (int i = 0; i < 119; ++i) flock.step(0, true);
    require(flock.phase == Phase::locked, "premature rearm");
    flock.step(0, true);
    require(flock.phase == Phase::gather, "level dwell");
    double peak = 0;
    for (int age = 1; age <= 360; ++age) {
        int last_dock = 97;
        for (int row = 0; row < 8; ++row) {
            const int delay = 8 * row;
            const Motion start = peel(age, delay);
            if (age <= delay) {
                require(start.position == 0 && start.velocity == 0, "unreleased row");
                continue;
            }
            const int duration = std::min(age, 96) - delay;
            require(duration > 0 && duration < last_dock, "reverse docking order");
            last_dock = duration;
            const auto at_turn = rejoin(start, 0, duration);
            const auto at_home = rejoin(start, duration, duration);
            require(near(start.position, at_turn.position) && near(start.velocity, at_turn.velocity),
                    "discontinuous reversal");
            const double delta = 1e-5;
            const auto next = rejoin(start, delta, duration);
            require(near((next.position - start.position) / delta, start.velocity, 1e-6),
                    "position tangent");
            require(!at_home.position && !at_home.velocity, "failed docking");
            const double u = std::min(1.0, (age - delay) / 40.0);
            const double extremum = (1 - u) / (6 - 5*u);
            const auto p = rejoin(start, duration * extremum, duration);
            require(near(p.velocity, 0) && p.position >= start.position - 1e-12 &&
                    p.position <= 1 + 1e-12, "row excursion");
            peak = std::max(peak, p.position - start.position);
        }
    }
    std::cout << "E3 360 reversal ages x 8 rows, max extra travel " << peak << '\n';
}

void check_replay() {
    constexpr Tick start = 245700;
    for (int ticks_per_frame : {12,8,4,2,1}) {
        History history;
        Edges pending;
        std::vector<Tick> seen;
        for (Tick f = start - 32; f <= start + 528; f += ticks_per_frame) {
            for (Tick t = f; t < f + ticks_per_frame; ++t) {
                const Tick a = t - start;
                const bool support = (a >= 1 && a < 4) || (a >= 38 && a < 41);
                require(history.write({t, support ? 0.0 : 0.05, support}), "accepted tick");
                for (int lag : {240,480}) {
                    const auto p = history.read(lag);
                    if (t < start - 32 + lag + 1) {
                        require(!p, "stale warmup");
                        continue;
                    }
                    require(p && p->now.tick == t - lag && p->before.tick == t - lag - 1,
                            "interpolation bracket");
                    if (p->before.support != p->now.support)
                        require(pending.push({t, lag, p->now.support}), "edge overflow");
                }
            }
            pending.present(f+ticks_per_frame-1, 0.5, [&](Edge e) {
                const Tick age = e.due - start - e.lag;
                require(e.supported == (age == 1 || age == 38), "edge polarity");
                seen.push_back(e.due - start);
            });
        }
        require(seen == std::vector<Tick>{241,244,278,281,481,484,518,521}, "lost contact edge");
        const auto saved = history.read(480);
        require(saved.has_value(), "warm history");
        const double nan = std::numeric_limits<double>::quiet_NaN();
        require(!history.write({saved->now.tick+480,nan,true}) && history.read(480),
                "bad duplicate erased valid history");
        history.reset();
        require(history.write({start,0,true}) && !history.read(240), "restore");
        require(!history.write({start,1,false}) && !history.write({start-1,1,false}), "duplicate");
        require(history.write({start+1,0,true}), "contiguous sample");
        require(history.write({start+241,0,true}) && !history.read(240), "gap");
    }
    Edges maximum;
    for (Tick i = 0; i <= 12; ++i)
        for (int lag : {240,480}) require(maximum.push({start+i, lag, true}), "under capacity");
    require(!maximum.push({start+13,240,false}), "overflow not reported");
    int delivered = 0;
    maximum.present(start+12, 0.999999, [&](Edge){ ++delivered; });
    require(delivered == 24, "premature delivery");
    Edges restored = maximum;
    restored.present(start+12, 1, [&](Edge){ ++delivered; });
    restored.present(start+12, 1, [&](Edge){ ++delivered; });
    require(delivered == 26, "pending pair after copy or duplicate presentation");
    History simultaneous;
    for (Tick t = 0; t <= 481; ++t)
        simultaneous.write({t,0,t == 1 || t == 241});
    for (int lag : {240,480}) {
        const auto pair = simultaneous.read(lag);
        require(pair && !pair->before.support && pair->now.support && pair->now.tick == 481-lag,
                "simultaneous delayed contacts");
    }
    std::cout << "E4 three-tick contacts at 20/30/60/120/240 fps, wrap, reset and gap passed\n";
}

void check_storm() {
    Crest level;
    for (int i = 1; i <= 240; ++i)
        require(!level.step(i, 0, 0, 4, true), "spurious level event");
    require(!level.armed, "missing height check");
    auto climb = [](Crest &c, Tick first, int count, double speed) {
        for (int i = 0; i < count; ++i)
            require(!c.step(first + i, i*speed/240, (i+1)*speed/240, speed, true), "early event");
    };
    Crest c;
    climb(c, 1, 239, 3.005);
    require(!c.armed && !c.step(240, 3, 3, 0.2, true), "short climb");
    climb(c, 241, 240, 3.0);
    require(!c.armed, "speed equality");
    climb(c, 481, 240, 3.005);
    require(c.armed && c.step(721, 3.005, 3.006, 0.25, true), "level-off");
    const Tick ignition = c.fired;
    require(c.active, "inactive on ignition");
    Crest landed = c, missing = c, expiry = c;
    landed.step(ignition+1, 3, 3, 0, false);
    landed.step(ignition+2, 3, 3, 0, true);
    missing.step(ignition+2, 3, 3, 0, true);
    require(!landed.active && !missing.active && landed.fired == ignition &&
            missing.fired == ignition, "canceled event revived or cooldown lost");
    climb(expiry, ignition+1, 143, 4);
    require(expiry.active, "early expiry");
    expiry.step(ignition+144, 3, 3, 0, true);
    require(!expiry.active, "pulse exceeded lifetime");
    climb(c, ignition + 1, 1440, 4);
    require(!c.armed && c.streak == 0, "cooldown");
    climb(c, ignition + 1441, 239, 4);
    require(!c.armed, "old climb leaked through cooldown");
    require(!c.step(ignition + 1680, 3.98, 4, 4, true) && c.armed, "rearm");
    require(!c.step(ignition + 1681, 4, 4, 0, false) && !c.armed, "landing");
    c = {};
    climb(c, 1, 240, 4);
    require(!c.step(242, 4, 4, 0, true) && !c.armed, "gap ignition");
    climb(c, 243, 240, 4);
    require(!c.step(483, 4, 4, std::numeric_limits<double>::quiet_NaN(), true)
            && !c.armed, "invalid speed");
    for (int n : {1,2,6,8,32}) {
        const double a = opacity(2, n);
        require(near(1-a, std::exp(-2)) && near(0.8*a + 0.2*(1-a), 0.71879883, 1e-8),
                "integrated slab");
    }
    std::cout << "E5 climb, ignition, cooldown, invalidation and slab passed\n";
}
} // namespace

int main() {
    try {
        check_lens();
        check_bay();
        check_flock();
        check_replay();
        check_storm();
    } catch (const std::exception &error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
}
