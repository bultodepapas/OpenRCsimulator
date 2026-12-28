// MP-PUB-02/03. Run independent client workers against a fresh room per
// cycle. Same process here so that leaked descriptors and threads accumulate.
#include "room.hpp"
#include "club_client.hpp"
#include <initializer_list>
#include <map>
#include <memory>
#ifdef __APPLE__
#include <libproc.h>
#else
#include <filesystem>
#endif

using namespace openrc::mp;
using namespace openrc::mp::club;

namespace {
void check_pacing() {
    Pilot a, b;
    a.subject = 1;
    b.subject = 2;
    a.phase = b.phase = Phase::flying;
    check(!b.take_batch(a, 50), "Empty batch");
    a.dirty = b.dirty = true;
    check(b.take_batch(a, 62) && a.take_batch(b, 70), "Delayed first samples");
    check(!b.take_batch(a, 111) && b.take_batch(a, 112) && !a.take_batch(b, 112), "Independent 20 Hz caps");
    // The viewer acknowledged the peer resume, then resumed locally in
    // the same poll. Its own receipt must not starve the peer's poses.
    Control remote{Kind::state, 1, 1};
    remote.pose.subject = a.subject;
    remote.action = Action::reset;
    Control local = remote;
    local.action = Action::resume;
    local.pose.subject = b.subject;
    Pilot::ReceiptDue due{local, 130};
    check(!due.probe_viewer(b.subject, 140) && !due.probe_viewer(a.subject, 139),
          "Probed resume owner or sent too early");
    check(due.probe_viewer(a.subject, 140) && !due.probe_viewer(a.subject, 149) &&
          due.probe_viewer(a.subject, 150) && due.probe_viewer(a.subject, 160) &&
          !due.probe_viewer(a.subject, 170), "Viewer probe spacing or limit");
    due = {local, 130};
    check(due.probe_viewer(a.subject, 169) && !due.probe_viewer(a.subject, 170),
          "Caught up a late viewer probe");
    due = {remote, 130};
    check(!due.probe_viewer(b.subject, 140), "Probed a reset");
    b.awaiting.push_back({remote, 120});
    b.awaiting.push_back({local, 130});
    check(!b.take_batch(a, 170), "Movement overtook an unacknowledged reset");
    b.awaiting.pop_front();
    check(b.take_batch(a, 171), "Viewer resume blocked an acknowledged peer");
    check(b.awaiting.size() == 1 && !b.take_batch(a, 220), "Lost viewer receipt or broke 20 Hz cap");
    b.awaiting.push_back({remote, 190});
    check(!b.take_batch(a, 221), "Pending peer event behind viewer receipt");
    b.awaiting.pop_back();
    b.awaiting.front().event.action = Action::ready;
    check(!b.take_batch(a, 221), "Unconfirmed initial admission");
    b.awaiting.clear();
    check(b.take_batch(a, 221), "Unused slot consumed");
    check(b.take_batch(a, 1000) && !b.take_batch(a, 1001), "Burst after stall");
    a.phase = Phase::gone;
    check(!b.take_batch(a, 1050) && !a.take_batch(b, 1050), "Retired seat");
}

#ifdef __APPLE__
size_t descriptor_count() {
    std::array<proc_fdinfo, 512> entries{};
    int bytes = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, entries.data(), sizeof(entries));
    check(bytes > 0 && size_t(bytes) < sizeof(entries), "Descriptor list unavailable or truncated");
    return size_t(bytes) / sizeof(proc_fdinfo);
}

size_t thread_count() {
    proc_taskinfo info{};
    check(proc_pidinfo(getpid(), PROC_PIDTASKINFO, 0, &info, sizeof(info)) == sizeof(info), "Thread list unavailable");
    return size_t(info.pti_threadnum);
}
#else
size_t entries(const char *path) {
    return size_t(std::distance(std::filesystem::directory_iterator(path), std::filesystem::directory_iterator{}));
}
size_t descriptor_count() { return entries("/proc/self/fd"); }
size_t thread_count() { return entries("/proc/self/task"); }
#endif

void check_joined() {
    // A joined Linux thread can briefly remain in /proc. Never use that
    // transient count as the expected number of threads for later rooms.
    for (int i = 0; i < 100; ++i) {
        if (thread_count() == 1) return;
        std::this_thread::sleep_for(milliseconds(1));
    }
    check(thread_count() == 1, "Unjoined worker");
}

