#pragma once
#include "stik_asset.hpp"
#include "stik_impact.hpp"
#include <string>
#include <string_view>

namespace shadows::stik {

// A transform maps the aircraft model frame at impact to the current frame.
// The origin is the transformed model origin, not the rigid body's centre.
struct WreckTransform {
    Coord origin{};
    std::array<Coord,3> basis() const;
    std::array<float,4> rotation{1,0,0,0}; // Unit quaternion, wxyz.
    bool operator==(const WreckTransform&) const = default;
};

class WreckFloor;

class WreckLayout {
public:
    static constexpr unsigned count = 18;
    static constexpr unsigned all = (1u << count)-2; // Core never detaches.
    static constexpr char digest[] = "5110d92fa97aa4e3eb0f6254211d35135fb09d1e3e8d9f8afbcc7baba3f9fdee";
    using Transforms = std::array<WreckTransform,count>;
    using Vector = std::array<double,3>;
    struct Body {
        // Centre and collision bounds use model axes. Velocity and spin
        // use the fixed world axes, before any diagnostic camera turn.
        double kg{};
        Vector center{}, velocity{}, angular{};
        Box collision;
        WreckTransform pose; // Collider model origin, independent of reparented visuals.
        double allocatedJ{};
        float lift{}; // Height correction on this body alone.
        bool operator==(const Body&) const = default;
    };
    struct Launch {
        struct Section {
            double kg{}, allocatedJ{};
            Vector moment{};
            bool operator==(const Section&) const = default;
        };
        // Optional immutable geometry for the articulated floor experiment.
        struct Support {
            std::shared_ptr<const WreckFloor> mesh;
            bool operator==(const Support&) const;
        } support;
        Transforms visible{}, restingVisual{};
        double usedJ{}; // Positive kinetic energy change before ground rebound.
        std::array<Body,count> bodies{};
        std::array<Section,count> pending{};
        Vector coreMoment{};
        std::uint64_t randomState{};
        unsigned active{}, frame{}, groundContacts{}, pairContacts{};
        // Partners on each of the last two physics ticks, oldest first.
        // Bit i identifies group i. The next bit identifies the plane.
        static constexpr unsigned plane = 1u<<count;
        std::array<std::array<unsigned,count>,2> contacts{};
        Transforms resting{};
        unsigned quietTicks{};
        bool sleeping{};
        bool operator==(const Launch&) const = default;
        // Advance the visual bodies only. One tick is 1/240 s.
        void step(float groundY, impact::Surface surface);
    };
    struct Group {
        std::string key;
        double delay, weight;
        Box bounds;
        double kg{};
        Vector moment{}; // kg m, before floors and carriage
    };
    struct Plan {
        bool broken{};
        unsigned scheduled{};
        std::array<unsigned,count> carrier{}, parent{};
        std::array<Box,count> bounds{};
        std::array<double,count> due{};
        bool operator==(const Plan&) const = default;
        unsigned owner(unsigned chain, unsigned released) const;
        Box coreBounds(unsigned released) const;
        unsigned at(double age) const;
        std::vector<unsigned> activationOrder(unsigned visualFrame) const;
        // Flat-ground launch before any solver step. Supply releases in
        // activation order, including those due immediately after impact.
        Transforms place(WreckTransform model, float groundY, std::span<const unsigned> order) const;
    };
    explicit WreckLayout(const std::filesystem::path& path);
    // Velocities in body axes at the accepted aircraft CG. The visual
    // owner converts them once and keeps them out of the flight solver.
    Launch launch(const Plan&, WreckTransform model, float groundY, std::span<const unsigned> order,
                  Coord cg, Vector velocity, Vector rates, const impact::Contact&,
                  const WreckTransform& detected, std::shared_ptr<const WreckFloor> floor = {}) const;
    static void advance(Launch&, const Plan&, float groundY, impact::Surface, unsigned frame);
    unsigned id(std::string_view key) const;
    const Group& group(unsigned i) const { return groups.at(i); }
    Plan resolve(const impact::Contact&, bool broken, Coord local) const;
    // The session selects the struck sections. Resolve carriage once,
    // before activation, including when only some releases have fired.
    Plan plan(unsigned level, bool broken, unsigned selected = 0, unsigned direct = 0,
              std::optional<Coord> contact = {}) const;

private:
    friend class WreckMesh;
    struct Range { unsigned chain, elements; };
    struct Reveal {
        unsigned chain, trigger;
        bool twoSided;
        std::vector<Vertex> vertices;
    };
    std::array<Group,count> groups;
    std::array<unsigned,count> parent{};
    std::array<std::vector<Range>,137> surfaces;
    std::vector<Reveal> reveals;
};

// Freeze the selected articulation, including the authored hinge reveals.
// Build only on ownership changes. The same indexed geometry and position
// stream serve all passes. A release can reveal both sides of a fracture.
class WreckMesh {
public:
    using Transforms = WreckLayout::Transforms;
    using Bounds = std::array<Box,WreckLayout::count>;
    WreckMesh(const WreckLayout&, const Asset&, const WreckLayout::Plan&, unsigned active,
              Pose pose = {}, bool freezeFloor = false);
    std::shared_ptr<const WreckFloor> floor;
    std::vector<std::uint32_t> indices;
    std::vector<Surface> surfaces;
    Bounds evaluate(const Transforms&, std::vector<Vertex>& output) const;
private:
    std::vector<Vertex> rest;
    std::vector<unsigned> body;
    Bounds local;
    unsigned active;
};
// Indexed support in the frozen pose. A release changes ownership and
// exposes faces without mutating the data shared by a tentative replay.
class WreckFloor {
    friend class WreckMesh;
    struct Node {
        Box box;
        unsigned first{}, end{}, left{}, right{};
    };
    struct Roster {
        unsigned released{};
        std::array<std::vector<unsigned>,WreckLayout::count> roots;
    };
    std::vector<Coord> points;
    std::vector<Node> nodes;
    std::vector<Roster> rosters;
    std::span<const unsigned> roots(unsigned released, unsigned group) const;
    WreckLayout::Plan plan;
    Pose pose;
    unsigned build(unsigned first, unsigned end);
    void add(unsigned chain, unsigned trigger, std::span<const Vertex>);
    WreckFloor(const WreckLayout::Plan&, Pose, size_t reserve);
public:
    // The installation and layout readers admit one digest each.
    bool sameSource(const WreckFloor& other) const { return pose==other.pose && plan==other.plan; }
    struct Support { Coord point; Box bounds; };
    struct Patch {
        std::array<Coord,5> points{};
        unsigned count{};
    };
    Patch patch(unsigned released, unsigned group, const std::array<Coord,3>& axes, Coord low, float tolerance) const;
    Support lowest(unsigned released, unsigned group, Coord up) const;
};
} // namespace shadows::stik
