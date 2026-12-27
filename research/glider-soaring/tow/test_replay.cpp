#include "tape.hpp"
#include <cstdlib>
#include <iostream>

using namespace tow;
using namespace tow::tape;

#define CHECK(expr) do { if (!(expr)) { std::cerr << __LINE__ << " failed " #expr "\n"; std::exit(1); } } while (false)

static Boundary initial() {
	Boundary b{};
	b.pair.generation = 9;
	b.pair.bodies[0] = 10.01;
	b.pair.bodies[6] = b.pair.bodies[19] = 1;
	return b;
}

static void match(const Tape &t) {
	CHECK(replay(t, Mode::Decisions) == Verdict::DecisionMatch);
	CHECK(replay(t, Mode::Solver) == Verdict::PhysicalMatch);
}

static void reject(const Tape &t, Verdict reason = Verdict::Refused) {
	CHECK(replay(t, Mode::Decisions) == reason);
	CHECK(replay(t, Mode::Solver) == reason);
}

static Tape release(int tick) {
	Recorder writer;
	CHECK(writer.start(initial()));
	for (int n = 0; n < 40; ++n)
		CHECK(writer.record({n >= tick ? 11 : 0, true}) == Result::Committed);
	return writer.finish();
}

struct FailedK3 : Sink {
	bool valid(Phase phase, int actor, const R *) const { return phase != Phase::K3 || actor != glider; }
};

struct FailedWriter : Sink {
	Recorder &owner;
	bool publish(Row row) const {
		const auto now = owner.snapshot();
		CHECK(equal(now.pair, row.accepted.pair));
		CHECK(now.controller.values() == row.accepted.controller.values());
		CHECK(now.ledger.action == Action::Opened);
		CHECK(!owner.start(initial()));
		CHECK(owner.record({11}) == Result::Held);
		return false;
	}
};

struct TryReopen : Sink {
	Session &owner;
	bool publish(Row row) const {
		CHECK(!owner.open(initial()));
		CHECK(owner.advance({}, row) == Result::Held);
		CHECK(equal(owner.snapshot().pair, row.accepted.pair));
		return true;
	}
};

static void single_use() {
	Session session;
	CHECK(session.open(initial()));
	Row row;
	CHECK(session.advance({}, row, nullptr, TryReopen{{}, session}) == Result::Committed);
	CHECK(!session.open(initial()));
	Recorder recorder;
	CHECK(recorder.start(initial()));
	CHECK(recorder.record({}) == Result::Committed);
	CHECK(!recorder.start(initial()));
	match(recorder.finish());
	CHECK(!recorder.start(initial()));
	CHECK(recorder.record({}) == Result::Held);
	const auto finished = recorder.finish();
	CHECK(finished.count == 1 && finished.end_tick == 1);
	match(finished);
}

