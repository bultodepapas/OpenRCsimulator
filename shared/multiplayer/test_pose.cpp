// g++ -std=c++17 -Wall -Wextra -Werror -pedantic pose.cpp test_pose.cpp -o /tmp/test_pose
// test_pose [capture.txt ...] runs the protocol checks and optional offline tapes.
#include "test_capture.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <limits>
#include <sstream>
#include <string>

using namespace openrc::mp;

namespace {

int checks = 0;
void check(bool ok, int line) {
    ++checks;
    if (!ok) {
        std::cerr << "FAIL at test_pose.cpp line " << line << '\n';
        std::exit(1);
    }
}
#define CHECK(condition) check((condition), __LINE__)

Group example() {
    Group group{Direction::upstream, 1, 1, 1};
    group.records[0] = {1, 1, 2, 1000, 240, {1, -2, -3}, {1, 0, 0, 0}, 6000, {1, -1, 1.5, 0}};
    return group;
}

std::optional<Group> round_trip(const Group &group) {
    auto packet = encode(group, max_payload);
    if (!packet) return std::nullopt;
    return decode(packet->bytes.data(), packet->size, max_payload);
}

void golden_and_malformed() {
    // Independent Python struct fixture in research/multiplayer-public-beta/model.py.
    const std::uint8_t golden[] = {
        1,1,1,0, 0,0,0,0, 0,0,0,1, 0,0,0,1,
        0,0,0,1, 0,0,0,1, 0,0,0,2, 0,0,3,232, 0,0,0,240,
        0,0,3,232, 255,255,248,48, 255,255,244,72, 127,255,0,0, 0,0,0,0,
        23,112,2,254, 3,0,31,0
    };
    const auto expected = example();
    auto packet = encode(expected, 64);
    CHECK(packet && packet->size == sizeof(golden));
    CHECK(std::equal(std::begin(golden), std::end(golden), packet->bytes.begin()));
    auto decoded = decode(golden, sizeof(golden), 64);
    CHECK(decoded && decoded->direction == Direction::upstream && decoded->count == 1 &&
          decoded->number == 1 && decoded->room == 1);
    const auto &p = decoded->records[0];
    CHECK(p.subject == 1 && p.epoch == 1 && p.sequence == 2 && p.capture_ms == 1000 && p.tick == 240);
    CHECK(p.position_m == expected.records[0].position_m && p.attitude == expected.records[0].attitude);
    CHECK(p.prop_rpm == 6000 && p.surface_deg == expected.records[0].surface_deg && p.tier == 0);

    CHECK(!decode(nullptr, 64, 64));
    CHECK(!decode(golden, 64, 63) && !encode(expected, 63));
    for (std::size_t length = 0; length <= max_payload + 1; ++length) {
        if (length != sizeof(golden)) CHECK(!decode(packet->bytes.data(), length, max_payload));
    }
    const auto reject = [&](int at, std::uint8_t value) {
        auto bytes = packet->bytes;
        bytes[static_cast<std::size_t>(at)] = value;
        CHECK(!decode(bytes.data(), 64, max_payload));
    };
    reject(0, 2); reject(1, 0); reject(1, 3); reject(2, 0); reject(2, 2); reject(3, 1);
    for (int at : {11, 15, 19, 23, 27}) reject(at, 0);
    reject(28, 255); reject(36, 127); reject(40, 128); // Time and outer guard.
    reject(48, 0); reject(50, 128); reject(50, 127); // Norm and reserved -32768.
    for (int at = 58; at < 62; ++at) reject(at, 128);
    for (int bit = 0; bit < 4; ++bit) reject(62, static_cast<std::uint8_t>(31 ^ (1 << bit)));
    reject(62, 63); reject(63, 1);

    Group group = example();
    group.direction = Direction::downstream;
    group.room = 0xfedcba9876543210ULL;
    group.number = 0xfedcba98;
    group.count = 20;
    group.records.fill(expected.records[0]);
    for (unsigned i = 0; i < group.count; ++i) group.records[i].subject = i + 1;
    group.records.back().tier = 2;
    CHECK(capacity(0) == 0 && capacity(63) == 0 && capacity(64) == 1 && capacity(975) == 19);
    CHECK(!encode(group, 975));
    auto full = encode(group, 976);
    CHECK(full && full->size == 976);
    auto batch = round_trip(group);
    CHECK(batch && batch->count == 20 && batch->room == group.room && batch->number == group.number);
    CHECK(batch->records.back().subject == 20 && batch->records.back().tier == 2);
    full->bytes[1] = 1;
    CHECK(!decode(full->bytes.data(), 976, 976)); // Multiple upstream records.
    full->bytes[1] = 2;
    full->bytes.back() = 3;
    CHECK(!decode(full->bytes.data(), 976, 976)); // Invalid last record rejects entire batch.
    group.count = 21;
    CHECK(!encode(group, 1200));
}

void rounding_and_ranges() {
    auto group = example();
    auto &p = group.records[0];
    p.position_m = {-0.0005, 0.0005, -20000};
    p.attitude = {0.5, -0.5, 0.5, -0.5};
    p.prop_rpm = 0.5;
    p.surface_deg = {-0.25, 0.25, -63.5, 63.5};
    const auto decoded = round_trip(group);
    CHECK(decoded.has_value());
    const auto &q = decoded->records[0];
    CHECK(q.position_m[0] == -0.001 && q.position_m[1] == 0.001 && q.position_m[2] == -20000);
    CHECK(q.attitude == p.attitude && q.prop_rpm == 1);
    CHECK(q.surface_deg[0] == -0.5 && q.surface_deg[1] == 0.5 &&
          q.surface_deg[2] == -63.5 && q.surface_deg[3] == 63.5);
    const auto packet = encode(group, max_payload);
    CHECK(packet && packet->bytes[48] == 64 && packet->bytes[49] == 0 &&
          packet->bytes[50] == 192 && packet->bytes[51] == 0);
    p.prop_rpm = 65536;
    p.surface_deg = {};
    const auto absent = round_trip(group);
    CHECK(absent && !absent->records[0].prop_rpm && !absent->records[0].surface_deg[0]);
    for (double bad : {std::numeric_limits<double>::quiet_NaN(),
                       std::numeric_limits<double>::infinity(), -std::numeric_limits<double>::infinity()}) {
        auto g = example();
        g.records[0].prop_rpm = bad;
        CHECK(!encode(g, 64));
        g = example(); g.records[0].surface_deg[0] = bad;
        CHECK(!encode(g, 64));
        g = example(); g.records[0].position_m[1] = bad;
        CHECK(!encode(g, 64));
        g = example(); g.records[0].attitude[2] = bad;
        CHECK(!encode(g, 64));
    }
    p.prop_rpm = 0;
    p.position_m[0] = 20000.0001;
    CHECK(!encode(group, 64));
    p.position_m[0] = 0;
    p.surface_deg[1] = -63.51;
    CHECK(!encode(group, 64));
    p.surface_deg[1] = 0;
    p.attitude = {};
    CHECK(!encode(group, 64));
}

void lifecycle() {
    const Seat seat{7, 1, 1, Direction::upstream, 31, 100, 12};
    PoseGate gate(seat);
    auto g = example();
    auto &p = g.records[0];
    auto start = p;
    start.tick = 0;
    start.capture_ms = 0;
    start.sequence = 1;
    CHECK(!gate.motion(7, g, 0, 1000));
    CHECK(!gate.baseline(6, 1, start, 0, true));
    CHECK(!gate.baseline(7, 2, start, 0, true));
    CHECK(!gate.baseline(7, 1, start, 1001, true));
    CHECK(gate.baseline(7, 1, start, 1001, false));
    CHECK(!gate.motion(7, g, 0, 1001));
    CHECK(!gate.baseline(7, 1, start, 1001, true)); // Same epoch cannot reopen.
    ++start.epoch;
    start.capture_ms = 2000;
    CHECK(gate.baseline(7, 1, start, 2000, true));
    p.capture_ms = 3000;
    CHECK(!gate.motion(7, g, 0, 3000)); // Previous epoch.
    ++p.epoch;
    CHECK(!gate.motion(6, g, 0, 3000));
    CHECK(!gate.motion(7, g, 1, 3000));
    CHECK(!gate.motion(7, g, 0, 2899));
    CHECK(!gate.motion(7, g, 0, 4001));
    const auto reject = [&](auto mutate) {
        Group invalid = g;
        mutate(invalid);
        CHECK(!gate.motion(7, invalid, 0, 3000) && gate.last()->sequence == 1);
    };
    reject([](Group &v) { v.records[0].subject++; });
    reject([](Group &v) { v.records[0].epoch++; });
    reject([](Group &v) { v.room++; });
    reject([](Group &v) { v.direction = Direction::downstream; });
    reject([](Group &v) { v.records[0].position_m[0] += 101; });
    reject([](Group &v) { v.records[0].tick = 1; v.records[0].attitude = {0, 1, 0, 0}; });
    reject([](Group &v) { v.records[0].tick = 10000; });
    reject([](Group &v) { v.records[0].capture_ms = 2000; });
    reject([](Group &v) { v.records[0].sequence = 1; });
    g.number = 40;
    CHECK(gate.motion(7, g, 0, 3000));
    CHECK(!gate.motion(7, g, 0, 3000));
    g.number = 39;
    p.capture_ms += 50; p.tick += 12; ++p.sequence; p.attitude[0] = -1;
    CHECK(gate.motion(7, g, 0, 3050)); // Late group carries a newer sample.
    auto moved = p;
    moved.position_m[1] += 1;
    CHECK(!gate.terminal(7, 1, moved, 3050));
    p.attitude[0] = 1; // Opposite quaternion sign represents the same pose.
    CHECK(gate.terminal(7, 1, p, 6050));
    CHECK(!gate.active() && !gate.terminal(7, 1, p, 6050));
    ++p.sequence; ++p.tick; ++p.capture_ms;
    CHECK(!gate.motion(7, g, 0, 3051));
    CHECK(!gate.baseline(7, 1, start, 3051, true));
    ++p.epoch; p.tick = 0; p.sequence = UINT32_MAX; p.capture_ms = 6100;
    CHECK(gate.baseline(7, 1, p, 6100, true));
    p.sequence = 1; ++p.tick; ++p.capture_ms;
    CHECK(!gate.motion(7, g, 0, 6101)); // No modular rollover.
    ++p.epoch;
    CHECK(!gate.baseline(7, 1, p, room_lifetime_ms, false));
    CHECK(gate.baseline(7, 1, p, 6101, true));
    ++p.sequence; ++p.tick;
    CHECK(!gate.motion(7, g, 0, 6101) && gate.terminal(7, 1, p, 6101)); // Two ticks in one ms.
    gate.remove();
    ++p.epoch;
    CHECK(!gate.last() && !gate.baseline(7, 1, p, 6101, true));
    Seat no_prop = seat;
    no_prop.animations = 30;
    PoseGate other(no_prop);
    CHECK(!other.baseline(7, 1, p, 6101, true));
    p.prop_rpm.reset();
    CHECK(other.baseline(7, 1, p, 6101, true));
}

// Two downstream batches emitted in the same relay cycle. Freshness belongs
// to each airplane, even when a delayed batch also carries stale traffic.
void reordered_batches() {
    Group first = example();
    first.direction = Direction::downstream;
    first.count = 2;
    first.records[1] = first.records[0];
    first.records[1].subject = 2;
    Group second = first;
    ++second.number;
    second.records[1].subject = 3;
    const auto early = round_trip(second);
    const auto late = round_trip(first);
    CHECK(early && late);
    const auto bind = [](Pose pose) {
        PoseGate gate({7, 1, pose.subject, Direction::downstream, 31, 100, 12});
        pose.sequence = 1;
        pose.tick = pose.capture_ms = 0;
        CHECK(gate.baseline(7, 1, pose, 0, true));
        return gate;
    };
    auto one = bind(early->records[0]);
    auto two = bind(late->records[1]);
    auto three = bind(early->records[1]);
    CHECK(one.motion(7, *early, 0, 1050));
    CHECK(three.motion(7, *early, 1, 1050));
    CHECK(!one.motion(7, *late, 0, 1050));
    CHECK(two.motion(7, *late, 1, 1050));
    CHECK(one.last()->tick == 240 && two.last()->tick == 240 && three.last()->tick == 240);
}

// Detached scalar rows: tick N E D w x y z rpm aileron_R aileron_L elevator rudder.
// The tape has no room clock. Measure individual quantization errors, never timing.
void capture(const char *path) {
    std::ifstream file(path);
    CHECK(file.is_open());
    std::size_t rows = 0;
    double position = 0, angle = 0, rpm = 0, surface = 0;
    std::string line;
    while (std::getline(file, line)) {
        auto group = example();
        auto sample = fixture::row(line);
        CHECK(sample.has_value());
        auto &p = group.records[0] = *sample;
        p.subject = p.epoch = p.sequence = 1;
        const auto group_out = round_trip(group);
        CHECK(group_out && group_out->records[0].prop_rpm);
        const auto &q = group_out->records[0];
        CHECK(q.tick == p.tick);
        double norm = 0, dot = 0;
        for (unsigned i = 0; i < 4; ++i) {
            norm += p.attitude[i] * p.attitude[i];
            dot += p.attitude[i] * q.attitude[i];
            CHECK(q.surface_deg[i].has_value());
            surface = std::max(surface, std::abs(*p.surface_deg[i] - *q.surface_deg[i]));
        }
        const auto &a = p.position_m;
        const auto &b = q.position_m;
        position = std::max(position, std::hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]));
        angle = std::max(angle, 2 * std::acos(std::min(1.0, std::abs(dot) / std::sqrt(norm))));
        rpm = std::max(rpm, std::abs(*p.prop_rpm - *q.prop_rpm));
        ++rows;
    }
    CHECK(file.eof() && !file.bad() && rows > 0);
    std::cout << path << " rows=" << rows << " max_position_m=" << position
              << " max_angle_deg=" << angle * (180 / std::acos(-1.0))
              << " max_rpm_error=" << rpm << " max_surface_deg=" << surface << '\n';
    CHECK(position <= 0.000867 && angle <= 0.000062 && rpm <= 0.5 && surface <= 0.25);
}
// Test pipe for reusing the old LAN vectors as scalar inputs. No legacy
// message or signed room time ever reaches the production codec.
void encode_cases() {
    for (std::string line; std::getline(std::cin, line);) {
        std::istringstream input(line);
        Group g{Direction::upstream, 0, 1, 1};
        std::uint32_t subject, epoch, sequence, capture;
        CHECK(bool(input >> g.room >> subject >> epoch >> sequence >> capture));
        CHECK(bool(std::getline(input, line)));
        const auto sample = fixture::row(line);
        CHECK(sample.has_value());
        auto &p = g.records[0] = *sample;
        p.subject = subject;
        p.epoch = epoch;
        p.sequence = sequence;
        p.capture_ms = capture;
        const auto packet = encode(g, 64);
        CHECK(packet && packet->size == 64);
        std::cout.write(reinterpret_cast<const char *>(packet->bytes.data()), 64);
    }
    CHECK(std::cin.eof() && std::cout);
}

