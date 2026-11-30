// Standalone CPU experiment for the bounded ORCPRB01 format written by export_probe.py.
// Compile against meshoptimizer v1.2; no Godot headers or runtime are needed.
#include "meshoptimizer.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <limits>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

#if MESHOPTIMIZER_VERSION != 1020
#error "This probe is pinned to meshoptimizer 1.2"
#endif

struct Vertex {
    float position[3], normal[3], uv0[2], tangent[4], uv1[2];
};
static_assert(sizeof(Vertex) == 56, "probe vertex layout must be 14 floats");
static_assert(offsetof(Vertex, uv0) == offsetof(Vertex, normal) + 3 * sizeof(float), "attribute layout");
static_assert(sizeof(unsigned int) == 4 && sizeof(float) == 4, "32-bit unsigned and float required");

using Indices = std::vector<unsigned int>;
using Triangles = std::vector<std::array<unsigned int, 3>>;

static void require(bool condition, const std::string& message) {
    if (!condition) throw std::runtime_error(message);
}

static void read_exact(std::istream& in, void* destination, size_t bytes) {
    in.read(static_cast<char*>(destination), static_cast<std::streamsize>(bytes));
    require(bool(in), "truncated probe input");
}

static uint32_t read_u32(std::istream& in) {
    unsigned char b[4];
    read_exact(in, b, sizeof(b));
    return uint32_t(b[0]) | (uint32_t(b[1]) << 8) | (uint32_t(b[2]) << 16) | (uint32_t(b[3]) << 24);
}

static void check_indices(const Indices& indices, size_t vertex_count) {
    require(indices.size() % 3 == 0, "index count is not a multiple of three");
    for (unsigned int index : indices) require(index < vertex_count, "index out of range");
}

static Triangles sorted_triangles(const Indices& indices) {
    Triangles result;
    result.reserve(indices.size() / 3);
    for (size_t i = 0; i < indices.size(); i += 3)
        result.push_back({indices[i], indices[i + 1], indices[i + 2]});
    std::sort(result.begin(), result.end());
    return result;
}

struct Compact {
    std::vector<Vertex> vertices;
    Indices indices;
};

// Reorder/fetch compaction is reversible for every referenced vertex. In
// addition to comparing oriented triangle identities, compare the complete
// 56-byte vertex records so a remap cannot silently alter a corner attribute.
static Compact compact_checked(const std::vector<Vertex>& vertices, const Indices& before,
                               const Indices& reordered) {
    check_indices(before, vertices.size());
    check_indices(reordered, vertices.size());
    require(before.size() == reordered.size(), "reordering changed index count");
    std::vector<unsigned int> remap(vertices.size());
    size_t count = meshopt_optimizeVertexFetchRemap(remap.data(), reordered.data(), reordered.size(), vertices.size());
    require(count <= vertices.size(), "invalid compact vertex count");
    Compact out{std::vector<Vertex>(vertices.size()), Indices(reordered.size())};
    meshopt_remapVertexBuffer(out.vertices.data(), vertices.data(), vertices.size(), sizeof(Vertex), remap.data());
    meshopt_remapIndexBuffer(out.indices.data(), reordered.data(), reordered.size(), remap.data());
    out.vertices.resize(count);
    check_indices(out.indices, count);
    std::vector<unsigned int> inverse(count, ~0u);
    for (size_t old = 0; old < remap.size(); ++old) {
        if (remap[old] == ~0u) continue;
        require(remap[old] < count && inverse[remap[old]] == ~0u, "invalid vertex remap");
        inverse[remap[old]] = static_cast<unsigned int>(old);
        require(std::memcmp(&vertices[old], &out.vertices[remap[old]], sizeof(Vertex)) == 0,
                "vertex attributes changed during remap");
    }
    Indices restored(out.indices.size());
    for (size_t i = 0; i < out.indices.size(); ++i) restored[i] = inverse[out.indices[i]];
    require(sorted_triangles(before) == sorted_triangles(restored), "triangle corner tuples changed");
    return out;
}

struct Metrics {
    meshopt_VertexCacheStatistics cache;
    meshopt_VertexFetchStatistics fetch;
};

static Metrics analyze(const Indices& indices, size_t vertex_count) {
    check_indices(indices, vertex_count);
    return {meshopt_analyzeVertexCache(indices.data(), indices.size(), vertex_count, 16, 0, 0),
            meshopt_analyzeVertexFetch(indices.data(), indices.size(), vertex_count, sizeof(Vertex))};
}

