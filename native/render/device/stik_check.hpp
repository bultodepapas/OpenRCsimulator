#pragma once
#include "stik_fixture.hpp"
#include "stik_wreck.hpp"
#include <span>
#include <string_view>

namespace shadows::stik {
void saveDisplay(const std::filesystem::path&,unsigned stamp,std::span<const std::uint8_t> bgra,bool srgb);
Fixture articulate(const std::filesystem::path& path, bool sided, bool apron);
Fixture apronFlight(const std::filesystem::path&, std::istream&);
Fixture tailFixture(const std::filesystem::path&);
struct TailPair {
    static constexpr unsigned flightQuota=8;
    struct Sample {
        size_t pixel, tap;
        int receiver, blocker, ray;
        float depth;
        double cosine;
        bool operator==(const Sample&) const = default;
    };
    // The eye always uses the original geometry. Only the control light draw changes.
    std::vector<Vertex> control, initial;
    // Preserve every role and depth, including visibility on the runway.
    struct Eye { float role, value; };
    std::vector<Eye> eye;
    std::vector<Sample> samples;
    // Independent of the light grid, including rays whose tap hits
    // another surface. Keep the strict, fully attributed samples separate.
    struct Ray { size_t pixel; double cosine; bool blocked; };
    std::vector<Ray> rays;
    std::array<std::vector<Sample>,2> neutral, held;
    void prepare(const Fixture&, unsigned pose, bool stale);
};
// Seven checked submissions for one frozen pose. Keep the eye intact.
// Omit one blocker from the runway pass or the station's sole light map.
struct GearAudit {
    static constexpr unsigned views = 7;
    unsigned arm{};
    unsigned firstIndex{};
    bool resolved=false;
    // Two RGBA32Uint bit planes followed by one R32Uint centre record.
    static constexpr size_t finePixels=1024*1024;
    static constexpr size_t rayBytes=9*finePixels*sizeof(std::uint32_t);
    std::vector<std::uint32_t> rays, intactRays;
    std::vector<float> intactLight;
    std::vector<float> baseline;
    std::vector<Surface> ranges;
    struct Pixel { float value; unsigned char role; bool blocked; };
    std::vector<Pixel> full;
    void prepare(const Fixture&, std::span<const Surface>, unsigned view);
};
struct ApronTile {
    float u = 0, v = 0, span = 2;
    bool operator==(const ApronTile&) const = default;
};
enum class ApronPath { Geometry, Projected, FieldOnly };
struct View {
    float light_x, light_y, center, width, lift, heading, travel, altitude = 0, slope = 0, fade = 0;
    bool ground = false, sweep = false, hideRoof = false, crop = false;
    ApronTile actor{}, field{};
    bool pan = false, perspective = false, flightSweep = false, varyingField = false;
    bool omitRudder = false;
    GearAudit* gear = nullptr;
    bool gearArea = false;
    // Diagnostic lens cuts aim at the runway.
    double distance = 16, down = .6, forward = .8;
    int mapSide=1024;
    ApronPath path=ApronPath::Geometry;
    bool projected() const { return path!=ApronPath::Geometry; }
    int actorSide() const { return projected() ? 256 : 1024; }
    bool cueOff() const { return path==ApronPath::FieldOnly; }
    bool station = false;
    double axisX=0, axisZ=1;
    bool pilotLens = false, detail = false, resolve = false, fieldOnly = false;
};
View view(const Fixture& fixture, unsigned pose, unsigned orientation, bool flight);
ApronTile fitApron(const Fixture&, unsigned pose, const View&, bool fit, bool small, bool noBackup);
struct FadePair {
    std::vector<float> rgb;
    void check(bool backup, std::span<const float> color);
};
// Measured viewport hypotheses for these diagnostic trials only.
enum class PhaseSnap { Reference, FloatEven, FloatUp };
// Pixel coverage is snapped in both cases. Only the depth plane differs.
enum class EyePlane { Snapped, Projected };
struct WreckTrial {
    static constexpr double age[]{0,.04,.08,.08,.10,.12,.14,.20,.22,.27};
    Asset asset;
    WreckLayout layout;
    WreckLayout::Plan plan;
    std::optional<WreckMesh> mesh;
    unsigned active = 0;
    WreckTrial(const std::filesystem::path&, Fixture&);
    bool sample(Fixture&, unsigned pass);
};
struct PhaseAtlas {
    static constexpr unsigned cases = 60;
    Asset asset;
    unsigned feature = 0;
    std::array<std::vector<Vertex>,2> poses;
    std::array<int,254> predicted;
    std::array<int,2> worst;
    PhaseAtlas(const std::filesystem::path&, std::string_view mode, Fixture&);
    void pack(Fixture&, unsigned pass, bool collapse);
    void check(const Fixture&, View, unsigned bits, PhaseSnap snap, std::span<const float> depth) const;
};
void compare(const Fixture& fixture, unsigned pose, View view, unsigned stamp, unsigned subpixelBits,
             std::span<const float> depth, std::span<const float> diagnostics,
             std::span<const float> color, const std::filesystem::path& directory,
             std::span<const float> actorDepth, EyePlane eyePlane, TailPair* tail);
} // namespace shadows::stik
