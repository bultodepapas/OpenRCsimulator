#include "airborne.hpp"

#include <charconv>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <string_view>

#if defined(__unix__) || defined(__APPLE__)
#include "live.hpp"
#endif

namespace {
template<class T>
bool number(std::istream &row, T &out) {
	std::string token;
	if (!(row >> token)) return false;
	auto end = token.data() + token.size();
	const auto result = std::from_chars(token.data(), end, out);
	return result.ec == std::errc{} && result.ptr == end;
}

bool end(std::istream &row) {
	row >> std::ws;
	return row.eof();
}

struct Stream {
	stik::Airborne owner;
	uint64_t sequence = 0, run = 1, branch = 1, operation = 1;

	bool live = false, telemetry_ok = true;
	uint64_t pilot_id = 0;
	stik::Inputs held{};

	void receipt(uint64_t id, bool accepted, bool publish, const char *reason = "invalid") {
		std::ostringstream row;
		row << std::setprecision(17);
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
#if defined(__unix__) || defined(__APPLE__)
		if (live) {
			if (telemetry_ok) telemetry_ok = stik::write_live(row.str());
			return;
		}
#endif
		std::cout << row.str() << std::flush;
	}

	void fly(uint64_t id, const stik::Inputs &axes) {
		switch (owner.step(axes)) {
			case stik::Step::accepted:
				held = axes;
				pilot_id = id;
				++operation;
				receipt(id, true, true);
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
		if (publish) ++operation;
		receipt(id, accepted, publish, reason);
	}
};
} // namespace

int main(int argc, char **argv) {
	Stream session;
	if (argc != 1) {
#if defined(__unix__) || defined(__APPLE__)
		if (argc == 2 && std::string_view(argv[1]) == "--live") {
			session.live = true;
			return stik::live_loop(session);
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