void cycle(const std::string &dir, bool reject_one) {
    QuicTransport net(true, 0, dir, "127.0.0.1");
    Room relay(net);
    auto until = [&](auto ready) {
        const auto start = micros();
        while (true) {
            bool live = relay.poll();
            if (ready()) return;
            check(live && micros() - start < 7000000, "Worker cycle stalled");
            std::this_thread::sleep_for(milliseconds(1));
        }
    };
    {
        Client a(net.port(), dir + "/pilot1");
        auto held = [&](Client &pilot, bool incomplete) {
            const auto clock_start = micros();
            until([&] {
                auto state = pilot.poll();
                check(state.error.empty(), "Client failed while syncing");
                return state.synced;
            });
            Pose pose;
            pose.attitude[0] = 1;
            pose.surface_deg.fill(0);
            if (!incomplete) pose.prop_rpm = 0;
            check(pilot.submit(pose, Status::held, 1, micros() - clock_start), "Held start refused");
        };
        held(a, false);
        until([&] { return a.poll().admitted; });
        {
            Client b(net.port(), dir + "/pilot2");
            held(b, reject_one);
            if (reject_one) {
                until([&] { return !b.poll().error.empty(); });
                check(relay.pilots[1].phase == Phase::gone && a.poll().error.empty(), "Peer failure isolation");
            } else {
                bool seen_a = false, seen_b = false;
                until([&] {
                    auto first = a.poll();
                    auto second = b.poll();
                    check(first.error.empty() && second.error.empty(), "Worker failed");
                    if (first.count) seen_b = first.rows[0].pose.subject == 2 && first.rows[0].status == Status::held;
                    if (second.count) seen_a = second.rows[0].pose.subject == 1 && second.rows[0].status == Status::held;
                    return seen_a && seen_b && second.admitted;
                });
            }
        }
        if (!reject_one) {
            until([&] {
                auto first = a.poll();
                check(first.error.empty(), "Lost survivor");
                return first.count && first.rows[0].pose.subject == 2 && first.rows[0].status == Status{};
            });
        }
        check(relay.pilots[0].phase == Phase::flying, "Lost first slot");
    }
    until([&] { return relay.pilots[0].phase == Phase::gone && relay.pilots[1].phase == Phase::gone; });
}

struct Trial {
    QuicTransport net;
    Room relay;
    Pose origin{};

    explicit Trial(const std::string &dir, bool synchronized = utc_requested())
        : net(true, 0, dir, "127.0.0.1"), relay(net, true, synchronized) {
        origin.attitude[0] = 1;
        origin.surface_deg.fill(0);
        origin.prop_rpm = 0;
    }

    template<typename Ready>
    void until(Ready ready) {
        const auto start = micros();
        for (;;) {
            check(relay.poll() && micros() - start < 7000000, "Pilot transaction timed out");
            if (ready()) return;
            std::this_thread::sleep_for(milliseconds(1));
        }
    }

    Control first_resume() const {
        auto request = relay.pilots[0].ready;
        ++request.id;
        request.previous_epoch = 1;
        request.action = Action::resume;
        request.status = Status::active;
        request.pose.capture_ms = relay.now();
        return request;
    }

    void sync(Client &pilot, std::initializer_list<Client *> idle = {}) {
        until([&] {
            // Keep the game-side poll alive during other pilots' handshakes.
            for (auto *other : idle) {
                const auto pending = other->poll();
                check(pending.error.empty(), pending.error.c_str());
                check(!pending.count, "Unexpected peer update during clock sync");
            }
            auto state = pilot.poll();
            check(state.error.empty(), state.error.c_str());
            return state.synced;
        });
    }

    void ready(Client &pilot) {
        sync(pilot);
        check(pilot.submit(origin, Status::held, 1, pilot.elapsed_usec()), "Held start rejected");
    }
};

void incompatible_clock(const std::string &dir) {
    Trial trial(dir, !utc_requested());
    Client pilot(trial.net.port(), dir + "/pilot1");
    trial.until([&] {
        auto state = pilot.poll();
        check(!state.synced && !state.admitted, "Mixed clocks allowed before refusal");
        return !state.error.empty();
    });
    const auto &seat = trial.relay.pilots[0];
    check(seat.phase == Phase::gone && seat.subject && !seat.probe && !seat.ready.id,
          "Mixed clock room accepted a probe or reserved a seat");
}

void check_presentation_limits() {
    Update batch;
    for (uint32_t i = 0; i < 96; ++i) {
        Row row{};
        row.baseline = i % 3 == 0;
        row.pose.tick = i;
        batch.append(row);
    }
    check(batch.count == 64 && batch.controls == 32, "Lost presentation capacity");
    for (size_t i = 0; i < batch.count; ++i) {
        const auto tick = i < 16 ? 3 * i : 48 + (i - 16);
        check(batch.rows[i].pose.tick == tick, "Reordered presentation queue");
    }
    bool refused = false;
    try { batch.append({{}, Status::held, true}); }
    catch (const std::runtime_error &) { refused = true; }
    check(refused && batch.count == 64 && batch.controls == 32, "Dropped reliable event on overflow");

    Update full;
    for (uint32_t tick = 0; tick <= 40; ++tick) {
        for (uint32_t subject = 1; subject <= 3; ++subject) {
            Row row{};
            row.baseline = !tick;
            row.pose.subject = subject;
            row.pose.tick = tick;
            full.append(row);
        }
    }
    check(full.count == 99 && full.controls == 3, "Lost a peer's motion history");
    for (size_t i = 0; i < full.count; ++i)
        check(full.rows[i].pose.subject == i % 3 + 1 && full.rows[i].pose.tick == (i < 3 ? 0 : 8 + i / 3),
              "Reordered multi-pilot presentation");
}