static void timing_and_restore() {
	for (int tick : {3, 4, 5, 6, 32}) {
		const Tape t = release(tick);
		match(t);
		CHECK(t.rows[tick-1].accepted.pair.attached());
		for (size_t n = 0; n < t.count; ++n) CHECK(valid(t.rows[n].accepted));
		CHECK(t.rows[tick].event == Event::Release && t.rows[tick].accepted.pair.released_at == tick);
		CHECK(t.rows[tick].accepted.pair.tick == tick + 1);
		for (int n = tick + 1; n < 40; ++n) CHECK(t.rows[n].event == Event::None);
		if (tick == 32) CHECK(t.rows[26].event == Event::Slack);
	}
	Recorder before;
	CHECK(before.start(initial()));
	for (int n = 0; n < 5; ++n) CHECK(before.record({}) == Result::Committed);
	const auto saved = before.snapshot();
	CHECK(before.record({11}, FailedK3{}) == Result::Rejected);
	CHECK(equal(saved.pair, before.snapshot().pair));
	CHECK(saved.controller.values() == before.snapshot().controller.values());
	CHECK(before.snapshot().ledger.sequence == 0);
	const auto prefix = before.finish();
	CHECK(prefix.count == 5);
	reject(prefix, Verdict::Incomplete);

	Recorder failed;
	CHECK(failed.start(saved));
	CHECK(failed.record({11}, FailedWriter{{}, failed}) == Result::AcceptedFault);
	CHECK(failed.snapshot().pair.released_at == 5);
	CHECK(failed.record({11}) == Result::Held);
	reject(failed.finish(), Verdict::Incomplete);
	CHECK(!failed.start(saved));
	reject(failed.finish(), Verdict::Incomplete);

	Recorder retry;
	CHECK(retry.start(saved));
	CHECK(retry.record({11}) == Result::Committed);
	CHECK(equal(failed.snapshot().pair, retry.snapshot().pair));
	match(retry.finish());
	Recorder restored;
	CHECK(restored.start(failed.snapshot()));
	CHECK(restored.record({11}) == Result::Committed);
	CHECK(restored.record({12}) == Result::Committed);
	const auto after = restored.finish();
	CHECK(after.rows[0].event == Event::None && after.rows[0].result == Action::Opened);
	CHECK(after.rows[1].event == Event::None && after.rows[1].result == Action::AlreadyOpen);
	match(after);
}

static void refusal_and_integrity() {
	Recorder writer;
	CHECK(writer.start(initial()));
	CHECK(writer.record({10, false}) == Result::Committed);
	CHECK(writer.record({10, true}) == Result::Committed);
	CHECK(writer.record({11, true}) == Result::Committed);
	const auto base = writer.finish();
	CHECK(base.rows[0].result == Action::Denied && base.rows[1].result == Action::Denied);
	CHECK(base.rows[2].result == Action::Opened);
	match(base);
	auto bad = base;
	bad.initial.controller.glider_owner = Owner::Machine;
	reject(bad);
	bad = base;
	bad.initial.controller.held.tug_permit = true;
	reject(bad);
	bad = base;
	bad.initial.controller.phase = 3;
	reject(bad);
	bad = base;
	bad.identity.glider_id = 1;
	reject(bad);
	bad = base;
	bad.identity.binary = nullptr;
	reject(bad);
	bad = base;
	bad.identity.version = 2;
	reject(bad);
	bad = base;
	bad.identity.fixture = 5;
	reject(bad);
	bad = base;
	bad.initial.pair.bodies[19] = 0;
	reject(bad);
	bad = base;
	bad.count--;
	reject(bad, Verdict::Incomplete);
	bad = base;
	bad.count = bad.rows.size()+1;
	reject(bad);
	bad = base;
	bad.rows[2].input.request = 9;
	reject(bad);
	bad = base;
	bad.rows[2].command.glider_open = false;
	reject(bad);
	bad = base;
	bad.rows[1].accepted.pair.bodies[0] += 1e-12;
	reject(bad);
	bad = base;
	std::swap(bad.rows[0], bad.rows[1]);
	reject(bad);
	bad = release(32);
	std::swap(bad.rows[26].event, bad.rows[32].event);
	reject(bad);
	bad = base;
	bad.rows[1].accepted.controller.phase = 3;
	CHECK(replay(bad, Mode::Decisions) == Verdict::Refused);
	CHECK(replay(bad, Mode::Solver) == Verdict::PhysicalMatch);
	Recorder full;
	CHECK(full.start(initial()));
	for (size_t i = 0; i < base.rows.size(); ++i) CHECK(full.record({}) == Result::Committed);
	CHECK(full.record({}) == Result::AcceptedFault);
	CHECK(full.snapshot().pair.tick == 65);
	reject(full.finish(), Verdict::Incomplete);
}

int main() {
	single_use();
	timing_and_restore();
	refusal_and_integrity();
	std::cout << "PASS WP-06 synthetic decision and solver replay\n";
}
