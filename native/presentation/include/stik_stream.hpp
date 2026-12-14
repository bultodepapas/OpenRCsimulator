#pragma once
#include "stik_fixture.hpp"
#include <functional>
#include <istream>
#include <string_view>

namespace shadows::stik {

// The first record fixes clear air (STIKA1), legacy (STIKG1) or soft
// runway (STIKS1) or the Club crosswind (STIKW1). A strike changes ownership at the same physical tick.
// One reused frame slot. Call next only after the previous GPU read retires.
class FlightInput {
    using Buffered = std::function<std::string_view()>;
    Asset asset;
    const bool northLight, shadows;
    bool runway = false, held = false;
    bool soft = false;
    bool crosswind = false;
    struct Sites {
        double north{}, east{}, down{};
        double aircraft{}, mast{};
    } sites;
    std::uint64_t strike = 0;
    bool redraw = false, continuous = false;
    std::uint64_t request{}, run{}, branch{}, operation{}, tick{};
    enum class Record { end, replaced, pose };
    Record read(std::istream& input, Fixture& model, std::ostream& notices, const Buffered& buffered);
public:
    explicit FlightInput(const std::filesystem::path& path, bool north = false, bool enabled = true)
        : asset(path,enabled), northLight(north), shadows(enabled) {}
    // If supplied, buffered() may only inspect bytes already in this stream.
    bool next(std::istream& input, Fixture& model, std::ostream& notices, const Buffered& buffered = {});
    bool reusesPose() const { return redraw; }
    bool withdrawn() const { return held; }
    void report(std::ostream& output, unsigned stamp, bool compared = true) const;
};

} // namespace shadows::stik
