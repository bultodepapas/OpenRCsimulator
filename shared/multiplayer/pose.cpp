#include "wire.hpp"

#include <algorithm>
#include <cmath>
#include <numeric>

namespace openrc::mp {
namespace {

using wire::Byte;
using wire::get;
using wire::put;

std::int64_t get_signed(const Byte *in, unsigned width) {
    const std::int64_t value = static_cast<std::int64_t>(get(in, width));
    const std::int64_t range = std::int64_t{1} << (8 * width);
    return value >= range / 2 ? value - range : value;
}

bool valid_header(const Group &group, std::size_t limit) {
    if (!group.room || !group.number || !group.count || group.count > capacity(limit)) return false;
    return group.direction == Direction::downstream ||
           (group.direction == Direction::upstream && group.count == 1);
}

std::int64_t lead(const Pose &p) {
    return std::int64_t(p.tick) * 1000 - std::int64_t(p.capture_ms) * 240;
}

Byte validity(const Pose &pose) {
    Byte mask = pose.prop_rpm ? 1 : 0;
    for (unsigned i = 0; i < 4; ++i) {
        if (pose.surface_deg[i]) mask |= static_cast<Byte>(2u << i);
    }
    return mask;
}

bool validate(Pose &pose, Direction direction) {
    if (!pose.subject || !pose.epoch || !pose.sequence || pose.capture_ms >= room_lifetime_ms ||
        pose.tier > 2 || (direction == Direction::upstream && pose.tier)) return false;
    // Trial outer guard from the 40 km square Club ground. A tighter model
    // envelope still needs field and maneuver qualification.
    for (double v : pose.position_m) {
        if (!std::isfinite(v) || std::abs(v) > 20000.0) return false;
    }
    auto &q = pose.attitude;
    const double norm = std::sqrt(std::inner_product(q.begin(), q.end(), q.begin(), 0.0));
    if (!(norm >= 0.999 && norm <= 1.001)) return false;
    for (double &v : q) v /= norm;
    if (pose.prop_rpm && !(*pose.prop_rpm >= 0 && *pose.prop_rpm <= 65535)) return false;
    for (auto deflection : pose.surface_deg) {
        if (deflection && !(std::abs(*deflection) <= 63.5)) return false;
    }
    return true;
}

// validate() establishes each scaled range before rounding. For negative
// numbers put() writes the low bytes of the standard unsigned conversion.
std::uint64_t quantize(double scaled) {
    return static_cast<std::uint64_t>(std::lround(scaled));
}

} // namespace

bool wire::write_record(Byte *out, Pose pose, Direction direction) {
    if (pose.prop_rpm && !std::isfinite(*pose.prop_rpm)) return false;
    if (pose.prop_rpm && (*pose.prop_rpm < 0 || *pose.prop_rpm > 65535)) pose.prop_rpm.reset();
    if (!validate(pose, direction)) return false;
    put(out, pose.subject, 4);
    put(out + 4, pose.epoch, 4);
    put(out + 8, pose.sequence, 4);
    put(out + 12, pose.capture_ms, 4);
    put(out + 16, pose.tick, 4);
    for (unsigned i = 0; i < 3; ++i)
        put(out + 20 + 4 * i, quantize(pose.position_m[i] * 1000), 4);
    for (unsigned i = 0; i < 4; ++i) {
        put(out + 32 + 2 * i, quantize(pose.attitude[i] * 32767), 2);
        put(out + 42 + i, quantize(pose.surface_deg[i].value_or(0) * 2), 1);
    }
    put(out + 40, quantize(pose.prop_rpm.value_or(0)), 2);
    out[46] = validity(pose);
    out[47] = pose.tier;
    return true;
}

bool wire::read_record(const Byte *in, Pose &pose, Direction direction) {
    const Byte mask = in[46];
    if (mask > 31) return false;
    pose.subject = static_cast<std::uint32_t>(get(in, 4));
    pose.epoch = static_cast<std::uint32_t>(get(in + 4, 4));
    pose.sequence = static_cast<std::uint32_t>(get(in + 8, 4));
    pose.capture_ms = static_cast<std::uint32_t>(get(in + 12, 4));
    pose.tick = static_cast<std::uint32_t>(get(in + 16, 4));
    for (unsigned i = 0; i < 3; ++i)
        pose.position_m[i] = static_cast<double>(get_signed(in + 20 + 4 * i, 4)) / 1000;
    for (unsigned i = 0; i < 4; ++i) {
        const auto component = get_signed(in + 32 + 2 * i, 2);
        if (component == -32768 || in[42 + i] == 128) return false;
        pose.attitude[i] = static_cast<double>(component) / 32767;
        if (mask & (2u << i)) pose.surface_deg[i] = static_cast<double>(get_signed(in + 42 + i, 1)) / 2;
        else if (in[42 + i]) return false;
    }
    const auto rpm = get(in + 40, 2);
    if (mask & 1) pose.prop_rpm = static_cast<double>(rpm);
    else if (rpm) return false;
    pose.tier = in[47];
    return validate(pose, direction);
}

std::optional<Datagram> encode(const Group &group, std::size_t payload_limit) {
    if (!valid_header(group, payload_limit)) return std::nullopt;
    Datagram packet;
    packet.size = header_size + group.count * record_size;
    auto out = packet.bytes.data();
    out[0] = 1;
    out[1] = static_cast<Byte>(group.direction);
    out[2] = static_cast<Byte>(group.count);
    out[3] = 0;
    put(out + 4, group.room, 8);
    put(out + 12, group.number, 4);
    for (std::size_t i = 0; i < group.count; ++i) {
        if (!wire::write_record(out + header_size + record_size * i, group.records[i], group.direction))
            return std::nullopt;
    }
    return packet;
}

std::optional<Group> decode(const Byte *data, std::size_t size, std::size_t payload_limit) {
    if (!data || size < header_size || size > payload_limit || size > max_payload ||
        data[0] != 1 || data[3] != 0 || size != header_size + data[2] * record_size)
        return std::nullopt;
    Group group{static_cast<Direction>(data[1]), get(data + 4, 8),
                static_cast<std::uint32_t>(get(data + 12, 4)), data[2]};
    if (!valid_header(group, payload_limit)) return std::nullopt;
    for (std::size_t i = 0; i < group.count; ++i) {
        if (!wire::read_record(data + header_size + record_size * i, group.records[i], group.direction))
            return std::nullopt;
    }
    return group;
}

bool PoseGate::allowed(std::uint64_t generation, std::uint64_t room, Pose &pose,
                       std::uint32_t now_ms, bool live) const {
    // Trial live clock bounds follow the earlier LAN skew fixtures. A reliable
    // frozen sample can be older than the viewer's connection.
    return generation && generation == seat_.connection_generation && room && room == seat_.room &&
           pose.subject == seat_.subject && now_ms < room_lifetime_ms &&
           pose.capture_ms <= now_ms + 100 && (!live || pose.capture_ms + 1000 >= now_ms) &&
           (seat_.direction == Direction::upstream || seat_.direction == Direction::downstream) &&
           std::isfinite(seat_.max_speed_m_s) && seat_.max_speed_m_s > 0 &&
           std::isfinite(seat_.max_turn_rad_s) && seat_.max_turn_rad_s > 0 &&
           !(validity(pose) & ~seat_.animations) && validate(pose, seat_.direction);
}

bool PoseGate::advances(const Pose &pose, bool terminal) const {
    const Pose &prev = *last_;
    if (pose.epoch != prev.epoch || pose.capture_ms < prev.capture_ms || pose.tick < prev.tick)
        return false;
    const double dot = std::inner_product(pose.attitude.begin(), pose.attitude.end(),
                                          prev.attitude.begin(), 0.0);
    if (pose.tick == prev.tick) {
        // A terminal receipt may repeat a final observation, never move it.
        return terminal && pose.sequence >= prev.sequence && pose.capture_ms == prev.capture_ms &&
               pose.position_m == prev.position_m && std::abs(dot) >= 1.0 - 1e-14 &&
               pose.prop_rpm == prev.prop_rpm && pose.surface_deg == prev.surface_deg;
    }
    if (pose.sequence <= prev.sequence || (!terminal && pose.capture_ms == prev.capture_ms)) return false;
    // At most 250 ms of catch-up from ANY earlier observation in this epoch.
    // Repeating the allowance per packet can strand a viewer after packet loss.
    if (lead(pose) - minimum_lead_ > 250 * 240) return false;
    const double seconds = (pose.tick - prev.tick) / 240.0;
    const auto &p = pose.position_m;
    const auto &q = prev.position_m;
    const double distance = std::hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2]);
    const double angle = 2 * std::acos(std::min(1.0, std::abs(dot)));
    return distance <= seconds * seat_.max_speed_m_s + 0.002 &&
           angle <= seconds * seat_.max_turn_rad_s + 0.00013;
}

bool PoseGate::baseline(std::uint64_t generation, std::uint64_t room, Pose pose,
                        std::uint32_t now_ms, bool active) {
    if (!allowed(generation, room, pose, now_ms, active) ||
        (last_ && (pose.epoch <= last_->epoch || pose.capture_ms < last_->capture_ms))) return false;
    last_ = pose;
    minimum_lead_ = lead(pose);
    active_ = active;
    return true;
}

bool PoseGate::terminal(std::uint64_t generation, std::uint64_t room, Pose pose, std::uint32_t now_ms) {
    if (!active_ || !allowed(generation, room, pose, now_ms, false) || !advances(pose, true)) return false;
    last_ = pose;
    active_ = false;
    return true;
}

bool PoseGate::motion(std::uint64_t generation, const Group &group, std::size_t index, std::uint32_t now_ms) {
    if (!active_ || !valid_header(group, max_payload) || group.direction != seat_.direction ||
        index >= group.count) return false;
    Pose pose = group.records[index];
    if (!allowed(generation, group.room, pose, now_ms, true) || !advances(pose, false)) return false;
    minimum_lead_ = std::min(minimum_lead_, lead(pose));
    last_ = pose;
    return true;
}

} // namespace openrc::mp
