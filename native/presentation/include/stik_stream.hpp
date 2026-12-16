#pragma once
#include "stik_fixture.hpp"
#include "stik_view.hpp"
#include "stik_impact.hpp"
#include "stik_wreck.hpp"
#include <functional>
#include <istream>
#include <optional>
#include <string>
#include <string_view>

namespace shadows::stik {

// STIKX transfers a single wreck. STIKD also resolves prepared groups.
// Body axes and rates retain the accepted producer's convention.
struct Impact {
    unsigned point{}, fragments{}, cursor{};
    bool gear{};
    std::array<double,3> velocity{}, rates{};
    double sink{};
    std::optional<impact::Contact> contact;
    std::optional<impact::DisplayPose> display;
    std::optional<Pose> articulation;
    WreckTransform detected; // Only the detected basis rotates velocities into world axes.
    unsigned scheduled{}, released{}, visualFrame{};
    std::unique_ptr<WreckLayout::Launch> launch;
    WreckMesh::Bounds previous{}, current{}; // Per owner, metres in the impact frame.
    std::string payload; // Same endpoint on every update for this operation.
};

enum class WreckGround { PreparedBox, PosedMesh };

// The first record fixes clear air (STIKA1), legacy (STIKG1) or soft
// runway (STIKS1), calm Club (STIKL1) or Club crosswind (STIKW1). A strike changes ownership at the same physical tick.
// One reused frame slot. Call next only after the previous GPU read retires.
class FlightInput {
    using Buffered = std::function<std::string_view()>;
    Asset asset;
    std::filesystem::path layoutPath;
    std::optional<WreckLayout> layout;
    std::unique_ptr<WreckMesh> topology;
    const bool northLight, shadows, motion;
    const WreckGround ground;
    bool runway = false, held = false;
    std::optional<Impact> wreck;
    std::array<double,3> installedCg{};
    std::optional<bool> brokenAtCheckpoint;
    bool soft = false;
    bool crosswind = false, calmClub = false;
    struct Sites {
        double north{}, east{}, down{};
        double aircraft{}, mast{};
    } sites;
    std::uint64_t strike = 0;
    ViewEdit edit{};
    bool redraw = false, continuous = false, rebind = false;
    std::uint64_t request{}, run{}, branch{}, operation{}, tick{};
    enum class Record { end, replaced, pose };
    Record read(std::istream& input, Fixture& model, std::ostream& notices, const Buffered& buffered);
public:
    explicit FlightInput(const std::filesystem::path& path, bool north = false, bool enabled = true, bool moveWreck = true,
                         WreckGround support = WreckGround::PreparedBox)
        : asset(path,enabled), layoutPath(path.parent_path()/"stik.wreck"), northLight(north), shadows(enabled),
          motion(moveWreck), ground(support) {}
    // If supplied, buffered() may only inspect bytes already in this stream.
    bool next(std::istream& input, Fixture& model, std::ostream& notices, const Buffered& buffered = {});
    // Position of the source endpoint before any diagnostic camera transform.
    std::array<double,2> horizontalPosition() const { return {sites.north,sites.east}; }
    ViewEdit viewEdit() const { return edit; }
    std::uint64_t requestId() const { return request; }
    bool reusesPose() const { return redraw; }
    bool rebuildMesh() const { return rebind && !redraw; }
    bool withdrawn() const { return held && !wreck; }
    const std::optional<Impact>& impact() const { return wreck; }
    void report(std::ostream& output, unsigned stamp, bool compared = true) const;
};

} // namespace shadows::stik
