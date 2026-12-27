// MP-PUB-02. One disposable worker per launch. No engine values or calls
// cross this boundary. Local timestamps are relative to worker creation.
#pragma once
#include "club.hpp"
#include "transport.hpp"
#include <atomic>
#include <mutex>
#include <thread>
#include <vector>

namespace openrc::mp::club {

struct Row {
    Pose pose;
    Status status{};
    bool baseline{};
    int64_t received_usec{};
};

struct Update {
    std::string error;
    bool synced{}, admitted{}, utc{};
    int64_t probe_radius_usec{}, slew_remaining_usec{};
    int64_t stable_phase_usec = -1, max_mapping_error_usec{};
    int64_t first_resume_enqueued_usec{};
    uint32_t subject{};
    int64_t now_usec{}, poll_usec{}, spread_usec{}, confirmed_hold_tick = -1;
    // Separate limits in one ordered batch. A slow frame can discard old
    // motion, never an epoch boundary, snapshot, crash or removal.
    static constexpr size_t motion_limit = 32, control_limit = 32;
    static constexpr size_t motion_capacity = motion_limit * (seat_limit - 1);
    std::array<Row, motion_capacity + control_limit> rows{};
    size_t count{}, controls{};

    void append(const Row &row) {
        if (row.baseline) {
            check(controls < control_limit, "Presentation control backlog");
            ++controls;
        } else if (count - controls >= motion_limit) {
            // Give each aircraft its own motion history, even after a slow
            // frame. Rows from a departed pilot may still await presentation.
            auto end = rows.begin() + static_cast<std::ptrdiff_t>(count);
            const auto same = [&](const Row &r) { return !r.baseline && r.pose.subject == row.pose.subject; };
            auto oldest = end;
            if (size_t(std::count_if(rows.begin(), end, same)) >= motion_limit)
                oldest = std::find_if(rows.begin(), end, same);
            else if (count - controls == motion_capacity)
                oldest = std::find_if(rows.begin(), end, [](const Row &r) { return !r.baseline; });
            if (oldest != end) {
                std::move(oldest + 1, end, oldest);
                --count;
            }
        }
        rows[count++] = row;
    }
};

class Client {
    const int64_t origin_ = micros();
    std::atomic<bool> stop_{false};
    std::atomic<uint32_t> stage_{0};
    std::mutex lock_;
    Update result_;
    int64_t offset_{}, main_seen_ = origin_;
    struct Sample { Action action; Pose pose; };
    std::array<Sample, 16> requests_{};
    size_t count_{};
    std::optional<Pose> motion_;
    int64_t capture_ = -1;
    uint32_t stamp_{};
    Status previous_{};
    uint64_t epoch_{};

    // Only the worker accesses the following protocol state.
    Clock clock_;
    std::optional<UtcBridge> utc_;
    Stream stream_;
    uint64_t room_{};
    uint32_t subject_{}, probe_{}, sent_{}, probe_due_{}, revision_{}, group_{};
    bool waiting_{}, installed_{}, accepted_{}, admitted_{};
    struct Peer {
        uint32_t subject{};
        std::optional<Lifecycle> model;
    };
    std::array<Peer, seat_limit - 1> peers_{};
    std::array<uint32_t, seat_limit - 1> roster_{};
    size_t expected_{}, members_{}, snapshots_{};
    // Assignment precedes loading. A slow pilot can legitimately arrive
    // after a newer subject has left. Only reject IDs actually retired.
    static constexpr size_t max_subject = seat_limit * (1 + room_lifetime_ms / retire_delay_ms);
    std::vector<bool> retired_;
    std::optional<Publisher> pilot_;
    AckProbes ready_probes_;
    uint32_t ready_at_{};
    int64_t repeat_resume_at_{};
    std::thread worker_;

