// UI-FS-07. Offline numeric references for detached, accepted samples only.
// One owner per aircraft and epoch. No scene objects or simulation dependencies.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <optional>
#include <stdexcept>

namespace effects {
using Tick = std::int64_t;

// E1. Signed source radius in units of the projected lip. The core has its own draw.
inline double source_radius(double r) {
    if (!(r >= 1 && std::isfinite(r))) throw std::domain_error("invalid annulus radius");
    if (r < 2) return 4.8 * (r - 4 / r);
    if (r >= 2.5) return r;
    const double t = 2 * (r - 2);
    return t * (4.8 + t * (-2.6 + 0.3 * t));
}

// Solve b(r) = -s without subtracting nearly equal roots.
inline std::optional<double> echo_radius(double s) {
    if (!(s >= 0 && s <= 14.4)) return std::nullopt;
    const double a = s / 4.8;
    return 8 / (std::hypot(a, 4.0) + a);
}

// Alternate inner branch. Each slope is db/dr, scaled to the segment in the cubic.
inline double wider_echo(double r) {
    if (!(r >= 1 && r < 2)) return source_radius(r);
    struct Knot { double x, y, slope; };
    constexpr Knot points[] = {{1, -14.4, 28}, {1.15, -10.4, 7},
                               {1.45, -8, 7}, {2, 0, 9.6}};
    const int i = r < 1.15 ? 0 : (r < 1.45 ? 1 : 2);
    const Knot a = points[i], b = points[i + 1];
    const double width = b.x - a.x;
    const double u = (r - a.x) / width, v = 1 - u;
    return v * v * ((1 + 2 * u) * a.y + u * width * a.slope)
         + u * u * ((1 + 2 * v) * b.y - v * width * b.slope);
}

// J = [a b; c d] is the center derivative in internal pixels per lip radius.
inline double minor_radius(double a, double b, double c, double d) {
    const double major = (std::hypot(a + d, c - b) + std::hypot(a - d, c + b)) / 2;
    return major > 0 ? std::abs(a * d - b * c) / major : 0;
}

inline bool lens_enabled(double pixels, bool previously_on, bool view_valid) {
    return view_valid && std::isfinite(pixels) && pixels >= (previously_on ? 24 : 32);
}

// E2. Integral from zero to x of the CDF of two independent uniform spans.
// Piecewise form avoids division by vanishing spans on axis-aligned cuts.
inline double integrated_area(double x, double a, double b) {
    if (x <= 0) return 0;
    if (x >= a + b) return x - (a + b) / 2;
    if (x < a) return x * x * x / (6 * a * b);
    if (x <= b) return (x * (x - a) / 2 + a * a / 6) / b;
    const double tail = a + b - x;
    return x - (a + b) / 2 + tail * tail * tail / (6 * a * b);
}

// Centered box. Pass |normal_i| * full side length_i in the same units as height.
// For non-unit normals scale height too. This is an oracle for a mesh clipper.
struct BoxCut {
    double a, b, c, radius;
    explicit BoxCut(std::array<double, 3> widths) {
        for (double w : widths)
            if (!(w >= 0 && std::isfinite(w))) throw std::domain_error("invalid span");
        std::sort(widths.begin(), widths.end());
        a = widths[0]; b = widths[1]; c = widths[2];
        radius = (a + b + c) / 2;
        if (!(c > 0 && std::isfinite(radius))) throw std::domain_error("invalid normal");
    }

    double fraction(double height) const {
        if (!std::isfinite(height)) throw std::domain_error("invalid height");
        const double x = radius - std::abs(height);
        if (x <= 0) return height > 0 ? 1 : 0;
        const double f = (integrated_area(x, a, b) - integrated_area(x - c, a, b)) / c;
        return height > 0 ? 1 - f : f;
    }

    double solve(double fill) const {
        if (!(fill >= 0 && fill <= 1)) throw std::domain_error("invalid fill");
        if (fill == 0 || fill == 1 || fill == 0.5) return (2 * fill - 1) * radius;
        double low = -radius, high = radius;
        for (int i = 0; i < 48; ++i) {
            const double mid = (low + high) / 2;
            if (fraction(mid) < fill) low = mid;
            else high = mid;
        }
        return (low + high) / 2;
    }
};

// Longitudinal half-fill fixture. Return the unconstrained rise at the forward end.
struct Surge {
    double angle = 0, rate = 0;

