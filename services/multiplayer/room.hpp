// MP-PUB-02. Two seats on a dedicated relay. No simulation, files or scene data
// from clients. A new run allocates a new incarnation and new connections.
#pragma once
#include "club.hpp"
#include "transport.hpp"
#include <sys/random.h>
#include <unistd.h>
#include <cstdio>
#include <deque>

namespace openrc::mp::club {

enum class Phase { pending, handshake, loading, queued, roster, baseline, flying, gone };

struct Pilot {
    Phase phase = Phase::pending;
    Stream stream;
    LoadingLease lease;
    uint32_t subject{}, activity{}, probe{}, transaction{}, revision{}, member_id{};
    std::optional<Lifecycle> model;
    Control ready;
    struct ReceiptDue { Control event; uint32_t sent; bool copy_resume{}; };
    std::deque<ReceiptDue> awaiting;
    bool dirty{};
    uint32_t next_batch{};

    // An empty batch consumes no send slot. After jitter or a stall the
    // first fresh pose can go immediately, without granting catch-up credit.
    bool take_batch(const Pilot &source, uint32_t time) {
        if (time < next_batch || !source.dirty || source.phase != Phase::flying ||
            phase != Phase::flying) return false;
        // Both pilots must have installed the member. Once the relay has
        // accepted a resume, the viewer gates movement on that epoch locally.
        // APPLIED can still be in flight. Keep it queued with its deadline.
        for (const auto &due : awaiting) {
            const auto &event = due.event;
            if (event.action == Action::ready) return false;
            if (event.pose.subject == subject) continue;
            if (event.kind != Kind::state || event.action != Action::resume ||
                event.pose.subject != source.subject || !source.model || !source.model->last() ||
                event.pose.epoch != source.model->last()->epoch) return false;
        }
        next_batch = time + 50;
        return true;
    }
};

struct Room {
    uint64_t room{};
    uint32_t next_subject = 1, revision = 1, next_group = 1;
    const int64_t start = micros();
    QuicTransport &net;
    std::array<Pilot, 2> pilots;

