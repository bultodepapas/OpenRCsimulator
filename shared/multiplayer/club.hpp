// MP-PUB-02. One private Club room per relay.
#pragma once
#include "lifecycle.hpp"
#include "wire.hpp"
#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <stdexcept>
#include <string_view>

namespace openrc::mp::club {
using namespace std::chrono;
using wire::get;
using wire::put;

constexpr std::string_view manifest = "30adaf155c45f43d365dab20e9fcf61ecca4f0be8eac28a168818af3def4a12e";
constexpr uint32_t timeout = 5000;
inline constexpr uint32_t retire_delay_ms = 250;

inline void check(bool ok, const char *reason) {
    if (!ok) throw std::runtime_error(reason);
}

// After a reliable send on an otherwise quiet path, give QUIC up to
// three opportunities to detect loss. Never catch up after a stall.
struct AckProbes {
    uint32_t next = 10;
    bool due(uint32_t age_ms) {
        if (age_ms < next || age_ms >= 40) return false;
        next = age_ms + 10;
        return true;
    }
};

// The server owns the loading deadline. Heartbeats keep the path alive,
// but only a later preparation milestone can extend the lease, once.
struct LoadingLease {
    uint32_t start{}, stage{}, duration = 90000;
    bool valid(uint32_t now) const { return now >= start && now - start < duration; }
    bool progress(uint32_t next, uint32_t now) {
        if (!valid(now) || next <= stage || next > 255) return false;
        if (stage && now - start >= 45000) duration = 150000;
        stage = next;
        return true;
    }
};

inline int64_t micros() {
    return duration_cast<microseconds>(steady_clock::now().time_since_epoch()).count();
}

// Explicitly synchronized test sites only. A round trip cannot identify
// constant one-way delay bias. Never infer UTC quality from low jitter.
inline bool utc_requested() {
    const char *value = std::getenv("OPENRC_CLUB_CLOCK");
    if (!value || !*value || std::string_view(value) == "probes") return false;
    check(std::string_view(value) == "utc", "Unknown Club clock mode");
    return true;
}

// Cross-sample on the worker only. Keep absolute time on this machine.
// A minute of phase resolves the ambiguity for any accepted RTT (<=160ms).
class UtcBridge {
    std::optional<int64_t> previous_;
    std::optional<int64_t> room_origin_;
    int64_t last_{};
public:
    static constexpr int64_t period = 60000000;
    static int64_t difference(int64_t delta) {
        delta %= period;
        if (delta > period / 2) delta -= period;
        if (delta < -period / 2) delta += period;
        return delta;
    }
    uint32_t sample(int64_t elapsed, int64_t wall, bool relay = false) {
        auto base = wall - elapsed;
        check(elapsed >= last_ && (!previous_ ||
              std::abs(base - *previous_) <= 1000 + (elapsed - last_) / 1000),
              "UTC clock changed, rejoin required");
        previous_ = base;
        last_ = elapsed;
        // All pilots subtract the same origin while it tracks the relay.
        // Check the raw reading for jumps before filtering or wrapping it.
        if (relay) {
            if (!room_origin_ || std::abs(base - *room_origin_) > 200) room_origin_ = base;
            base = *room_origin_;
        }
        return uint32_t((base % period + period) % period);
    }
    uint32_t phase(int64_t origin, bool relay = false) {
        for (int tries = 0; tries < 3; ++tries) {
            const auto before = micros();
            const auto wall = duration_cast<microseconds>(system_clock::now().time_since_epoch()).count();
            const auto after = micros();
            if (after - before <= 40)
                return sample(before - origin + (after - before) / 2, wall, relay);
        }
        throw std::runtime_error("UTC cross-sample unavailable");
    }
};

// HELLO has the ASCII manifest instead of a room. The other envelopes have
// a nonzero room, ID and one u32 parameter. A probe carries three u32 times.
enum Type : uint8_t { hello = 1, welcome, ping, pong, begin, member, end, installed, admitted, loading,
                      utc_ping, utc_pong };

inline Frame envelope(Type type, uint32_t id, uint64_t room, uint32_t value = 0,
                      uint32_t received = 0, uint32_t sent = 0, uint32_t phase = 0) {
    Frame frame;
    frame.size = type == hello ? 72 : type == utc_pong ? 32 :
                 (type == ping || type == pong || type == utc_ping ? 28 : 20);
    auto *out = frame.bytes.data();
    put(out, frame.size - 2, 2);
    out[2] = type;
    out[3] = 1;
    put(out + 4, id, 4);
    if (type == hello) {
        std::copy(manifest.begin(), manifest.end(), out + 8);
    } else {
        put(out + 8, room, 8);
        put(out + 16, value, 4);
        if (frame.size >= 28) {
            put(out + 20, received, 4);
            put(out + 24, sent, 4);
            if (type == utc_pong) put(out + 28, phase, 4);
        }
    }
    return frame;
}

struct Message {
    uint8_t type{};
    uint32_t id{}, value{}, received{}, sent{}, phase{};
    uint64_t room{};
    std::optional<Control> control;
};

inline Message parse(const Frame &frame, Direction direction) {
    const auto *p = frame.bytes.data();
    check(frame.size >= 8 && frame.size <= frame.bytes.size() && get(p, 2) + 2 == frame.size &&
          p[3] == 1 && get(p + 4, 4), "Invalid stream header");
    Message m;
    m.type = p[2];
    m.id = uint32_t(get(p + 4, 4));
    if (m.type == hello) {
        check(direction == Direction::upstream && frame.size == 72 && m.id == 1 &&
              std::equal(manifest.begin(), manifest.end(), p + 8), "Incompatible Club manifest");
        return m;
    }
    check(frame.size >= 20 && get(p + 8, 8), "Missing room");
    m.room = get(p + 8, 8);
    if (m.type >= uint8_t(Kind::proposal)) {
        m.control = decode_control(direction, p, frame.size);
        check(bool(m.control), "Invalid lifecycle message");
        return m;
    }
    const bool request = m.type == ping || m.type == utc_ping;
    const bool upstream = request || m.type == installed || m.type == loading;
    check(m.type >= welcome && m.type <= utc_pong && upstream == (direction == Direction::upstream),
          "Unexpected control direction");
    const bool probe = request || m.type == pong || m.type == utc_pong;
    check(frame.size == (m.type == utc_pong ? 32u : probe ? 28u : 20u), "Invalid envelope size");
    m.value = uint32_t(get(p + 16, 4));
    if (probe) {
        m.received = uint32_t(get(p + 20, 4));
        m.sent = uint32_t(get(p + 24, 4));
        check(m.value < room_lifetime_ms && m.received <= m.sent && m.sent < room_lifetime_ms &&
              (!request || !m.sent), "Invalid probe");
        if (m.type == utc_pong) {
            m.phase = uint32_t(get(p + 28, 4));
            check(m.phase < UtcBridge::period, "Invalid clock phase");
        }
    }
    return m;
}

// Exceptions retire the connection. Never resynchronize a failed stream.
struct Stream {
    Frame frame;
    uint32_t started{};
    void check_time(uint32_t now) const {
        check(!frame.size || now - started < timeout, "Partial frame timeout");
    }
    template<typename Handler>
    void read(const uint8_t *bytes, size_t count, Direction direction, uint32_t now, Handler handle) {
        check_time(now);
        for (size_t i = 0; i < count; ++i) {
            if (!frame.size) started = now;
            frame.bytes[frame.size++] = bytes[i];
            if (frame.size < 2) continue;
            auto length = get(frame.bytes.data(), 2) + 2;
            check(length >= 8 && length <= frame.bytes.size(), "Invalid control length");
            if (frame.size == length) {
                handle(parse(frame, direction));
                frame.size = 0;
            }
        }
    }
};

// Each exchange bounds room minus local time between t2-t3 and t1-t0.
// Queueing widens one or both sides. The shortest forward and return
// paths need not occur on the same round trip.
class Clock {
    struct Sample {
        int64_t lower, upper;
        uint32_t received;
        int64_t rtt() const { return upper - lower; }
        int64_t midpoint_us() const { return (upper + lower) * 500; }
    };
    // More chances to observe both propagation floors without retaining
    // old path conditions for longer than the original 32 second window.
    std::array<Sample, 96> recent_{};
    bool dense_probes_{};
    size_t count_{};
    int64_t offset_{}, target_{}, spread_{}, lower_{}, upper_{};
    bool ready_{};
    std::optional<uint32_t> relay_phase_;
    bool phase_changed_{};
    int64_t max_mapping_error_{};
    uint32_t last_{}, updated_{};
public:
    bool ready() const { return ready_; }
    int64_t offset() const { return offset_; }
    int64_t spread_usec() const { return spread_; }
    // Feasible error radius over the recent probe window, assuming fixed
    // offset. Unlike midpoint variation this includes static path bias.
    int64_t probe_radius_usec() const {
        return std::max(offset_ - lower_, upper_ - offset_);
    }
    int64_t slew_remaining_usec() const { return std::abs(target_ - offset_); }
    // Only claim a common reference if *every* synchronized mapping
    // used it, including before a missed or delayed presentation poll.
    int64_t stable_phase_usec() const {
        return relay_phase_ && !phase_changed_ ? int64_t(*relay_phase_) : -1;
    }
    int64_t max_mapping_error_usec() const { return max_mapping_error_; }
    void measure_mapping(uint32_t local_phase) {
        if (!relay_phase_) return;
        const auto error = int64_t(local_phase) - *relay_phase_ - offset_;
        max_mapping_error_ = std::max(max_mapping_error_, std::abs(UtcBridge::difference(error)));
    }
    uint32_t probe_interval_ms() const {
        if (count_ < 3) return 25;
        if (dense_probes_) return count_ < recent_.size() ? 125 : 333;
        return count_ < 32 ? 125 : 1000;
    }
    struct Reference { uint32_t local, relay; };
    void observe(uint32_t t0, uint32_t t1, uint32_t t2, uint32_t t3,
                 std::optional<Reference> reference = std::nullopt) {
        check(t3 >= t0 && t2 >= t1 && t3 - t0 >= t2 - t1 && t3 < room_lifetime_ms &&
              t2 < room_lifetime_ms, "Invalid clock exchange");
        auto rtt = (t3 - t0) - (t2 - t1);
        // The two-hop trial gives each probe leg 30–70 ms. Exclude
        // retransmission outliers without censoring normal high jitter.
        if (rtt > 160) return;
        const Sample sample{int64_t(t2) - t3, int64_t(t1) - t0, t3};
        check(!count_ || std::abs(sample.midpoint_us() - offset_) <= 100000,
              "Room clock jumped, rejoin required");
        recent_[count_ % recent_.size()] = sample;
        ++count_;
        auto bounds = sample, best = sample;
        int64_t low = sample.midpoint_us(), high = low;
        for (size_t i = 0; i < std::min(count_, recent_.size()); ++i) {
            const auto &s = recent_[i];
            if (t3 - s.received >= 32000) continue;
            if (s.rtt() < best.rtt()) best = s;
            bounds.lower = std::max(bounds.lower, s.lower);
            bounds.upper = std::min(bounds.upper, s.upper);
            low = std::min(low, s.midpoint_us());
            high = std::max(high, s.midpoint_us());
        }
        spread_ = high - low;
        // Keep the low-latency path on a single exchange. Millisecond
        // rounding and drift can dominate or even separate tight bounds.
        const bool nearby = best.rtt() <= 10;
        dense_probes_ = !nearby && !reference;
        if (bounds.lower > bounds.upper) bounds = best;
        lower_ = bounds.lower * 1000 - 1000;
        upper_ = bounds.upper * 1000 + 1000;
        target_ = (nearby ? best : bounds).midpoint_us();
        if (reference) {
            // Map the difference of origin phases to the minute selected
            // by the ordinary probes. Neither host sends an absolute epoch.
            const auto delta = int64_t(reference->local) - reference->relay;
            target_ += UtcBridge::difference(delta - target_);
            // Keep the original exchange guards, including the 1 ms
            // quantization allowance and up to 200 us of relay drift.
            // Consistency with causality cannot prove that assumption.
            check(target_ >= sample.lower * 1000 - 3500 && target_ <= sample.upper * 1000 + 3500 &&
                  (!ready_ || std::abs(target_ - offset_) <= 5000),
                  "UTC inconsistent with Club probes, rejoin required");
        }
        if (!ready_) {
            offset_ = target_;
            ready_ = count_ >= 16 || (count_ >= 3 && nearby);
        }
        if (ready_ && reference) {
            if (relay_phase_ && *relay_phase_ != reference->relay) phase_changed_ = true;
            relay_phase_ = reference->relay;
            measure_mapping(reference->local);
        }
        last_ = t3;
    }
    uint32_t advance(uint32_t local) {
        check(local >= updated_ && local < room_lifetime_ms && local - last_ < timeout, "Room clock expired");
        const int64_t step = local - updated_; // at most one millisecond per second
        offset_ += std::clamp(target_ - offset_, -step, step);
        updated_ = local;
        if (!ready()) return 0;
        const int64_t now = (int64_t(local) * 1000 + offset_) / 1000;
        check(now >= 0 && now < room_lifetime_ms, "Room clock outside lifetime");
        return uint32_t(now);
    }
};

// Both installed Stiks require all five animation channels.
inline bool complete(const Pose &pose) {
    return pose.prop_rpm && std::all_of(pose.surface_deg.begin(), pose.surface_deg.end(),
                                       [](const auto &v) { return v.has_value(); });
}

inline Seat seat(uint64_t room, uint32_t subject, Direction direction) {
    // One owner per connection. Reusing a slot requires a new, never-reused
    // subject, lifecycle and authenticated transport.
    return Seat{1, room, subject, direction, 31, 100, 12};
}
} // namespace openrc::mp::club