// The general codec allows missing animation channels. This field requires
// all five. Incomplete movement must not consume the next sequence number.
void incomplete_channels(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    Client viewer(trial.net.port(), dir + "/pilot1");
    trial.ready(viewer);
    trial.until([&] { return viewer.poll().admitted; });
    Client sender(trial.net.port(), dir + "/pilot2");
    trial.ready(sender);
    trial.until([&] { return sender.poll().admitted; });
    check(sender.submit(trial.origin, Status::active, 2, sender.elapsed_usec()), "Resume rejected");
    trial.until([&] {
        return relay.pilots[1].model->status() == Status::active && relay.pilots[0].awaiting.empty();
    });
    viewer.poll();
    Group update{Direction::downstream, relay.room, 1, 1};
    auto &pose = update.records[0];
    pose = *relay.pilots[1].model->last();
    pose.sequence = 2;
    pose.tick = 12;
    pose.capture_ms += 50;
    pose.prop_rpm.reset();
    auto send = [&] {
        const auto packet = encode(update, max_payload).value();
        check(trial.net.send(0, packet.bytes.data(), packet.size, true), "Test datagram refused");
    };
    send();
    const auto deadline = relay.now() + 50;
    trial.until([&] { return relay.now() >= deadline; });
    pose.prop_rpm = 1500;
    ++update.number;
    send();
    trial.until([&] {
        auto state = viewer.poll();
        check(state.error.empty(), "Viewer disconnected on bad motion");
        if (!state.count) return false;
        check(state.count == 1 && !state.rows[0].baseline &&
              state.rows[0].pose.prop_rpm == 1500, "Incomplete animation reached presentation");
        return true;
    });
    Control hold{Kind::state, ++relay.revision, relay.room, 2, 3, 1, 1, Status::held, Action::hold, pose};
    hold.pose.tick += 12;
    hold.pose.capture_ms += 50;
    ++hold.pose.sequence;
    hold.pose.surface_deg[3].reset();
    relay.event(0, hold);
    trial.until([&] {
        auto state = viewer.poll();
        check(!state.count, "Incomplete reliable boundary reached presentation");
        return state.error == "Incomplete Club state";
    });
}

void full_owner_queue(const std::string &dir, bool copy) {
    Trial trial(dir);
    auto &relay = trial.relay;
    auto &p = relay.pilots[0];
    auto &peer = relay.pilots[1];
    Client owner(trial.net.port(), dir + "/pilot1");
    trial.ready(owner);
    trial.until([&] { return owner.poll().admitted && p.awaiting.empty(); });
    Client viewer(trial.net.port(), dir + "/pilot2");
    trial.ready(viewer);
    trial.until([&] { return viewer.poll().admitted && p.awaiting.empty() && peer.awaiting.empty(); });
    // Simulate a pilot who has stopped acknowledging the other airplane.
    p.awaiting.resize(Pilot::receipt_limit, {peer.ready, relay.now()});
    const auto request = trial.first_resume();
    if (copy) {
        relay.propose(0, request, true);
        check(!p.pending_resume && p.model->last()->epoch == 1, "Full queue accepted a copy");
        p.awaiting.pop_front();
        relay.propose(0, request);
        check(p.model->last()->epoch == 2 && p.awaiting.size() == Pilot::receipt_limit,
              "Original request failed after a receipt drained");
        return;
    }
    try {
        relay.propose(0, request);
    } catch (const std::runtime_error &error) {
        check(std::string_view(error.what()) == "Missing lifecycle receipts", "Unexpected resume rejection");
        relay.reject(0, error.what());
    }
    check(p.phase == Phase::gone && p.model->last()->epoch == 1, "Published an unqueued epoch");
    bool removed = false;
    trial.until([&] {
        auto state = viewer.poll();
        check(state.error.empty() && state.admitted, "Full owner queue lost healthy viewer");
        if (state.count)
            removed = state.count == 1 && state.rows[0].status == Status{} && state.rows[0].pose.epoch == 1;
        return removed && peer.awaiting.empty();
    });
}

// Stop polling after a real admission. Deliver the two copies in a known
// order and inspect the relay before it flushes anything to the worker.
void resume_proposal(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    auto &p = relay.pilots[0];
    Client owner(trial.net.port(), dir + "/pilot1");
    trial.ready(owner);
    trial.until([&] { return owner.poll().admitted && p.awaiting.empty(); });
    const auto revision = relay.revision;
    const auto request = trial.first_resume();
    auto ignored = [&](const Control &bad) {
        relay.propose(0, bad, true);
        check(!p.pending_resume && relay.revision == revision && p.model->status() == Status::held,
              "Invalid resume copy advanced lifecycle");
    };
    auto bad = request;
    ++bad.id;
    ignored(bad);
    bad = request;
    ++bad.pose.subject;
    ignored(bad);
    bad = request;
    ++bad.room;
    ignored(bad);
    bad = request;
    bad.pose.position_m[0] += 1;
    ignored(bad);
    bad = request;
    bad.action = Action::reset;
    bad.status = Status::held;
    ignored(bad);
    p.stream.frame.size = 1;
    ignored(request);
    p.stream.frame.size = 0;
    p.awaiting.push_back({p.ready, relay.now()});
    ignored(request);
    p.awaiting.clear();
    relay.propose(0, request, true);
    relay.propose(0, request, true);
    check(p.pending_resume == request.id && p.awaiting.size() == 1 &&
          p.model->last()->epoch == 2 && relay.revision == revision + 1, "Resume copy not unique");
    const auto due = p.awaiting.front();
    auto refuse = [&](Control conflict) {
        try {
            relay.control(0, parse(encode_control(conflict).value(), Direction::upstream));
        } catch (const std::runtime_error &) {
            return;
        }
        throw std::runtime_error("Accepted conflicting ordered request or premature APPLIED");
    };
    Control ack{Kind::applied, due.event.id, relay.room};
    ack.pose = due.event.pose;
    refuse(ack);
    bad = request;
    ++bad.pose.capture_ms;
    refuse(bad);
    bad = request;
    ++bad.id;
    refuse(bad);
    relay.propose(0, request);
    relay.propose(0, request, true);
    check(!p.pending_resume && p.awaiting.size() == 1 && p.awaiting.front().sent == due.sent &&
          relay.revision == revision + 1, "Stream match repeated or refreshed the event");
    relay.control(0, parse(encode_control(ack).value(), Direction::upstream));
    check(p.awaiting.empty(), "Matched resume still awaiting APPLIED");
}

