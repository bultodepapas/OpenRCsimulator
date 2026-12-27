// Standalone MP-PUB-01c stream and lifecycle tests. See protocol.md.
#include "lifecycle.hpp"
#include <cstdlib>
#include <iostream>
#include <string_view>

using namespace openrc::mp;

namespace {
int checks = 0;
#define CHECK(condition) do { ++checks; if (!(condition)) { \
    std::cerr << "FAIL at " << __FILE__ << ":" << __LINE__ << " " #condition "\n"; std::exit(1); \
} } while (false)

constexpr Seat source{11, 1, 1, Direction::upstream, 31, 100, 12};
constexpr Seat sink{22, 1, 1, Direction::downstream, 31, 100, 12};

Control ready() {
    return {Kind::proposal, 1, 1, 0, 0, 1, 1, Status::held, Action::ready,
            {1, 1, 1, 1000, 0, {1, -2, -3}, {1, 0, 0, 0}, 6000, {1, -1, 1.5, 0}}};
}

Control transport(const Control &m, Direction direction) {
    const auto frame = encode_control(m);
    CHECK(frame);
    auto result = decode_control(direction, frame->bytes.data(), frame->size);
    CHECK(result);
    return *result;
}

void framing() {
    const auto frame = encode_control(ready());
    CHECK(frame && frame->size == 76);
    const auto &bytes = frame->bytes;
    const std::array<std::uint8_t, 76> golden{
        0,74, 16,1, 0,0,0,1, 0,0,0,0,0,0,0,1, 0,0,0,0, 0,0,0,0, 1,1,1,1,
        0,0,0,1, 0,0,0,1, 0,0,0,1, 0,0,3,232, 0,0,0,0,
        0,0,3,232, 255,255,248,48, 255,255,244,72, 127,255,0,0,0,0,0,0, 23,112,2,254,3,0,31,0};
    CHECK(bytes == golden);
    CHECK(!decode_control(Direction::downstream, bytes.data(), bytes.size()));
    CHECK(!decode_control(Direction::upstream, nullptr, bytes.size()));
    for (std::size_t i = 0; i < bytes.size(); ++i)
        CHECK(!decode_control(Direction::upstream, bytes.data(), i));
    const auto reject = [&](std::size_t index, std::uint8_t value) {
        auto bad = bytes;
        bad[index] = value;
        CHECK(!decode_control(Direction::upstream, bad.data(), bad.size()));
    };
    reject(1, 6); reject(2, 255); reject(2, 18); reject(3, 2); reject(7, 0); reject(15, 0);
    reject(19, 1); reject(23, 1); reject(24, 3); reject(25, 0); reject(26, 4); reject(27, 0);
    reject(27, 6); reject(31, 0); reject(35, 2); reject(39, 2); reject(47, 1); reject(75, 1);
    using Result = ControlStream::Result;
    Control out;
    for (unsigned length : {0u, 5u, 6u, 21u, 23u, 73u, 75u, 1024u, 65535u}) {
        ControlStream bad(Direction::upstream);
        CHECK(bad.push(static_cast<std::uint8_t>(length >> 8), 0, out) == Result::partial);
        CHECK(bad.push(static_cast<std::uint8_t>(length), 0, out) == Result::invalid);
        CHECK(bad.push(0, 0, out) == Result::invalid && !bad.finished());
    }
    ControlStream slow(Direction::upstream);
    CHECK(slow.push(0, 1, out) == Result::partial && !slow.finished());
    CHECK(slow.push(74, 5000, out) == Result::partial);
    CHECK(!slow.poll(5001) && slow.push(16, 5001, out) == Result::invalid);
    ControlStream backwards(Direction::upstream);
    CHECK(backwards.push(0, 100, out) == Result::partial && !backwards.poll(99));
    ControlStream stream(Direction::upstream);
    for (int i = 0; i < 2; ++i) {
        for (std::size_t b = 0; b < bytes.size(); ++b)
            CHECK(stream.push(bytes[b], b + static_cast<unsigned>(i) * 100, out) ==
                  (b + 1 == bytes.size() ? Result::complete : Result::partial));
        CHECK(stream.finished() && out.id == 1 && out.pose.position_m[2] == -3);
    }
}

