#pragma once
#include "stik_fixture.hpp"
#include <istream>

namespace shadows::stik {

// Complete intact endpoints from one stock installation. The first record
// fixes either clear air (STIKA1) or the flat runway (STIKG1) for the stream.
// One reused frame slot. Call next only after the previous GPU read retires.
class FlightInput {
    Asset asset;
    const bool northLight;
    bool runway = false, held = false;
    bool redraw = false, continuous = false;
    std::uint64_t request{}, run{}, branch{}, operation{}, tick{};
    bool read(std::istream& input, Fixture& model, std::ostream& notices);
public:
    explicit FlightInput(const std::filesystem::path& path, bool north = false) : asset(path), northLight(north) {}
    bool next(std::istream& input, Fixture& model, std::ostream& notices);
    bool reusesPose() const { return redraw; }
    void report(std::ostream& output, unsigned stamp) const;
};

} // namespace shadows::stik