// Hold back only the owner's ordered acceptance. Use the real client, QUIC,
// validator and copy scheduler, with a manually delayed stream write.
void delayed_owner_receipt(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    auto &source = relay.pilots[0];
    Client owner(trial.net.port(), dir + "/pilot1");
    trial.ready(owner);
    trial.until([&] { return owner.poll().admitted && source.awaiting.empty(); });
    check(owner.submit(trial.origin, Status::active, 2, owner.elapsed_usec()), "Resume rejected");
    const auto start = relay.now();
    while (source.awaiting.empty()) {
        check(relay.now() - start < 1000, "Missing resume proposal");
        trial.net.poll();
        std::array<uint8_t, 1200> buf{};
        size_t size;
        bool datagram;
        if (trial.net.receive(0, buf.data(), buf.size(), size, datagram)) {
            check(!datagram, "Motion before acceptance");
            source.stream.read(buf.data(), size, Direction::upstream, relay.now(), [&](auto m) {
                if (!m.control) return relay.control(0, m);
                auto receipt = source.model->propose(1, *m.control, ++relay.revision, relay.now());
                check(receipt && receipt->changed && receipt->reply.action == Action::resume, "Invalid resume");
                source.awaiting.push_back({receipt->reply, relay.now(), true});
            });
        }
        std::this_thread::sleep_for(milliseconds(1));
    }
    const auto resume = source.awaiting.front().event;
    const auto accepted = relay.now();
    auto wait = [&](uint32_t elapsed) {
        trial.until([&] {
            auto state = owner.poll();
            check(state.error.empty() && !state.count && state.confirmed_hold_tick == 0 &&
                  source.awaiting.size() == 1, "Copy advanced the ordered lifecycle");
            return relay.now() - accepted >= elapsed;
        });
    };
    auto pose = trial.origin;
    for (uint32_t n = 1; n <= 4; ++n) {
        wait(50 * n);
        pose.tick = 12 * n;
        check(owner.submit(pose, Status::active, 2, owner.elapsed_usec()), "Early pose rejected");
    }
    wait(250);
    check(source.model->last()->tick == 48 && source.model->last()->sequence == 5 &&
          source.model->last()->epoch == 2, "Motion blocked by delayed owner receipt");
    pose.tick = 60;
    check(owner.submit(pose, Status::held, 2, owner.elapsed_usec()), "Hold rejected");
    wait(290);
    check(source.model->status() == Status::active, "Hold overtook ordered resume");
    relay.send(0, encode_control(resume).value());
    trial.until([&] {
        auto state = owner.poll();
        check(state.error.empty(), "Lost owner while recovering resume");
        return state.confirmed_hold_tick == 60 && source.awaiting.empty();
    });
    check(source.model->status() == Status::held && source.model->last()->sequence == 6,
          "Hold lost or sequence restarted");
    std::puts("MP-PUB delayed owner acceptance PASS.");
}

// Hold back only the return leg of APPLIED. Movement that overtakes
// RESUME must be discarded, then a fresh update can travel while the
// receipt is still on its way to the relay.
void delayed_resume_receipt(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    Client viewer(trial.net.port(), dir + "/pilot1");
    trial.ready(viewer);
    trial.until([&] { return viewer.poll().admitted; });
    Client sender(trial.net.port(), dir + "/pilot2");
    trial.ready(sender);
    auto &receiver = relay.pilots[0];
    auto &source = relay.pilots[1];
    trial.until([&] { return sender.poll().admitted && receiver.awaiting.empty() && source.awaiting.empty(); });
    auto held = viewer.poll();
    check(held.count == 1 && held.rows[0].status == Status::held, "Missing peer before resume");
    Group early{Direction::downstream, relay.room, relay.next_group++, 1};
    auto &pose = early.records[0];
    pose = *source.model->last();
    pose.epoch = 2;
    pose.sequence = 2;
    pose.tick = 12;
    pose.capture_ms = relay.now() + 50;
    pose.prop_rpm = 999;
    auto packet = encode(early, max_payload).value();
    check(trial.net.send(0, packet.bytes.data(), packet.size, true), "Early movement refused by QUIC");
    trial.until([&] { return relay.now() >= pose.capture_ms; });
    check(!viewer.poll().count, "Movement displayed before resume");

    check(sender.submit(trial.origin, Status::active, 2, sender.elapsed_usec()), "Resume rejected");
    trial.until([&] { return source.model->status() == Status::active; });
    const auto start = relay.now();
    bool resumed = false, sent = false, moved = false;
    while (!moved && relay.now() - start < 1000) {
        trial.net.poll();
        relay.step(1); // Leave the viewer's control stream unread.
        relay.forward_motion();
        auto state = viewer.poll();
        check(state.error.empty() && sender.poll().error.empty(), "Failed during delayed receipt");
        for (size_t i = 0; i < state.count; ++i) {
            const auto &row = state.rows[i];
            check(row.status == Status::active && row.pose.epoch == 2, "Wrong active state");
            if (!resumed) {
                check(row.baseline && !row.pose.tick, "Missing active baseline");
                resumed = true;
            } else {
                check(!moved && !row.baseline && row.pose.sequence == 2 && row.pose.tick == 12 &&
                      row.pose.prop_rpm == 1500, "Replayed or duplicated premature movement");
                moved = true;
            }
        }
        if (!sent && relay.now() - start >= 50) {
            auto next = trial.origin;
            next.tick = 12;
            next.prop_rpm = 1500;
            check(sender.submit(next, Status::active, 2, sender.elapsed_usec()), "Movement rejected");
            sent = true;
        }
        std::this_thread::sleep_for(milliseconds(1));
    }
    check(resumed && source.model->last()->tick == 12, "Missing source movement");
    check(moved, "Movement blocked waiting for return leg of APPLIED");
    check(receiver.awaiting.size() == 1 && receiver.awaiting.front().event.action == Action::resume,
          "Resume receipt prematurely consumed");
    // Only the current resume can proceed. None of the earlier membership
    // or epoch changes may be outstanding, even behind a local event.
    auto pending = receiver;
    auto active = source;
    active.dirty = true;
    const auto next = pending.next_batch;
    auto &event = pending.awaiting.front().event;
    --event.pose.epoch;
    check(!pending.take_batch(active, next), "Movement overtook older epoch");
    ++event.pose.epoch;
    ++event.pose.subject;
    check(pending.may_forward(active), "Unrelated pilot blocked movement");
    --event.pose.subject;
    for (auto action : {Action::ready, Action::snapshot, Action::hold, Action::crash, Action::reset}) {
        event.action = action;
        check(!pending.take_batch(active, next), "Movement overtook membership or stop");
    }
    event.action = Action::resume;
    check(pending.take_batch(active, next) && !pending.take_batch(active, next+49),
          "Resume altered batch pacing");
    trial.until([&] { return receiver.awaiting.empty(); });
    check(!viewer.poll().count && !source.dirty, "Motion resent after APPLIED");
    std::puts("MP-PUB delayed resume receipt PASS.");
}

