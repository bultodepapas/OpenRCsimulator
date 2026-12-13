#include "handoff.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <limits>

namespace shadows::session {
namespace {
constexpr Id maximum = std::numeric_limits<Id>::max();
bool same_branch(Key a, Key b) {
    return a.installation == b.installation && a.run == b.run && a.branch == b.branch;
}
}

Result Handoff::invalidate() {
    valid_ = false;
    pending_.reset();
    return Result::invalid;
}

Result Handoff::checkpoint(bool accepted, Key key, Census census) {
    if (!accepted) return Result::refused;
    if (!key.installation || !key.run || !key.branch || !key.operation ||
        (census.intact & census.fragments) || stamp_.epoch == maximum) return Result::invalid;
    if (!stamp_.epoch) {
        if (key.kind != Kind::initialize) return Result::invalid;
    } else if (key.kind == Kind::restore) {
        if (key.installation != accepted_.installation || key.run != accepted_.run ||
            key.branch <= accepted_.branch) return Result::stale;
    } else if (key.kind == Kind::reset) {
        if (key.installation < accepted_.installation ||
            (key.installation == accepted_.installation && key.run <= accepted_.run)) return Result::stale;
    } else {
        return Result::invalid;
    }
    // Old leases survive a branch transition. An old completion can only retire its own slot.
    stamp_ = {stamp_.epoch+1, 0};
    accepted_ = key;
    census_ = census;
    highWater_ = 0;
    history_ = {};
    journal_ = {};
    if (pending_) ++skipped_;
    pending_.reset();
    valid_ = true;
    return Result::accepted;
}

Result Handoff::commit(bool accepted, Key key, std::span<const Incident> incidents) {
    if (!accepted) return Result::refused;
    if (!valid_) return Result::invalid;
    if (!same_branch(key, accepted_)) return Result::stale;
    auto& entry = history_[key.operation % capacity];
    if (key.operation <= accepted_.operation) {
        if (key == entry.key && entry.count == incidents.size() &&
            std::equal(incidents.begin(), incidents.end(), entry.incidents.begin()))
            return Result::duplicate;
        return invalidate();
    }
    const bool step = key.kind == Kind::step && accepted_.tick != maximum && key.tick == accepted_.tick+1;
    const bool edit = key.kind == Kind::intervention && key.tick == accepted_.tick;
    if ((!step && !edit) || key.operation != accepted_.operation+1 ||
        incidents.size() > maxChanges || highWater_ > maximum-incidents.size()) return invalidate();

    auto candidate = census_;
    for (const auto& event : incidents) {
        if (!std::has_single_bit(event.part)) return invalidate();
        if (event.change == Change::detach && (event.part & candidate.intact)) {
            candidate.intact &= ~event.part;
            candidate.fragments |= event.part;
        } else if (event.change == Change::remove && (event.part & (candidate.intact | candidate.fragments))) {
            candidate.intact &= ~event.part;
            candidate.fragments &= ~event.part;
        } else return invalidate();
    }

    entry = {key, unsigned(incidents.size()), {}};
    for (unsigned i = 0; i < incidents.size(); ++i) {
        entry.incidents[i] = incidents[i];
        ++highWater_;
        journal_[(highWater_-1) % capacity] = {key, highWater_, i, incidents[i]};
    }
    accepted_ = key;
    census_ = candidate;
    // Never lease the prior intact aircraft after a newer physical commit.
    if (pending_) {
        ++skipped_;
        pending_.reset();
    }
    return Result::accepted;
}

bool Handoff::present(Key accepted, Display display) {
    if (!valid_ || accepted != accepted_ || !display.pose || !display.camera || !display.light ||
        !std::isfinite(display.phase) || !std::isfinite(display.aftermathSeconds) ||
        display.aftermathSeconds < 0 || stamp_.sequence == maximum) return false;
    if (pending_) ++skipped_;
    ++stamp_.sequence;
    pending_ = Snapshot{stamp_, accepted_, census_, highWater_, display};
    return true;
}

const Snapshot* Handoff::acquire() {
    if (!pending_) return nullptr;
    for (auto& slot : slots_) {
        if (slot) continue;
        slot = pending_;
        pending_.reset();
        return &*slot;
    }
    return nullptr;
}

Retirement Handoff::release(Stamp stamp) {
    for (auto& slot : slots_) {
        if (slot && slot->stamp == stamp) {
            slot.reset();
            return {true, acquire()};
        }
    }
    return {false, nullptr};
}

bool Handoff::current(Stamp stamp) const {
    return valid_ && stamp == stamp_ && std::any_of(slots_.begin(), slots_.end(), [&](const auto& slot) {
        return slot && slot->stamp == stamp && slot->accepted == accepted_;
    });
}

Update Handoff::update(Stamp stamp) const {
    if (!current(stamp) || stamp == queued_) return Update::reject;
    if (stamp.epoch != queued_.epoch || stamp.sequence != queued_.sequence+1)
        return Update::rebuild;
    return Update::contiguous;
}

bool Handoff::queued(Stamp stamp) {
    if (update(stamp) == Update::reject) return false;
    queued_ = stamp;
    return true;
}

Delivery Handoff::next(Receipt& receipt, Record& record) const {
    if (!valid_ || receipt.owner_ != this || receipt.epoch_ != stamp_.epoch || receipt.cursor_ > highWater_) return Delivery::stale;
    if (receipt.incomplete_ || highWater_-receipt.cursor_ > capacity) {
        receipt.incomplete_ = true;
        return Delivery::expired;
    }
    if (receipt.cursor_ == highWater_) return Delivery::current;
    record = journal_[receipt.cursor_ % capacity];
    return Delivery::available;
}

bool Handoff::acknowledge(Receipt& receipt, const Record& record) const {
    Record expected{};
    if (next(receipt, expected) != Delivery::available || record != expected) return false;
    ++receipt.cursor_;
    return true;
}
} // namespace shadows::session
