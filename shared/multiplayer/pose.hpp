// MP-PUB-01c. Detached presentation data shared by the relay and client.
#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>

namespace openrc::mp {

constexpr std::size_t header_size = 16;
constexpr std::size_t record_size = 48;
constexpr std::size_t max_records = 20;
constexpr std::size_t max_payload = header_size + max_records * record_size;
constexpr std::uint32_t room_lifetime_ms = 24 * 60 * 60 * 1000;

constexpr std::size_t capacity(std::size_t payload_limit) {
    if (payload_limit < header_size) return 0;
    if (payload_limit >= max_payload) return max_records;
    return (payload_limit - header_size) / record_size;
}

enum class Direction : std::uint8_t { upstream = 1, downstream = 2 };

struct Pose {
    std::uint32_t subject{}, epoch{}, sequence{}, capture_ms{}, tick{};
    std::array<double, 3> position_m{}; // Fixed datum O, NED.
    std::array<double, 4> attitude{};   // Body to NED, wxyz.
    std::optional<double> prop_rpm;
    std::array<std::optional<double>, 4> surface_deg{}; // Right, left, elevator, rudder.
    std::uint8_t tier{};
};

struct Group {
    Direction direction{};
    std::uint64_t room{};
    std::uint32_t number{};
    std::size_t count{};
    std::array<Pose, max_records> records{};
};

struct Datagram {
    std::array<std::uint8_t, max_payload> bytes{};
    std::size_t size{};
};

// Pass the negotiated QUIC application payload limit. Split batches before encoding.
// Absent animations use nullopt. Out-of-range prop speeds are omitted on send.
std::optional<Datagram> encode(const Group &group, std::size_t payload_limit);
std::optional<Group> decode(const std::uint8_t *data, std::size_t size, std::size_t payload_limit);

// One gate per authenticated seat. The reliable roster supplies the binding and
// approved model limits. Never construct a gate from a received datagram.
struct Seat {
    std::uint64_t connection_generation;
    std::uint64_t room;
    std::uint32_t subject;
    Direction direction;
    std::uint8_t animations; // Validity bits allowed for this installation.
    double max_speed_m_s;
    double max_turn_rad_s;
};

class PoseGate {
public:
    explicit PoseGate(Seat seat) : seat_(seat) {}

    // Only the ordered control path installs a baseline or closes an epoch.
    bool baseline(std::uint64_t generation, std::uint64_t room, Pose pose,
                  std::uint32_t now_ms, bool active);
    bool terminal(std::uint64_t generation, std::uint64_t room, Pose pose, std::uint32_t now_ms);
    // Group numbers are diagnostics. Judge each decoded record independently.
    bool motion(std::uint64_t generation, const Group &group, std::size_t index, std::uint32_t now_ms);
    void remove() { seat_.connection_generation = 0; last_.reset(); active_ = false; }
    const std::optional<Pose> &last() const { return last_; }
    bool active() const { return active_; }

private:
    bool allowed(std::uint64_t generation, std::uint64_t room, Pose &pose,
                 std::uint32_t now_ms, bool live) const;
    bool advances(const Pose &pose, bool terminal) const;

    Seat seat_;
    std::optional<Pose> last_;
    std::int64_t minimum_lead_{}; // milli-ticks since room origin, within this epoch
    bool active_ = false;
};

} // namespace openrc::mp