// Keep the receiving window stalled for more than 32 sends, but less
// than the five-second lease. The final pause must reach the next poll
// along with the latest motion, even if nothing drains the old poses.
void stalled_window(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    Pose pose = trial.origin;
    Client viewer(trial.net.port(), dir + "/pilot1");
    trial.ready(viewer);
    trial.until([&] { return viewer.poll().admitted; });
    Client sender(trial.net.port(), dir + "/pilot2");
    trial.ready(sender);
    trial.until([&] { return sender.poll().admitted; });
    auto &receiver = relay.pilots[0];
    auto &source = relay.pilots[1];
    trial.until([&] { return source.awaiting.empty() && receiver.awaiting.empty(); });
    check(viewer.poll().admitted, "Viewer not admitted");
    check(sender.submit(pose, Status::active, 2, sender.elapsed_usec()), "Resume rejected");
    trial.until([&] { return source.model->status() == Status::active && receiver.awaiting.empty(); });
    int64_t capture = 0;
    for (uint32_t n = 1; n <= 40; ++n) {
        trial.until([&] { return relay.now() >= receiver.next_batch; });
        pose.tick = n * 12;
        capture = sender.elapsed_usec();
        check(sender.submit(pose, Status::active, 2, capture), "Motion rejected");
        trial.until([&] { return source.model->last()->tick == pose.tick && !source.dirty; });
    }
    trial.until([&] { return relay.now() >= receiver.next_batch; });
    check(sender.submit(pose, Status::held, 2, capture), "Pause rejected");
    trial.until([&] { return source.model->status() == Status::held; });
    const auto deadline = relay.now() + 500;
    trial.until([&] { return receiver.awaiting.empty() || receiver.phase == Phase::gone || relay.now() >= deadline; });
    auto batch = viewer.poll();
    check(batch.error.empty(), batch.error.c_str());
    check(receiver.phase == Phase::flying && receiver.awaiting.empty(), "Motion displaced a pause");
    check(batch.count == 34 && batch.rows[0].baseline && batch.rows[0].status == Status::active &&
          batch.rows[33].baseline && batch.rows[33].status == Status::held &&
          batch.rows[33].pose.tick == pose.tick, "Lost or reordered boundaries");
    for (size_t i = 1; i <= 32; ++i)
        check(!batch.rows[i].baseline && batch.rows[i].pose.tick == (i + 8) * 12, "Stale queued motion");
    check(!viewer.poll().count, "Delivered stalled update twice");
}

