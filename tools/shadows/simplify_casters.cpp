// Offline only. Build against meshoptimizer v0.25; never linked into the simulator.
// Input: u32 vertex count, then nonindexed float32 xyz triangles, little endian.
// Output: u32 vertex and index counts, then compact float32 xyz and u32 indices.
#include "meshoptimizer.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <limits>
#include <numeric>
#include <vector>

struct Vertex { float x, y, z; };
static_assert(sizeof(Vertex) == 12, "expected tightly packed float32 xyz");
static_assert(sizeof(float) == 4 && std::numeric_limits<float>::is_iec559, "IEEE float32 is required");
static_assert(sizeof(unsigned int) == 4, "32-bit indices are required");
static_assert(MESHOPTIMIZER_VERSION == 250, "meshoptimizer 0.25 is required");

static unsigned int find_root(std::vector<unsigned int>& parents, unsigned int v) {
    while (parents[v] != v) {
        parents[v] = parents[parents[v]];
        v = parents[v];
    }
    return v;
}

using Vector = std::array<double, 3>;

static Vector difference(const Vertex& a, const Vertex& b) {
    return {double(a.x) - double(b.x), double(a.y) - double(b.y), double(a.z) - double(b.z)};
}

static double dot(const Vector& a, const Vector& b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

static Vector cross(const Vector& a, const Vector& b) {
    return {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]};
}

// An axis-aligned box misses a diagonal sheet or rod. Estimate a diameter by
// two farthest-point sweeps, choose its farthest-off-line point, and measure
// all vertices against the resulting plane. Two percent is intentionally
// conservative because this three-point plane is an estimate, not a best fit.
static bool thin_component(const std::vector<Vertex>& vertices) {
    auto farthest = [&](size_t from) {
        size_t best = from;
        double best_distance = 0;
        for (size_t i = 0; i < vertices.size(); ++i) {
            const Vector delta = difference(vertices[i], vertices[from]);
            const double distance = dot(delta, delta);
            if (distance > best_distance) { best = i; best_distance = distance; }
        }
        return best;
    };
    const size_t end = farthest(0);
    const size_t start = farthest(end);
    const Vector axis = difference(vertices[end], vertices[start]);
    const double axis_squared = dot(axis, axis);
    if (axis_squared == 0) return true;
    Vector normal = {0, 0, 0};
    double normal_squared = 0;
    for (const Vertex& vertex : vertices) {
        const Vector candidate = cross(axis, difference(vertex, vertices[start]));
        const double magnitude = dot(candidate, candidate);
        if (magnitude > normal_squared) { normal = candidate; normal_squared = magnitude; }
    }
    constexpr double threshold_squared = 0.02 * 0.02;
    // normal_squared / axis_squared is the squared distance off the axis.
    if (normal_squared <= threshold_squared * axis_squared * axis_squared) return true;
    double largest_plane_distance_squared = 0;
    for (const Vertex& vertex : vertices) {
        const double distance = dot(normal, difference(vertex, vertices[start]));
        largest_plane_distance_squared = std::max(largest_plane_distance_squared, distance * distance);
    }
    return largest_plane_distance_squared <= threshold_squared * normal_squared * axis_squared;
}

