// Weather contract for the independent Club final. No view or flight log required.
#include "airborne.hpp"
#include "stik_impact.hpp"
#include <iostream>

int main() try {
	const stik::Installation flight(stik::Launch::east, true, true);
	constexpr auto last = shadows::impact::clubLastTick;
	if (!flight.covers_tick(last) || flight.covers_tick(last+1))
		throw std::runtime_error("weather and wire horizons differ");
	const auto &band = flight.stage.spatial;
	auto background = band;
	background.has_band = false;
	if (!flight.stage.spatial_weather || band.epoch_offset_s != 0. || band.modes.size() != 108)
		throw std::runtime_error("missing spatial installation");
	auto increment = [&](double east, double time) {
		const nk::Vec3 p{15., east, -6.};
		const auto a = nk::spatial_weather_sample(band, p.data(), time);
		const auto b = nk::spatial_weather_sample(background, p.data(), time);
		if (!a.ok || !b.ok || a.wind_ned[1] != b.wind_ned[1] || a.wind_ned[2] != b.wind_ned[2])
			throw std::runtime_error("invalid transverse flow");
		return (a.wind_ned[0] - b.wind_ned[0]).v;
	};
	const double expected[] = {0., -.84375, -2., -.84375, 0.};
	for (double t : {0., 10.}) {
		for (int i = 0; i < 5; ++i) {
			const auto value = increment(-100. + 50.*i + t, t);
			if (std::abs(value-expected[i]) > 1.e-14)
				throw std::runtime_error("wrong band strength or phase");
		}
	}
	// A fixed site does not travel with the field.
	if (increment(0., 0.) == increment(0., 10.) || increment(0., 10.) == increment(10., 10.))
		throw std::runtime_error("global or frozen sample");
	const nk::Vec3 outside{0., 0., .251};
	if (nk::spatial_weather_sample(band, outside.data(), 0.).ok)
		throw std::runtime_error("accepted a site below the domain");
	std::cout << "PASS transverse samples, fixed site, moving sites and refused depth\n";
	return 0;
} catch (const std::exception &e) {
	std::cerr << e.what() << '\n';
	return 1;
}