// Drop a roster member on either side of INSTALLED. The joining pilot
// should keep the same held start, clock, subject and transaction deadline.
void departure_during_join(const std::string &dir, Phase at, bool keep_member = false) {
    Trial trial(dir);
    auto &relay = trial.relay;
    Pose pose = trial.origin;
    Client departing(trial.net.port(), dir + "/pilot1");
    trial.ready(departing);
    trial.until([&] { return departing.poll().admitted; });
    std::unique_ptr<Client> survivor;
    if (keep_member) {
        survivor = std::make_unique<Client>(trial.net.port(), dir + "/pilot3");
        trial.ready(*survivor);
        trial.until([&] { return survivor->poll().admitted; });
    }
    const auto members = keep_member ? 2u : 1u;
    Client joining(trial.net.port(), dir + "/pilot2");
    trial.ready(joining);
    const auto &pilot = relay.pilots[members];
    trial.until([&] { return pilot.phase == at; });
    check(pilot.member_id == members && pilot.member_count == members && pilot.subject == members + 1,
          "Expected occupied roster");
    const auto transaction = pilot.transaction;
    trial.net.close(0);
    bool snapshot = false, removed = false, retained = false;
    trial.until([&] {
        auto state = joining.poll();
        check(state.error.empty() && state.subject == members + 1, "Lost joining pilot");
        for (size_t i = 0; i < state.count; ++i) {
            const auto &row = state.rows[i];
            if (row.pose.subject == 2) {
                check(keep_member && !retained && !removed && row.baseline && row.status == Status::held,
                      "Unexpected surviving member");
                retained = true;
                continue;
            }
            check(at == Phase::baseline && row.baseline && row.pose.subject == 1 && !removed,
                  "Displayed a member without a snapshot");
            if (!snapshot && row.status == Status::held) snapshot = true;
            else if (snapshot && row.status == Status{}) removed = true;
            else check(false, "Wrong departure order");
        }
        return state.admitted && state.confirmed_hold_tick == 0 && pilot.awaiting.empty();
    });
    check(retained == keep_member && removed == (at == Phase::baseline) && transaction == pilot.transaction &&
          pilot.phase == Phase::flying && pilot.model->status() == Status::held,
          "Departure changed the join transaction");
    check(joining.submit(pose, Status::active, 2, joining.elapsed_usec()), "Resume after join rejected");
    trial.until([&] { return pilot.model->status() == Status::active && pilot.awaiting.empty(); });
}

void four_pilots(const std::string &dir) {
    Trial trial(dir);
    const auto port = trial.net.port();
    using Roster = std::map<uint32_t, Status>;
    const auto expect = [&](Client &pilot, Roster peers, uint32_t tick, bool baseline = true,
                            uint32_t held_tick = 0) {
        trial.until([&] {
            const auto state = pilot.poll();
            check(state.error.empty(), state.error.c_str());
            peers.erase(state.subject);
            for (size_t i = 0; i < state.count; ++i) {
                const auto &row = state.rows[i];
                auto peer = peers.find(row.pose.subject);
                check(peer != peers.end() && row.status == peer->second && row.baseline == baseline,
                      "Unexpected, duplicate or missing peer state");
                if (row.status != Status{})
                    check(row.pose.tick == (held_tick && row.status == Status::held ? held_tick : tick) &&
                          row.pose.position_m[0] == (tick ? peer->first : 0),
                          "Crossed peer histories");
                peers.erase(peer);
            }
            return state.admitted && peers.empty();
        });
    };
    // Subject 2 loads slowly. Subject 3 arrives and leaves before it,
    // so the first pilot must still accept a previously unseen lower ID.
    Client first(port, dir + "/pilot1");
    trial.ready(first);
    expect(first, {}, 0);
    Client slow(port, dir + "/pilot2");
    trial.sync(slow, {&first});
    {
        Client temporary(port, dir + "/pilot3");
        trial.ready(temporary);
        expect(temporary, {{1, Status::held}}, 0);
        expect(first, {{3, Status::held}}, 0);
    }
    expect(first, {{3, Status{}}}, 0);
    trial.until([&] { return trial.relay.pilots[2].phase == Phase::pending; });
    Client fourth(port, dir + "/pilot4");
    trial.sync(fourth, {&first, &slow});
    auto fifth = std::make_unique<Client>(port, dir + "/pilot3");
    trial.sync(*fifth, {&first, &slow, &fourth});
    for (auto *p : {&slow, &fourth, fifth.get()})
        check(p->submit(trial.origin, Status::held, 1, p->elapsed_usec()), "Concurrent start failed");

    const auto held = Status::held, active = Status::active;
    const std::map<uint32_t, Client *> pilots{{1, &first}, {2, &slow}, {4, &fourth}, {5, fifth.get()}};
    for (auto [subject, p] : pilots) {
        expect(*p, {{1, held}, {2, held}, {4, held}, {5, held}}, 0);
        check(p->poll().subject == subject, "Unexpected pilot ID");
    }
    for (auto [subject, p] : pilots)
        check(p->submit(trial.origin, active, 2, p->elapsed_usec()), "Simultaneous resume failed");
    for (auto [subject, p] : pilots)
        expect(*p, {{1, active}, {2, active}, {4, active}, {5, active}}, 0);
    trial.until([&] {
        for (const auto &p : trial.relay.pilots)
            if (!p.awaiting.empty()) return false;
        return true;
    });
    // Keep the next send slot closed until all four samples have arrived.
    // Each viewer must then receive three distinct poses in one datagram.
    for (auto &p : trial.relay.pilots) p.next_batch = UINT32_MAX;
    const auto before = trial.relay.next_group;
    Pose motion = trial.origin;
    motion.tick = 12;
    int64_t first_capture = 0;
    for (auto [subject, p] : pilots) {
        motion.position_m[0] = subject;
        const auto capture = p->elapsed_usec();
        if (subject == 1) first_capture = capture;
        check(p->submit(motion, active, 2, capture), "Motion failed");
    }
    trial.until([&] {
        for (const auto &p : trial.relay.pilots)
            if (!p.dirty) return false;
        return true;
    });
    for (auto &p : trial.relay.pilots) p.next_batch = 0;
    for (auto [subject, p] : pilots)
        expect(*p, {{1, active}, {2, active}, {4, active}, {5, active}}, 12, false);
    check(trial.relay.next_group == before + pilots.size(), "Split the downstream batch");
    motion.position_m[0] = 1;
    check(first.submit(motion, held, 2, first_capture), "Hold failed");
    for (auto *p : {&slow, &fourth, fifth.get()}) expect(*p, {{1, held}}, 12);
    fifth.reset();
    for (auto *p : {&first, &slow, &fourth}) expect(*p, {{5, Status{}}}, 0);
    trial.until([&] { return trial.relay.pilots[3].phase == Phase::pending; });
    Client replacement(port, dir + "/pilot3");
    // QUIC slot retirement can outlast the one-second live pose window.
    // Keep the held pilot frozen and give both flying pilots a fresh sample
    // after clock sync, before the replacement asks for its roster.
    trial.sync(replacement, {&first, &slow, &fourth});
    motion.tick = 24;
    for (auto id : {2u, 4u}) {
        motion.position_m[0] = id;
        auto &pilot = *pilots.at(id);
        check(pilot.submit(motion, active, 2, pilot.elapsed_usec()), "Fresh motion before replacement failed");
    }
    for (auto *p : {&first, &slow, &fourth}) expect(*p, {{2, active}, {4, active}}, 24, false);
    trial.ready(replacement);
    expect(replacement, {{1, held}, {2, active}, {4, active}}, 24, true, 12);
    for (auto *p : {&first, &slow, &fourth}) expect(*p, {{6, held}}, 0);
    motion.tick = 36;
    motion.position_m[0] = 2;
    const auto capture = slow.elapsed_usec();
    check(slow.submit(motion, active, 2, capture), "Motion after replacement failed");
    for (auto *p : {&first, &fourth, &replacement}) expect(*p, {{2, active}}, 36, false);
    // Two failing viewers must not cause a removal to overtake the hold
    // being broadcast to the last healthy viewer.
    auto &relay = trial.relay;
    trial.until([&] {
        for (const auto &p : relay.pilots)
            if (!p.awaiting.empty()) return false;
        return true;
    });
    for (auto &p : relay.pilots)
        if (p.subject == 1 || p.subject == 4)
            p.awaiting.resize(Pilot::receipt_limit, {p.ready, relay.now()});
    check(slow.submit(motion, held, 2, capture), "Hold after replacement failed");
    expect(replacement, {{2, held}, {1, Status{}}, {4, Status{}}}, 36);
    expect(slow, {{1, Status{}}, {4, Status{}}}, 0);
    std::puts("MP-PUB four pilots PASS. 12 motion paths, hold, departure and fresh mixed roster.");
}