static void write_metrics(std::ostream& out, const Metrics& m) {
    out << "{\"acmr\":" << m.cache.acmr << ",\"atvr\":" << m.cache.atvr
        << ",\"overfetch\":" << m.fetch.overfetch << ",\"transformed\":" << m.cache.vertices_transformed
        << ",\"fetched_bytes\":" << m.fetch.bytes_fetched << '}';
}

static size_t codec_roundtrip(const Indices& indices, size_t vertex_count) {
    if (indices.empty()) return 0;
    std::vector<unsigned char> encoded(meshopt_encodeIndexSequenceBound(indices.size(), vertex_count));
    const size_t bytes = meshopt_encodeIndexSequence(encoded.data(), encoded.size(), indices.data(), indices.size());
    require(bytes > 0, "index sequence encoding failed");
    Indices decoded(indices.size());
    require(meshopt_decodeIndexSequence(decoded.data(), decoded.size(), sizeof(unsigned int), encoded.data(), bytes) == 0,
            "index sequence decoding failed");
    require(decoded == indices, "index sequence round trip changed indices");
    return bytes;
}

struct Lod {
    size_t target, actual, compact_vertices;
    float estimated_error;
};

static Lod simplify(const std::vector<Vertex>& vertices, const Indices& indices, int percent, bool with_attributes) {
    const size_t target = std::max<size_t>(1, (indices.size() / 3) * percent / 100) * 3;
    constexpr float error_limit = 0.01f; // Relative to the surface's extents; combined metric for attributes.
    const float weights[5] = {1.f, 1.f, 1.f, 10.f, 10.f}; // normal xyz and UV0 uv
    Indices reduced(indices.size());
    float result_error = 0.f;
    const unsigned int options = meshopt_SimplifyLockBorder; // Prune and permissive are deliberately OFF.
    size_t count = with_attributes
        ? meshopt_simplifyWithAttributes(reduced.data(), indices.data(), indices.size(), vertices[0].position,
              vertices.size(), sizeof(Vertex), vertices[0].normal, sizeof(Vertex), weights, 5, nullptr,
              target, error_limit, options, &result_error)
        : meshopt_simplify(reduced.data(), indices.data(), indices.size(), vertices[0].position,
              vertices.size(), sizeof(Vertex), target, error_limit, options, &result_error);
    require(count <= indices.size() && count % 3 == 0 && std::isfinite(result_error), "invalid simplifier output");
    reduced.resize(count);
    check_indices(reduced, vertices.size());
    Compact compact = compact_checked(vertices, reduced, reduced);
    return {target / 3, count / 3, compact.vertices.size(), result_error};
}

static void write_lod(std::ostream& out, const Lod& lod) {
    out << "{\"target_triangles\":" << lod.target << ",\"actual_triangles\":" << lod.actual
        << ",\"library_estimated_error\":" << lod.estimated_error
        << ",\"compact_vertices\":" << lod.compact_vertices
        << ",\"compact_probe_vertex_bytes\":" << lod.compact_vertices * sizeof(Vertex)
        << ",\"uint32_index_bytes\":" << lod.actual * 3 * sizeof(unsigned int) << '}';
}

