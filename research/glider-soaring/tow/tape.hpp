// WP-06. Lossless, bounded recording for the centered synthetic fixture in one binary.
#pragma once

#include "pair.hpp"
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <tuple>

namespace tow::tape {

enum class Owner { Machine, Pilot };
enum class Action { None, Denied, Opened, AlreadyOpen };
enum class Event { None, Release, Slack, Tension };
enum class Mode { Decisions, Solver };
enum class Verdict { DecisionMatch, PhysicalMatch, Incomplete, Refused };

// Fixed nominal fixture, centered hooks, zero external loads, 240 Hz.
// Only recordings from this program instance have a compatible producer.
inline const int producer = 0;
struct Identity {
	const int *binary = &producer;
	int version = 1, tug_id = 1, glider_id = 2, fixture = 1, controller = 1;
	bool supported() const {
		return binary == &producer && version == 1 && tug_id == 1 && glider_id == 2 &&
			fixture == 1 && controller == 1;
	}
};

struct Sample {
	int64_t request = 0; // Timed intervention. Zero is no request.
	bool neutral = true; // Synthetic pickup input.
};

struct Commands {
	bool tug_permit = false, glider_open = false;
};

struct Controller {
	Owner tug_owner = Owner::Machine, glider_owner = Owner::Pilot;
	int phase = 0;
	bool picked_up = false;
	Commands held;
	Sample last;
	auto values() const {
		return std::make_tuple(tug_owner, glider_owner, phase, picked_up, held.tug_permit,
			held.glider_open, last.request, last.neutral);
	}
};

// The attempt ledger includes refused commands. A denied held request stays
// denied until a new sequence even if pickup becomes ready in the meantime.
struct Ledger {
	int64_t sequence = 0;
	Action action = Action::None;
};

struct Boundary {
	Frame pair;
	Controller controller;
	Ledger ledger;
};

struct Row {
	Sample input;
	Commands command;
	Action result;
	Event event; // At most one physical event per interval in this law.
	Boundary accepted;
};

struct Tape {
	Identity identity;
	Boundary initial;
	std::array<Row, 64> rows{};
	std::size_t count = 0;
	int64_t end_tick = -1; // A verified footer is required even for an empty prefix.
};

inline bool valid(const Boundary &b) {
	const auto &c = b.controller;
	const auto &l = b.ledger;
	if (b.pair.tick < 0 || b.pair.tick > max_id) return false;
	const auto last_refresh = ((b.pair.tick - 1) / 4) * 4;
	const bool permit = b.pair.tick > 0 && (b.pair.attached() || b.pair.released_at >= last_refresh);
	if (c.tug_owner != Owner::Machine || c.glider_owner != Owner::Pilot ||
			c.phase != b.pair.tick % 4 || l.sequence < b.pair.sequence || l.sequence > max_id ||
			(c.last.request && c.last.request != l.sequence) ||
			(c.held.glider_open != (c.picked_up && c.last.request != 0)) || c.held.tug_permit != permit ||
			(b.pair.tick > 0 && c.last.neutral && !c.picked_up) ||
			(b.pair.tick == 0 && (c.picked_up || l.sequence != 0))) return false;
	if (!l.sequence) return l.action == Action::None;
	if (l.action == Action::Denied) return b.pair.attached() && l.sequence > b.pair.sequence;
	return (l.action == Action::Opened || l.action == Action::AlreadyOpen) &&
		!b.pair.attached() && l.sequence == b.pair.sequence;
}

// Guidance refreshes every fourth tick. Pickup latches at a neutral input.
// Release sampling remains immediate on every tick, including held guidance.
inline Controller decide(const Boundary &before, Sample input) {
	Controller c = before.controller;
	if (c.phase == 0) c.held.tug_permit = before.pair.attached();
	c.phase = (c.phase + 1) % 4;
	c.picked_up = c.picked_up || input.neutral;
	c.held.glider_open = c.picked_up && input.request != 0;
	c.last = input;
	return c;
}

inline bool arbitrate(const Boundary &before, Sample input, Commands command, Ledger &next, Input &physical) {
	const int64_t id = input.request;
	if (id < 0 || id > max_id || (id && id < before.ledger.sequence) ||
			(command.glider_open && !id)) return false;
	next = before.ledger;
	physical = {double(before.pair.generation), 0};
	if (id > next.sequence) {
		next.sequence = id;
		if (!before.pair.attached()) next.action = Action::AlreadyOpen;
		else next.action = command.tug_permit && command.glider_open ? Action::Opened : Action::Denied;
		if (next.action != Action::Denied) physical.release_sequence = double(id);
	}
	return true;
}

inline Event transition(const Frame &before, const Frame &after) {
	if (!after.attached()) return before.attached() ? Event::Release : Event::None;
	auto taut = [](const Frame &frame) {
		Line line;
		State derivative;
		// The installed pair already validated the exact same endpoint.
		return evaluate(Fixture{}, frame.bodies.data(), true, line, derivative.data()) && line.tension > 0.0;
	};
	const bool left = taut(before), right = taut(after);
	return left == right ? Event::None : right ? Event::Tension : Event::Slack;
}

inline bool equal(const Frame &a, const Frame &b) {
	return a.generation == b.generation && a.tick == b.tick && a.released_at == b.released_at &&
		a.sequence == b.sequence && a.departed_energy == b.departed_energy &&
		std::memcmp(a.bodies.data(), b.bodies.data(), a.bodies.size() * sizeof(R)) == 0;
}

// Trial controller and ledger are local until Pair accepts. No external
// observer can see an intermediate controller, tape row or actor commit.
struct Sink {
	bool valid(Phase, int, const R *) const { return true; }
	bool publish(Row) const { return true; }
};

class Session {
	Pair pair{Fixture{}};
	Boundary current{};
	bool opened = false, stopped = true;

public:
	bool open(const Boundary &initial) {
		if (opened || !valid(initial) || !pair.start_from(initial.pair)) return false;
		opened = true;
		current = initial;
		stopped = false;
		return true;
	}
	Boundary snapshot() const { return current; }

