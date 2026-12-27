// MP-PUB-01c. Single-subject reliable state on the ordered control stream.
#pragma once
#include "pose.hpp"

namespace openrc::mp {

enum class Kind : std::uint8_t { proposal = 16, state, applied, remove };
enum class Status : std::uint8_t { held = 1, active, crashed };
enum class Action : std::uint8_t { ready = 1, resume, reset, hold, crash, snapshot };

struct Control {
    Kind kind{};
    std::uint32_t id{}; // Request number on a proposal, revision otherwise.
    std::uint64_t room{};
    std::uint32_t previous_epoch{}, request{};
    std::uint8_t aircraft{}, paint{};
    Status status{};
    Action action{};
    Pose pose{}; // Only subject and epoch are present on applied and remove.
};

struct Frame {
    std::array<std::uint8_t, 28 + record_size> bytes{};
    std::size_t size{};
};

std::optional<Frame> encode_control(const Control &message);
std::optional<Control> decode_control(Direction from, const std::uint8_t *bytes, std::size_t size);

// Feed stream bytes in order. Call poll even when no bytes arrive. An invalid
// frame or timeout poisons this stream, never scan ahead for a new header.
class ControlStream {
public:
    enum class Result { partial, complete, invalid };
    explicit ControlStream(Direction direction) : direction_(direction) {}
    Result push(std::uint8_t byte, std::uint64_t now_ms, Control &out);
    bool poll(std::uint64_t now_ms);
    bool finished() const { return valid_ && !frame_.size; }

private:
    Direction direction_;
    Frame frame_{};
    bool valid_ = true;
    std::uint64_t started_ms_{};
    std::size_t expected_{};
};

struct Receipt {
    Control reply; // Send to the requester even on retry.
    bool changed; // Broadcast or update the model only once.
};

// One instance per authoritative seat on the relay or roster entry on the
// viewer. The connection owner assigns the generation and checks the roster.
class Lifecycle {
public:
    Lifecycle(Seat seat, std::uint8_t aircraft) : seat_(seat), aircraft_(aircraft), gate_(seat) {}
    // Relay supplies the next available room revision. Consume it on change only.
    std::optional<Receipt> propose(std::uint64_t generation, const Control &proposal,
                                   std::uint32_t revision, std::uint32_t now_ms);
    std::optional<Receipt> apply(std::uint64_t generation, const Control &event, std::uint32_t now_ms);
    bool motion(std::uint64_t generation, const Group &group, std::size_t index, std::uint32_t now_ms) {
        return gate_.motion(generation, group, index, now_ms);
    }
    std::optional<Control> snapshot(std::uint32_t revision) const;
    const std::optional<Pose> &last() const { return gate_.last(); }
    Status status() const { return status_; }

private:
    bool commit(std::uint64_t generation, const Control &event, std::uint32_t now_ms);
    bool matches(std::uint64_t generation, const Control &message, std::uint32_t now_ms) const;
    std::optional<Receipt> retry(const Control &message) const;
    Seat seat_;
    std::uint8_t aircraft_;
    PoseGate gate_;
    Status status_{};
    Control prior_{};
    Control reply_{};
    std::uint32_t revision_{};
    bool retired_ = false;
};

bool acknowledges(std::uint64_t generation, std::uint64_t expected_generation,
                  const Control &ack, const Control &pending);

// Pilot-side mailbox for one admission. Motion can be replaced at any time.
// The caller keeps subsequent ordered boundaries until begin() succeeds,
// or retires this binding on overload. No dependency on a simulation clock.
class Publisher {
public:
    Publisher(Seat seat, std::uint8_t aircraft);
    bool begin(Action action, Pose observation);
    const std::optional<Control> &pending() const { return pending_; }
    // A redundant relay acceptance can release motion only. The ordered
    // event must still match before advancing the lifecycle or sending APPLIED.
    bool grant_motion(std::uint64_t generation, const Control &event, std::uint32_t now_ms);
    bool motion_granted() const { return grant_.has_value(); }
    bool confirm(std::uint64_t generation, const Control &event, std::uint32_t now_ms);
    bool observe(Pose observation);
    std::optional<Pose> take_motion();

private:
    Seat seat_;
    std::uint8_t aircraft_;
    Lifecycle accepted_;
    std::uint32_t request_{}, sequence_{}, observed_tick_{}, observed_ms_{};
    std::optional<Control> pending_, terminal_, grant_;
    std::optional<Pose> latest_;
};

} // namespace openrc::mp
