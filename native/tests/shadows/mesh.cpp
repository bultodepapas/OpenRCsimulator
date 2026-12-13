#include "mesh.hpp"
#include "fixture.hpp"
#include <algorithm>
#include <bit>
#include <iostream>
#include <limits>
#include <stdexcept>

namespace {
using namespace shadows;
using namespace shadows::cook;
void expect(bool ok, const char* reason) {
    if (!ok) throw std::logic_error(reason);
}
template<class F> void reject(F f, std::string_view expected = {}) {
    try { f(); }
    catch (const std::runtime_error& e) {
        if (expected.empty() || expected == e.what()) return;
        throw;
    }
    throw std::logic_error("bad mesh accepted");
}
template<class T> void put(Bytes& out, T value) {
    for (unsigned i=0; i<sizeof(T); ++i) out.push_back(static_cast<std::uint8_t>(value >> (8*i)));
}
void seal(Bytes& out) {
    auto hash = sha256(View(out).subspan(64));
    std::copy(hash.begin(),hash.end(),out.begin());
}
constexpr std::array materials{Material::opaque_two_sided,Material::opaque_two_sided,Material::unsupported};
struct Example {
    Bytes positions, indices;
    std::array<Primitive,3> parts{};
    Example() {
        // Strided inputs with a prefix and no trailing pad.
        for (auto p : {Point{0,0,0},Point{1,0,0},Point{0,1,0}}) {
            put(positions,0u);
            for (double x : {p.x,p.y,p.z}) put(positions,std::bit_cast<Word>(static_cast<float>(x)));
        }
        for (Word i : {2,1,0}) { put(indices,0u); put(indices,i); }
        Stream xyz{positions,4,16,3,Component::xyz_f32};
        parts = {Primitive{Draw::plain,7,1,xyz},Primitive{Draw::excluded_lines,8,0,{}},
                 Primitive{Draw::indexed,9,2,xyz,{indices,4,8,3,Component::i32}}};
    }
    Source source(Word id=1, Word parent=0, Size revision=1) const {
        Source src{42,id,parent,revision,Edit::replace,parts};
        src.transform[0] = -2;
        src.transform[3] = 3;
        return src;
    }
};
void admission() {
    Example e;
    const Bytes valid=encode(e.source());
    Installation scene(42,materials);
    for (Size n=0; n<valid.size(); ++n) {
        Bytes cut(valid.begin(),valid.begin()+n);
        if (n>=64) seal(cut);
        reject([&]{ scene.apply(cut); });
        expect(!scene.find(1),"partial installation");
    }
    scene.apply(valid);
    const Mesh* mesh=scene.find(1);
    expect(mesh && mesh->indices==std::vector<Word>{0,1,2,5,4,3} && mesh->positions.size()==6 &&
           mesh->low.x==1 && mesh->high.x==3 && mesh->high.y==1 &&
           mesh->ranges.size()==3 && mesh->ranges[0].material==1 &&
           mesh->ranges[1].draw==Draw::excluded_lines && !mesh->ranges[1].count &&
           mesh->ranges[2].first==3 && mesh->ranges[2].surface==9 && mesh->ranges[2].material==2,
           "lost range, position, winding or binding");
    reject([&]{ scene.apply(valid); },"stale revision");
    scene.apply(encode(e.source(2,1)));
    reject([&]{ scene.apply(encode(e.source(1,2,2))); },"cyclic or missing parent");
    reject([&]{ scene.apply(encode(e.source(3,4))); },"cyclic or missing parent");
    const auto removal=encode({42,1,0,2,Edit::remove,{}});
    reject([&]{ scene.apply(removal); },"orphaned child");
    reject([&]{ encode({42,1,0,2,Edit::remove,e.parts}); },"invalid edit payload");
    scene.apply(encode({42,2,0,2,Edit::remove,{}}));
    expect(!scene.find(2),"removal failed");

    // Rehash changes to reach runtime checks beyond the integrity gate.
    auto corrupt = [&](Size byte, std::uint8_t value, std::string_view why, bool rehash=true) {
        auto raw=encode(e.source(1,0,2));
        raw.at(byte)=value;
        if (rehash) seal(raw);
        reject([&]{ scene.apply(raw); },why);
        expect(scene.find(1)==mesh && mesh->revision==1 && mesh->indices[3]==5,"changed on refusal");
    };
    corrupt(64,0,"mesh digest",false);
    corrupt(68,2,"mesh format");
    corrupt(88,2,"invalid edit payload");
    corrupt(104,0,"invalid draw");
    corrupt(112,3,"unsupported material");
    corrupt(112,255,"unsupported material");
    corrupt(220,7,"invalid or duplicate surface");
    corrupt(131,127,"invalid transformed position");
    corrupt(valid.size()-4,1,"collapsed triangle");
    corrupt(valid.size()-4,3,"nonlocal index");
    corrupt(valid.size()-1,255,"nonlocal index");
    Bytes extra=removal;
    extra.push_back(0);
    seal(extra);
    reject([&]{ scene.apply(extra); },"invalid mesh payload");
    scene.apply(removal);
    expect(!scene.find(1),"stale object");
    reject([&]{ scene.apply(valid); },"stale revision");
    scene.apply(encode(e.source(1,0,3)));
    expect(scene.find(1)->revision==3,"cannot restore with newer revision");
}
void source_failures() {
    auto bad = [](auto mutate, std::string_view why) {
        Example e;
        auto src=e.source();
        mutate(e,src);
        reject([&]{ encode(src); },why);
    };
    bad([](auto& e,auto&){ e.parts[0].positions.offset=~Size{}; },"invalid stream span");
    bad([](auto& e,auto&){ e.parts[0].positions.stride=~Size{}-3; },"invalid stream span");
    bad([](auto& e,auto&){ e.parts[0].positions.offset=1; },"invalid stream span");
    bad([](auto& e,auto&){ e.parts[0].positions.stride=8; },"invalid stream span");
    bad([](auto& e,auto&){ e.parts[0].positions.count=2; },"invalid triangle count");
    bad([](auto& e,auto&){ e.parts[0].positions.type=Component::i32; },"position type");
    bad([](auto& e,auto&){ e.parts[0].indices=e.parts[2].indices; },"indices on plain surface");
    bad([](auto& e,auto&){ e.parts[2].indices={}; },"invalid triangle count");
    bad([](auto& e,auto&){ e.parts[2].indices.stride=9; },"invalid stream span");
    bad([](auto& e,auto&){ e.indices[7]=255; },"negative index");
    bad([](auto& e,auto&){ e.indices[4]=3; },"nonlocal index");
    bad([](auto& e,auto&){ e.parts[2].surface=7; },"invalid or duplicate surface");
    bad([](auto& e,auto&){ e.positions[6]=255; e.positions[7]=127; },"invalid transformed position");
    bad([](auto&,auto& s){ s.transform[3]=1000001; },"invalid transformed position");
    bad([](auto&,auto& s){ s.transform[3]=-1000001; },"invalid transformed position");
    bad([](auto&,auto& s){ s.transform[3]=std::numeric_limits<double>::infinity(); },
        "invalid transformed position");
}
void budgets() {
    Example e;
    const Bytes item=encode(e.source()), second=encode(e.source(2));
    const Size bytes=sizeof(Mesh)+3*sizeof(Range)+6*sizeof(Point)+24;
    const Limits exact{1,3,6,2,bytes,96};
    Limits peak=exact;
    peak.peak_decoded=2*bytes-1;
    Installation edit(42,materials,peak);
    edit.apply(item);
    reject([&]{ edit.apply(encode(e.source(1,0,2))); },"peak decoded bytes");
    expect(edit.find(1)->revision==1,"lost prior revision");
    Limits retained;
    retained.objects=1;
    retained.identities=2;
    Installation history(42,materials,retained);
    history.apply(item);
    history.apply(encode({42,1,0,2,Edit::remove,{}}));
    history.apply(second);
    history.apply(encode({42,2,0,2,Edit::remove,{}}));
    reject([&]{ history.apply(encode(e.source(3))); },"identity cap");
    reject([&]{ history.apply(item); },"stale revision");
    history.apply(encode(e.source(1,0,3)));
    reject([&]{ encode(e.source(1,0,~Size{})); },"revision exhausted");
    Installation fresh(43,materials,retained);
    reject([&]{ fresh.apply(item); },"installation generation");
    auto source=e.source();
    source.generation=43;
    fresh.apply(encode(source));
    reject([&]{ fresh.apply(encode({42,1,0,4,Edit::remove,{}})); },"installation generation");
    expect(fresh.find(1)->revision==1,"cross-generation edit");
    for (auto member : {&Limits::objects,&Limits::surfaces,&Limits::vertices,&Limits::triangles,
                        &Limits::decoded,&Limits::upload}) {
        Limits limits;
        limits.*member=exact.*member;
        Installation scene(42,materials,limits);
        scene.apply(item);
        scene.apply(encode(e.source(1,0,2)));
        reject([&]{ scene.apply(second); });
        expect(!scene.find(2) && scene.find(1)->revision==2,"over budget");
        --(limits.*member);
        Installation tight(42,materials,limits);
        reject([&]{ tight.apply(item); });
    }
}
void shelter_round_trip() {
    Tape tape=shelter();
    auto expected=encode_tape(tape);
    Installation scene(42,materials);
    for (auto& frame : tape.frames) {
        std::array<Bytes,4> vertices;
        std::vector<Primitive> parts;
        Bytes order;
        for (Word i : {0,1,2,0,2,3}) put(order,i);
        for (Size i=0; i<frame.triangles.size(); i+=2) {
            const auto& a=frame.triangles[i];
            const auto& b=frame.triangles[i+1];
            auto& v=vertices.at(i/2);
            auto add = [&](Point p) {
                for (double x : {p.x,p.y,p.z}) put(v,std::bit_cast<Size>(x));
            };
            add(a.a); add(a.b); add(a.c);
            const bool plain = a.id%2;
            if (plain) { add(b.a); add(b.b); }
            add(b.c);
            parts.push_back({plain ? Draw::plain : Draw::indexed,a.id,a.casts ? 2u : 1u,
                             {v,0,24,v.size()/24,Component::xyz_f64},
                             plain ? Stream{} : Stream{order,0,4,6,Component::u32}});
        }
        scene.apply(encode({42,1,0,frame.sequence,Edit::replace,parts}));
        frame.triangles.clear();
        const auto& mesh=*scene.find(1);
        auto at = [&](Word i) { return mesh.positions.at(mesh.indices.at(i)); };
        for (const auto& r : mesh.ranges) {
            for (Word j=r.first; j<r.first+r.count; j+=3)
                frame.triangles.push_back({r.surface,r.material==2,at(j),at(j+1),at(j+2)});
        }
    }
    expect(encode_tape(tape)==expected,"cooked shelter changed device input");
}
void limits() {
    Bytes v(4000000*12), i;
    i.reserve(6000000*2);
    for (Word n=0; n<6000000; ++n) put(i,std::uint16_t(n%3));
    v[6]=0x80; v[7]=0x3f; // +1 in y
    v[14]=0x80; v[15]=0x3f; // +1 in x
    Primitive p{Draw::indexed,1,1,{v,0,12,4000000,Component::xyz_f32},{i,0,2,6000000,Component::u16}};
    Source src{42,1,0,1,Edit::replace,{&p,1}};
    src.transform[3]=-1000000;
    src.transform[11]=1000000;
    Installation scene(42,materials);
    scene.apply(encode(src));
    const auto* mesh=scene.find(1);
    expect(mesh && mesh->low.x==-1000000 && mesh->high.z==1000000 &&
           mesh->positions.size()==4000000 && mesh->indices.size()==6000000,"reference limits");
    ++p.positions.count;
    reject([&]{ encode(src); },"caster vertex cap");
    --p.positions.count;
    ++p.indices.count;
    reject([&]{ encode(src); },"invalid triangle count");
    p.indices.count+=2;
    reject([&]{ encode(src); },"invalid triangle count");
}
} // namespace
int main(int argc, char**) {
    try {
        if (argc==2) limits();
        else { admission(); source_failures(); budgets(); shelter_round_trip(); }
        std::cout << "Mesh admission passed\n";
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}