// Keep the first pilot admitted while the other cancels a loading attempt,
// joins, leaves and joins again. The slot must never restore its old subject.
void replace_pilot(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    Client survivor(trial.net.port(), dir + "/pilot1");
    trial.ready(survivor);
    trial.until([&] { return survivor.poll().admitted; });
    {
        Client cancel(trial.net.port(), dir + "/pilot2");
        check(cancel.progress(1) && !cancel.progress(1) && !cancel.progress(0), "Loading progress");
        trial.until([&] { return cancel.poll().synced && relay.pilots[1].lease.stage == 1; });
        check(cancel.progress(9), "Loading checkpoint");
        trial.until([&] { return relay.pilots[1].lease.stage == 9; });
    }
    const auto released = [&] {
        trial.until([&] {
            auto state = survivor.poll();
            check(state.error.empty() && state.admitted && !state.count, "Unexpected peer after leave");
            return relay.pilots[1].phase == Phase::pending;
        });
    };
    released();
    Pose pose;
    pose.attitude[0] = 1;
    pose.surface_deg.fill(0);
    pose.prop_rpm = 0;
    for (uint32_t subject : {3u, 4u, 5u}) {
        {
            Client replacement(trial.net.port(), dir + "/pilot2");
            trial.sync(replacement, {&survivor});
            const auto capture = survivor.elapsed_usec();
            auto expected = Status::held;
            if (subject != 3) {
                check(survivor.submit(pose, Status::active, subject - 2, capture), "Resume failed");
                expected = subject == 4 ? Status::active : Status::crashed;
                if (expected == Status::crashed)
                    check(survivor.submit(pose, expected, 3, capture), "Crash failed");
                trial.until([&] {
                    return survivor.poll().confirmed_hold_tick == -1 &&
                           relay.pilots[0].model->status() == expected && relay.pilots[0].awaiting.empty();
                });
            }
            trial.ready(replacement);
            bool seen = false, snapshot = false;
            trial.until([&] {
                auto first = survivor.poll();
                auto next = replacement.poll();
                check(first.error.empty() && next.error.empty(), "Failed replacement");
                if (first.count) seen = first.rows[0].pose.subject == subject;
                if (next.count) snapshot = next.rows[0].pose.subject == 1 &&
                                           next.rows[0].baseline && next.rows[0].status == expected;
                return seen && snapshot && next.admitted && next.subject == subject;
            });
            if (subject == 4) {
                trial.until([&] { return relay.pilots[1].awaiting.empty() && relay.pilots[0].awaiting.empty(); });
                // Simulate an unresponsive viewer right when the other pilot
                // pauses. The pause confirmation must precede its removal.
                auto &backlog = relay.pilots[1].awaiting;
                backlog.resize(16, {{}, relay.now()});
                check(survivor.submit(pose, Status::held, 2, capture), "Pause failed");
                trial.until([&] {
                    auto state = survivor.poll();
                    check(state.error.empty(), "Peer eviction invalidated survivor receipt");
                    if (!state.count) return false;
                    check(state.confirmed_hold_tick == 0 && state.rows[0].pose.subject == subject &&
                          state.rows[0].status == Status{}, "Removal overtook pause");
                    return true;
                });
            }
        }
        if (subject != 4) trial.until([&] {
            auto state = survivor.poll();
            return state.count && state.rows[0].pose.subject == subject && state.rows[0].status == Status{};
        });
        released();
    }
    std::puts("MP-PUB loading cancel and fresh subjects on mutual TLS PASS.");
}
// A single occupied room, unlike the short test which recreates the
// relay. Only the visitor's worker and authenticated connection change.
void successive_admissions(const std::string &dir) {
    Trial trial(dir);
    auto &relay = trial.relay;
    Client survivor(trial.net.port(), dir + "/pilot1");
    trial.ready(survivor);
    trial.until([&] { return survivor.poll().admitted; });
    Pose pose = trial.origin;
    check(survivor.submit(pose, Status::active, 2, survivor.elapsed_usec()), "First resume failed");
    auto next = survivor.elapsed_usec() + 50000;
    auto fly = [&] {
        const auto now = survivor.elapsed_usec();
        if (now >= next) {
            pose.tick += 12;
            check(survivor.submit(pose, Status::active, 2, now), "Lost continuous publisher");
            next = now + 50000;
        }
        auto state = survivor.poll();
        check(state.error.empty() && state.subject == 1 && state.admitted, "Survivor disconnected");
        return state;
    };
    trial.until([&] { return !fly().count && relay.pilots[0].model->last()->tick > 0; });
    const auto fds = descriptor_count();
    uint32_t last_tick = 0;
    for (uint32_t subject = 2; subject <= 51; ++subject) {
        {
            Client visitor(trial.net.port(), dir + "/pilot2");
            trial.ready(visitor);
            bool held = false, snapshot = false, moving = false;
            trial.until([&] {
                const auto guest = visitor.poll();
                check(guest.error.empty(), guest.error.c_str());
                check(guest.subject == subject, "Reused a retired subject");
                for (size_t i = 0; i < guest.count; ++i) {
                    const auto &row = guest.rows[i];
                    check(row.pose.subject == 1 && row.pose.epoch == 2 && row.status == Status::active &&
                          row.baseline == !snapshot && row.pose.tick > last_tick, "Stale visitor snapshot or motion");
                    last_tick = row.pose.tick;
                    snapshot = true;
                    moving |= !row.baseline;
                }
                const auto state = fly();
                if (state.count) {
                    const auto &row = state.rows[0];
                    check(!held && state.count == 1 && row.pose.subject == subject && row.baseline &&
                          row.status == Status::held && row.pose.epoch == 1, "Unexpected visitor start");
                    held = true;
                }
                return snapshot && moving && held && guest.admitted && guest.confirmed_hold_tick == 0;
            });
            check(visitor.submit(trial.origin, Status::active, 2, visitor.elapsed_usec()), "Visitor resume refused");
            trial.until([&] {
                auto state = fly();
                if (!state.count) return false;
                const auto &row = state.rows[0];
                check(state.count == 1 && row.baseline && row.pose.subject == subject &&
                      row.status == Status::active && row.pose.epoch == 2, "Lost visitor resume");
                return true;
            });
        }
        bool removed = false;
        trial.until([&] {
            auto state = fly();
            if (state.count) {
                const auto &row = state.rows[0];
                check(!removed && state.count == 1 && row.baseline && row.pose.subject == subject &&
                      row.status == Status{} && row.pose.epoch == 2, "Lost or duplicate removal");
                removed = true;
            }
            return removed && relay.pilots[1].phase == Phase::pending && relay.pilots[0].awaiting.empty();
        });
        check(descriptor_count() == fds && thread_count() == 2, "Leaked visitor resource");
    }
    std::printf("MP-PUB 50 successive admissions PASS. One active epoch through tick %u.\n", pose.tick);
}
} // namespace

