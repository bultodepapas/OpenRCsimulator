#pragma once

#include "tape_io.hpp"
#include <array>
#include <map>

namespace shadows::cook {
using Word = std::uint32_t;
using Size = std::uint64_t;
enum class Draw : Word { plain = 1, indexed, excluded_lines };
enum class Component { none, xyz_f32, xyz_f64, u16, u32, i32 };
struct Stream {
    View data{};
    Size offset{}, stride{}, count{};
    Component type{};
};
struct Primitive {
    Draw draw;
    Word surface, material;
    Stream positions, indices{};
};
using Affine = std::array<double, 12>;
inline constexpr Affine identity{1,0,0,0, 0,1,0,0, 0,0,1,0};
enum class Edit : Word { replace = 1, remove };
struct Source {
    Size generation;
    Word id, parent;
    Size revision;
    Edit edit;
    std::span<const Primitive> primitives;
    Affine transform = identity;
};

// Only constant, opaque, two-sided materials are supported by this profile.
enum class Material { unsupported, opaque_two_sided };
struct Range {
    Word surface, material, first, count, base, vertices;
    Draw draw;
};
struct Mesh {
    Word parent{};
    Size revision{};
    std::vector<Point> positions;
    std::vector<Word> indices;
    std::vector<Range> ranges;
    Point low{}, high{};
};
struct Limits {
    Size objects = 4096, surfaces = 65536, vertices = 8000000, triangles = 4000000;
    Size decoded = 256ULL << 20, upload = 160ULL << 20;
    Size identities = 8192, peak_decoded = 384ULL << 20;
};

// A record replaces one complete object. A removal retains its revision.
Bytes encode(const Source& source);
class Installation {
public:
    Installation(Size generation, std::span<const Material> materials, Limits limits = {});
    void apply(View record);
    // Borrow on the owner thread until the next successful edit of this ID.
    const Mesh* find(Word id) const;
private:
    std::map<Word, Mesh> meshes_;
    std::vector<Material> materials_;
    Size generation_;
    Limits limits_;
};
} // namespace shadows::cook