void transitions() {
    Lifecycle relay(source, 1), viewer(sink, 1);
    Group motion{Direction::downstream, 1, 8, 1};
    auto p = ready();
    motion.records[0] = p.pose;
    CHECK(!viewer.motion(22, motion, 0, 1000) && !relay.snapshot(1));
    CHECK(!relay.propose(10, p, 1, 1000) && !viewer.propose(22, p, 1, 1000));
    for (int i = 0; i < 4; ++i) {
        auto bad = p;
        if (i == 0) ++bad.room;
        if (i == 1) ++bad.pose.subject;
        if (i == 2) ++bad.aircraft;
        if (i == 3) ++bad.id;
        CHECK(!relay.propose(11, bad, 1, 1000) && !relay.last());
    }
    const auto advance = [&](std::uint32_t rev, std::uint32_t now) {
        auto original = transport(p, Direction::upstream);
        auto accepted = relay.propose(11, original, rev, now);
        CHECK(accepted && accepted->changed && accepted->reply.request == p.id);
        const auto event = transport(accepted->reply, Direction::downstream);
        CHECK(!viewer.apply(23, event, now));
        auto applied = viewer.apply(22, event, now);
        CHECK(applied && applied->changed);
        auto ack = transport(applied->reply, Direction::upstream);
        CHECK(acknowledges(22, 22, ack, event) && !acknowledges(21, 22, ack, event));
        ++ack.pose.epoch;
        CHECK(!acknowledges(22, 22, ack, event));
        const auto retry = relay.propose(11, original, rev + 1, now);
        CHECK(retry && !retry->changed && retry->reply.id == rev);
        const auto duplicate = viewer.apply(22, event, now);
        CHECK(duplicate && !duplicate->changed && duplicate->reply.id == rev);
        auto conflict = p;
        ++conflict.pose.position_m[0];
        CHECK(!relay.propose(11, conflict, rev + 1, now));
        auto stale = event;
        ++stale.pose.position_m[0];
        CHECK(!viewer.apply(22, stale, now));
        CHECK(viewer.last()->epoch == relay.last()->epoch && viewer.status() == p.status);
        ++p.id;
        p.previous_epoch = p.pose.epoch = event.pose.epoch;
        return event;
    };
    const auto held = advance(3, 1000);
    CHECK(!viewer.motion(22, motion, 0, 1000));
    p.status = Status::active;
    p.action = Action::resume;
    p.pose.capture_ms = 8000;
    p.pose.position_m[0] += 1;
    CHECK(!relay.propose(11, p, 4, 8000));
    p.pose.position_m[0] -= 1;
    advance(4, 8000);
    CHECK(p.pose.epoch == 2 && !viewer.apply(22, held, 8000));
    CHECK(!relay.propose(11, p, 5, 8000)); // Already active.
    p.pose.tick = 12; p.pose.sequence = 2; p.pose.capture_ms = 8050;
    p.pose.position_m[0] += 1;
    motion.records[0] = p.pose;
    CHECK(viewer.motion(22, motion, 0, 8050));
    p.action = Action::hold; p.status = Status::held;
    advance(7, 8050); // Terminal may overtake the last datagram at either hop.
    motion.records[0].tick += 12;
    motion.records[0].sequence++;
    motion.records[0].capture_ms += 50;
    CHECK(!viewer.motion(22, motion, 0, 8100));
    auto snapshot = relay.snapshot(8);
    CHECK(snapshot && snapshot->pose.capture_ms == 8050);
    Lifecycle late(sink, 1);
    CHECK(late.apply(22, transport(*snapshot, Direction::downstream), 50000));
    CHECK(!late.motion(22, motion, 0, 50000) && late.last()->capture_ms == 8050);
    p.action = Action::resume; p.status = Status::active;
    p.pose.sequence = 1; p.pose.capture_ms = 50050;
    advance(9, 50050);
    CHECK(!viewer.motion(22, motion, 0, 50050));
    p.action = Action::crash; p.status = Status::crashed;
    p.pose.tick++; p.pose.sequence++; p.pose.capture_ms += 4;
    advance(10, 50054);
    p.action = Action::resume; p.status = Status::active; p.pose.sequence = 1;
    CHECK(!relay.propose(11, p, 11, 50055)); // A crash needs a reset.
    p.action = Action::reset; p.status = Status::held;
    CHECK(!relay.propose(11, p, 11, 50055)); // Must be tick zero.
    p.pose.tick = 0;
    p.pose.capture_ms = 50056;
    auto reset = advance(11, 50056);
    CHECK(viewer.last()->epoch == 4 && !viewer.last()->tick);
    Control remove{};
    remove.kind = Kind::remove; remove.room = 1; remove.id = 12;
    remove.pose.subject = 1; remove.pose.epoch = 3;
    CHECK(!viewer.apply(22, remove, 50060) && viewer.last());
    remove.pose.epoch++;
    auto retired = viewer.apply(22, transport(remove, Direction::downstream), 50060);
    CHECK(retired && retired->changed && !viewer.last() && acknowledges(22, 22, retired->reply, remove));
    auto retry = viewer.apply(22, remove, 50061);
    CHECK(retry && !retry->changed);
    reset.id = 13;
    CHECK(!viewer.apply(22, reset, 50062) && !viewer.apply(22, *relay.snapshot(13), 50062));
    CHECK(!viewer.motion(22, motion, 0, 50062));
    snapshot->pose.epoch = UINT32_MAX;
    snapshot->id = UINT32_MAX;
    Lifecycle exhausted(sink, 1);
    CHECK(exhausted.apply(22, *snapshot, 50062) && !exhausted.apply(22, held, 50062));
    p.previous_epoch = p.pose.epoch = UINT32_MAX;
    CHECK(!encode_control(p));
}

