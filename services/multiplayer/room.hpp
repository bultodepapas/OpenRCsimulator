// MP-PUB-03. Four seats on a dedicated relay. No simulation, files or scene data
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
    uint32_t member_count{};
    std::optional<Lifecycle> model;
    Control ready;
    struct ReceiptDue {
        Control event;
        uint32_t sent;
        bool copy_resume{};
        AckProbes probes{};

        // A viewer can have no traffic after the reliable baseline. Give
        // QUIC three opportunities to detect a lost tail packet before the
        // first motion arrives. Never catch up after a stalled poll.
        bool probe_viewer(uint32_t recipient, uint32_t time) {
            return event.kind == Kind::state && event.action == Action::resume &&
                   event.pose.subject != recipient && probes.due(time - sent);
        }
    };
    static constexpr size_t receipt_limit = 16;
    std::deque<ReceiptDue> awaiting;
    // While this is nonzero the same request must arrive on stream 0
    // before the owner can acknowledge its acceptance or propose again.
    uint32_t pending_resume{};
    // Each bit is a viewer that still needs this source's latest sample.
    // Pacing, admission or backpressure on one link cannot consume another's copy.
    uint32_t dirty{};
    uint32_t next_batch{};

    bool may_forward(const Pilot &source) const {
        if (!source.dirty || source.phase != Phase::flying ||
            phase != Phase::flying) return false;
        // A pending receipt for a third aircraft never blocks this source.
        // The viewer must acknowledge its own admission and this member.
        // Only the current resume can travel alongside its APPLIED receipt.
        for (const auto &due : awaiting) {
            const auto &event = due.event;
            if (event.pose.subject != subject && event.pose.subject != source.subject) continue;
            if (event.action == Action::ready) return false;
            if (event.pose.subject == subject) continue;
            if (event.kind != Kind::state || event.action != Action::resume ||
                !source.model || !source.model->last() ||
                event.pose.epoch != source.model->last()->epoch) return false;
        }
        return true;
    }

    // Only the first eligible record consumes the viewer's 20 Hz send slot.
    bool take_batch(const Pilot &source, uint32_t time) {
        if (time < next_batch || !may_forward(source)) return false;
        next_batch = time + 50;
        return true;
    }
};

