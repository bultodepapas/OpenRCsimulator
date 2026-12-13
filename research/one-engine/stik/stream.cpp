#include "airborne.hpp"

#include <charconv>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>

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

	void receipt(uint64_t id, bool accepted, bool publish, const char *reason = "invalid") const {
		std::cout << id << (accepted ? " accepted " : " refused ") << run << ' ' << branch << ' ' << operation;
		if (!accepted) std::cout << ' ' << reason;
		if (publish) {
			const auto state = owner.snapshot();
			std::cout << " pose " << state.tick;
			auto emit = [](const auto &values) {
				for (auto value : values) std::cout << ' ' << value;
			};
			emit(state.inputs);
			emit(state.previous);
			emit(state.body);
			emit(state.aux);
			emit(state.wheels);
			emit(state.loads);
			emit(owner.angles());
		}
		std::cout << std::endl;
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
					switch (owner.step(axes)) {
						case stik::Step::accepted: publish = accepted = true; break;
						case stik::Step::invalid_input: break;
						case stik::Step::held: reason = "paused"; break;
						case stik::Step::low_altitude: reason = "low_altitude"; break;
						case stik::Step::fault: reason = "fault"; break;
					}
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
		if (publish) ++operation;
		receipt(id, accepted, publish, reason);
	}
};
} // namespace

int main() {
	Stream session;
	std::cout << std::setprecision(17);
	session.receipt(0, true, true);
	for (std::string line; std::getline(std::cin, line);) {
		session.consume(line);
		if (!std::cout) return 1;
	}
	return std::cin.bad() ? 1 : 0;
}
