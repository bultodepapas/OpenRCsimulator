#pragma once
#include "cascades.hpp"
#include <optional>

namespace shadows::core {
// Absolute render metres. Use the swept box of the actual surviving geometry.
struct Bounds { Point low, high; };

struct Crop {
    Axes axes;
    Bounds receivers; // Light-space extents before support expansion.
    Support support;
    double pitch;
    // Covers plane correction, raster and depth error together. If unavailable
    // keep all depths for each overlapping light-plane footprint.
    std::optional<double> depthMargin;
};

Crop receiverCrop(const Cascades& layers, unsigned index, std::optional<double> depthMargin);

// Empty sectors are distinct from missing bounds. Only a proven separation
// permits rejection. Call separately for every applicable view and layer.
bool submit(const Crop& crop, size_t triangleCount, const std::optional<Bounds>& world);
} // namespace shadows::core
