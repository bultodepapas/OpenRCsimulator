#include "lifecycle.hpp"
#include "wire.hpp"

#include <algorithm>
#include <cmath>
#include <numeric>

namespace openrc::mp {
namespace {
using wire::Byte;
using wire::get;
using wire::put;
constexpr std::size_t short_size = 24, long_size = 28 + record_size;

std::size_t message_size(Kind kind) {
    switch (kind) {
        case Kind::proposal: case Kind::state: return long_size;
        case Kind::applied: case Kind::remove: return short_size;
    }
    return 0;
}

bool valid(const Control &m) {
    const auto &p = m.pose;
    if (!m.id || !m.room || !p.subject || !p.epoch) return false;
    if (m.kind == Kind::applied || m.kind == Kind::remove) return true;
    const bool proposal = m.kind == Kind::proposal;
    if ((!proposal && m.kind != Kind::state) || p.tier || (m.aircraft != 1 && m.aircraft != 2) ||
        m.paint != 1 || m.status < Status::held || m.status > Status::crashed) return false;
    if (m.action == Action::snapshot)
        return !proposal && !m.request && !m.previous_epoch;
    if (proposal != (m.request == 0)) return false;
    if (m.action == Action::ready)
        return !m.previous_epoch && p.epoch == 1 && !p.tick && p.sequence == 1 && m.status == Status::held;
    if (!m.previous_epoch) return false;
    if (m.action == Action::resume || m.action == Action::reset) {
        if (m.previous_epoch == UINT32_MAX || p.sequence != 1 ||
            p.epoch != m.previous_epoch + (proposal ? 0u : 1u)) return false;
        return m.action == Action::resume ? m.status == Status::active : !p.tick && m.status == Status::held;
    }
    return p.epoch == m.previous_epoch &&
           ((m.action == Action::hold && m.status == Status::held) ||
            (m.action == Action::crash && m.status == Status::crashed));
}

bool same_frozen_pose(const Pose &a, const Pose &b) {
    const double dot = std::inner_product(a.attitude.begin(), a.attitude.end(), b.attitude.begin(), 0.0);
    return a.tick == b.tick && a.position_m == b.position_m && a.prop_rpm == b.prop_rpm &&
           a.surface_deg == b.surface_deg && std::abs(dot) >= 1.0 - 1e-14;
}

bool identical(const Control &message, const Control &prior) {
    // Compare decoded fields directly. A second quantization of a normalized
    // quaternion can collapse distinct orientations into one code.
    const auto &a = message.pose;
    const auto &b = prior.pose;
    if (message.kind != prior.kind || message.id != prior.id || message.room != prior.room ||
        a.subject != b.subject || a.epoch != b.epoch) return false;
    if (message.kind != Kind::remove &&
        (message.previous_epoch != prior.previous_epoch || message.request != prior.request ||
         message.aircraft != prior.aircraft || message.paint != prior.paint || message.status != prior.status ||
         message.action != prior.action || a.sequence != b.sequence || a.capture_ms != b.capture_ms ||
         a.tick != b.tick || a.tier != b.tier || a.position_m != b.position_m || a.attitude != b.attitude ||
         a.prop_rpm != b.prop_rpm || a.surface_deg != b.surface_deg)) return false;
    return true;
}

Control short_message(Kind kind, const Control &event) {
    Control result{};
    result.kind = kind;
    result.id = event.id;
    result.room = event.room;
    result.pose.subject = event.pose.subject;
    result.pose.epoch = event.pose.epoch;
    return result;
}
} // namespace

std::optional<Frame> encode_control(const Control &m) {
    if (!valid(m)) return std::nullopt;
    Frame frame;
    frame.size = message_size(m.kind);
    auto out = frame.bytes.data();
    put(out, frame.size - 2, 2);
    out[2] = static_cast<Byte>(m.kind);
    out[3] = 1;
    put(out + 4, m.id, 4);
    put(out + 8, m.room, 8);
    if (frame.size == short_size) {
        put(out + 16, m.pose.subject, 4);
        put(out + 20, m.pose.epoch, 4);
    } else {
        put(out + 16, m.previous_epoch, 4);
        put(out + 20, m.request, 4);
        out[24] = m.aircraft;
        out[25] = m.paint;
        out[26] = static_cast<Byte>(m.status);
        out[27] = static_cast<Byte>(m.action);
        if (!wire::write_record(out + 28, m.pose, Direction::upstream)) return std::nullopt;
    }
    return frame;
}

std::optional<Control> decode_control(Direction from, const Byte *in, std::size_t size) {
    if (!in || size < 4 || get(in, 2) != size - 2 || in[3] != 1) return std::nullopt;
    Control m;
    m.kind = static_cast<Kind>(in[2]);
    const bool upstream = m.kind == Kind::proposal || m.kind == Kind::applied;
    if (message_size(m.kind) != size || from != (upstream ? Direction::upstream : Direction::downstream))
        return std::nullopt;
    m.id = static_cast<std::uint32_t>(get(in + 4, 4));
    m.room = get(in + 8, 8);
    if (size == short_size) {
        m.pose.subject = static_cast<std::uint32_t>(get(in + 16, 4));
        m.pose.epoch = static_cast<std::uint32_t>(get(in + 20, 4));
    } else {
        m.previous_epoch = static_cast<std::uint32_t>(get(in + 16, 4));
        m.request = static_cast<std::uint32_t>(get(in + 20, 4));
        m.aircraft = in[24];
        m.paint = in[25];
        m.status = static_cast<Status>(in[26]);
        m.action = static_cast<Action>(in[27]);
        if (!wire::read_record(in + 28, m.pose, Direction::upstream)) return std::nullopt;
    }
    if (!valid(m)) return std::nullopt;
    return m;
}

bool ControlStream::poll(std::uint64_t now_ms) {
    if (frame_.size && (now_ms < started_ms_ || now_ms - started_ms_ >= 5000)) valid_ = false;
    return valid_;
}

ControlStream::Result ControlStream::push(Byte byte, std::uint64_t now_ms, Control &out) {
    if (!poll(now_ms)) return Result::invalid;
    if (!frame_.size) started_ms_ = now_ms;
    frame_.bytes[frame_.size++] = byte;
    if (frame_.size == 2) {
        expected_ = static_cast<std::size_t>(get(frame_.bytes.data(), 2)) + 2;
        valid_ = expected_ == short_size || expected_ == long_size;
    } else if (frame_.size == 3) {
        valid_ = message_size(static_cast<Kind>(byte)) == expected_;
    } else if (frame_.size == 4) {
        valid_ = byte == 1;
    }
    if (!valid_) return Result::invalid;
    if (frame_.size != expected_) return Result::partial;
    auto message = decode_control(direction_, frame_.bytes.data(), frame_.size);
    if (!message) {
        valid_ = false;
        return Result::invalid;
    }
    out = *message;
    frame_.size = 0;
    expected_ = 0;
    return Result::complete;
}

bool Lifecycle::matches(std::uint64_t generation, const Control &m, std::uint32_t now_ms) const {
    return generation && generation == seat_.connection_generation && now_ms < room_lifetime_ms &&
           seat_.room == m.room && seat_.subject == m.pose.subject &&
           (m.kind == Kind::remove || m.aircraft == aircraft_);
}

std::optional<Receipt> Lifecycle::retry(const Control &message) const {
    if (!identical(message, prior_)) return std::nullopt;
    return Receipt{reply_, false};
}

bool Lifecycle::commit(std::uint64_t generation, const Control &event, std::uint32_t now_ms) {
    const auto &previous = gate_.last();
    if (retired_ || event.id <= revision_ || !valid(event) ||
        (previous ? previous->epoch != event.previous_epoch : event.previous_epoch != 0)) return false;
    if (event.action == Action::resume &&
        (!previous || status_ != Status::held || !same_frozen_pose(*previous, event.pose))) return false;
    const bool terminal = event.action == Action::crash || event.action == Action::hold;
    if (terminal) {
        if (!gate_.terminal(generation, event.room, event.pose, now_ms)) return false;
    } else if (!gate_.baseline(generation, event.room, event.pose, now_ms, event.status == Status::active)) {
        return false;
    }
    status_ = event.status;
    revision_ = event.id;
    return true;
}

std::optional<Receipt> Lifecycle::propose(std::uint64_t generation, const Control &proposal,
                                          std::uint32_t revision, std::uint32_t now_ms) {
    if (seat_.direction != Direction::upstream || proposal.kind != Kind::proposal ||
        !matches(generation, proposal, now_ms)) return std::nullopt;
    if (!valid(proposal)) return std::nullopt;
    if (proposal.id == reply_.request) return retry(proposal);
    if (proposal.id != reply_.request + 1) return std::nullopt;
    Control event = proposal;
    event.kind = Kind::state;
    event.request = proposal.id;
    event.id = revision;
    if (event.action == Action::reset || event.action == Action::resume) ++event.pose.epoch;
    if (!commit(generation, event, now_ms)) return std::nullopt;
    prior_ = proposal;
    reply_ = event;
    return Receipt{event, true};
}

std::optional<Receipt> Lifecycle::apply(std::uint64_t generation, const Control &event, std::uint32_t now_ms) {
    if (seat_.direction != Direction::downstream || (event.kind != Kind::state && event.kind != Kind::remove) ||
        !matches(generation, event, now_ms)) return std::nullopt;
    if (!valid(event)) return std::nullopt;
    if (event.id == revision_) return retry(event);
    if (event.kind == Kind::remove) {
        if (event.id < revision_ || !last() || event.pose.epoch != last()->epoch) return std::nullopt;
        gate_.remove();
        retired_ = true;
        revision_ = event.id;
        status_ = {};
    } else if (!commit(generation, event, now_ms)) {
        return std::nullopt;
    }
    prior_ = event;
    reply_ = short_message(Kind::applied, event);
    return Receipt{reply_, true};
}

std::optional<Control> Lifecycle::snapshot(std::uint32_t revision) const {
    if (!last() || !revision || revision < revision_ || seat_.direction != Direction::upstream) return std::nullopt;
    return Control{Kind::state, revision, seat_.room, 0, 0, aircraft_, 1, status_, Action::snapshot, *last()};
}

bool acknowledges(std::uint64_t generation, std::uint64_t expected_generation,
                  const Control &ack, const Control &pending) {
    return generation && generation == expected_generation && ack.kind == Kind::applied &&
           (pending.kind == Kind::state || pending.kind == Kind::remove) &&
           valid(ack) && valid(pending) && ack.room == pending.room && ack.id == pending.id &&
           ack.pose.subject == pending.pose.subject && ack.pose.epoch == pending.pose.epoch;
}

Publisher::Publisher(Seat seat, std::uint8_t aircraft)
    : seat_(seat), aircraft_(aircraft),
      accepted_({seat.connection_generation, seat.room, seat.subject, Direction::downstream,
                 seat.animations, seat.max_speed_m_s, seat.max_turn_rad_s}, aircraft) {}

bool Publisher::begin(Action action, Pose pose) {
    if (seat_.direction != Direction::upstream || !seat_.connection_generation || request_ == UINT32_MAX)
        return false;
    const bool closing = action == Action::hold || action == Action::crash;
    const bool awaiting_resume = pending_ && pending_->action == Action::resume;
    if (pending_ && !(awaiting_resume && closing)) return false;
    if (terminal_ && !(terminal_->action == Action::hold && action == Action::crash)) return false;
    if ((action == Action::ready) != !accepted_.last() || action == Action::snapshot) return false;
    if (action == Action::resume && accepted_.status() != Status::held) return false;
    if (closing && !awaiting_resume && accepted_.status() != Status::active) return false;
    if (closing && (sequence_ == UINT32_MAX || pose.tick < observed_tick_ || pose.capture_ms < observed_ms_))
        return false;
    const auto status = action == Action::resume ? Status::active :
                        action == Action::crash ? Status::crashed : Status::held;
    // While waiting for a resume the terminal is local only. Bind it to the
    // assigned epoch on confirmation before making it available to the I/O owner.
    const auto previous = accepted_.last() ? accepted_.last()->epoch : 0u;
    pose.subject = seat_.subject;
    pose.epoch = previous ? previous : 1;
    pose.sequence = closing ? sequence_ + 1 : 1;
    pose.tier = 0;
    Control next{Kind::proposal, request_ + 1, seat_.room, previous, 0, aircraft_, 1, status, action, pose};
    if (!encode_control(next)) return false;
    latest_.reset();
    observed_tick_ = pose.tick;
    observed_ms_ = pose.capture_ms;
    if (awaiting_resume) {
        terminal_ = next;
    } else {
        pending_ = next;
        request_ = next.id;
        sequence_ = pose.sequence;
    }
    return true;
}

bool Publisher::observe(Pose pose) {
    if (terminal_ || sequence_ == UINT32_MAX ||
        (pending_ ? pending_->action != Action::resume : accepted_.status() != Status::active)) return false;
    if (pose.tick <= observed_tick_ || pose.capture_ms <= observed_ms_) return false;
    pose.subject = seat_.subject;
    pose.epoch = accepted_.last()->epoch;
    pose.sequence = sequence_ + 1;
    pose.tier = 0;
    std::array<Byte, record_size> checked{};
    if (!wire::write_record(checked.data(), pose, Direction::upstream)) return false;
    observed_tick_ = pose.tick;
    observed_ms_ = pose.capture_ms;
    latest_ = pose;
    return true;
}

std::optional<Pose> Publisher::take_motion() {
    if (!latest_ || terminal_ || (pending_ ? !grant_ : accepted_.status() != Status::active))
        return std::nullopt;
    auto pose = *latest_;
    latest_.reset();
    pose.epoch = grant_ ? grant_->pose.epoch : accepted_.last()->epoch;
    sequence_ = pose.sequence;
    return pose;
}

bool Publisher::grant_motion(std::uint64_t generation, const Control &event, std::uint32_t now_ms) {
    if (grant_ || terminal_ || event.action != Action::resume) return false;
    auto candidate = *this;
    if (!candidate.confirm(generation, event, now_ms)) return false;
    grant_ = event;
    return true;
}

bool Publisher::confirm(std::uint64_t generation, const Control &event, std::uint32_t now_ms) {
    if (!pending_ || event.kind != Kind::state || event.request != pending_->id ||
        event.action != pending_->action || event.previous_epoch != pending_->previous_epoch ||
        event.pose.capture_ms != pending_->pose.capture_ms || event.pose.tick != pending_->pose.tick ||
        event.pose.sequence != pending_->pose.sequence) return false;
    if (grant_ && !identical(event, *grant_)) return false;
    const auto applied = accepted_.apply(generation, event, now_ms);
    if (!applied || !applied->changed) return false;
    grant_.reset();
    pending_.reset();
    if (terminal_) {
        pending_ = terminal_;
        terminal_.reset();
        pending_->previous_epoch = pending_->pose.epoch = event.pose.epoch;
        request_ = pending_->id;
        sequence_ = pending_->pose.sequence;
    }
    return true;
}

} // namespace openrc::mp
