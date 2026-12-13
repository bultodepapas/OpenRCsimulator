#include "airborne.hpp"

#include <charconv>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <string_view>
#include <type_traits>

#if defined(__unix__) || defined(__APPLE__)
#include "live.hpp"
#endif

namespace {
template<class T>
bool number(std::istream &row, T &out) {
	std::string token;
	if (!(row >> token)) return false;
	if constexpr (std::is_floating_point_v<T>) {
		std::istringstream value(token);
		value.imbue(std::locale::classic());
		return (value >> out) && value.eof() && std::isfinite(out);
	} else {
		auto end = token.data() + token.size();
		const auto result = std::from_chars(token.data(), end, out);
		return result.ec == std::errc{} && result.ptr == end;
	}
}

bool end(std::istream &row) {
	row >> std::ws;
	return row.eof();
}

struct Stream {
	stik::Airborne owner;
	uint64_t sequence = 0, run = 1, branch = 1, operation = 1;

	bool live = false, telemetry_ok = true, view = false;
	uint64_t pilot_id = 0;
	stik::Inputs held{};
	double phase = 0;
	std::string deferred;
	// In clocked view mode even stderr can be a stalled pipe. Retain only the
	// last four refusals and report them after the session clock stops.
	std::array<std::string,4> refusals;
	size_t cursor = 0;

	void send(const std::string &line) {
#if defined(__unix__) || defined(__APPLE__)
		if (live) {
			deferred = line;
			if (telemetry_ok) telemetry_ok = stik::write_live(deferred, view);
			return;
		}
#endif
		std::cout << line << std::flush;
	}

	void receipt(uint64_t id, bool accepted, bool publish, const char *reason = "invalid",
			const char *kind = "initialize") {
		std::ostringstream row;
		row << std::setprecision(17);
		if (view && publish) {
			const auto state = owner.snapshot();
			row << "STIKA1 " << id << ' ' << run << ' ' << branch << ' ' << operation << ' '
				<< state.tick << ' ' << kind;
			for (int index : {0,1,2,6,7,8,9}) row << ' ' << state.body[index];
			for (double angle : owner.angles()) row << ' ' << angle;
			row << ' ' << state.inputs[3] << ' ' << owner.steering() << ' ' << phase;
			for (double value : owner.model_cg()) row << ' ' << value;
			row << '\n';
			send(row.str());
			return;
		}
		row << id << (accepted ? " accepted " : " refused ") << run << ' ' << branch << ' ' << operation;
		if (!accepted) row << ' ' << reason;
		if (publish) {
			const auto state = owner.snapshot();
			row << " pose " << state.tick;
			auto emit = [&row](const auto &values) {
				for (auto value : values) row << ' ' << value;
			};
			emit(state.inputs);
			emit(state.previous);
			emit(state.body);
			emit(state.aux);
			emit(state.wheels);
			emit(state.loads);
			emit(owner.angles());
		}
		row << '\n';
		if (view && live) {
			if (!accepted) {
				refusals[cursor] = row.str();
				cursor = (cursor+1) % refusals.size();
			}
		} else if (view) std::cerr << row.str();
		else send(row.str());
	}

	void fly(uint64_t id, const stik::Inputs &axes) {
		switch (owner.step(axes)) {
			case stik::Step::accepted:
				held = axes;
				pilot_id = id;
				++operation;
				// Prescribed instantaneous blade presentation at every accepted tick.
				// Advance even when the telemetry reader is stalled.
				phase = std::fmod(phase + 2*std::numbers::pi*(owner.snapshot().aux[0]/60.0)*(1.0/240),
					2*std::numbers::pi);
				receipt(id, true, true, "", "step");
				return;
			case stik::Step::invalid_input: receipt(id, false, false); return;
			case stik::Step::held: receipt(id, false, false, "paused"); break;
			case stik::Step::low_altitude: receipt(id, false, false, "low_altitude"); break;
			case stik::Step::fault: receipt(id, false, false, "fault"); break;
		}
		pilot_id = 0;
	}

	void consume(const std::string &line) {
		std::istringstream row(line);
		uint64_t id = 0;
		std::string kind;
		bool accepted = false;
		bool publish = false;
		const char *reason = "invalid";
		if (number(row, id) && id == sequence + 1 && id > 0 && row >> kind) {
			sequence = id;
			if (kind == "step") {
				stik::Inputs axes{};
				if (number(row, axes[0]) && number(row, axes[1]) && number(row, axes[2]) &&
						number(row, axes[3]) && end(row)) {
					fly(id, axes);
					return;
				}
			} else if (kind == "save" && end(row)) {
				owner.save();
				accepted = true;
			} else if ((kind == "pause" || kind == "resume") && end(row)) {
				owner.pause(kind == "pause");
				accepted = true;
			} else if (kind == "restore" && end(row)) {
				publish = accepted = owner.restore();
				if (accepted) ++branch;
			} else if (kind == "reset" && end(row)) {
				owner.reset();
				++run;
				branch = 1;
				publish = accepted = true;
			}
		}
		if (accepted && (publish || kind == "pause")) pilot_id = 0;
		if (publish) {
			++operation;
			phase = 0;
		}
		receipt(id, accepted, publish, reason, kind.c_str());
	}
};
} // namespace

int main(int argc, char **argv) {
	Stream session;
	if (argc > 2) return 2;
	const std::string_view mode = argc == 2 ? argv[1] : "";
	session.view = mode == "--view" || mode == "--live-view";
	if (argc == 2 && mode != "--view") {
#if defined(__unix__) || defined(__APPLE__)
		if (mode == "--live" || mode == "--live-view") {
			session.live = true;
			int status = stik::live_loop(session);
			for (size_t i = 0; i < session.refusals.size(); ++i)
				std::cerr << session.refusals[(session.cursor+i) % session.refusals.size()];
			return status;
		}
#endif
		return 2;
	}
	session.receipt(0, true, true);
	for (std::string line; std::getline(std::cin, line);) {
		session.consume(line);
		if (!std::cout) return 1;
	}
	return std::cin.bad() ? 1 : 0;
}
