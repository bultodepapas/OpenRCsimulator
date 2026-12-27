// Independent of Godot, QUIC and wall time.
#include "club.hpp"
#include <cstdio>
#include <random>

using namespace openrc::mp;
using namespace openrc::mp::club;

namespace {
int passed = 0;
void expect(bool ok) {
    if (!ok) throw std::runtime_error("Unexpected Club result");
    ++passed;
}
template<typename Test>
void rejects(Test run) {
    try { run(); }
    catch (const std::runtime_error &) { ++passed; return; }
    throw std::runtime_error("Invalid input accepted");
}

// Replay an identical set of four-timestamp exchanges for every filter.
// The true room clock is 3000 ms ahead. Ignore the initial 32 probes for
// the steady-state comparison, but check monotonicity through acquisition.
void jitter_traces() {
    std::mt19937 random(20261227);
    auto leg = [&]() { return 30u + uint32_t(random() % 41); };
    std::array<int64_t, 128 * 32> errors{};
    size_t n = 0;
    for (int path = 0; path < 128; ++path) {
        Clock clock;
        int64_t previous = 0;
        for (uint32_t probe = 0; probe < 64; ++probe) {
            const auto send = 1000 * probe;
            const auto forward = leg(), reverse = leg();
            const auto receive = send + forward + reverse;
            clock.advance(receive);
            clock.observe(send, send + 3000 + forward, send + 3000 + forward, receive);
            if (clock.ready()) {
                const int64_t now = int64_t(receive) * 1000 + clock.offset();
                expect(now > previous);
                previous = now;
            }
            if (probe >= 32) errors[n++] = std::abs(clock.offset() - 3000000);
        }
    }
    expect(n == errors.size());
    std::sort(errors.begin(), errors.end());
    std::printf("Clock traces readings=%zu p95_us=%lld max_us=%lld\n", n,
                static_cast<long long>(errors[(95*n-1)/100]), static_cast<long long>(errors.back()));
    expect(errors[(95*n-1)/100] <= 2000 && errors.back() <= 5000);
}

// Exercise the actual single-outstanding-probe schedule, including
// acquisition, expiry and steady flight. Read once per second after 15 s.
void scheduled_probes() {
    std::array<int64_t, 128 * 75> errors{};
    size_t n = 0;
    unsigned probes = 0;
    for (int path = 0; path < 128; ++path) {
        std::mt19937 random(20261227 + path);
        Clock clock;
        uint32_t next = 0, read = 15000;
        while (next < 90000) {
            const auto sent = next;
            const auto forward = 30u + uint32_t(random() % 41);
            const auto received = sent + forward + 30u + uint32_t(random() % 41);
            next = std::max(received, sent + clock.probe_interval_ms());
            while (read < received && read < 90000) {
                clock.advance(read);
                errors[n++] = std::abs(clock.offset() - 3000000);
                read += 1000;
            }
            clock.advance(received);
            clock.observe(sent, sent + 3000 + forward, sent + 3000 + forward, received);
            ++probes;
        }
    }
    expect(n == errors.size());
    std::sort(errors.begin(), errors.end());
    const auto p95 = errors[(95*n-1)/100];
    std::printf("Scheduled clock readings=%zu probes=%u p95_us=%lld max_us=%lld\n", n, probes,
                static_cast<long long>(p95), static_cast<long long>(errors.back()));
    expect(p95 <= 1000 && errors.back() <= 3000 && probes <= 128 * 340);
}

void probe_cadence() {
    Clock nearby, remote, anchored;
    for (uint32_t i = 1; i <= 96; ++i) {
        const auto sent = 125 * i;
        nearby.observe(sent, sent+2, sent+2, sent+4);
        remote.observe(sent, sent+50, sent+50, sent+100);
        anchored.observe(sent, sent+50, sent+50, sent+100, Clock::Reference{0, 0});
        const auto sparse = i < 3 ? 25u : (i < 32 ? 125u : 1000u);
        expect(nearby.probe_interval_ms() == sparse && anchored.probe_interval_ms() == sparse);
        expect(remote.probe_interval_ms() == (i < 3 ? 25u : (i < 96 ? 125u : 333u)));
    }
}

void clock_paths() {
    Clock clock;
    // Alternating asymmetric queues. No individual exchange has the right
    // midpoint, but each leg has a 30 ms floor.
    for (uint32_t i = 0; i < 32; ++i) {
        const auto t = i * 125;
        const auto server = t + 4000 + (i % 2 ? 30 : 70);
        clock.advance(t + 100);
        clock.observe(t, server, server, t + 100);
        expect(clock.ready() == (i >= 15));
        expect(clock.probe_interval_ms() == (i < 2 ? 25u : 125u));
    }
    expect(clock.offset() == 4000000 && clock.spread_usec() == 40000);
    // Eliminate the old samples. A fixed 30/50 ms path has an irreducible
    // -10 ms bias without an independent clock. Slew within the rate limit.
    for (uint32_t i = 4; i < 50; ++i) {
        const auto t = i * 1000;
        const auto before = clock.offset();
        clock.advance(t + 80);
        clock.observe(t, t+4030, t+4030, t+80);
        expect(clock.ready() && std::abs(clock.offset() - before) <= 1000);
    }
    expect(clock.offset() == 3990000 && clock.spread_usec() == 0);
    expect(clock.probe_radius_usec() == 41000);
    rejects([&] { clock.observe(50000, 54140, 54140, 50080); });
    rejects([&] { clock.advance(54080); });
}

void reference_paths() {
    UtcBridge relay_origin;
    const auto minute = UtcBridge::period;
    expect(relay_origin.sample(0, minute - 50, true) == minute - 50);
    // Opposite sides of a minute still have a common origin. The first
    // larger drift changes it for all subsequent pilots, even after wrap.
    expect(relay_origin.sample(1000, minute + 1150, true) == minute - 50);
    expect(relay_origin.sample(2000, minute + 2151, true) == 151);
    expect(relay_origin.sample(3000, minute + 2951, true) == 151);
    rejects([&] { relay_origin.sample(4000, 2 * minute + 3951, true); });
    UtcBridge client_origin;
    expect(client_origin.sample(0, minute - 50) == minute - 50);
    expect(client_origin.sample(1000, minute + 1150) == 150);

    // Two independent sites sit at opposite limits of the external
    // +/-1 ms contract. Relay readings vary by 400 us across the two
    // queries. The common origin must disappear from their difference.
    Clock east, west;
    UtcBridge shared;
    for (int64_t t = 0; t < 2000; t += 125) {
        const auto phase = shared.sample(t*1000, minute + t*1000, true);
        const auto a = shared.sample(t*1000+1, minute + t*1000 - 199, true);
        const auto b = shared.sample(t*1000+2, minute + t*1000 + 202, true);
        expect(a == phase && b == phase);
        east.advance(t+100);
        west.advance(t+100);
        east.observe(t, t+70, t+70, t+100, Clock::Reference{1000, a});
        west.observe(t, t+30, t+30, t+100, Clock::Reference{59999000, b});
    }
    expect(east.ready() && west.ready() && east.stable_phase_usec() == 0 && west.stable_phase_usec() == 0);
    expect(east.offset() - west.offset() == 2000);
    expect(east.max_mapping_error_usec() == 0 && west.max_mapping_error_usec() == 0);

    UtcBridge bridge;
    expect(bridge.sample(1000, 999) == UtcBridge::period - 1);
    expect(bridge.sample(101000, 101001) == 1);
    rejects([&] { bridge.sample(100000, 100000); });
    rejects([&] { bridge.sample(201000, 202200); });
    rejects([&] { bridge.sample(201000, 199800); });
    // Whole-minute jumps cannot be detected from the wrapped phase alone.
    rejects([&] { bridge.sample(201000, 60201001); });

    // Same 100 ms RTT on both connections. Each steady-clock origin is
    // different and the room is already several minutes old.
    for (uint32_t forward : {30u, 70u}) {
        Clock ordinary, anchored;
        const uint32_t offset = forward == 30 ? 180003 : 239997;
        const Clock::Reference reference = forward == 30 ?
            Clock::Reference{1000, 59998000} : Clock::Reference{59998000, 1000};
        for (uint32_t t = 0; t < 8000; t += 125) {
            const auto relay = t + forward + offset;
            ordinary.advance(t + 100);
            anchored.advance(t + 100);
            ordinary.observe(t, relay, relay, t + 100);
            anchored.observe(t, relay, relay, t + 100, reference);
            expect(anchored.ready() == (t >= 15 * 125));
            expect(anchored.offset() == offset * 1000);
            expect(anchored.spread_usec() == 0 && anchored.probe_radius_usec() == 71000);
            expect(ordinary.offset() == int64_t(offset) * 1000 + (forward == 30 ? -20000 : 20000));
        }
        auto changed = reference;
        expect(anchored.stable_phase_usec() == reference.relay && anchored.max_mapping_error_usec() == 0);
        expect(ordinary.stable_phase_usec() == -1);
        anchored.measure_mapping((reference.local + 67) % minute);
        expect(anchored.max_mapping_error_usec() == 67);
        changed.local = (changed.local + 500) % UtcBridge::period;
        const auto now = 8000 + offset + forward;
        anchored.advance(8100);
        anchored.observe(8000, now, now, 8100, changed);
        expect(anchored.slew_remaining_usec() == 500);
        expect(anchored.max_mapping_error_usec() == 500);
        expect(anchored.advance(8200) == offset + 8200 && anchored.slew_remaining_usec() == 400);
        anchored.measure_mapping(changed.local);
        expect(anchored.max_mapping_error_usec() == 500);
        changed.local = (changed.local + 7000) % UtcBridge::period;
        rejects([&] { anchored.observe(8100, now+100, now+100, 8200, changed); });
    }
    Clock reanchored;
    for (uint32_t t = 0; t < 125; t += 25) {
        reanchored.advance(t + 4);
        reanchored.observe(t, t+2, t+2, t+4, Clock::Reference{0, t == 75 ? 59999800u : 0u});
        expect(reanchored.stable_phase_usec() == (t == 50 ? 0 : -1));
    }
    expect(reanchored.max_mapping_error_usec() == 200);
    Clock distant;
    rejects([&] { distant.observe(10, 1050, 1050, 110, Clock::Reference{1100000, 0}); });
    // A stable but wrong external clock can still satisfy every probe.
    // With a 70/30 ms path, +20 ms of skew looks exactly like 50/50.
    Clock biased;
    for (uint32_t t = 0; t < 2000; t += 125)
        biased.observe(t, t+70, t+70, t+100, Clock::Reference{20000, 0});
    expect(biased.ready() && biased.spread_usec() == 0 && biased.offset() == 20000);
    expect(biased.probe_radius_usec() >= biased.offset());
    Clock nearby;
    for (uint32_t t = 0; t < 100; t += 25)
        nearby.observe(t, t+2, t+2, t+4, Clock::Reference{0, 500});
    expect(nearby.ready() && nearby.offset() == -500);
    rejects([&] { nearby.advance(5079); });
}
}