    double step(double braking_g) {
        constexpr double k = 3.141592653589793 / 0.360;
        const double w2 = 9.80665 * std::hypot(1.0, braking_g) * k * std::tanh(k * 0.060);
        rate += (w2 * (std::atan(braking_g) - angle) - 0.70 * std::sqrt(w2) * rate) / 240;
        angle += rate / 240;
        return 0.180 * std::tan(angle);
    }
};

// E3. World up in body right/down axes. An upright zero is a valid level frame.
inline std::optional<double> bank_degrees(double right, double down) {
    const double projection = std::hypot(right, down);
    if (!(down < 0 && projection >= 0.20 && projection <= 1.000001)) return std::nullopt;
    return std::atan2(-right, -down) * (180.0 / 3.141592653589793);
}

// Use this only to select a panel, never as the attitude validity flag.
inline int high_wing(double right, double down) {
    if (!bank_degrees(right, down)) return 0;
    return (right > 0) - (right < 0);
}

// Feed once per contiguous interval. Reset this object on an epoch change or gap.
// Signed roll is conventional (+right bank). side is the latched high panel.
struct Flock {
    enum class Phase { gather, out, returning, locked };
    Phase phase = Phase::gather;
    int side = 0, count = 0, turn_age = 0;

    void step(double bank_deg, bool valid_airborne) {
        if (!valid_airborne || !std::isfinite(bank_deg) || std::abs(bank_deg) >= 90) {
            *this = {};
            return;
        }
        const double bank = std::abs(bank_deg);
        const int high = bank_deg > 0 ? -1 : 1;
        switch (phase) {
        case Phase::gather:
            if (bank <= 35) { count = side = 0; break; }
            if (high != side) { side = high; count = 0; }
            if (++count == 48) { phase = Phase::out; count = 0; }
            break;
        case Phase::out:
            ++count;
            if (bank <= 25 || high != side || count >= 360) {
                phase = Phase::returning;
                turn_age = count;
                count = 0;
            }
            break;
        case Phase::returning:
            if (++count == std::min(turn_age, 96)) {
                phase = Phase::locked;
                count = side = 0;
            }
            break;
        case Phase::locked:
            count = bank < 8 ? count + 1 : 0;
            if (count == 120) *this = {};
            break;
        }
    }
};

// Position and derivative per tick in a coordinate frame moving with the wing.
// Apply per component. Return starts at the exact position and velocity at interruption.
struct Motion { double position, velocity; };

inline Motion peel(double age, double delay) {
    constexpr double duration = 40;
    const double u = std::clamp((age - delay) / duration, 0.0, 1.0);
    return {u * u * (3 - 2 * u), 6 * u * (1 - u) / duration};
}

inline Motion rejoin(Motion start, double age, double duration) {
    if (!(duration > 0)) throw std::domain_error("invalid return duration");
    const double u = std::clamp(age / duration, 0.0, 1.0);
    const double v = 1 - u;
    return {v * v * ((1 + 2 * u) * start.position + u * duration * start.velocity),
            -6 * u * v * start.position / duration + v * (1 - 3 * u) * start.velocity};
}

// E4. One sample per accepted tick. Consume the delayed pair at every write.
// This fixture retains only support and height. Clear at a new owner or epoch.
struct Sample { Tick tick = -1; double height = 0; bool support = false; };
struct Pair { Sample before, now; };

class History {
    static constexpr int slots = 482;
    std::array<Sample, slots> data{};
    Tick last = -1;
public:
    void reset() { data.fill(Sample{}); last = -1; }
    Tick latest() const { return last; }

    bool write(Sample s) {
        if (s.tick <= last) return false;
        if (!std::isfinite(s.height)) { reset(); last = s.tick; return false; }
        if (last >= 0 && s.tick - last != 1) reset();
        last = s.tick;
        data[last % slots] = s;
        return true;
    }