int main(int argc, char** argv) {
    if (argc != 3) {
        std::cerr << "usage: simplify_casters INPUT OUTPUT\n";
        return 2;
    }
    const uint32_t endian_test = 1;
    if (*reinterpret_cast<const unsigned char*>(&endian_test) != 1) {
        std::cerr << "little-endian host required\n";
        return 1;
    }
    std::ifstream in(argv[1], std::ios::binary);
    uint32_t count = 0;
    if (!in.read(reinterpret_cast<char*>(&count), sizeof(count)) || count == 0 || count % 3 != 0 || count > 10000000) {
        std::cerr << "invalid input vertex count\n";
        return 1;
    }
    in.seekg(0, std::ios::end);
    const auto file_size = in.tellg();
    if (file_size < 0 || uint64_t(file_size) != sizeof(count) + uint64_t(count) * sizeof(Vertex)) {
        std::cerr << "invalid input size\n";
        return 1;
    }
    in.seekg(sizeof(count), std::ios::beg);
    std::vector<Vertex> original(count);
    if (!in.read(reinterpret_cast<char*>(original.data()), count * sizeof(Vertex)) || in.peek() != EOF) {
        std::cerr << "invalid input size\n";
        return 1;
    }
    for (const auto& p : original) {
        if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z)) {
            std::cerr << "non-finite position\n";
            return 1;
        }
    }
    // Position-only exact weld: preserve geometry and do not constrain on absent normals/UVs.
    std::vector<unsigned int> remap(count), indices(count);
    size_t vertex_count = meshopt_generateVertexRemap(remap.data(), nullptr, count, original.data(), count, sizeof(Vertex));
    std::vector<Vertex> vertices(vertex_count);
    meshopt_remapVertexBuffer(vertices.data(), original.data(), count, sizeof(Vertex), remap.data());
    meshopt_remapIndexBuffer(indices.data(), nullptr, count, remap.data());

    // Simplify independent connected components so a tiny disconnected component cannot disappear.
    std::vector<unsigned int> parents(vertex_count);
    std::iota(parents.begin(), parents.end(), 0u);
    for (size_t i = 0; i < indices.size(); i += 3) {
        unsigned int a = find_root(parents, indices[i]);
        unsigned int b = find_root(parents, indices[i + 1]);
        unsigned int c = find_root(parents, indices[i + 2]);
        parents[b] = a;
        parents[c] = a;
    }
    std::vector<std::vector<unsigned int>> components(vertex_count);
    for (size_t i = 0; i < indices.size(); i += 3) {
        auto& component = components[find_root(parents, indices[i])];
        component.insert(component.end(), indices.begin() + i, indices.begin() + i + 3);
    }
    std::vector<unsigned int> result;
    result.reserve(indices.size());
    std::vector<unsigned int> local_index(vertex_count, std::numeric_limits<unsigned int>::max());
    size_t reduced_components = 0;
    for (auto& component : components) {
        if (component.empty()) continue;
        std::vector<Vertex> local_vertices;
        std::vector<unsigned int> local_to_global;
        std::vector<unsigned int> local_indices;
        local_indices.reserve(component.size());
        std::array<float, 3> lo = {INFINITY, INFINITY, INFINITY};
        std::array<float, 3> hi = {-INFINITY, -INFINITY, -INFINITY};
        for (auto global : component) {
            if (local_index[global] == std::numeric_limits<unsigned int>::max()) {
                local_index[global] = static_cast<unsigned int>(local_vertices.size());
                local_vertices.push_back(vertices[global]);
                local_to_global.push_back(global);
                const auto& p = vertices[global];
                const float xyz[] = {p.x, p.y, p.z};
                for (int axis = 0; axis != 3; ++axis) {
                    lo[axis] = std::min(lo[axis], xyz[axis]);
                    hi[axis] = std::max(hi[axis], xyz[axis]);
                }
            }
            local_indices.push_back(local_index[global]);
        }
        float shortest = INFINITY, longest = 0;
        for (int axis = 0; axis != 3; ++axis) {
            shortest = std::min(shortest, hi[axis] - lo[axis]);
            longest = std::max(longest, hi[axis] - lo[axis]);
        }
        // Protect small components and very thin sheets/rods in their entirety. The
        // simplifier may otherwise remove a visually important isolated silhouette.
        if (component.size() >= 192 && longest > 0 && shortest >= longest * 0.01f && !thin_component(local_vertices)) {
            std::vector<unsigned int> simplified(component.size());
            const size_t target = std::max<size_t>(36, (component.size() / 6) * 3); // 50% triangles
            float error = 0;
            const size_t out_count = meshopt_simplify(simplified.data(), local_indices.data(), local_indices.size(),
                &local_vertices[0].x, local_vertices.size(), sizeof(Vertex), target, 0.002f, 0, &error);
            // Keep a component whole if simplification cannot provide a valid result.
            if (out_count >= 12 && out_count <= component.size() && out_count % 3 == 0 && std::isfinite(error) && error <= 0.002f) {
                simplified.resize(out_count);
                for (auto local : simplified) result.push_back(local_to_global[local]);
                if (out_count < component.size()) ++reduced_components;
            } else {
                result.insert(result.end(), component.begin(), component.end());
            }
        } else {
            result.insert(result.end(), component.begin(), component.end());
        }
        for (auto global : local_to_global) local_index[global] = std::numeric_limits<unsigned int>::max();
    }
    // Reorder and compact to the actually referenced vertices.
    meshopt_optimizeVertexCache(result.data(), result.data(), result.size(), vertices.size());
    std::vector<Vertex> compact(vertices.size());
    size_t compact_count = meshopt_optimizeVertexFetch(compact.data(), result.data(), result.size(), vertices.data(), vertices.size(), sizeof(Vertex));
    compact.resize(compact_count);
    if (compact.empty() || result.empty() || compact.size() > count || result.size() > count || result.size() % 3 != 0) {
        std::cerr << "invalid output count\n";
        return 1;
    }
    for (auto index : result) {
        if (index >= compact.size()) { std::cerr << "invalid output index\n"; return 1; }
    }
    uint32_t output_vertices = static_cast<uint32_t>(compact.size());
    uint32_t output_indices = static_cast<uint32_t>(result.size());
    std::ofstream out(argv[2], std::ios::binary | std::ios::trunc);
    out.write(reinterpret_cast<const char*>(&output_vertices), sizeof(output_vertices));
    out.write(reinterpret_cast<const char*>(&output_indices), sizeof(output_indices));
    out.write(reinterpret_cast<const char*>(compact.data()), compact.size() * sizeof(Vertex));
    out.write(reinterpret_cast<const char*>(result.data()), result.size() * sizeof(unsigned int));
    if (!out) { std::cerr << "output write failed\n"; return 1; }
    std::cout << count / 3 << " -> " << result.size() / 3 << " triangles, " << vertex_count << " -> " << compact_count
              << " vertices, " << reduced_components << " reduced components\n";
}
