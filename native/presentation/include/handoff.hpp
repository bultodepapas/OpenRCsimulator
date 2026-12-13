#pragma once

#include <array>
#include <cstdint>
#include <optional>
#include <span>

namespace shadows::session {

// Single-owner, bounded protocol for a detached actor with up to 64 logical parts.
// A bit belongs to the intact actor, a fragment, or neither after removal.
using Id = std::uint64_t;
enum class Kind { initialize, step, intervention, restore, reset };
struct Key {
    Id installation, run, branch, tick, operation;
    Kind kind;
    bool operator==(const Key&) const = default;
};
struct Census {
    Id intact, fragments;
    bool operator==(const Census&) const = default;
};
enum class Change { detach, remove };
struct Incident {
    Change change;
    Id part;
    bool operator==(const Incident&) const = default;
};
struct Record {
    Key key;
    Id cursor, ordinal;
    Incident incident;
    bool operator==(const Record&) const = default;
};
struct Display {
    Id pose, camera, light;
    double phase, aftermathSeconds;
    bool held;
    bool operator==(const Display&) const = default;
};
struct Stamp {
    Id epoch, sequence;
    bool operator==(const Stamp&) const = default;
};
struct Snapshot {
    Stamp stamp;
    Key accepted;
    Census census;
    Id highWater;
    Display display;
    bool operator==(const Snapshot&) const = default;
};
struct Retirement {
    bool retired;
    const Snapshot* retry;
};
class Handoff;
class Receipt {
public:
    Receipt(const Receipt&) = delete;
    Receipt& operator=(const Receipt&) = delete;
    bool incomplete() const { return incomplete_; }
    Id cursor() const { return cursor_; }

private:
    friend class Handoff;
    explicit Receipt(const Handoff* owner, Id epoch) : owner_(owner), epoch_(epoch) {}
    const Handoff* owner_;
    Id epoch_, cursor_{};
    bool incomplete_{};
};
enum class Result { accepted, duplicate, refused, stale, invalid };
enum class Update { reject, rebuild, contiguous };
enum class Delivery { current, available, expired, stale };

// Only the owner calls these methods. Retain a borrowed snapshot through the
// final GPU read and return its stamp to the owner after completion.
class Handoff {
public:
    static constexpr unsigned capacity = 4;
    Handoff() = default;
    Handoff(const Handoff&) = delete;
    Handoff& operator=(const Handoff&) = delete;

    Result checkpoint(bool accepted, Key key, Census census);
    Result commit(bool accepted, Key key, std::span<const Incident> incidents);
    bool present(Key accepted, Display display);
    const Snapshot* acquire();
    [[nodiscard]] Retirement release(Stamp stamp);
    bool current(Stamp stamp) const;
    Update update(Stamp stamp) const;
    bool queued(Stamp stamp);

    // One receipt per reader. It starts at the checkpoint and cannot outlive this owner.
    Receipt subscribe() const { return Receipt(this, stamp_.epoch); }
    Delivery next(Receipt& receipt, Record& record) const;
    bool acknowledge(Receipt& receipt, const Record& record) const;
    Id epoch() const { return stamp_.epoch; }
    Id skipped() const { return skipped_; }
    bool valid() const { return valid_; }

private:
    Stamp stamp_{}, queued_{};
    Key accepted_{};
    Census census_{};
    Id highWater_{}, skipped_{};
    bool valid_{};
    std::array<Record, capacity> journal_{};
    // A part can detach once and then retire once, even in the same transaction.
    static constexpr unsigned maxChanges = 2*64;
    struct Operation {
        Key key{};
        unsigned count{};
        std::array<Incident, maxChanges> incidents{};
    };
    std::array<Operation, capacity> history_{};
    std::array<std::optional<Snapshot>, 2> slots_{};
    std::optional<Snapshot> pending_;
    Result invalidate();
};
} // namespace shadows::session