int main() {
    AckProbes admission;
    expect(!admission.due(9) && admission.due(10) && !admission.due(10));
    expect(admission.due(23) && !admission.due(32) && admission.due(33));
    expect(!admission.due(43));
    admission = {};
    expect(admission.due(10) && !admission.due(40));
    jitter_traces();
    scheduled_probes();
    probe_cadence();
    clock_paths();
    reference_paths();
    for (auto type : {hello, welcome, ping, pong, begin, member, end, installed, admitted, loading, utc_ping, utc_pong}) {
        auto f = envelope(type, 1, 234, 12);
        auto direction = type == hello || type == ping || type == utc_ping || type == installed || type == loading ?
                         Direction::upstream : Direction::downstream;
        auto other = direction == Direction::upstream ? Direction::downstream : Direction::upstream;
        rejects([&] { parse(f, other); });
        for (size_t i = 0; i <= f.size; ++i) {
            Stream stream;
            int calls = 0;
            auto on_message = [&](const Message &m) {
                ++calls;
                expect(m.type == type && m.id == 1 && (type == hello || (m.value == 12 && m.room == 234)));
            };
            stream.read(f.bytes.data(), i, direction, 1, on_message);
            stream.read(f.bytes.data() + i, f.size - i, direction, 4999, on_message);
            expect(calls == 1);
        }
        Stream slow;
        slow.read(f.bytes.data(), 1, direction, 1, [](auto){});
        rejects([&] { slow.check_time(5001); });
        --f.size;
        rejects([&] { parse(f, direction); });
        ++f.size;
        f.bytes[3] = 0;
        rejects([&] { parse(f, direction); });
    }
    auto bad = envelope(hello, 1, 0);
    bad.bytes[50] ^= 1;
    rejects([&] { parse(bad, Direction::upstream); });
    bad = envelope(ping, 1, 234, 10, 5, 6);
    rejects([&] { parse(bad, Direction::upstream); });
    bad = envelope(utc_ping, 1, 234, 10, 5, 6);
    rejects([&] { parse(bad, Direction::upstream); });
    bad = envelope(utc_pong, 1, 234, 10, 5, 6, UtcBridge::period);
    rejects([&] { parse(bad, Direction::downstream); });
    auto phase = envelope(utc_pong, 1, 234, 10, 5, 6, 59999999);
    expect(parse(phase, Direction::downstream).phase == 59999999);
    phase.bytes[2] = pong;
    rejects([&] { parse(phase, Direction::downstream); });
    Pose pose;
    pose.prop_rpm = 0;
    pose.surface_deg.fill(0);
    expect(complete(pose));
    for (auto &v : pose.surface_deg) {
        v.reset();
        expect(!complete(pose));
        v = 0;
    }
    pose.prop_rpm.reset();
    expect(!complete(pose));
    LoadingLease lease{1000};
    expect(!lease.valid(999) && lease.valid(90999) && !lease.valid(91000));
    expect(!lease.progress(0, 1000) && !lease.progress(256, 1001));
    expect(lease.progress(1, 1000) && lease.progress(2, 45999));
    expect(!lease.progress(2, 46000) && !lease.progress(1, 47000) && !lease.valid(91000));
    expect(lease.progress(4, 90999) && lease.valid(150999) && !lease.valid(151000));
    expect(lease.progress(6, 149999) && !lease.valid(151000));
    expect(!lease.progress(7, 151000));
    LoadingLease stalled{0};
    expect(stalled.progress(8, 50000) && !stalled.progress(9, 90000));
    Clock jitter;
    jitter.observe(0, 1070, 1070, 140);
    jitter.observe(150, 1230, 1230, 310);
    jitter.observe(320, 1400, 1400, 481);
    expect(!jitter.ready()); // 160 ms accepted, 161 ms dropped.
    jitter.observe(490, 1520, 1520, 550);
    expect(!jitter.ready() && jitter.probe_interval_ms() == 125);
    for (uint32_t t = 600; t < 1900; t += 100)
        jitter.observe(t, t+1030, t+1030, t+80);
    expect(jitter.ready() && jitter.advance(1900) == 2900);
    expect(jitter.spread_usec() == 10000);
    Clock clock;
    expect(!clock.ready());
    clock.observe(10, 3010, 3012, 16);
    clock.observe(20, 3021, 3022, 23);
    clock.observe(25, 3120, 3121, 187); // High RTT discarded.
    expect(!clock.ready());
    clock.observe(190, 3195, 3196, 200);
    expect(clock.ready() && clock.advance(200) == 3200);
    for (uint32_t i = 200; i <= 700; i += 100) {
        clock.observe(i, i+2991, i+2991, i+2);
        expect(clock.advance(i+2) >= i+3001); // Slew, no step backward.
    }
    expect(clock.offset() < 3000000);
    rejects([&] { clock.advance(700); });
    rejects([&] { clock.advance(5702); });
    rejects([&] { clock.observe(900, 3900, 3905, 904); });
    rejects([&] { clock.observe(900, 3901, 3900, 904); });
    rejects([&] { clock.observe(900, 3901, 3901, 899); });
    rejects([&] { clock.observe(900, 4500, 4500, 902); });
    std::printf("Club frame and clock checks: %d passed\n", passed);
}