    const bool reusable;
    const bool utc;
    UtcBridge reference;
    bool trace_start{};
    explicit Room(QuicTransport &transport, bool allow_rejoin = false, bool synchronized = utc_requested())
        : net(transport), reusable(allow_rejoin), utc(synchronized) {
        check(getentropy(&room, sizeof room) == 0 && room, "Room identity unavailable");
    }
    uint32_t now() const { return uint32_t((micros() - start) / 1000); }
    // Short, opt-in trace for the shared-clock fixture. Never log poses.
    void trace(const char *stage, const Pose &pose) const {
        if (!trace_start || pose.epoch != 2 || pose.sequence > 10) return;
        std::printf("START %u %s %u %lld\n", pose.subject, stage, pose.sequence, static_cast<long long>(micros()));
        std::fflush(stdout);
    }
    void send(size_t i, const Frame &frame) {
        check(net.send(i, frame.bytes.data(), frame.size, false), "Relay control backlog");
    }
    void event(size_t i, const Control &control) {
        auto &acks = pilots[i].awaiting;
        check(acks.size() < 16, "Missing lifecycle receipts");
        send(i, encode_control(control).value());
        acks.push_back({control, now()});
    }
    void broadcast(size_t i, const Control &change) {
        auto status = pilots[1-i].phase;
        if (status != Phase::flying && status != Phase::baseline) return;
        try {
            event(1-i, change);
        } catch (const std::runtime_error &error) {
            // The receiver owns its queue. Never evict a healthy sender
            // when the other pilot stops acknowledging.
            reject(1-i, error.what());
        }
    }
    void propose(size_t i, const Control &request) {
        auto &p = pilots[i];
        check(complete(request.pose), "Incomplete Stik state");
        auto receipt = p.model->propose(1, request, revision + 1, now());
        check(bool(receipt), "Rejected proposal");
        if (receipt->changed) {
            ++revision;
            p.dirty = false;
            if (request.action == Action::resume) trace("accepted", receipt->reply.pose);
        }
        // A failed broadcast can issue a later removal back to this pilot.
        // Queue the transition first to preserve reliable revision order.
        event(i, receipt->reply);
        if (receipt->changed && request.action == Action::resume)
            p.awaiting.back().copy_resume = true;
        if (receipt->changed) broadcast(i, receipt->reply);
    }
    void admit(size_t i) {
        auto &p = pilots[i];
        auto receipt = p.model->propose(1, p.ready, revision + 1, now());
        check(receipt && receipt->changed, "Rejected held start");
        send(i, envelope(admitted, ++revision, room, p.subject));
        event(i, receipt->reply);
        p.phase = Phase::flying;
        broadcast(i, receipt->reply);
        std::printf("Admitted subject %u at revision %u\n", p.subject, revision);
        std::fflush(stdout);
    }
    void roster(size_t i) {
        auto &p = pilots[i];
        auto &other = pilots[1-i];
        if (other.phase == Phase::roster || other.phase == Phase::baseline) return;
        p.phase = Phase::roster;
        p.revision = revision;
        p.member_id = other.phase == Phase::flying ? other.subject : 0;
        send(i, envelope(begin, revision, room, p.member_id ? 1 : 0));
        if (p.member_id) send(i, envelope(member, revision, room, p.member_id));
        send(i, envelope(end, revision, room, p.member_id ? 1 : 0));
    }
    void control(size_t i, const Message &m) {
        auto &p = pilots[i];
        p.activity = now();
        if (p.phase == Phase::handshake) {
            check(m.type == hello, "Expected HELLO");
            check(next_subject != UINT32_MAX, "Room identity exhausted");
            p.subject = next_subject++;
            p.lease.start = p.activity;
            p.model.emplace(seat(room, p.subject, Direction::upstream), 1);
            p.phase = Phase::loading;
            send(i, envelope(welcome, 1, room, p.subject));
            return;
        }
        check(m.room == room, "Stale room");
        if (m.type == ping || m.type == utc_ping) {
            check((m.type == utc_ping) == utc, "Club clock mode mismatch");
            check(m.id == ++p.probe, "Out-of-order probe");
            const auto phase = utc ? reference.phase(start, true) : 0;
            send(i, envelope(utc ? utc_pong : pong, m.id, room, m.value, p.activity, now(), phase));
        } else if (m.type == loading) {
            check(p.phase == Phase::loading && m.value == p.subject &&
                  p.lease.progress(m.id, p.activity), "Invalid loading stage or expired reservation");
        } else if (p.phase == Phase::loading) {
            check(p.lease.valid(p.activity) && p.probe >= 3 && m.control && m.control->kind == Kind::proposal &&
                  m.control->action == Action::ready && m.control->pose.subject == p.subject &&
                  m.control->aircraft == 1 && complete(m.control->pose) && m.id == 1, "Invalid held start");
            p.ready = *m.control;
            p.transaction = now();
            p.phase = Phase::queued;
        } else if (p.phase == Phase::roster) {
            check(m.type == installed && m.id == p.revision && m.value == p.member_id, "Wrong roster receipt");
            if (!p.member_id) return admit(i);
            auto &other = pilots[1-i];
            // Only one roster transaction can be in flight. A departing
            // member advances the room revision, but has no baseline left
            // to send. Replace the roster under the original deadline.
            if (other.phase != Phase::flying) {
                check(revision > p.revision, "Roster removal without revision");
                return roster(i);
            }
            check(other.subject == p.member_id, "Unexpected roster replacement");
            p.phase = Phase::baseline;
            auto state = other.model->snapshot(revision).value();
            event(i, state);
            std::printf("Snapshot subject %u status %u age %lld ms\n", state.pose.subject,
                        unsigned(state.status), static_cast<long long>(now()) - state.pose.capture_ms);
        } else if (m.control && m.control->kind == Kind::applied) {
            check(!p.awaiting.empty() && acknowledges(1, 1, *m.control, p.awaiting.front().event), "Wrong event receipt");
            const auto &event = p.awaiting.front().event;
            if (event.action == Action::resume && event.pose.subject != p.subject) trace("applied", event.pose);
            p.awaiting.pop_front();
            if (p.phase == Phase::baseline) admit(i);
        } else {
            check(p.phase == Phase::flying && m.control && m.control->kind == Kind::proposal,
                  "Unexpected pilot message");
            propose(i, *m.control);
        }
    }
    void leave(size_t i) {
        auto &p = pilots[i];
        const bool was_flying = p.phase == Phase::flying;
        p.phase = Phase::gone;
        p.activity = now();
        if (was_flying) {
            std::printf("Released subject %u\n", p.subject);
            std::fflush(stdout);
            Control remove{Kind::remove, ++revision, room};
            remove.pose = *p.model->last();
            broadcast(i, remove);
        }
    }
    void reject(size_t i, const char *reason) {
        std::fprintf(stderr, "Closing Club slot %zu: %s\n", i, reason);
        net.close(i);
        leave(i);
    }
    void step(size_t i) {
        auto &p = pilots[i];
        if (p.phase == Phase::gone) {
            if (reusable && now() - p.activity >= 250) {
                net.retire(i);
                p = Pilot{};
            }
            return;
        }
        if (net.closed(i)) return leave(i);
        if (!net.connected(i)) return;
        if (p.phase == Phase::pending) {
            p.phase = Phase::handshake;
            p.activity = now();
        }
        auto time = now();
        check(p.awaiting.empty() || time - p.awaiting.front().sent < timeout, "Missing APPLIED");
        check(time - p.activity < timeout, "Pilot stopped responding");
        if (p.phase == Phase::loading) check(p.lease.valid(time), "Loading reservation expired");
        if (p.phase >= Phase::queued && p.phase < Phase::flying)
            check(time - p.transaction < 10000, "Roster timed out");
        p.stream.check_time(time);
        std::array<uint8_t, 1200> buf{};
        size_t size;
        bool datagram;
        for (int n = 0; n < 16 && net.receive(i, buf.data(), buf.size(), size, datagram); ++n) {
            if (datagram) {
                auto group = decode(buf.data(), size, max_payload);
                if (p.phase == Phase::flying && group && complete(group->records[0]) && p.model->motion(1, *group, 0, time)) {
                    trace("incoming", group->records[0]);
                    p.dirty = true;
                }
            } else {
                p.stream.read(buf.data(), size, Direction::upstream, time, [&](auto m) { control(i, m); });
            }
        }
        if (p.phase == Phase::queued) roster(i);
    }
    void forward_motion() {
        const auto time = now();
        for (size_t i = 0; i < pilots.size(); ++i) {
            auto &source = pilots[i];
            if (!pilots[1-i].take_batch(source, time)) continue;
            Group group{Direction::downstream, room, next_group++, 1};
            group.records[0] = *source.model->last();
            auto packet = encode(group, 64).value();
            if (net.send(1-i, packet.bytes.data(), packet.size, true)) trace("queued", group.records[0]);
            source.dirty = false;
        }
    }
    // Give QUIC a separate send opportunity after the reliable acceptance.
    // One attempt only, behind any fresh peer pose. Popping APPLIED cancels it.
    void copy_resumes() {
        const auto time = now();
        for (size_t i = 0; i < pilots.size(); ++i) {
            auto &pilot = pilots[i];
            if (pilot.phase != Phase::flying) continue;
            for (auto &due : pilot.awaiting) {
                if (!due.copy_resume || time - due.sent < 10) continue;
                due.copy_resume = false;
                auto packet = encode_control(due.event).value();
                if (net.send(i, packet.bytes.data(), packet.size, true)) trace("copy", due.event.pose);
            }
        }
    }
    bool poll() {
        if (now() >= room_lifetime_ms) return false;
        net.poll();
        for (size_t i = 0; i < pilots.size(); ++i) {
            try {
                step(i);
            } catch (const std::runtime_error &error) {
                reject(i, error.what());
            }
        }
        if (!reusable && pilots[0].phase == Phase::gone && pilots[1].phase == Phase::gone) return false;
        forward_motion();
        copy_resumes();
        return true;
    }
};
} // namespace openrc::mp::club
