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
    std::array<float,4> rotation{1,0,0,0}; // Unit quaternion, wxyz.
};

class WreckLayout {
public:
    static constexpr unsigned count = 18;
    static constexpr unsigned all = (1u << count)-2; // Core never detaches.
    static constexpr char digest[] = "a36e01018bf071624c564a94b9638b13a170c324e531998d67be4fda15f7f899";
    using Transforms = std::array<WreckTransform,count>;
    struct Group {
        std::string key;
        double delay;
        Box bounds;
    };
    struct Plan {
        bool broken{};
        unsigned scheduled{};
        std::array<unsigned,count> carrier{}, parent{};
        std::array<Box,count> bounds{};
        std::array<double,count> due{};
        unsigned at(double age) const;
        std::vector<unsigned> activationOrder(unsigned visualFrame) const;
        // Flat-ground launch before any solver step. Supply releases in
        // activation order, including those due immediately after impact.
        Transforms place(WreckTransform model, float groundY, std::span<const unsigned> order) const;
    };
    explicit WreckLayout(const std::filesystem::path& path);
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

// Prepared stock articulation only, including the authored hinge reveals.
// Build only on ownership changes. The same indexed geometry and position
// stream serve all passes. A release can reveal both sides of a fracture.
class WreckMesh {
public:
    using Transforms = WreckLayout::Transforms;
    using Bounds = std::array<Box,WreckLayout::count>;
    WreckMesh(const WreckLayout&, const Asset&, const WreckLayout::Plan&, unsigned active);
    std::vector<std::uint32_t> indices;
    std::vector<Surface> surfaces;
    Bounds evaluate(const Transforms&, std::vector<Vertex>& output) const;
private:
    std::vector<Vertex> rest;
    std::vector<unsigned> body;
    Bounds local;
    unsigned active;
};
} // namespace shadows::stik