void cumulative_catch_up() {
    PoseGate relay(source), viewer(sink);
    auto pose = ready().pose;
    CHECK(relay.baseline(11, 1, pose, 1000, true) && viewer.baseline(22, 1, pose, 1000, true));
    Group group{Direction::upstream, 1, 1, 1};
    pose.tick = 60; pose.capture_ms = 1050; pose.sequence = 2;
    group.records[0] = pose;
    CHECK(relay.motion(11, group, 0, 1050)); // Lost before the second hop.
    pose.tick = 120; pose.capture_ms = 1100; pose.sequence = 3;
    group.records[0] = pose;
    CHECK(!relay.motion(11, group, 0, 1100) && !relay.terminal(11, 1, pose, 1100));
    pose.tick = 84; // 100 ms + 250 ms at 240 Hz.
    CHECK(relay.terminal(11, 1, pose, 1100) && viewer.terminal(22, 1, pose, 1100));
}

void quaternion_retries() {
    auto packet = *encode_control(ready());
    // Two accepted wire quaternions that normalize to DIFFERENT orientations
    // but produce identical bytes on the next encoding.
    packet.bytes[60] = 102; packet.bytes[61] = 146;
    packet.bytes[62] = 76; packet.bytes[63] = 146;
    auto first = decode_control(Direction::upstream, packet.bytes.data(), packet.size);
    --packet.bytes[61];
    auto conflict = decode_control(Direction::upstream, packet.bytes.data(), packet.size);
    CHECK(first && conflict && first->pose.attitude != conflict->pose.attitude);
    CHECK(encode_control(*first)->bytes == encode_control(*conflict)->bytes);
    Lifecycle relay(source, 1);
    CHECK(relay.propose(11, *first, 1, 1000));
    CHECK(!relay.propose(11, *conflict, 2, 1000));
    auto repeat = relay.propose(11, *first, 2, 1000);
    CHECK(repeat && !repeat->changed);
}