    uint32_t local_ms() const { return uint32_t((micros() - origin_) / 1000); }
    static void send(QuicTransport &net, const Frame &frame) {
        check(net.send(0, frame.bytes.data(), frame.size, false), "Client control backlog");
    }
    void present(Row row) {
        row.received_usec = micros();
        std::lock_guard guard(lock_);
        result_.append(row);
    }
    Peer *peer(uint32_t id) {
        for (auto &p : peers_)
            if (p.subject == id) return &p;
        return nullptr;
    }
    void retire(uint32_t id) {
        check(id && id <= max_subject, "Invalid retired subject");
        if (id >= retired_.size()) retired_.resize(size_t(id) + 1);
        retired_[id] = true;
    }
    void install(QuicTransport &net, const Message &m) {
        if (m.type == begin) {
            check(m.value <= peers_.size() && pilot_->pending(), "Invalid roster");
            if (revision_) {
                // Before snapshots the serialized admission can only lose
                // members. Each replacement must be a strict subset.
                check(installed_ && !accepted_ && !snapshots_ && m.id > revision_ && m.value < expected_,
                      "Unexpected roster replacement");
            }
            roster_.fill(0);
            expected_ = m.value;
            members_ = 0;
            installed_ = false;
            revision_ = m.id;
        } else if (m.type == member) {
            check(!installed_ && members_ < expected_ && m.id == revision_ &&
                  m.value && m.value <= max_subject && m.value != subject_ &&
                  std::find(roster_.begin(), roster_.end(), m.value) == roster_.end() &&
                  (!peers_[0].subject || peer(m.value)), "Unexpected roster member");
            roster_[members_++] = m.value;
        } else {
            check(!installed_ && m.id == revision_ && m.value == expected_ && members_ == expected_,
                  "Incomplete roster");
            for (size_t i = 0; i < peers_.size(); ++i) {
                const auto prior = peers_[i].subject;
                if (prior && std::find(roster_.begin(), roster_.end(), prior) == roster_.end()) retire(prior);
                peers_[i].subject = roster_[i];
            }
            installed_ = true;
            send(net, envelope(installed, revision_, room_, members_ ? roster_[members_ - 1] : 0));
        }
    }
    void remote_event(QuicTransport &net, const Control &event, uint32_t now) {
        const auto id = event.pose.subject;
        auto *p = peer(id);
        if (event.action == Action::snapshot) {
            // All snapshots form one revision, in announced member order.
            check(!accepted_ && snapshots_ < expected_ && id == roster_[snapshots_] && p && !p->model &&
                  (snapshots_ ? event.id == revision_ : event.id >= revision_), "Unexpected remote snapshot");
            ++snapshots_;
        } else {
            check(snapshots_ == expected_ && event.id > revision_, "Stale lifecycle revision");
            if (!p) {
                check(admitted_ && event.action == Action::ready && id && id <= max_subject &&
                      (id >= retired_.size() || !retired_[id]), "Unannounced remote aircraft");
                p = peer(0);
                check(p != nullptr, "Club roster full");
                p->subject = id;
            }
        }
        if (!p->model) p->model.emplace(seat(room_, id, Direction::downstream), 1);
        auto result = p->model->apply(1, event, now);
        check(result && result->changed, "Rejected remote baseline");
        present({event.pose, p->model->status(), true});
        send(net, encode_control(result->reply).value());
        if (event.kind == Kind::remove) {
            retire(id);
            *p = {};
        }
    }
    void control(QuicTransport &net, const Message &m, uint32_t local) {
        if (!room_) {
            check(m.type == welcome && m.id == 1 && m.value && m.value <= max_subject, "Missing Club welcome");
            room_ = m.room;
            subject_ = m.value;
            pilot_.emplace(seat(room_, subject_, Direction::upstream), 1);
            return;
        }
        check(room_ == m.room, "Wrong room incarnation");
        if (m.type == pong || m.type == utc_pong) {
            check(waiting_ && m.id == probe_ && m.value == sent_, "Unmatched clock probe");
            check((m.type == utc_pong) == utc_.has_value(), "Club clock mode mismatch");
            std::optional<Clock::Reference> reference;
            if (utc_) reference = Clock::Reference{utc_->phase(origin_), m.phase};
            clock_.observe(sent_, m.received, m.sent, local, reference);
            waiting_ = false;
            return;
        }
        check(clock_.ready(), "Roster before clock sync");
        const auto now = clock_.advance(local);
        if (m.type == begin || m.type == member || m.type == end) {
            install(net, m);
        } else if (m.type == admitted) {
            check(installed_ && !accepted_ && snapshots_ == expected_ && m.value == subject_ &&
                  m.id > revision_, "Invalid admission");
            accepted_ = true;
            revision_ = m.id;
        } else {
            check(installed_ && m.control, "Unexpected Club control");
            const Control &event = *m.control;
            check(event.kind == Kind::remove || complete(event.pose), "Incomplete Club state");
            if (event.pose.subject == subject_) {
                check(accepted_ && (admitted_ ? m.id > revision_ : m.id == revision_) &&
                      pilot_->confirm(1, event, now), "Invalid pilot receipt");
                repeat_resume_at_ = 0;
                admitted_ = true;
                {
                    std::lock_guard guard(lock_);
                    result_.confirmed_hold_tick = event.status == Status::held ? int64_t(event.pose.tick) : -1;
                }
                Control ack{Kind::applied, m.id, room_};
                ack.pose = event.pose;
                send(net, encode_control(ack).value());
            } else {
                remote_event(net, event, now);
            }
            // The relay needs APPLIED for both our own held admission
            // and a new peer before it can forward that peer's first pose.
            if (event.kind == Kind::state && event.action == Action::ready) {
                ready_at_ = local;
                ready_probes_ = {};
            }
            revision_ = m.id;
        }
    }
    void publish(QuicTransport &net) {
        if (repeat_resume_at_) {
            // Every request still goes on stream 0. Only the same, still
            // outstanding resume gets a single independent send opportunity.
            const auto late = micros() - repeat_resume_at_;
            if (!pilot_->pending() || pilot_->motion_granted()) repeat_resume_at_ = 0;
            else if (late >= 0) {
                repeat_resume_at_ = 0;
                if (late < 50000) {
                    const auto frame = encode_control(*pilot_->pending()).value();
                    net.send(0, frame.bytes.data(), frame.size, true);
                }
            }
        }
        if (pilot_->pending() && !pilot_->motion_granted()) return;
        std::optional<Sample> next;
        {
            std::lock_guard guard(lock_);
            if (count_) {
                // A queued stop supersedes motion. Keep all boundaries in
                // order until the reliable resume reaches the worker.
                if (pilot_->pending()) return;
                next = requests_[0];
                for (size_t i = 1; i < count_; ++i) requests_[i-1] = requests_[i];
                --count_;
            } else if (motion_) {
                next = Sample{Action{}, *motion_};
                motion_.reset();
            }
        }
        if (!next) return;
        if (next->action != Action{}) {
            check(pilot_->begin(next->action, next->pose), "Invalid local boundary");
            send(net, encode_control(*pilot_->pending()).value());
            if (next->action == Action::resume) {
                const auto queued = micros();
                repeat_resume_at_ = queued + 10000;
                std::lock_guard guard(lock_);
                if (!result_.first_resume_enqueued_usec) result_.first_resume_enqueued_usec = queued;
            }
        } else {
            check(pilot_->observe(next->pose), "Invalid local motion");
            Group group{Direction::upstream, room_, ++group_, 1};
            group.records[0] = pilot_->take_motion().value();
            auto packet = encode(group, 64).value();
            net.send(0, packet.bytes.data(), packet.size, true);
        }
    }
    void run(uint16_t port, const std::string &dir, const std::string &address) {
        if (utc_requested()) utc_.emplace();
        // Keep the probe-to-probe jump check independent of these more
        // frequent reads. Small successive changes can add up to a jump.
        UtcBridge monitor;
        QuicTransport net(false, port, dir, address);
        uint32_t last_stage = 0;
        bool loading_flight = true;
        bool started = false;
        while (!stop_) {
            net.poll();
            const auto local = local_ms();
            check(started || local < timeout, "No relay response. Check UDP access.");
            check(!net.closed(0), started ? "Relay disconnected." : "Could not verify the relay or invitation.");
            const auto now = clock_.advance(local);
            stream_.check_time(local);
            if (net.connected(0)) {
                if (!started) {
                    send(net, envelope(hello, 1, 0));
                    started = true;
                }
                std::array<uint8_t, 1200> buf{};
                size_t size;
                bool datagram;
                for (int n = 0; n < 16 && net.receive(0, buf.data(), buf.size(), size, datagram); ++n) {
                    if (datagram) {
                        // One owner-only copy can overtake stream recovery.
                        // Never install a baseline or send APPLIED from here.
                        if (size == 28 + record_size) {
                            auto copy = decode_control(Direction::downstream, buf.data(), size);
                            if (admitted_ && copy && copy->id > revision_ && complete(copy->pose))
                                pilot_->grant_motion(1, *copy, now);
                            continue;
                        }
                        auto batch = decode(buf.data(), size, max_payload);
                        if (!batch || batch->count > peers_.size()) continue;
                        for (size_t i = 0; i < batch->count; ++i) {
                            const auto &pose = batch->records[i];
                            auto *p = peer(pose.subject);
                            if (p && p->model && complete(pose) && p->model->motion(1, *batch, i, now))
                                present({*p->model->last(), Status::active, false});
                        }
                    } else {
                        stream_.read(buf.data(), size, Direction::downstream, local,
                                     [&](auto m) { control(net, m, local); });
                    }
                }
                if (admitted_ && ready_probes_.due(local - ready_at_)) net.request_ack(0);
                if (room_ && !waiting_ && local >= probe_due_) {
                    sent_ = local;
                    send(net, envelope(utc_ ? utc_ping : ping, ++probe_, room_, sent_));
                    waiting_ = true;
                    probe_due_ = local + clock_.probe_interval_ms();
                }
                if (clock_.ready()) {
                    // Check the effective mapping between probes as well.
                    // The worker retains excursions too short for a game poll.
                    if (utc_) clock_.measure_mapping(monitor.phase(origin_));
                    const uint32_t stage = stage_;
                    if (loading_flight && stage > last_stage) {
                        send(net, envelope(loading, stage, room_, subject_));
                        last_stage = stage;
                    }
                    publish(net);
                    if (pilot_->pending() || admitted_) loading_flight = false;
                }
            }
            {
                std::lock_guard guard(lock_);
                // A cold shader compile can block the window for seconds.
                // Before READY the relay bounds this by the loading lease.
                check(loading_flight || micros() - main_seen_ < 5000000, "Flight stopped responding");
                result_.subject = subject_;
                result_.synced = clock_.ready();
                result_.spread_usec = clock_.spread_usec();
                result_.utc = utc_.has_value();
                result_.probe_radius_usec = clock_.probe_radius_usec();
                result_.slew_remaining_usec = clock_.slew_remaining_usec();
                result_.stable_phase_usec = clock_.stable_phase_usec();
                result_.max_mapping_error_usec = clock_.max_mapping_error_usec();
                result_.admitted = admitted_;
                offset_ = clock_.offset();
            }
            std::this_thread::sleep_for(milliseconds(1));
        }
        net.close(0);
        for (int i = 0; i < 10; ++i) {
            net.poll();
            std::this_thread::sleep_for(milliseconds(1));
        }
    }

public:
    Client(uint16_t port, std::string dir, std::string address = "127.0.0.1")
        : worker_([this, port, dir, address] {
        try { run(port, dir, address); }
        catch (const std::exception &e) {
            std::lock_guard guard(lock_);
            result_.error = e.what();
        }
    }) {}
    ~Client() {
        stop_ = true;
        worker_.join();
    }
    int64_t elapsed_usec() const { return micros() - origin_; }
    bool progress(uint32_t stage) {
        if (stage <= stage_ || stage > 255) return false;
        stage_ = stage;
        return true;
    }
    Update poll() {
        std::lock_guard guard(lock_);
        main_seen_ = micros();
        result_.poll_usec = main_seen_;
        result_.now_usec = result_.synced ? main_seen_ - origin_ + offset_ : 0;
        auto batch = result_;
        result_.count = result_.controls = 0;
        return batch;
    }
    bool submit(Pose pose, Status status, uint64_t epoch, int64_t capture) {
        std::lock_guard guard(lock_);
        if (!result_.synced || !result_.error.empty() || !epoch || capture < capture_ || capture < 0 ||
            capture > micros() - origin_ + 1000 || capture + offset_ < 0) return false;
        // A terminal sample may repeat an earlier observation. Preserve its
        // exact timestamp even if the time offset has since been slewed.
        if (capture_ != capture) stamp_ = uint32_t((capture + offset_ + 500) / 1000);
        capture_ = capture;
        pose.capture_ms = stamp_;
        if (status == Status::active && previous_ == status && epoch == epoch_) {
            motion_ = pose;
            return true;
        }
        if (count_ == requests_.size()) return false;
        Action action;
        if (!epoch_) action = Action::ready;
        else if (status == Status::crashed) action = Action::crash;
        else if (status == Status::active) action = Action::resume;
        else action = epoch != epoch_ ? Action::reset : Action::hold;
        if ((action == Action::ready && status != Status::held) ||
            epoch != epoch_ + (action == Action::ready || action == Action::resume || action == Action::reset))
            return false;
        requests_[count_++] = {action, pose};
        motion_.reset();
        previous_ = status;
        epoch_ = epoch;
        return true;
    }
};
} // namespace openrc::mp::club