// Differential test pipe for check_wire.py. Emit the decoded numbers rather
// than re-encoding, which could hide an error shared by the reader and writer.
void decode_cases() {
    std::cout << std::setprecision(std::numeric_limits<double>::max_digits10);
    for (std::size_t limit, size; std::cin >> limit >> size;) {
        CHECK(std::cin.get() == '\n' && size <= max_payload + 1);
        std::array<std::uint8_t, max_payload + 1> bytes{};
        CHECK(bool(std::cin.read(reinterpret_cast<char *>(bytes.data()), static_cast<std::streamsize>(size))));
        auto group = decode(bytes.data(), size, limit);
        if (!group) {
            std::cout << "reject\n";
            continue;
        }
        std::cout << unsigned(group->direction) << ' ' << group->room << ' ' << group->number;
        const auto channel = [](std::optional<double> value) {
            if (value) std::cout << ' ' << *value;
            else std::cout << " -";
        };
        for (std::size_t i = 0; i < group->count; ++i) {
            const auto &p = group->records[i];
            std::cout << ' ' << p.subject << ' ' << p.epoch << ' ' << p.sequence
                      << ' ' << p.capture_ms << ' ' << p.tick;
            for (double v : p.position_m) std::cout << ' ' << v;
            for (double v : p.attitude) std::cout << ' ' << v;
            channel(p.prop_rpm);
            for (auto v : p.surface_deg) channel(v);
            std::cout << ' ' << unsigned(p.tier);
        }
        std::cout << '\n';
    }
    CHECK(std::cin.eof());
}
} // namespace

int main(int argc, char **argv) {
    if (argc == 2 && std::string(argv[1]) == "--encode-cases") {
        encode_cases();
        return 0;
    }
    if (argc == 2 && std::string(argv[1]) == "--decode-cases") {
        decode_cases();
        return 0;
    }
    golden_and_malformed();
    rounding_and_ranges();
    lifecycle();
    reordered_batches();
    for (int i = 1; i < argc; ++i) capture(argv[i]);
    std::cout << "MP-PUB-01c " << checks << " checks passed\n";
}
