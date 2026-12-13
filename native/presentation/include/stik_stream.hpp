#pragma once
#include "stik_fixture.hpp"
#include <istream>

namespace shadows::stik {

// The first record fixes clear air (STIKA1), legacy (STIKG1) or soft
// runway (STIKS1). A strike changes ownership at the same physical tick.
// One reused frame slot. Call next only after the previous GPU read retires.
class FlightInput {
    Asset asset;
    const bool northLight;
    bool runway = false, held = false;
    bool soft = false;
    std::uint64_t strike = 0;
    bool redraw = false, continuous = false;
    std::uint64_t request{}, run{}, branch{}, operation{}, tick{};
    bool read(std::istream& input, Fixture& model, std::ostream& notices);
public:
    explicit FlightInput(const std::filesystem::path& path, bool north = false) : asset(path), northLight(north) {}
    bool next(std::istream& input, Fixture& model, std::ostream& notices);
    bool reusesPose() const { return redraw; }
    void report(std::ostream& output, unsigned stamp, bool compared = true) const;
};

} // namespace shadows::stik