void delayed_receipt() {
    Lifecycle relay(source, 1);
    Publisher pilot(source, 1);
    auto p = ready().pose;
    CHECK(!pilot.observe(p) && !pilot.begin(Action::resume, p));
    CHECK(pilot.begin(Action::ready, p) && pilot.pending());
    const auto send = [&](std::uint32_t revision) {
        auto request = transport(*pilot.pending(), Direction::upstream);
        auto receipt = relay.propose(11, request, revision, request.pose.capture_ms);
        CHECK(receipt && receipt->changed);
        return transport(receipt->reply, Direction::downstream);
    };
    auto initial = send(1);
    CHECK(!pilot.grant_motion(11, initial, 1000));
    CHECK(!pilot.confirm(12, initial, 1000) && pilot.pending());
    CHECK(pilot.confirm(11, initial, 1000) && !pilot.pending());
    p.capture_ms = 2000;
    CHECK(pilot.begin(Action::resume, p));
    auto resume = send(2);
    CHECK(!pilot.confirm(11, initial, 2000));
    p.tick = 12; p.capture_ms = 2050;
    CHECK(pilot.observe(p) && !pilot.take_motion());
    auto early = pilot;
    CHECK(!early.grant_motion(12, resume, 2050));
    CHECK(!early.grant_motion(11, resume, 3001));
    for (int field = 0; field < 9; ++field) {
        auto wrong = resume;
        switch (field) {
            case 0: ++wrong.room; break;
            case 1: ++wrong.pose.subject; break;
            case 2: ++wrong.pose.epoch; break;
            case 3: ++wrong.request; break;
            case 4: ++wrong.previous_epoch; break;
            case 5: ++wrong.pose.capture_ms; break;
            case 6: ++wrong.pose.tick; break;
            case 7: wrong.pose.position_m[0] += 1; break;
            case 8: wrong.id = 1; break;
        }
        CHECK(!early.grant_motion(11, wrong, 2050) && !early.take_motion());
    }
    CHECK(early.grant_motion(11, resume, 2050) && early.pending() && early.motion_granted());
    CHECK(!early.grant_motion(11, resume, 2050));
    auto first = early.take_motion();
    CHECK(first && first->sequence == 2 && first->epoch == 2 && first->tick == 12);
    auto conflict = resume;
    ++conflict.id;
    CHECK(!early.confirm(11, conflict, 2050) && early.pending());
    auto stopped = early;
    CHECK(stopped.begin(Action::crash, p) && !stopped.take_motion());
    CHECK(stopped.confirm(11, resume, 2050) && stopped.pending()->pose.sequence == 3 &&
          stopped.pending()->pose.epoch == 2 && stopped.pending()->action == Action::crash);
    CHECK(early.confirm(11, resume, 2050) && !early.pending() && !early.motion_granted());
    CHECK(!early.grant_motion(11, resume, 2050));
    p.tick = 24; p.capture_ms = 2100;
    CHECK(early.observe(p) && early.take_motion()->sequence == 3);
    CHECK(pilot.observe(p) && !pilot.take_motion());
    CHECK(pilot.confirm(11, resume, 2100));
    auto newest = pilot.take_motion();
    CHECK(newest && newest->tick == 24 && newest->epoch == 2 && newest->sequence == 2);
    CHECK(!pilot.observe(p) && !pilot.take_motion());
    CHECK(pilot.begin(Action::hold, p));
    CHECK(pilot.confirm(11, send(3), 2100));
    p.capture_ms = 3000;
    CHECK(pilot.begin(Action::resume, p));
    resume = send(4); // Flight continues locally while the receipt is in transit.
    p.tick = 36; p.capture_ms = 3050;
    CHECK(pilot.observe(p) && pilot.begin(Action::hold, p));
    CHECK(pilot.begin(Action::crash, p) && pilot.pending()->action == Action::resume);
    CHECK(!pilot.grant_motion(11, resume, 3050));
    CHECK(!pilot.take_motion() && !pilot.observe(p));
    CHECK(pilot.confirm(11, resume, 3050));
    CHECK(pilot.pending() && pilot.pending()->action == Action::crash);
    CHECK(pilot.pending()->previous_epoch == 3 && pilot.pending()->pose.epoch == 3);
    CHECK(!pilot.take_motion() && !pilot.confirm(11, resume, 3050));
    CHECK(pilot.confirm(11, send(5), 3050) && !pilot.take_motion());
    CHECK(relay.status() == Status::crashed && relay.last()->tick == 36);
    CHECK(!pilot.begin(Action::resume, p));
}
// Compare the one-frame and incremental readers against independent fixtures.
// The test stream carries one direction byte, one length byte and that frame.
int decode_cases() {
    while (std::cin.peek() != EOF) {
        const int code = std::cin.get();
        const int size = std::cin.get();
        std::array<std::uint8_t, 255> bytes{};
        if ((code != 1 && code != 2) || size < 0 ||
            !std::cin.read(reinterpret_cast<char *>(bytes.data()), size)) return 1;
        const auto from = code == 1 ? Direction::upstream : Direction::downstream;
        const auto direct = decode_control(from, bytes.data(), static_cast<std::size_t>(size));
        ControlStream stream(from);
        Control event{};
        unsigned complete = 0;
        for (int i = 0; i < size; ++i) {
            auto result = stream.push(bytes[static_cast<std::size_t>(i)], 0, event);
            if (result == ControlStream::Result::complete) ++complete;
        }
        CHECK(bool(direct) == (complete == 1 && stream.finished()));
        if (!direct) {
            std::cout << "reject\n";
            continue;
        }
        const auto &p = event.pose;
        std::cout << int(event.kind) << ' ' << event.id << ' ' << event.room << ' '
                  << p.subject << ' ' << p.epoch;
        if (event.kind == Kind::proposal || event.kind == Kind::state)
            std::cout << ' ' << event.previous_epoch << ' ' << event.request << ' '
                      << int(event.aircraft) << ' ' << int(event.paint) << ' '
                      << int(event.status) << ' ' << int(event.action) << ' '
                      << p.sequence << ' ' << p.capture_ms << ' ' << p.tick;
        std::cout << '\n';
    }
    return 0;
}

