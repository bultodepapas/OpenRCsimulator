#pragma once
#include "stik_asset.hpp"
#include <array>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

// Diagnostic geometry for captured, authored and single-slot airborne trials.
namespace shadows::stik {
struct Endpoint {
    std::uint32_t tick;
    double north, east, down, phase;
    std::array<double,3> compression;
};
struct Fixture {
    struct Camera {
        float lightX{}, lightY{}, center{}, width{}, slope{};
        // Pilot station expressed in the final, possibly rescaled map frame.
        float distance{}, north{}, east{}, down{}, horizontal{};
        bool detail{};
        unsigned grid=1;
        bool operator==(const Camera&) const = default;
    } camera; // Final flight view, resolved after ownership and map scale.
    float altitude = 0; // Positive for a CG-relative airborne view above a flat receiver.
    // The wreck can outgrow the flight tile. Transform both draws
    // uniformly, retaining the metric origin for inspection and turf.
    struct Map {
        Coord origin{};
        float metres = 1;
        bool operator==(const Map&) const = default;
    } map, previousMap;
    struct Club {
        double north{}, east{};
        enum Axis { None, North, East } x = None;
        float metres = 1;
    } club; // Ground origin of the tracking camera, retained through terminal withdrawal.
    bool shadows = true; // Session setting, independent of the accepted flight.
    bool receive = false; // Score the aircraft as an opaque receiver.
    std::uint32_t fieldStart = 0; // First static index in the combined trial, zero for aircraft only.
    bool allowsGroundIntersection = false; // Soft contact or a detected impact at the end of a step.
    bool withdrawn = false; // Terminal notice. Only the runway remains visible.
    std::vector<Endpoint> landing;
    std::string digest;
    std::vector<std::uint32_t> indices;
    std::vector<Surface> surfaces; // Empty only for the two-sided controls.
    PoseBounds previous{}, current{}; // Flight endpoints in their CG-relative map frame.
    std::vector<std::vector<Vertex>> frames;
};
Fixture read(const std::filesystem::path& path, bool landing = false);
} // namespace shadows::stik