    std::optional<Pair> read(int lag) const {
        if ((lag != 240 && lag != 480) || last <= lag) return std::nullopt;
        const Tick t = last - lag;
        const Pair p{data[(t - 1) % slots], data[t % slots]};
        if (p.before.tick != t - 1 || p.now.tick != t) return std::nullopt;
        return p;
    }
};

// Per epoch, one support change per lag per tick. The owner handles discontinuities.
struct Edge { Tick due; int lag; bool supported; };
class Edges {
    std::array<Edge, 2 * (12 + 1)> pending{};
    std::size_t head = 0, size = 0;
public:
    // False asks the owner to drop continuity and rewarm both history and queue.
    bool push(Edge e) {
        if (size == pending.size() || (size && e.due < pending[(head+size-1)%pending.size()].due))
            return false;
        pending[(head+size)%pending.size()] = e;
        ++size;
        return true;
    }

    // Due ticks are integral. Compare with floor(t - 1 + fraction) without
    // converting a long session tick to floating point.
    template<class Deliver>
    void present(Tick t, double fraction, Deliver deliver) {
        if (t < 0 || !(fraction >= 0 && fraction <= 1)) throw std::domain_error("bad display clock");
        const Tick through = fraction == 1 ? t : t - 1;
        while (size && pending[head].due <= through) {
            deliver(pending[head]);
            head = (head+1)%pending.size();
            --size;
        }
    }
};

// A discontinuity invalidates both the pose ring and any undelivered edges.
// An older or duplicate stamp cannot alter either. Reset on a new epoch.
class Replay {
    History history;
    Edges edges;
public:
    void reset() { history.reset(); edges = {}; }
    std::optional<Pair> read(int lag) const { return history.read(lag); }

    bool write(Sample s) {
        const Tick previous = history.latest();
        if (s.tick <= previous) return false;
        if (previous >= 0 && s.tick - previous != 1) edges = {};
        if (!history.write(s)) { edges = {}; return false; }
        for (int lag : {240, 480}) {
            const auto p = history.read(lag);
            if (p && p->before.support != p->now.support &&
                !edges.push({s.tick, lag, p->now.support})) {
                reset();
                history.write(s); // seed fresh continuity, keep the latest stamp
                return false;
            }
        }
        return true;
    }

    template<class Deliver>
    void present(Tick t, double fraction, Deliver deliver) {
        edges.present(t, fraction, deliver);
    }
};

// E5. Feed an interval ending at t. The first eligible climb interval starts
// at ignition + 1440. Landing or missing evidence cancels arming, preserving cooldown.
struct Crest {
    Tick last = -1;
    Tick fired = -1;
    int streak = 0;
    bool armed = false;
    bool active = false;
    double base = 0;
    double previous_speed = 0;

    // A paused policy change can suppress an event without advancing the clock.
    void cancel() { active = false; streak = 0; armed = false; }

    bool step(Tick t, double height_before, double height, double speed_up, bool airborne) {
        if (t <= last || t < 1) return false;
        const bool gap = last >= 0 && t - last != 1;
        last = t;
        if (gap || !airborne || !std::isfinite(height_before) || !std::isfinite(height) ||
            !std::isfinite(speed_up)) {
            cancel();
            return false;
        }
        if (fired >= 0 && t - fired >= 144) active = false;
        if (fired >= 0 && t - fired <= 1440) return false;
        if (armed && previous_speed > 0.25 && speed_up <= 0.25) {
            fired = t; armed = false; streak = 0; active = true;
            return true;
        }
        previous_speed = speed_up;
        if (!armed) {
            if (speed_up > 3) {
                if (streak == 0) base = height_before;
                streak = std::min(streak + 1, 240);
                armed = streak == 240 && height - base >= 3;
            } else streak = 0;
        }
        return false;
    }
};

inline double opacity(double optical_depth, int steps) {
    if (!(std::isfinite(optical_depth) && optical_depth >= 0 && steps > 0))
        throw std::domain_error("invalid slab");
    const double alpha = -std::expm1(-optical_depth / steps);
    double coverage = 0;
    for (int i = 0; i < steps; ++i) coverage += (1 - coverage) * alpha;
    return coverage;
}
} // namespace effects
