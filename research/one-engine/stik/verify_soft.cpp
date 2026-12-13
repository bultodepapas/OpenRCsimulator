// Compare with contacts.gd without a running session or flight controller.
#include "airborne.hpp"
#include <bit>
#include <fstream>
#include <iostream>

int main(int argc, char** argv) try {
	static_assert(std::endian::native == std::endian::little);
	if (argc != 2) return 2;
	std::ifstream in(argv[1], std::ios::binary);
	auto number = [&] {
		double x;
		if (!in.read(reinterpret_cast<char*>(&x), sizeof(x)) || !std::isfinite(x))
			throw std::runtime_error("bad reference record");
		return x;
	};
	const stik::Installation stock(stik::Launch::north, true);
	const auto& rules = stock.rules;
	unsigned stops = 0, strikes = 0, touches = 0;
	for (unsigned i = 0; i < 360; ++i) {
		const auto stop = number(), hit = number(), count = number();
		std::array<nk::R,13> previous{}, state{};
		for (auto& x : previous) x = number();
		for (auto& x : state) x = number();
		const int point = rules.terminal(previous.data(), state.data(), stock.stage, stock.mass_kg);
		const bool strike = rules.strike(state.data(), rules.min_rpm);
		std::array<nk::R,6> loads{};
		const bool loaded = nk::hull_loads(state.data(), stock.stage.hull, loads);
		if (point != stop || strike != hit || rules.strike(state.data(), std::nextafter(rules.min_rpm.v,0.)) ||
				count != (loaded ? 6 : 0))
			throw std::runtime_error("wrong contact at " + std::to_string(i));
		if (loaded) for (auto x : loads)
			if (std::bit_cast<uint64_t>(x.v) != std::bit_cast<uint64_t>(number()))
				throw std::runtime_error("hull load mismatch at " + std::to_string(i));
		stops += point >= 0;
		strikes += strike;
		touches += loaded;
	}
	if (!strikes || !stops || touches <= stops || in.peek() != EOF) return 1;
	std::cout << "PASS 360 contacts, " << touches << " loaded, " << stops << " terminal, "
			<< strikes << " disc penetrations\n";
	return 0;
} catch (const std::exception& e) {
	std::cerr << e.what() << '\n';
	return 1;
}