int main(int argc, char **argv) try {
    if (argc == 3 && std::string_view(argv[2]) == "--rejoin") {
        successive_admissions(argv[1]);
        check_joined();
        return 0;
    }
    check(argc == 2, "Expected fixture directory");
    check_pacing();
    check_presentation_limits();
    incompatible_clock(argv[1]);
    resume_proposal(argv[1]);
    full_owner_queue(argv[1], false);
    full_owner_queue(argv[1], true);
    check_joined();
    delayed_owner_receipt(argv[1]);
    delayed_resume_receipt(argv[1]);
    incomplete_channels(argv[1]);
    departure_during_join(argv[1], Phase::roster);
    departure_during_join(argv[1], Phase::baseline);
    departure_during_join(argv[1], Phase::roster, true);
    departure_during_join(argv[1], Phase::baseline, true);
    four_pilots(argv[1]);
    check_joined();
    stalled_window(argv[1]);
    replace_pilot(argv[1]);
    check_joined();
    cycle(argv[1], true);
    check_joined();
    const auto fds = descriptor_count();
    for (int i = 0; i < 50; ++i) {
        cycle(argv[1], false);
        check(descriptor_count() == fds, "Leaked descriptor");
        check_joined();
    }
    std::puts("MP-PUB workers PASS. 50 rooms, 100 workers, peer removal, descriptors and threads released.");
    return 0;
} catch (const std::exception &error) {
    std::fprintf(stderr, "MP-PUB workers failed: %s\n", error.what());
    return 1;
}
