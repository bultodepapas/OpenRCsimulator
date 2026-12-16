// ONE-4d. Synchronous observer of sealed operations. The output pipe may
// replace snapshots, but it never owns or acknowledges incident records.
#pragma once
#include "airborne.hpp"
#include "handoff.hpp"
#include "producer.hpp"
#include <array>
#include <algorithm>
#include <bit>
#include <atomic>
#include <optional>
#include <ostream>
#include <sstream>
#include <vector>

namespace stik {
enum class Transfer { withdraw, impact, breakup, crossing, articulated };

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
		Id input, epoch, cursor, ordinal, removed, remaining, fragments, strike, point;
		Step guard;
	};
	// One row per command, plus initialization, interventions and each
	// automatic attempt on a held command. Keep the command bytes (no EOL)
	// even when parsing failed or the ID was reused.
	// A Club circuit needs more than the short approach's 34 seconds.
	// Reserve the larger history only for this recorded installation.
	static constexpr size_t approach_limit = 8192, club_limit = 65536;
	struct Outcome {
		Id input, epoch, cursor, live;
		Key key;
		const char *source, *result;
		size_t size, event_count;
		bool pending_output;
		std::array<char,256> request;
	};
	std::vector<Outcome> outcomes;
	// A committed operation can disappear from the pose pipe. Preserve its
	// solver fields separately from the smaller, lossy display record.
	std::vector<State> states;
	size_t decisions = 0, commits = 0, events = 0;
	// Only the simulation owner advances these counts. The recorder reads
	// immutable elements below the published boundary, never these counters.
	std::atomic<size_t> published{0};
	bool overflow = false;
	Journal journal;
	struct Reader {
		Receipt receipt;
		explicit Reader(const Journal &owner) : receipt(owner.subscribe()) {}
	};
	std::optional<Reader> reader;
	std::vector<Entry> rows;
	Id live = 0;
	const Transfer policy;
	const bool keyboard;
	const std::string_view profile;
	const std::string binding;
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
	static constexpr char digits[] = "0123456789abcdef";

	static void event_line(std::ostream &out, const Entry &r) {
		out << "STIKE1_ROW " << r.input << ' ' << r.epoch << ' ' << r.key.run << ' ' << r.key.branch
			<< ' ' << r.key.operation << ' ' << r.key.tick << ' ' << action(r.key.kind) << ' '
			<< r.cursor << ' ' << r.ordinal << ' ' << r.removed << ' ' << r.remaining << ' ' << r.strike
			<< ' ' << (r.guard==Step::accepted ? "active" :
				r.guard==Step::gear_limit ? "gear_limit" : "hull_contact") << ' ' << r.point << '\n';
		if (r.fragments)
			out << "STIKF1 " << r.key.operation << ' ' << r.cursor << ' ' << r.removed
				<< ' ' << r.fragments << '\n';
	}

	// Encode each field explicitly. Preserve signed zero and omit padding.
	static void state_line(std::ostream &out, size_t operation, const State &s) {
		std::ostringstream row;
		row << "STIKSTATE1 " << operation << ' ' << s.tick << ' ' << static_cast<int>(s.guard)
			<< ' ' << s.point << ' ' << s.strike_tick << ' ' << s.pending_strike << ' ';
		auto words = [&](const auto &values) {
			for (double value : values) {
				const auto bits = std::bit_cast<uint64_t>(value);
				for (int shift=60; shift>=0; shift-=4) row.put(digits[(bits>>shift)&15]);
			}
		};
		words(s.previous);
		words(s.body);
		words(s.aux);
		words(s.inputs);
		words(s.wheels);
		words(s.travel);
		words(s.loads);
		if (!row) out.setstate(std::ios::badbit);
		out << row.str() << '\n';
	}

	static void decision_line(std::ostream &out, size_t ordinal, const Outcome &r) {
		if (r.pending_output) out << "STIKB1 " << ordinal << '\n';
		out << "STIKC1_ROW " << ordinal << ' ' << r.input << ' ' << r.source << ' ' << r.result
			<< ' ' << r.epoch << ' ' << r.key.run << ' ' << r.key.branch << ' ' << r.key.operation
			<< ' ' << r.key.tick << ' ' << r.cursor << ' ' << r.live << ' ';
		if (!r.size) out << '-';
		for (size_t i=0; i<r.size; ++i) {
			const auto byte = static_cast<unsigned char>(r.request[i]);
			out << digits[byte>>4] << digits[byte&15];
		}
		out << '\n';
	}

