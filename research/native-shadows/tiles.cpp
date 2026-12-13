// Q39. An exact early out for fixed point-comparison kernels on synthetic D16.
// Deliberately counts logical reads. No graphics API, hardware PCF or timings.
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdlib>
#include <iostream>

namespace {
void require(bool ok, const char* message) {
    if (!ok) {
        std::cerr << "FAIL " << message << '\n';
        std::exit(1);
    }
}

constexpr int size = 127, width = 8, blocks = (size+width-1)/width;
constexpr int clear = 65535;
struct Range {
    int low=clear, high=0;
    void add(int d) {
        low=std::min(low,d);
        high=std::max(high,d);
    }
};
struct Counts { int reads=0, solved=0, raw=0; };
struct Map {
    std::array<std::uint16_t,size*size> depth{};
    std::array<Range,blocks*blocks> table{};
    int revision = 0, built = -1;
    void reduce() {
        table.fill(Range{});
        for (int y=0; y<size; ++y)
            for (int x=0; x<size; ++x)
                table[y/width*blocks+x/width].add(depth[y*size+x]);
        built = revision;
    }
};
// Integer code units and signed slopes per texel. In this fixture radius
// is at most 2 and references stay within signed int, even beyond clear.
struct Query {
    int x,y,z,dx,dy,r;
    bool four=false;
    int phaseX=0, phaseY=0; // selected center minus receiver in quarter texels
};
enum Result { mixed=-1, blocked=0, lit=1 };
Result classify(const Map& m, Query q, Counts& c) {
    const int left=q.four ? 0 : q.r;
    if (m.built != m.revision || q.x-left<0 || q.y-left<0 ||
        q.x+q.r>=size || q.y+q.r>=size) return mixed;
    Range all;
    for (int j=(q.y-left)/width; j<=(q.y+q.r)/width; ++j)
        for (int i=(q.x-left)/width; i<=(q.x+q.r)/width; ++i) {
            const Range b=m.table[j*blocks+i];
            all.add(b.low);
            all.add(b.high);
            ++c.reads;
        }
    // Round outward in code units. For four taps keep the conservative
    // symmetric envelope even though the actual taps start at offset 0.
    const int phase=(std::abs(q.dx*q.phaseX + q.dy*q.phaseY)+3)/4;
    const int span=q.r*(std::abs(q.dx)+std::abs(q.dy))+phase;
    if (all.low==clear || q.z+span<=all.low) return lit;
    if (all.high<clear && q.z-span>all.high) return blocked;
    return mixed;
}

void controls() {
    Counts c;
    Map m;
    Query q{7,7,400,0,0,2};
    m.depth.fill(400);
    m.reduce();
    require(classify(m,q,c)==lit,"equality is lit");
    q.z=401;
    require(classify(m,q,c)==blocked,"one code behind");
    q.dx=-1;
    require(classify(m,q,c)==mixed,"signed slope");
    require(classify(m,{7,7,400,0,-1,2},c)==mixed,"upper y slope");
    require(classify(m,{7,7,402,0,-1,2},c)==mixed,"lower y equality");
    require(classify(m,{7,7,398,0,-1,2},c)==lit,"upper equality");
    require(classify(m,{7,7,397,-1,1,2},c)==mixed,"diagonal span");
    require(classify(m,{7,7,392,4,0,2,false,1,0},c)==mixed,"quarter texel");
    require(classify(m,{7,7,398,0,1,2,false,0,1},c)==mixed,"round phase outward");
    q.dx=0;
    m.depth[8*size+8]=clear;
    ++m.revision;
    require(classify(m,q,c)==mixed,"stale summary");
    m.reduce();
    q.z=70000;
    require(classify(m,q,c)==mixed,"empty beyond far");
    m.depth.fill(clear);
    m.reduce();
    require(classify(m,q,c)==lit,"empty tile");
    q.x=0;
    require(classify(m,q,c)==mixed,"uncertified border");
    m.depth[125*size+125]=1;
    m.reduce();
    require(classify(m,{124,124,400,0,0,2},c)==mixed,"partial last tile");
    m.depth.fill(clear);
    m.depth[3*size+3]=200;
    m.reduce();
    require(classify(m,{4,4,400,0,0,2},c)==mixed,"interior wire");
}

void compare(bool noisy, bool four) {
    std::array<Map,3> maps;
    for (int i=0; i<3; ++i) {
        auto& m=maps[i];
        for (int y=0; y<size; ++y) {
            for (int x=0; x<size; ++x) {
                const bool dark=noisy ? ((x+y+i)%2==0) :
                    (i==0 ? ((x>=52 && x<=66 && y>=22 && y<104) || (y==64 && x>48 && x<83)) :
                     i==1 ? (x+y<98) : (x>70 && y<85));
                m.depth[y*size+x]=dark ? 12000 : clear;
            }
        }
        m.reduce();
    }
    Counts c;
    int queries=0;
    // Matched grids for this control. The classifier itself sees one owner.
    for (int y=2; y<size-2; ++y) {
        for (int x=2; x<size-2; ++x) {
            const Query q{x,y,20000,(x%19)-9,(y%31)-15,four ? 1 : 2,four};
            const int fade=x%5, blend=y%5; // quarters, integer arithmetic
            const std::array<bool,3> use{true,fade<4 && blend<4,fade<4 && blend>0};
            std::array<Result,3> prediction{};
            for (int i=0; i<3; ++i) {
                if (!use[i]) continue;
                prediction[i]=classify(maps[i],q,c);
                c.solved += prediction[i]!=mixed;
                ++queries;
            }
            int truth=0, trial=0;
            for (int v=four ? 0 : -2; v<=q.r; ++v)
                for (int u=four ? 0 : -2; u<=q.r; ++u) {
                    const int z=q.z+u*q.dx+v*q.dy;
                    std::array<int,3> full{}, fast{};
                    for (int i=0; i<3; ++i) {
                        const int d=maps[i].depth[(y+v)*size+x+u];
                        full[i]=(d==clear || z<=d);
                        if (!use[i]) continue;
                        if (prediction[i]==mixed) {
                            ++c.raw;
                            fast[i]=full[i];
                        } else fast[i]=prediction[i];
                        require(fast[i]==full[i],"incorrect comparison");
                    }
                    // Oracle always evaluates both worlds. Trial charges
                    // only nonzero coefficients. 16 units per tap.
                    truth += full[0]*((4-fade)*((4-blend)*full[1]+blend*full[2])+4*fade);
                    const int w0=(4-fade)*(4-blend), w1=(4-fade)*blend;
                    trial += fast[0]*(16-w0*(1-fast[1])-w1*(1-fast[2]));
                }
            require(truth==trial,"incorrect overlap or fade");
        }
    }
    const int taps=four ? 4 : 25;
    require(queries==34435 && c.raw==(queries-c.solved)*taps,"logical accounting");
    require(noisy ? c.solved==0 : c.solved>0 && c.solved<queries,"control selectivity");
    std::cout << (noisy ? "checker" : "shapes") << " taps " << taps << " owner queries " << queries
              << " solved " << c.solved << " full " << queries*taps << " raw " << c.raw
              << " summaries " << c.reads << " reduction " << 3*size*size << '\n';
}
} // namespace

int main() {
    controls();
    for (bool four : {true,false}) {
        compare(false,four);
        compare(true,four);
    }
    std::cout << "PASS fixed PCF owner comparisons\n";
}
