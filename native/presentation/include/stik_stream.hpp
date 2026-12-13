#pragma once
#include "stik_fixture.hpp"
#include <istream>

namespace shadows::stik {

// Each STIKA1 record is a complete, intact, clear-air endpoint from one stock installation.
// One reused frame slot. Call next only after the previous GPU read retires.
class FlightInput {
    Asset asset;
    std::uint64_t request{}, run{}, branch{}, operation{}, tick{};
public:
    explicit FlightInput(const std::filesystem::path& path) : asset(path) {}
    bool next(std::istream& input, Fixture& model);
    void report(std::ostream& output, unsigned stamp) const;
};

} // namespace shadows::stik
