#include "mesh.hpp"
#include <algorithm>
#include <bit>
#include <cmath>
#include <limits>
#include <set>
#include <stdexcept>

namespace shadows::cook {
namespace {
static_assert(sizeof(double) == 8 && std::numeric_limits<double>::is_iec559);
static_assert(sizeof(float) == 4 && std::numeric_limits<float>::is_iec559);
constexpr Size max_vertices = 4000000, max_triangles = 2000000, max_surfaces = 65536;
constexpr Size prefix = 64, header = 40, descriptor = 20;
constexpr Size max_record = prefix + header + descriptor*max_surfaces +
                            24*max_vertices + 12*max_triangles;
void check(bool ok, const char* why) {
    if (!ok) throw std::runtime_error(why);
}
void spend(Size& remaining, Size count, Size width, const char* why) {
    check(count <= remaining/width, why);
    remaining -= count*width;
}
void charge(Limits& budget, Size surfaces, Size vertices, Size triangles) {
    spend(budget.identities,1,1,"identity cap");
    if (vertices) spend(budget.objects,1,1,"object cap");
    spend(budget.surfaces,surfaces,1,"surface cap");
    spend(budget.vertices,vertices,1,"installation vertices");
    spend(budget.triangles,triangles,1,"installation triangles");
    spend(budget.decoded,1,sizeof(Mesh),"mesh bytes");
    spend(budget.decoded,surfaces,sizeof(Range),"range bytes");
    spend(budget.decoded,vertices,sizeof(Point),"position bytes");
    spend(budget.decoded,triangles,12,"index bytes");
    spend(budget.upload,vertices,12,"upload vertices");
    spend(budget.upload,triangles,12,"upload indices");
}

template<class T> T read(View bytes, Size at) {
    T x{};
    for (unsigned i=0; i<sizeof(T); ++i) x |= T(bytes[at+i]) << (8*i);
    return x;
}
void write(Bytes& out, Size x, unsigned width = 4) {
    for (unsigned i=0; i<width; ++i) out.push_back(static_cast<std::uint8_t>(x >> (8*i)));
}
void validate_stream(const Stream& s, Size width, Size alignment) {
    check(s.count && s.offset <= s.data.size() && width <= s.data.size()-s.offset &&
          s.stride >= width && !(s.offset%alignment) && !(s.stride%alignment) &&
          s.count-1 <= (s.data.size()-s.offset-width)/s.stride,"invalid stream span");
}
bool empty(const Stream& s) {
    return s.type == Component::none && s.data.empty() && !s.offset && !s.stride && !s.count;
}
Point position(const Stream& s, Size i, const Affine& t) {
    const Size at = s.offset + s.stride*i;
    auto scalar = [&](Size axis) -> double {
        if (s.type == Component::xyz_f32)
            return std::bit_cast<float>(read<Word>(s.data,at+4*axis));
        return std::bit_cast<double>(read<Size>(s.data,at+8*axis));
    };
    const double x=scalar(0), y=scalar(1), z=scalar(2);
    auto row = [&](Size j) {
        const double v = t[j]*x+t[j+1]*y+t[j+2]*z+t[j+3];
        check(std::isfinite(v) && std::abs(v) <= 1e6,"invalid transformed position");
        return v;
    };
    return {row(0),row(4),row(8)};
}
Word index(const Primitive& p, Size i) {
    if (p.draw == Draw::plain) return static_cast<Word>(i);
    const auto& s = p.indices;
    const Size at = s.offset + s.stride*i;
    const Word value = s.type == Component::u16 ? read<std::uint16_t>(s.data,at) : read<Word>(s.data,at);
    if (s.type == Component::i32) check(std::bit_cast<std::int32_t>(value)>=0,"negative index");
    check(value < p.positions.count,"nonlocal index");
    return value;
}
struct Counts {
    Size vertices{}, triangles{};
    std::set<Word> surfaces;
};
void validate_primitive(const Primitive& p, Counts& counts) {
    check(p.surface && counts.surfaces.insert(p.surface).second,"invalid or duplicate surface");
    if (p.draw == Draw::excluded_lines) {
        check(!p.material && empty(p.positions) && empty(p.indices),"excluded line payload");
        return;
    }
    check(p.material && (p.draw == Draw::plain || p.draw == Draw::indexed),"invalid draw");
    const auto& v = p.positions;
    const auto& i = p.indices;
    const Size elements = p.draw == Draw::indexed ? i.count : v.count;
    check(v.count && v.count <= max_vertices-counts.vertices,"caster vertex cap");
    check(elements && !(elements%3) && elements/3 <= max_triangles-counts.triangles,
          "invalid triangle count");
    check(v.type == Component::xyz_f32 || v.type == Component::xyz_f64,"position type");
    const Size scalar = v.type == Component::xyz_f32 ? 4 : 8;
    validate_stream(v,3*scalar,scalar);
    if (p.draw == Draw::indexed) {
        check(i.type == Component::u16 || i.type == Component::u32 || i.type == Component::i32,
              "index type");
        const Size width = i.type == Component::u16 ? 2 : 4;
        validate_stream(i,width,width);
    } else check(empty(i),"indices on plain surface");
    counts.vertices += v.count;
    counts.triangles += elements/3;
}
void validate_edit(Word id, Word parent, Size revision, Edit edit, Size surfaces) {
    check(revision < std::numeric_limits<Size>::max(),"revision exhausted");
    check(id && id != parent && revision && surfaces <= max_surfaces,"invalid object");
    check((edit == Edit::replace && surfaces) || (edit == Edit::remove && !surfaces && !parent),
          "invalid edit payload");
}

struct Reader {
    View data;
    View take(Size n) {
        check(n <= data.size(),"truncated mesh");
        auto result = data.first(n);
        data = data.subspan(n);
        return result;
    }
    Word word() { return read<Word>(take(4),0); }
    Primitive primitive() {
        const auto kind = Draw(word());
        const Word surface=word(), material=word();
        const Size vertices=word(), indices=word();
        Primitive p{kind,surface,material,{}};
        if (vertices) p.positions = {take(vertices*24),0,24,vertices,Component::xyz_f64};
        if (indices) p.indices = {take(indices*4),0,4,indices,Component::u32};
        return p;
    }
};
void append_checked(Mesh& mesh, const Primitive& p) {
    const Word base = static_cast<Word>(mesh.positions.size());
    const Word first = static_cast<Word>(mesh.indices.size());
    for (Size i=0; i<p.positions.count; ++i) {
        Point v = position(p.positions,i,identity);
        if (mesh.positions.empty()) mesh.low = mesh.high = v;
        auto& a = mesh.low;
        auto& b = mesh.high;
        a = {std::min(a.x,v.x),std::min(a.y,v.y),std::min(a.z,v.z)};
        b = {std::max(b.x,v.x),std::max(b.y,v.y),std::max(b.z,v.z)};
        mesh.positions.push_back(v);
    }
    const Size elements = p.draw == Draw::plain ? p.positions.count : p.indices.count;
    for (Size i=0; i<elements; ++i) mesh.indices.push_back(base+index(p,i));
    mesh.ranges.push_back({p.surface,p.material,first,static_cast<Word>(elements),base,
                           static_cast<Word>(p.positions.count),p.draw});
}
// The upload profile uses f32 positions. Narrow before checking the triangle
// so a real area in the source cannot hide a collapsed uploaded surface.
bool has_area(Point a, Point b, Point c) {
    auto edge = [](Point x, Point y) {
        auto difference = [](double end, double start) {
            return double(float(end))-double(float(start));
        };
        return Point{difference(x.x,y.x),difference(x.y,y.y),difference(x.z,y.z)};
    };
    const auto u=edge(b,a), v=edge(c,a);
    return u.y*v.z!=u.z*v.y || u.z*v.x!=u.x*v.z || u.x*v.y!=u.y*v.x;
}
void finalize_installation(const Mesh& mesh, const Counts& counts) {
    check(mesh.positions.size()==counts.vertices && mesh.indices.size()==3*counts.triangles &&
          mesh.ranges.size()==counts.surfaces.size(),"mesh count mismatch");
    for (const auto& r : mesh.ranges) {
        check(r.first <= mesh.indices.size() && r.count <= mesh.indices.size()-r.first &&
              r.base <= mesh.positions.size() && r.vertices <= mesh.positions.size()-r.base,
              "invalid final range");
        for (Word i=0; i<r.count; ++i) {
            const Word j=mesh.indices[r.first+i];
            check(j >= r.base && j-r.base < r.vertices,"invalid remap");
            if (i%3 == 2) {
                check(has_area(mesh.positions[mesh.indices[r.first+i-2]],
                               mesh.positions[mesh.indices[r.first+i-1]],mesh.positions[j]),
                      "collapsed triangle");
            }
        }
    }
}
} // namespace

Bytes encode(const Source& source) {
    check(source.generation,"missing generation");
    validate_edit(source.id,source.parent,source.revision,source.edit,source.primitives.size());
    Counts counts;
    Size size = prefix+header+source.primitives.size()*descriptor;
    for (const auto& p : source.primitives) {
        validate_primitive(p,counts);
        size += p.positions.count*24+p.indices.count*4;
    }
    check(source.edit == Edit::remove || counts.triangles,"missing required geometry");
    Bytes out(prefix);
    out.reserve(size);
    write(out,0x4853454d); // MESH
    write(out,1);
    write(out,source.id);
    write(out,source.parent);
    write(out,source.revision,8);
    write(out,Word(source.edit));
    write(out,source.primitives.size());
    write(out,source.generation,8);
    for (const auto& p : source.primitives) {
        for (Size n : std::array<Size,5>{Word(p.draw),p.surface,p.material,p.positions.count,p.indices.count})
            write(out,n);
        for (Size i=0; i<p.positions.count; ++i) {
            auto v = position(p.positions,i,source.transform);
            for (double x : {v.x,v.y,v.z}) write(out,std::bit_cast<Size>(x),8);
        }
        for (Size i=0; i<p.indices.count; ++i) write(out,index(p,i));
    }
    const auto hash = sha256(View(out).subspan(prefix));
    std::copy(hash.begin(),hash.end(),out.begin());
    return out;
}

Installation::Installation(Size generation, std::span<const Material> materials, Limits limits)
    : generation_(generation), limits_(limits) {
    check(generation,"missing generation");
    check(materials.size() <= max_surfaces,"material cap");
    materials_.assign(materials.begin(),materials.end());
}
const Mesh* Installation::find(Word id) const {
    const auto it = meshes_.find(id);
    return it == meshes_.end() || it->second.positions.empty() ? nullptr : &it->second;
}
void Installation::apply(View record) {
    check(record.size() >= prefix+header && record.size() <= max_record,"mesh length");
    const auto hash = sha256(record.subspan(prefix));
    check(std::equal(hash.begin(),hash.end(),record.begin()),"mesh digest");
    Reader r{record.subspan(prefix)};
    check(r.word()==0x4853454d && r.word()==1,"mesh format");
    const Word id=r.word(), parent=r.word();
    const Size revision=read<Size>(r.take(8),0);
    const Edit edit=Edit(r.word());
    const Word surfaces=r.word();
    check(read<Size>(r.take(8),0)==generation_,"installation generation");
    validate_edit(id,parent,revision,edit,surfaces);
    auto old = meshes_.find(id);
    check(old == meshes_.end() || revision > old->second.revision,"stale revision");
    check(edit != Edit::remove || find(id),"missing removal target");
    for (Word ancestor=parent; ancestor;) {
        const auto* node = find(ancestor);
        check(ancestor!=id && node,"cyclic or missing parent");
        ancestor=node->parent;
    }
    Limits remaining = limits_;
    for (const auto& [key,mesh] : meshes_) {
        if (key == id) continue;
        check(edit != Edit::remove || mesh.parent != id,"orphaned child");
        charge(remaining,mesh.ranges.size(),mesh.positions.size(),mesh.indices.size()/3);
    }
    Reader payload = r;
    Counts counts;
    for (Word i=0; i<surfaces; ++i) {
        const auto p = r.primitive();
        validate_primitive(p,counts);
        if (p.draw != Draw::excluded_lines)
            check(p.material <= materials_.size() &&
                  materials_[p.material-1] == Material::opaque_two_sided,"unsupported material");
    }
    check(r.data.empty() && (edit == Edit::remove || counts.triangles),"invalid mesh payload");
    charge(remaining,surfaces,counts.vertices,counts.triangles);
    // Bound the transient decoded payload while the previous revision is
    // retained for rollback. The input file and bounded ID tables are separate.
    Size peak = limits_.peak_decoded;
    spend(peak,limits_.decoded-remaining.decoded,1,"peak decoded bytes");
    if (old != meshes_.end()) {
        const auto& previous = old->second;
        spend(peak,1,sizeof(Mesh),"peak decoded bytes");
        spend(peak,previous.positions.size(),sizeof(Point),"peak decoded bytes");
        spend(peak,previous.indices.size(),sizeof(Word),"peak decoded bytes");
        spend(peak,previous.ranges.size(),sizeof(Range),"peak decoded bytes");
    }
    Mesh candidate;
    candidate.parent = parent;
    candidate.revision = revision;
    candidate.positions.reserve(counts.vertices);
    candidate.indices.reserve(3*counts.triangles);
    candidate.ranges.reserve(surfaces);
    for (Word i=0; i<surfaces; ++i) append_checked(candidate,payload.primitive());
    finalize_installation(candidate,counts);
    meshes_.insert_or_assign(id,std::move(candidate));
}
} // namespace shadows::cook