struct Room {
    uint64_t room{};
    uint32_t next_subject = 1, revision = 1, next_group = 1;
    const int64_t start = micros();
    QuicTransport &net;
    static_assert(seat_limit <= 32 && seat_limit - 1 <= max_records);
    std::array<Pilot, seat_limit> pilots;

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
        check(acks.size() < Pilot::receipt_limit, "Missing lifecycle receipts");
        send(i, encode_control(control).value());
        acks.push_back({control, now()});
    }
    void broadcast(size_t i, const Control &change) {
        // A removal advances the revision. Finish this revision for every
        // recipient before announcing even the first failed recipient.
        std::array<bool, seat_limit> removed{};
        for (size_t j = 0; j < pilots.size(); ++j) {
            auto status = pilots[j].phase;
            if (i == j || (status != Phase::flying && status != Phase::baseline)) continue;
            // One network poll can close several pilots. Let step() retire
            // each in turn instead of enqueueing changes on a closed link.
            if (net.closed(j)) continue;
            try {
                event(j, change);
            } catch (const std::runtime_error &error) {
                close(j, error.what());
                removed[j] = detach(j);
            }
        }
        for (size_t j = 0; j < pilots.size(); ++j)
            if (removed[j]) announce_removal(j);
    }
    void propose(size_t i, const Control &request, bool copy = false) {
        auto &p = pilots[i];
        if (copy) {
            if (p.phase != Phase::flying || p.pending_resume || p.stream.frame.size ||
                p.awaiting.size() >= Pilot::receipt_limit || p.model->status() != Status::held ||
                request.action != Action::resume || !complete(request.pose)) return;
            for (const auto &due : p.awaiting)
                if (due.event.pose.subject == p.subject) return;
        }
        check(complete(request.pose), "Incomplete Stik state");
        if (p.pending_resume)
            check(request.id == p.pending_resume, "Missing ordered resume");
        const auto received = trace_start ? micros() : 0;
        auto candidate = *p.model;
        auto receipt = candidate.propose(1, request, revision + 1, now());
        if (copy && (!receipt || !receipt->changed)) return;
        check(bool(receipt), "Rejected proposal");
        if (p.pending_resume) {
            // Lifecycle::retry compared every decoded field. The original
            // acceptance is already queued, with its original deadline.
            check(!receipt->changed, "Resume changed during recovery");
            p.pending_resume = 0;
            trace("matched", receipt->reply.pose);
            return;
        }
        // If the owner queue is full, removal must reference the epoch
        // the peer actually saw. A failed broadcast can itself send a later
        // removal to the owner, so enqueue before committing and broadcasting.
        event(i, receipt->reply);
        if (!receipt->changed) return;
        p.model = candidate;
        ++revision;
        p.dirty = 0;
        if (copy) p.pending_resume = request.id;
        if (trace_start && request.action == Action::resume && request.previous_epoch == 1)
            std::printf("START %u %s 1 %lld\n", p.subject, copy ? "recovered" : "request",
                        static_cast<long long>(received));
        if (request.action == Action::resume) {
            trace("accepted", receipt->reply.pose);
            p.awaiting.back().copy_resume = true;
        }
        broadcast(i, receipt->reply);
    }
    void admit(size_t i) {
        auto &p = pilots[i];
        auto receipt = p.model->propose(1, p.ready, revision + 1, now());
        check(receipt && receipt->changed, "Rejected held start");
        send(i, envelope(admitted, ++revision, room, p.subject));
        event(i, receipt->reply);
        p.phase = Phase::flying;
        broadcast(i, receipt->reply);
        if (trace_start)
            std::printf("START %u admitted 1 %lld\n", p.subject, static_cast<long long>(micros()));
        std::printf("Admitted subject %u at revision %u\n", p.subject, revision);
        std::fflush(stdout);
    }
    uint32_t flying_count() const {
        return uint32_t(std::count_if(pilots.begin(), pilots.end(),
                                      [](const Pilot &p) { return p.phase == Phase::flying; }));
    }
    void roster(size_t i) {
        auto &p = pilots[i];
        // Serialize admissions, not loading. Until INSTALLED, the announced
        // roster can only shrink. No replacement occupant can sneak in.
        for (const auto &other : pilots)
            if (&other != &p && (other.phase == Phase::roster || other.phase == Phase::baseline)) return;
        p.phase = Phase::roster;
        p.revision = revision;
        p.member_count = flying_count();
        p.member_id = 0;
        send(i, envelope(begin, revision, room, p.member_count));
        for (const auto &other : pilots) {
            if (other.phase != Phase::flying) continue;
            p.member_id = other.subject;
            send(i, envelope(member, revision, room, p.member_id));
        }
        send(i, envelope(end, revision, room, p.member_count));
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
            if (!p.member_count) return admit(i);
            if (flying_count() != p.member_count) {
                check(revision > p.revision, "Roster removal without revision");
                return roster(i);
            }
            p.phase = Phase::baseline;
            for (const auto &other : pilots) {
                if (other.phase != Phase::flying) continue;
                auto state = other.model->snapshot(revision).value();
                event(i, state);
                std::printf("Snapshot subject %u status %u age %lld ms\n", state.pose.subject,
                            unsigned(state.status), static_cast<long long>(now()) - state.pose.capture_ms);
            }
        } else if (m.control && m.control->kind == Kind::applied) {
            check(!p.awaiting.empty() && acknowledges(1, 1, *m.control, p.awaiting.front().event), "Wrong event receipt");
            const auto &event = p.awaiting.front().event;
            check(!p.pending_resume || event.pose.subject != p.subject, "APPLIED before ordered resume");
            if (event.action == Action::resume && event.pose.subject != p.subject) trace("applied", event.pose);
            if (trace_start && event.action == Action::ready && event.pose.subject == p.subject) {
                std::printf("START %u ready 1 %lld\n", p.subject, static_cast<long long>(micros()));
                std::fflush(stdout);
            }
            p.awaiting.pop_front();
            // All snapshots were queued together. Later changes (including
            // removals) still have their own receipts and deadlines.
            if (p.phase == Phase::baseline &&
                (p.awaiting.empty() || p.awaiting.front().event.action != Action::snapshot)) admit(i);
        } else {
            check(p.phase == Phase::flying && m.control && m.control->kind == Kind::proposal,
                  "Unexpected pilot message");
            propose(i, *m.control);
        }
    }
    bool detach(size_t i) {
        auto &p = pilots[i];
        const bool was_flying = p.phase == Phase::flying;
        p.phase = Phase::gone;
        p.activity = now();
        p.dirty = 0;
        for (auto &source : pilots) source.dirty &= ~(uint32_t{1} << i);
        return was_flying;
    }
    void announce_removal(size_t i) {
        const auto &p = pilots[i];
        std::printf("Released subject %u\n", p.subject);
        std::fflush(stdout);
        Control remove{Kind::remove, ++revision, room};
        remove.pose = *p.model->last();
        broadcast(i, remove);
    }
    void leave(size_t i) {
        if (detach(i)) announce_removal(i);
    }
    void close(size_t i, const char *reason) {
        std::fprintf(stderr, "Closing Club slot %zu: %s\n", i, reason);
        net.close(i);
    }
    void reject(size_t i, const char *reason) {
        close(i, reason);
        leave(i);
    }
    void step(size_t i) {
        auto &p = pilots[i];
        if (p.phase == Phase::gone) {
            if (reusable && now() - p.activity >= retire_delay_ms) {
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
                if (size == 28 + record_size) {
                    auto request = decode_control(Direction::upstream, buf.data(), size);
                    if (request && request->kind == Kind::proposal) propose(i, *request, true);
                    continue;
                }
                auto group = decode(buf.data(), size, max_payload);
                if (p.phase == Phase::flying && group && complete(group->records[0]) && p.model->motion(1, *group, 0, time)) {
                    trace("incoming", group->records[0]);
                    for (size_t j = 0; j < pilots.size(); ++j)
                        if (i != j && (pilots[j].phase == Phase::flying || pilots[j].phase == Phase::baseline))
                            p.dirty |= uint32_t{1} << j;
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
            auto &viewer = pilots[i];
            if (viewer.phase != Phase::flying || time < viewer.next_batch) continue;
            const auto bit = uint32_t{1} << i;
            Group group{Direction::downstream, room, next_group, 0};
            for (auto &source : pilots) {
                if (!(source.dirty & bit)) continue;
                if (group.count ? !viewer.may_forward(source) : !viewer.take_batch(source, time)) continue;
                group.records[group.count++] = *source.model->last();
                source.dirty &= ~bit;
            }
            if (!group.count) continue;
            ++next_group;
            auto packet = encode(group, max_payload).value();
            if (net.send(i, packet.bytes.data(), packet.size, true))
                for (size_t j = 0; j < group.count; ++j) trace("queued", group.records[j]);
        }
    }
    // Probe the viewer and attempt one owner copy behind fresh peer poses.
    // Receiving APPLIED cancels any remaining work for that event.
    void help_resumes() {
        const auto time = now();
        for (size_t i = 0; i < pilots.size(); ++i) {
            auto &pilot = pilots[i];
            if (pilot.phase != Phase::flying) continue;
            for (auto &due : pilot.awaiting) {
                if (due.probe_viewer(pilot.subject, time)) net.request_ack(i);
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
        // The single-use two-pilot fixture stops after both connections
        // close. Never stop it while another pilot is loading or flying.
        if (!reusable && pilots[0].phase == Phase::gone && pilots[1].phase == Phase::gone &&
            std::all_of(pilots.begin() + 2, pilots.end(), [](const Pilot &p) {
                return p.phase == Phase::pending || p.phase == Phase::gone;
            })) return false;
        forward_motion();
        help_resumes();
        return true;
    }
};
} // namespace openrc::mp::club
