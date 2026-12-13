#include "handoff.hpp"

#include <iostream>
#include <limits>
#include <stdexcept>

using namespace shadows::session;

namespace {
void require(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

constexpr Key start{1,1,1,20,1,Kind::initialize};
constexpr Key step{1,1,1,21,2,Kind::step};
constexpr Key edit{1,1,1,21,3,Kind::intervention};
constexpr Key restore{1,1,2,21,1,Kind::restore};
constexpr Key reset{1,2,1,0,1,Kind::reset};
constexpr Display flying{1,1,1,.25,0,false};
constexpr Display wreck{2,2,1,.5,.1,false};
constexpr Display held{2,3,2,.5,.1,true};
constexpr Census whole{63,0};
constexpr Incident left{Change::detach,1}, right{Change::detach,2};
constexpr std::array breaks{left, right};

const Snapshot* lease(Handoff& queue, Key key, Display display) {
    require(queue.present(key, display), "display refused");
    const auto* frame = queue.acquire();
    require(frame && queue.current(frame->stamp), "no valid lease");
    return frame;
}

void suspension() {
    Handoff queue;
    require(!queue.present(start, flying), "uninitialized frame");
    require(queue.checkpoint(true, start, whole) == Result::accepted, "initialization");
    const auto first = *lease(queue, start, flying);
    require(queue.update(first.stamp) == Update::rebuild && queue.queued(first.stamp) &&
            !queue.queued(first.stamp), "first write or duplicate");
    const auto* second = lease(queue, start, flying);
    const auto frozen = *second;
    require(queue.update(frozen.stamp) == Update::contiguous && queue.queued(frozen.stamp), "continuous frame");
    require(!queue.current(first.stamp), "outdated camera completion");
    require(queue.commit(false, step, breaks) == Result::refused && !queue.present(step, wreck) &&
            queue.current(frozen.stamp), "refusal exposed a candidate");

    require(queue.commit(true, step, breaks) == Result::accepted, "breaks");
    require(queue.commit(true, step, breaks) == Result::duplicate, "duplicate breaks");
    require(!queue.current(frozen.stamp), "intact completion after crash");
    require(queue.present(step, wreck) && !queue.acquire(), "overwrote leased slot");
    require(queue.commit(true, edit, {}) == Result::accepted, "same-tick intervention");
    for (int i = 0; i < 1000; ++i)
        require(queue.present(edit, held) && !queue.acquire(), "suspended presentation");
    require(queue.skipped() == 1000 && *second == frozen, "lost or mutated snapshot");
    auto release = queue.release(first.stamp);
    require(release.retired, "retire old lease");
    const auto* resumed = release.retry;
    require(resumed && resumed->census == Census{60,3} && resumed->accepted == edit &&
            resumed->highWater == 2 && resumed->display == held &&
            resumed->stamp.sequence == frozen.stamp.sequence+1001, "incomplete resumed state");
    const auto before = *resumed;
    require(queue.update(before.stamp) == Update::rebuild && queue.queued(before.stamp),
            "history used across skipped frames");
    require(!queue.release(first.stamp).retired && queue.current(before.stamp), "stale release freed new lease");

    auto consumer = queue.subscribe();
    Record a{}, b{};
    require(queue.next(consumer,a) == Delivery::available && a == Record{step,1,0,left} &&
            queue.acknowledge(consumer,a), "lost first break");
    require(!queue.acknowledge(consumer,a) && queue.next(consumer,b) == Delivery::available &&
            b == Record{step,2,1,right} && queue.acknowledge(consumer,b) &&
            queue.next(consumer,b) == Delivery::current, "duplicate or missing transfer");

    require(queue.checkpoint(false, restore, whole) == Result::refused && queue.current(before.stamp),
            "refused restore changed epoch");
    require(queue.checkpoint(true, restore, whole) == Result::accepted && !queue.current(before.stamp) &&
            !queue.present(edit,held) && queue.present(restore,held) && !queue.acquire(), "paused restore");
    require(*resumed == before && *second == frozen && !queue.acknowledge(consumer,a) &&
            queue.next(consumer,b) == Delivery::stale, "restore corrupted old readers");
    require(queue.commit(true, step, breaks) == Result::stale, "late commit");
    const auto* clean = queue.release(frozen.stamp).retry;
    require(clean && clean->accepted == restore && clean->census == whole && clean->highWater == 0 &&
            clean->stamp == Stamp{2,1} && !queue.release(first.stamp).retired, "clean checkpoint");
    require(queue.update(clean->stamp) == Update::rebuild && !queue.queued(before.stamp), "old epoch reuse");
    require(queue.checkpoint(true,reset,whole) == Result::accepted && queue.present(reset,flying) &&
            !queue.acquire(), "reset while full");
    const auto* fresh = queue.release(before.stamp).retry;
    require(fresh && fresh->stamp == Stamp{3,1} && fresh->accepted == reset &&
            fresh->census == whole && clean->stamp == Stamp{2,1}, "reset reuse");
}

void overrun() {
    Handoff queue;
    require(queue.checkpoint(true,start,whole) == Result::accepted, "checkpoint");
    auto fast = queue.subscribe();
    auto slow = queue.subscribe();
    Handoff other;
    require(other.checkpoint(true,start,whole) == Result::accepted, "other initialization");
    auto foreign = other.subscribe();
    Record record{};
    require(queue.next(foreign, record) == Delivery::stale, "foreign receipt");
    Key key = step;
    for (unsigned i = 1; i <= Handoff::capacity+1; ++i) {
        std::array change{Incident{Change::detach, Id(1) << (i-1)}};
        require(queue.commit(true,key,change) == Result::accepted, "journal commit");
        require(queue.next(fast,record) == Delivery::available && record.cursor == i &&
                queue.acknowledge(fast,record), "fast reader stalled");
        if (i <= Handoff::capacity) {
            require(queue.next(slow,record) == Delivery::available && record.cursor == 1, "early eviction");
            ++record.cursor;
            require(!queue.acknowledge(slow,record), "noncontiguous acknowledgement");
        }
        ++key.tick;
        ++key.operation;
    }
    require(queue.next(slow,record) == Delivery::expired && slow.incomplete() && !fast.incomplete(), "silent overrun");
    require(queue.commit(true,step,std::array{left}) == Result::invalid && !queue.valid(),
            "unverifiable duplicate");
}

void burst() {
    Handoff queue;
    require(queue.checkpoint(true,start,whole) == Result::accepted, "checkpoint");
    std::array<Incident,Handoff::capacity+1> changes{};
    for (unsigned i = 0; i < changes.size(); ++i) changes[i] = {Change::detach, Id(1) << i};
    require(queue.commit(true,step,changes) == Result::accepted &&
            queue.commit(true,step,changes) == Result::duplicate, "large damage batch");
    auto* frame = lease(queue,step,wreck);
    require(frame->census == Census{32,31} && frame->highWater == 5, "lost burst ownership");
    auto receipt = queue.subscribe();
    Record row{};
    require(queue.next(receipt,row) == Delivery::expired && receipt.incomplete(), "truncated batch");
    require(queue.commit(true,edit,std::array{Incident{Change::remove,1}}) == Result::accepted,
            "remove fragment");
    require(lease(queue,edit,held)->census == Census{32,30}, "removed fragment still visible");
    changes[0].part = 32;
    require(queue.commit(true,step,changes) == Result::invalid, "conflicting evicted prefix");
}

void invalidation() {
    Handoff queue;
    require(queue.checkpoint(true,start,whole) == Result::accepted, "initialization");
    require(queue.commit(true,step,breaks) == Result::accepted && queue.present(step,wreck), "initial commit");
    require(queue.commit(true,step,std::array{right,left}) == Result::invalid &&
            !queue.acquire() && !queue.present(step,wreck), "conflicting duplicate");
    require(queue.checkpoint(true,restore,{1,1}) == Result::invalid && !queue.valid(), "dual ownership");
    require(queue.checkpoint(true,restore,whole) == Result::accepted, "restore failed");
    require(queue.commit(true,{1,1,2,22,3,Kind::step},{}) == Result::invalid, "gap");
    require(queue.checkpoint(true,reset,whole) == Result::accepted, "reset after gap");
    auto invalid = flying;
    invalid.phase = std::numeric_limits<double>::infinity();
    require(!queue.present(reset,invalid), "nonfinite presentation");
    require(queue.commit(true,{1,2,1,1,2,Kind::step},std::array{left,left}) == Result::invalid &&
            !queue.present(reset,held), "part transferred twice");
}
}

int main() try {
    suspension();
    overrun();
    burst();
    invalidation();
    std::cout << "PASS Q17/Q29 bounded publication controls\n";
    return 0;
} catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
}