int main(int argc, char** argv) {
    try {
        require(argc == 2, "usage: native_probe INPUT.orcprobe");
        uint32_t endian_test = 1;
        require(*reinterpret_cast<unsigned char*>(&endian_test) == 1 && std::numeric_limits<float>::is_iec559,
                "probe format requires little-endian IEEE-754 floats");
        std::ifstream in(argv[1], std::ios::binary);
        require(bool(in), "cannot open probe input");
        char magic[8]; unsigned char sha[32];
        read_exact(in, magic, sizeof(magic));
        require(std::memcmp(magic, "ORCPRB01", 8) == 0, "wrong probe input format");
        read_exact(in, sha, sizeof(sha));
        const uint32_t surface_count = read_u32(in);
        require(surface_count > 0 && surface_count <= 1024, "invalid surface count");

        std::ostringstream hash, json;
        for (unsigned char byte : sha) hash << std::hex << std::setw(2) << std::setfill('0') << unsigned(byte);
        json << std::setprecision(9)
             << "{\"format\":\"ORCPRB01\",\"declared_source_sha256\":\"" << hash.str()
             << "\",\"meshoptimizer_version\":\"1.2\",\"probe_vertex_stride_bytes\":" << sizeof(Vertex)
             << ",\"analysis_model\":{\"cache_size\":16,\"warp_size\":0,\"primitive_group_size\":0,"
                "\"meaning\":\"CPU models, not GPU measurements\"},"
                "\"simplification\":{\"target_error\":0.01,\"error_units\":\"relative to surface extents; "
                "attribute-aware error is combined, not Hausdorff\",\"normal_weights\":[1,1,1],"
                "\"uv0_weights\":[10,10],\"lock_border\":true,\"prune\":false,\"permissive\":false},"
                "\"codec\":\"meshopt index sequence; exact index round trip\",\"surfaces\":[";
        uint64_t total_vertices = 0, total_indices = 0, total_codec_bytes = 0;
        for (uint32_t s = 0; s < surface_count; ++s) {
            uint32_t mesh = read_u32(in), primitive = read_u32(in), material = read_u32(in);
            uint32_t vertex_count = read_u32(in), index_count = read_u32(in), flags = read_u32(in);
            require(vertex_count > 0 && index_count > 0 && index_count % 3 == 0 && flags <= 3,
                    "invalid surface header");
            total_vertices += vertex_count; total_indices += index_count;
            require(total_vertices <= 1000000 && total_indices <= 3000000, "aggregate geometry limit exceeded");
            std::vector<Vertex> vertices(vertex_count);
            Indices indices(index_count);
            read_exact(in, vertices.data(), vertices.size() * sizeof(Vertex));
            read_exact(in, indices.data(), indices.size() * sizeof(unsigned int));
            for (const Vertex& v : vertices) {
                const float* components[] = {v.position, v.normal, v.uv0, v.tangent, v.uv1};
                const size_t lengths[] = {3, 3, 2, 4, 2};
                for (size_t k = 0; k < 5; ++k)
                    for (size_t j = 0; j < lengths[k]; ++j) require(std::isfinite(components[k][j]), "non-finite attribute");
            }
            check_indices(indices, vertices.size());
            const Metrics before = analyze(indices, vertices.size());
            Indices ordered(indices.size());
            meshopt_optimizeVertexCache(ordered.data(), indices.data(), indices.size(), vertices.size());
            Compact compact = compact_checked(vertices, indices, ordered);
            const Metrics after = analyze(compact.indices, compact.vertices.size());
            const size_t codec_bytes = codec_roundtrip(compact.indices, compact.vertices.size());
            total_codec_bytes += codec_bytes;
            const Lod geo50 = simplify(vertices, indices, 50, false);
            const Lod geo10 = simplify(vertices, indices, 10, false);
            const Lod attr50 = simplify(vertices, indices, 50, true);
            const Lod attr10 = simplify(vertices, indices, 10, true);
            if (s) json << ',';
            json << "{\"mesh\":" << mesh << ",\"primitive\":" << primitive << ",\"material\":";
            if (material == ~0u) json << "null"; else json << material;
            json << ",\"source_vertices\":" << vertices.size() << ",\"source_triangles\":" << indices.size() / 3
                 << ",\"attribute_flags\":" << flags << ",\"baseline\":";
            write_metrics(json, before);
            json << ",\"ordered\":"; write_metrics(json, after);
            json << ",\"ordered_compact_vertices\":" << compact.vertices.size()
                 << ",\"ordered_compact_probe_vertex_bytes\":" << compact.vertices.size() * sizeof(Vertex)
                 << ",\"sequence_encoded_bytes\":" << codec_bytes << ",\"geometry_50\":";
            write_lod(json, geo50); json << ",\"geometry_10\":"; write_lod(json, geo10);
            json << ",\"normal_uv0_50\":"; write_lod(json, attr50);
            json << ",\"normal_uv0_10\":"; write_lod(json, attr10); json << '}';
        }
        require(in.peek() == std::char_traits<char>::eof(), "trailing probe input bytes");
        json << "],\"totals\":{\"surfaces\":" << surface_count << ",\"source_vertices\":" << total_vertices
             << ",\"source_triangles\":" << total_indices / 3 << ",\"sequence_encoded_bytes\":" << total_codec_bytes
             << "},\"checks\":{\"indices_in_range\":true,\"triangle_counts_valid\":true,"
                "\"ordered_and_compacted_triangle_tuples_and_vertex_bytes_preserved\":true,"
                "\"index_sequence_roundtrip_exact\":true}}\n";
        std::cout << json.str();
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "native probe failed: " << e.what() << '\n';
        return 1;
    }
}
