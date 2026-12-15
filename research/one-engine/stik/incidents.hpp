// ONE-4d. Synchronous observer of sealed operations. The output pipe may
// replace snapshots, but it never owns or acknowledges incident records.
#pragma once
#include "airborne.hpp"
#include "handoff.hpp"
#include <optional>
#include <ostream>
#include <vector>

namespace stik {
class Incidents {
	using Id = shadows::session::Id;
	using Key = shadows::session::Key;
	using Kind = shadows::session::Kind;
	using Receipt = shadows::session::Receipt;
	using Journal = shadows::session::Handoff;
	// Logical roles, not draw ranges. The remaining airframe owns the
	// replacement hub and stubs when the intact blades have been removed.
	static constexpr Id airframe = 1, blades = 2;
	static constexpr size_t capacity = 256;
	struct Entry {
		Key key;
		Id input, epoch, cursor, ordinal, removed, remaining, strike, point;
		Step guard;
	};
	Journal journal;
	struct Reader {
		Receipt receipt;
		explicit Reader(const Journal &owner) : receipt(owner.subscribe()) {}
	};
	std::optional<Reader> reader;
	std::vector<Entry> rows;
	Id live = 0;
	Key last{};
	bool failed = false;

	static const char *action(Kind kind) {
		switch (kind) {
			case Kind::initialize: return "initialize";
			case Kind::reset: return "reset";
			case Kind::restore: return "restore";
			case Kind::intervention: return "strike";
			case Kind::step: return "step";
		}
		return "invalid";
	}
public:
	Incidents() { rows.reserve(capacity); }

	void observe(Id id, Id run, Id branch, Id operation, std::string_view kind, const State &state) {
		using namespace shadows::session;
		if (failed) return;
		const Kind change = kind=="initialize" ? Kind::initialize : kind=="reset" ? Kind::reset :
			kind=="restore" ? Kind::restore : kind=="strike" ? Kind::intervention : Kind::step;
		const Key key{1,run,branch,state.tick,operation,change};
		const bool held = state.guard != Step::accepted;
		const Id remaining = held ? 0 : state.strike_tick ? airframe : airframe|blades;
		auto append = [&](Id cursor, Id ordinal, Id part) {
			if (rows.size()==capacity) return false;
			rows.push_back({key,id,journal.epoch(),cursor,ordinal,part,remaining,state.strike_tick,
				held ? state.point : 0,state.guard});
			return true;
		};
		if (change!=Kind::step && change!=Kind::intervention) {
			if (journal.checkpoint(true,key,{remaining,0})!=Result::accepted) { failed=true; return; }
			reader.emplace(journal);
			failed = !append(0,0,0);
		} else {
			Incident events[2];
			size_t count=0;
			for (Id part : {blades,airframe})
				if ((live & part) && !(remaining & part)) events[count++]={Change::remove,part};
			if (!reader || (remaining & ~live) || journal.commit(true,key,{events,count})!=Result::accepted) {
				failed=true;
				return;
			}
			Record record{};
			for (size_t i=0; i<count; ++i) {
				if (journal.next(reader->receipt,record)!=Delivery::available || record.key!=key ||
						record.ordinal!=i || record.incident!=events[i] ||
						!append(record.cursor,i,record.incident.part) || !journal.acknowledge(reader->receipt,record)) {
					failed=true;
					return;
				}
			}
			if (journal.next(reader->receipt,record)!=Delivery::current) failed=true;
		}
		live=remaining;
		last=key;
	}

	// No output, file operation or allocation on the simulation clock.
	bool report(std::ostream &out, std::string_view profile) const {
		if (failed || !reader || !journal.valid()) {
			out << "incomplete Stik incident history\n";
			return false;
		}
		out << "STIKE1 " << profile << ' ' << last.installation << ' ' << rows.size() << '\n';
		for (const auto &r : rows)
			out << "STIKE1_ROW " << r.input << ' ' << r.epoch << ' ' << r.key.run << ' ' << r.key.branch
				<< ' ' << r.key.operation << ' ' << r.key.tick << ' ' << action(r.key.kind) << ' '
				<< r.cursor << ' ' << r.ordinal << ' ' << r.removed << ' ' << r.remaining << ' ' << r.strike
				<< ' ' << (r.guard==Step::accepted ? "active" :
					r.guard==Step::gear_limit ? "gear_limit" : "hull_contact") << ' ' << r.point << '\n';
		out << "STIKE1_END " << journal.epoch() << ' ' << last.run << ' ' << last.branch << ' '
			<< last.operation << ' ' << last.tick << ' ' << reader->receipt.cursor() << ' ' << live << '\n';
		return bool(out.flush());
	}
};
} // namespace stik
