// Research only. SPSC visual mailbox + separate lossless event channel.
// One producer, one consumer per object, no external references to slots.
// c++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread snapshot_handoff.cpp -o snapshot_handoff
#include <array>
#include <atomic>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <thread>

struct Frame {
    std::uint64_t tick = 0, generation = 0;
    std::array<std::uint64_t, 32> words{};
};
static Frame make_frame(std::uint64_t tick) {
    Frame f;
    f.tick = tick;
    f.generation = 1 + tick / 997;
    for (std::size_t i = 0; i < f.words.size(); ++i)
        f.words[i] = (tick * UINT64_C(0x9e3779b97f4a7c15)) ^ (f.generation + i);
    return f;
}
static bool valid(const Frame& f) {
    const auto expected = make_frame(f.tick);
    return f.generation == expected.generation && f.words == expected.words;
}
static void require(bool ok) { if (!ok) std::abort(); }

// The low bits name the middle slot; bit 2 marks a new publication.
// Producer writes only back; consumer reads only front. Exchange transfers
// ownership. acq_rel makes payload writes visible and orders slot reuse after
// the prior owner's access. Copy out before a consumer performs its next exchange.
class Mailbox {
    static constexpr unsigned dirty = 4;
    std::array<Frame, 3> slots{};
    alignas(64) std::atomic<unsigned> middle{1};
    alignas(64) unsigned back = 2;
    alignas(64) unsigned front = 0;
public:
    void publish(const Frame& f) {
        slots[back] = f;
        back = middle.exchange(back | dirty, std::memory_order_acq_rel) & 3;
    }
    bool try_read(Frame& out) {
        if (!(middle.load(std::memory_order_acquire) & dirty)) return false;
        front = middle.exchange(front, std::memory_order_acq_rel) & 3;
        out = slots[front];
        return true;
    }
};

// One producer and one consumer; one slot reserved to disambiguate full/empty.
// Full is explicit failure. This fixture retries only for test progress; an
// authoritative runtime needs an explicit bounded pause/refusal policy.
template<std::size_t N> class EventQueue {
    static_assert(N > 1, "queue needs at least two slots");
    std::array<std::uint64_t, N> slots{};
    alignas(64) std::atomic<std::size_t> write{0};
    alignas(64) std::atomic<std::size_t> read{0};
public:
    bool push(std::uint64_t v) {
        auto w = write.load(std::memory_order_relaxed);
        auto next = (w + 1) % N;
        if (next == read.load(std::memory_order_acquire)) return false;
        slots[w] = v;
        write.store(next, std::memory_order_release);
        return true;
    }
    bool pop(std::uint64_t& v) {
        auto r = read.load(std::memory_order_relaxed);
        if (r == write.load(std::memory_order_acquire)) return false;
        v = slots[r];
        read.store((r + 1) % N, std::memory_order_release);
        return true;
    }
};

int main() {
    { EventQueue<4> q; std::uint64_t v = 0;
      require(!q.pop(v)); require(q.push(1)); require(q.push(2)); require(q.push(3));
      require(!q.push(4)); require(q.pop(v) && v == 1); require(q.push(4));
      for (std::uint64_t i = 2; i <= 4; ++i) require(q.pop(v) && v == i);
      require(!q.pop(v)); }
    constexpr std::uint64_t count = 200000;
    for (unsigned round = 0; round < 5; ++round) {
        Mailbox poses; EventQueue<64> events;
        std::uint64_t reads = 0, full = 0;
        std::thread producer([&] {
            for (std::uint64_t n = 1; n <= count; ++n) {
                poses.publish(make_frame(n));
                while (!events.push(n)) { ++full; std::this_thread::yield(); }
                if ((n + round) % 67 == 0) std::this_thread::yield();
            }
        });
        std::uint64_t last_pose = 0, last_event = 0;
        while (last_event != count || last_pose != count) {
            Frame f; std::uint64_t e = 0; bool progressed = false;
            if (poses.try_read(f)) {
                require(valid(f) && f.tick > last_pose && f.tick <= count);
                last_pose = f.tick; ++reads; progressed = true;
            }
            if (events.pop(e)) {
                require(e == last_event + 1 && e <= count);
                last_event = e; progressed = true;
            }
            if (!progressed || (last_event + round) % 31 == 0) std::this_thread::yield();
        }
        producer.join();
        require(last_pose == count && last_event == count);
        std::cout << "round=" << round + 1 << " events=" << last_event
                  << " coherent_visual_reads=" << reads << " superseded_visual_ticks=" << count - reads
                  << " full_retries=" << full << '\n';
    }
    std::cout << "PASS: ordered events, coherent latest-value snapshots, final tick and explicit full handling\n";
}
