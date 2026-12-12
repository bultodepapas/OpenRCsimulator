// UI-FS-07. Three separate flights. The camera pauses at the shader clock wrap.
#include "effect_reference.hpp"
#include <iostream>
#include <limits>

namespace {
using namespace effects;
constexpr Tick wrap = 1024 * 240;
constexpr double invalid = std::numeric_limits<double>::quiet_NaN();

void require(bool condition, const char *what) {
    if (!condition) throw std::runtime_error(what);
}

// k is an accepted tick relative to the pause. A fractional frame sees the previous
// endpoint until the next edge is due. The held pose uses the current endpoint.
template<class Flight>
void run(Flight flight, int fps) {
    int last = -720;
    for (int frame = 1; frame <= 11 * fps; ++frame) {
        const int k = frame * 240 / fps - 720;
        while (last < k) flight.step(++last);
        flight.draw(k, (frame * 240 % fps) / double(fps));
        if (frame == 3 * fps) {
            const Flight saved = flight;
            flight.interrupt();
            flight = saved;
            flight.draw(0, 1);
            flight.draw(0, 1); // another view of the held endpoint
        }
    }
}

struct Bird {
    Flock flock;
    int direction;
    void step(int k) {
        // Cross 35 degrees at -72, then roll level through 25 degrees at +61.
        const double bank = k < 0 ? std::clamp(35.125 + (k + 72) * 0.25, 0.0, 40.125)
                                 : std::max(40.125 - k * 0.25, 0.0);
        const double r = direction * bank * (3.141592653589793 / 180);
        const auto angle = bank_degrees(-std::sin(r), -std::cos(r));
        require(angle && std::abs(*angle - direction * bank) < 1e-10, "E3 signed bank");
        flock.step(*angle, true);
        draw(k, 1);
    }
    void draw(int k, double) const {
        using P = Flock::Phase;
        // 48 banked intervals, 86 ticks out, 86 home, 120 level.
        const P phase = k < -25 ? P::gather : k < 61 ? P::out : k < 147 ? P::returning
                        : k < 267 ? P::locked : P::gather;
        require(flock.phase == phase, "E3 phase");
        if (phase == P::out || phase == P::returning)
            require(flock.side == -direction && flock.count == (k < 61 ? k + 25 : k - 61),
                    "E3 panel or event age");
    }
    void interrupt() {
        require(!bank_degrees(0, 1) && !bank_degrees(0, -0.199) && bank_degrees(0, -0.2) &&
                !bank_degrees(invalid, -1), "E3 attitude validity");
        flock.step(0, false);
        require(flock.phase == Flock::Phase::gather && !flock.side, "E3 retired flock");
    }
};

struct Pilot {
    Replay replay;
    Tick origin;
    // Three short contacts. At k=0 the first inset lifts off as the second lands.
    static constexpr int source[] = {-480, -477, -243, -240, -206, -203};
    int seen[2]{};

    void step(int k) {
        const bool down = (k >= -480 && k < -477) || (k >= -243 && k < -240) ||
                          (k >= -206 && k < -203);
        require(replay.write({origin + k, down ? 0.0 : 0.05, down}), "E4 lost sample");
        if (!k) require(!replay.write({origin, invalid, false}), "E4 accepted duplicate");
    }
    void draw(int k, double fraction) {
        const int through = fraction == 1 ? k : k - 1;
        replay.present(origin + k, fraction, [&](Edge e) {
            require(e.lag == 240 || e.lag == 480, "E4 wrong layer");
            int &i = seen[e.lag / 240 - 1];
            require(i < 6 && e.due == origin + source[i] + e.lag && e.due <= origin + through &&
                    e.supported == (i % 2 == 0), "E4 spurious, early or incorrect edge");
            ++i;
        });
        for (int lag : {240, 480}) {
            const int i = seen[lag / 240 - 1];
            require(i == 6 || source[i] + lag > through, "E4 missed display deadline");
            if (k == 0) {
                const auto p = replay.read(lag);
                require(p && p->now.support == (lag == 480) && p->before.support != p->now.support,
                        "E4 restored bracket");
            }
        }
    }
    void interrupt() {
        Replay gap = replay, bad = replay;
        require(gap.write({origin + 2, 0, false}), "E4 gap seed");
        require(!bad.write({origin + 1, invalid, false}), "E4 invalid height");
        replay.reset();
        for (Replay *r : {&gap, &bad, &replay}) {
            require(!r->read(240) && !r->read(480), "E4 stale bracket");
            r->present(origin + 2, 1, [](Edge) { throw std::runtime_error("E4 stale edge"); });
        }
    }
};

void overflow() {
    Replay replay;
    // Both layers toggle every tick. Defer a pair at 481 and miss 12 more ticks.
    for (int t = 0; t <= 494; ++t) {
        require(replay.write({t, 0, t % 2 != 0}) == (t < 494), "E4 overflow boundary");
        if (t <= 481) replay.present(t, t == 481 ? 0.5 : 1, [](Edge) {});
    }
    replay.present(494, 1, [](Edge) { throw std::runtime_error("E4 partial overflow"); });
    for (int t = 495; t <= 735; ++t) {
        require(replay.write({t, 0, true}), "E4 recovery");
        require(bool(replay.read(240)) == (t == 735), "E4 recovery bracket");
    }
}

struct Storm {
    Crest crest;
    double height = 10;
    static constexpr int first = -12, second = first + 1681;
    void step(int k) {
        const double speed = k < -264 ? 0 : k < -24 ? 3.005 : k < first ? 0.5
                             : k == first || k >= second ? 0.25 : 4;
        const double before = height;
        height += speed / 240;
        const bool fired = crest.step(wrap + k, before, height, speed, true);
        require(fired == (k == first || k == second), "E5 ignition tick");
        require(crest.armed == ((k >= -25 && k < first) || k == second - 1), "E5 arming");
        draw(k, 1);
    }
    void draw(int k, double) const {
        const int ignition = k < second ? first : second;
        require(crest.active == (k >= ignition && k < ignition + 144), "E5 pulse lifetime");
        if (crest.active) require(crest.fired == wrap + ignition, "E5 pulse age");
    }
    void interrupt() {
        crest.cancel();
        require(!crest.active && crest.fired == wrap + first && crest.last == wrap,
                "E5 held restriction lost cooldown");
        for (int k = 1; k < second; ++k) {
            const double before = height;
            height += 4.0 / 240;
            require(!crest.step(wrap + k, before, height, 4, true) && !crest.active &&
                    crest.armed == (k == second - 1), "E5 canceled pulse or cooldown");
        }
        crest.cancel();
        require(!crest.armed && !crest.streak && !crest.step(wrap + second, height, height, 0, true),
                "E5 disabled crossing fired");
    }
};
} // namespace

int main() {
    try {
        for (int fps : {20, 30, 59, 60, 120, 360}) {
            for (int direction : {-1, 1}) run(Bird{{}, direction}, fps);
            run(Pilot{{}, wrap}, fps);
            run(Pilot{{}, (Tick{1} << 53) + 1}, fps);
            run(Storm{}, fps);
        }
        overflow();
        std::cout << "E3-E5 20/30/59/60/120/360 fps, hold, restore and interruptions passed\n";
    } catch (const std::exception &error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
}