// The fixture supplies authenticated seat changes separately from packet bytes.
// Report the retained state even after rejection so the next case can depend on it.
int admission_cases() {
    std::optional<Lifecycle> model;
    Direction direction{};
    char op{};
    std::uint64_t generation{};
    while (std::cin >> op >> generation) {
        if (op == 'B') {
            std::uint64_t room{};
            std::uint32_t subject{}, code{};
            if (!(std::cin >> room >> subject >> code) || (code != 1 && code != 2)) return 1;
            direction = code == 1 ? Direction::upstream : Direction::downstream;
            model.emplace(Seat{generation, room, subject, direction, 31, 100, 12}, 1);
            continue;
        }
        std::uint32_t revision{};
        std::array<std::uint8_t, 255> bytes{};
        std::size_t size{};
        if (!model || !(std::cin >> revision >> size) || size > bytes.size() || std::cin.get() != ':'
            || !std::cin.read(reinterpret_cast<char *>(bytes.data()), static_cast<std::streamsize>(size))) return 1;
        const char *result = "reject";
        constexpr std::uint32_t now = 1600;
        if (op == 'M') {
            auto group = decode(bytes.data(), size, max_payload);
            if (group && model->motion(generation, *group, 0, now)) result = "move";
        } else if (op == 'C') {
            auto event = decode_control(direction, bytes.data(), size);
            if (event) {
                auto received = direction == Direction::upstream
                    ? model->propose(generation, *event, revision, now) : model->apply(generation, *event, now);
                if (received) result = received->changed ? "change" : "retry";
            }
        } else return 1;
        const auto pose = model->last().value_or(Pose{});
        std::cout << result << ' ' << int(model->status()) << ' ' << pose.subject << ' '
                  << pose.epoch << ' ' << pose.sequence << ' ' << pose.tick << '\n';
    }
    return std::cin.eof() ? 0 : 1;
}
} // namespace

int main(int argc, char **argv) {
    if (argc == 2 && std::string_view(argv[1]) == "--decode-cases") return decode_cases();
    if (argc == 2 && std::string_view(argv[1]) == "--admission-cases") return admission_cases();
    if (argc != 1) return 1;
    framing();
    transitions();
    cumulative_catch_up();
    quaternion_retries();
    delayed_receipt();
    std::cout << "MP-PUB lifecycle " << checks << " checks passed\n";
}