public:
	Incidents(Transfer mode, bool keys, std::string_view name, std::string_view weather) :
		outcomes(decision_limit(name)), states(outcomes.size()), rows(capacity),
		policy(mode), keyboard(keys),
		profile(name), binding(producer_digest()+" nk-stage-rk4 standalone-cpp "+std::string(profile)+
			" 1 "+controls()+" "+(weather.empty() ? "-" : std::string(weather))) {}

	static size_t decision_limit(std::string_view name) { return name=="--club" ? club_limit : approach_limit; }
	const std::string &identity() const { return binding; }

	const char *controls() const {
		if (policy==Transfer::articulated) return keyboard ? "keys-articulated" : "axes-articulated";
		if (policy==Transfer::crossing) return keyboard ? "keys-crossing" : "axes-crossing";
		if (policy==Transfer::breakup) return keyboard ? "keys-breakup" : "axes-breakup";
		if (policy==Transfer::impact) return keyboard ? "keys-impact" : "axes-impact";
		return keyboard ? "keys" : "axes";
	}

	// Single reader, append-only. Storage never moves while the clock runs.
	// A live slot can contain a visual update, a command and a held
	// step, including its same-tick strike. Stop before a partial slot.
	bool room_for_slot() const { return !overflow && !failed && outcomes.size()-decisions>=4; }
	size_t available() const { return published.load(std::memory_order_acquire); }
	void write_decision(std::ostream &out, size_t i) const {
		const auto &r = outcomes[i];
		for (size_t j=i ? outcomes[i-1].event_count : 0; j<r.event_count; ++j)
			event_line(out,rows[j]);
		if (std::string_view(r.result)=="commit")
			state_line(out,r.key.operation,states[r.key.operation-1]);
		decision_line(out,i+1,r);
	}

	void outcome(Id id, const std::string *request, const char *source, const char *result,
			bool pending_output = false) {
		if (failed || overflow || !reader) return;
		if (decisions==outcomes.size() || (request && request->size()>256)) {
			overflow = true;
			return;
		}
		auto &row = outcomes[decisions++];
		row.event_count = events;
		row.input = id;
		row.epoch = journal.epoch();
		row.cursor = reader->receipt.cursor();
		row.live = live;
		row.key = last;
		row.source = request ? "command" : source;
		row.result = result;
		row.pending_output = pending_output;
		if (request) {
			row.size = request->size();
			std::copy(request->begin(), request->end(), row.request.begin());
		}
		// A strike occurs inside step(). Publish it with the decision that
		// supplies the causing request, even if integration then fails.
		if (std::string_view(row.source)!="strike")
			published.store(decisions, std::memory_order_release);
	}

	void observe(Id id, Id run, Id branch, Id operation, std::string_view kind, const State &state) {
		using namespace shadows::session;
		if (failed || overflow) return;
		if (decisions==outcomes.size()) {
			overflow = true;
			return;
		}
		if (operation!=commits+1) { failed=true; return; }
		states[commits++] = state;
		const Kind change = kind=="initialize" ? Kind::initialize : kind=="reset" ? Kind::reset :
			kind=="restore" ? Kind::restore : kind=="strike" ? Kind::intervention : Kind::step;
		const Key key{1,run,branch,state.tick,operation,change};
		const bool held = state.guard != Step::accepted;
		const Id present = state.strike_tick ? airframe : airframe|blades;
		const Id remaining = held ? 0 : present;
		const Id fragments = held && policy!=Transfer::withdraw ? present : 0;
		auto append = [&](Id cursor, Id ordinal, Id part) {
			if (events==capacity) return false;
			rows[events++] = {key,id,journal.epoch(),cursor,ordinal,part,remaining,fragments,state.strike_tick,
				held ? state.point : 0,state.guard};
			return true;
		};
		if (change!=Kind::step && change!=Kind::intervention) {
			if (journal.checkpoint(true,key,{remaining,fragments})!=Result::accepted) { failed=true; return; }
			reader.emplace(journal);
			failed = !append(0,0,0);
		} else {
			Incident events[2];
			size_t count=0;
			for (Id part : {blades,airframe})
				if ((live & part) && !(remaining & part))
					events[count++]={(fragments & part) ? Change::detach : Change::remove,part};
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
	bool complete(std::ostream &out) const {
		if (overflow || !decisions) {
			out << "incomplete Stik command history\n";
			return false;
		}
		if (failed || !reader || !journal.valid() || commits!=last.operation) {
			out << "incomplete Stik incident history\n";
			return false;
		}
		return true;
	}
	bool report(std::ostream &out) const {
		if (!complete(out)) return false;
		out << "STIKBUILD1 " << binding << '\n';
		out << "STIKE1 " << profile << ' ' << last.installation << ' ' << events << '\n';
		for (size_t i=0; i<events; ++i) event_line(out,rows[i]);
		out << "STIKE1_END " << journal.epoch() << ' ' << last.run << ' ' << last.branch << ' '
			<< last.operation << ' ' << last.tick << ' ' << reader->receipt.cursor() << ' ' << live << '\n';
		for (size_t i=0; i<commits; ++i) state_line(out,i+1,states[i]);
		out << "STIKC1 " << profile << ' ' << last.installation << ' ' << controls() << ' '
			<< decisions << '\n';
		for (size_t i=0; i<decisions; ++i) decision_line(out,i+1,outcomes[i]);
		out << "STIKC1_END " << decisions << ' ' << journal.epoch() << ' ' << last.operation
			<< ' ' << reader->receipt.cursor() << '\n';
		return bool(out.flush());
	}
};
} // namespace stik