	template<class Gate = Sink>
	Result advance(Sample sample, Row &row, const Commands *solver = nullptr, const Gate &gate = {}) {
		if (stopped) return Result::Held;
		stopped = true;
		Boundary candidate = current;
		if (!solver) candidate.controller = decide(current, sample);
		const Commands command = solver ? *solver : candidate.controller.held;
		Input intervention;
		if (!arbitrate(current, sample, command, candidate.ledger, intervention)) return Result::Rejected;
		struct Staged {
			const Gate &gate;
			bool valid(Phase p, int actor, const R *s) const { return gate.valid(p, actor, s); }
			bool publish(Frame) const { return true; }
		};
		const Result result = pair.step(intervention, Staged{gate});
		if (result == Result::Rejected || result == Result::Held) return result;
		candidate.pair = pair.frame();
		const auto event = transition(current.pair, candidate.pair);
		current = candidate;
		row = {sample, command, sample.request ? candidate.ledger.action : Action::None, event, candidate};
		stopped = !gate.publish(Row(row));
		return stopped ? Result::AcceptedFault : Result::Committed;
	}
};

class Recorder {
	Session session;
	bool started = false, active = false;
	Tape tape;
public:
	bool start(const Boundary &initial) {
		// A recorder owns one prefix and footer for its entire lifetime.
		if (started || !session.open(initial)) return false;
		started = true;
		tape.initial = initial;
		active = true;
		return true;
	}
	template<class Gate = Sink>
	Result record(Sample input, const Gate &gate = {}) {
		if (!active) return Result::Held;
		active = false;
		Row row;
		const auto result = session.advance(input, row, nullptr, gate);
		if (result != Result::Committed || tape.count == tape.rows.size()) {
			return result == Result::Committed ? Result::AcceptedFault : result;
		}
		tape.rows[tape.count++] = row;
		active = true;
		return result;
	}
	Boundary snapshot() const { return session.snapshot(); }
	Tape finish() {
		if (active) tape.end_tick = session.snapshot().pair.tick;
		active = false;
		return tape;
	}
};

inline Verdict replay(const Tape &tape, Mode mode) {
	if (!tape.identity.supported() || tape.count > tape.rows.size() ||
			(mode != Mode::Decisions && mode != Mode::Solver)) return Verdict::Refused;
	Session session;
	if (!session.open(tape.initial)) return Verdict::Refused;
	if (tape.end_tick != tape.initial.pair.tick + int64_t(tape.count)) return Verdict::Incomplete;
	for (std::size_t i = 0; i < tape.count; ++i) {
		const Row &expected = tape.rows[i];
		Row actual;
		const auto *command = mode == Mode::Solver ? &expected.command : nullptr;
		if (session.advance(expected.input, actual, command) != Result::Committed ||
				actual.event != expected.event || actual.result != expected.result ||
				!equal(actual.accepted.pair, expected.accepted.pair) ||
				actual.accepted.ledger.sequence != expected.accepted.ledger.sequence ||
				actual.accepted.ledger.action != expected.accepted.ledger.action) return Verdict::Refused;
		if (mode == Mode::Decisions && (actual.command.tug_permit != expected.command.tug_permit ||
				actual.command.glider_open != expected.command.glider_open ||
				actual.accepted.controller.values() != expected.accepted.controller.values())) return Verdict::Refused;
	}
	return mode == Mode::Decisions ? Verdict::DecisionMatch : Verdict::PhysicalMatch;
}

} // namespace tow::tape
