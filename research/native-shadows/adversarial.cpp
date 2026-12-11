// VQ-04b-S01/S03/S11. Standalone counterexamples to the first proposal.
// Demonstrates CPU contracts. No GPU, host session or production renderer.
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <numbers>
#include <optional>
#include <stdexcept>

namespace {
void require(bool ok, const char* explanation) {
    if (!ok) throw std::runtime_error(explanation);
}
constexpr double pi=std::numbers::pi_v<double>;
struct Vec {
    double x,y,z;
    Vec operator+(Vec b) const {return {x+b.x,y+b.y,z+b.z};}
    Vec operator*(double k) const {return {k*x,k*y,k*z};}
};
double dot(Vec a, Vec b) {return a.x*b.x+a.y*b.y+a.z*b.z;}
Vec cross(Vec a, Vec b) {
    return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};
}
Vec unit(Vec a) {return a*(1./std::sqrt(dot(a,a)));}

// W points away from the source. Rotate -Y to W by the shortest rotation.
// Includes a partly visible disc just below the horizon. No pole switch at zenith.
Vec canonical(Vec w) {
    if (!(1.-w.y>=.5 && std::abs(dot(w,w)-1.)<=1e-12))
        throw std::invalid_argument("invalid celestial direction");
    const double k=w.x/(1.-w.y);
    return {1.-w.x*k,w.x,-w.z*k};
}
Vec sample_center(Vec p, Vec u, Vec w) {
    // Unit pitch, even resolution, map centered at the origin.
    const Vec v=cross(w,u);
    return u*(std::floor(dot(p,u))+.5)+v*(std::floor(dot(p,v))+.5);
}
void check_light_frame() {
    for (int i=0;i<=91;++i) for (int j=0;j<360;j+=5) {
        const double a=i*pi/180., h=j*pi/180.;
        const Vec w{std::sin(a)*std::cos(h),-std::cos(a),std::sin(a)*std::sin(h)};
        const Vec u=canonical(w),v=cross(w,u);
        require(std::abs(dot(u,w))<1e-12 && std::abs(dot(u,u)-1.)<1e-12
                && std::abs(dot(cross(u,v),w)-1.)<1e-12,"invalid light frame");
    }
    Vec previous{1,0,0};
    for (int i=900;i>=0;--i) {
        const double a=i*pi/2700.;
        const Vec w{.4*std::sin(a),-std::cos(a),std::sqrt(.84)*std::sin(a)};
        previous=unit(previous+w*(-dot(w,previous))); // original recommendation
    }
    const Vec point{.05,0,.7}, overhead{0,-1,0};
    const double a=sample_center(point,canonical(overhead),overhead).x;
    const double b=sample_center(point,previous,overhead).x;
    require(a>.40 && b<.40 && point.x<.40,"history-dependent edge did not flip");
    std::cout<<"overhead edge, fixed and transported x/pitch "<<a<<" "<<b<<"\n";
}

void check_footprint() {
    const double s=std::sin(5*pi/180.), pitch=3./512.;
    const double oneD=.5*pitch/s;
    for (int roll : {0,15,30,45,60,75,90}) {
        const double r=roll*pi/180.;
        const double du=std::cos(r)*pitch/s,dv=std::sin(r)*pitch/s;
        const double bound=.5*(std::abs(du)+std::abs(dv));
        for (int i=0;i<100;++i) for (int j=0;j<100;++j) {
            const double hit=du*(i/100.)+dv*(j/100.);
            const double pixel=.5*(du+dv);
            require(std::abs(pixel-hit)<=bound+1e-14,"rolled support bound");
            if (roll==45 && i==1 && j==1) {
                require(.04-hit>oneD && pixel>.04,"failed to expose 1-D band");
                std::cout<<"5 deg, nominal and rotated half-width (mm) "
                         <<1000*oneD<<" "<<1000*bound<<"\n";
            }
        }
    }
}

// Logical keys for a single ordered graphics queue. Completion and display
// receipts are deliberately not the authority for the next write.
struct Key {
    int epoch,pose,coverage;
    bool operator==(const Key&) const = default;
};
struct Layer {
    int device=1, serial=0;
    std::optional<Key> queued;
    void enqueue(int generation,int sequence,Key content) {
        require(device==generation && sequence>serial,"submission order");
        queued=content;
        serial=sequence;
    }
    void uncertain(int generation) {
        if (generation==device) queued.reset();
    }
    bool hit(Key wanted) const {return queued && *queued==wanted;}
};
void check_lifetime() {
    const Key a{1,11,2}, b{1,12,2}, restored{2,11,2};
    Layer first,second;
    first.enqueue(1,1,a);
    const Key lastDisplayed=a;
    second.enqueue(1,2,a);
    first.enqueue(1,3,b); // submitted, never displayed
    require(lastDisplayed==a && !first.hit(a) && second.hit(a),"present-drop alias");
    require(!first.hit({1,12,3}),"stale coverage");
    first.enqueue(1,4,a);
    require(!first.hit(restored),"same-tick restore");
    first.uncertain(1);
    require(!first.hit(a),"uncertain write reused");
    first=Layer{2,0,std::nullopt};
    first.enqueue(2,1,restored);
    first.uncertain(1); // callback from the previous device
    require(first.hit(restored),"old callback invalidated new device");
    std::cout<<"independent layer, lost present, restore and device epochs OK\n";
}

enum class Technique { automatic, native, projected, off };
enum class Cue { automatic, sun, vertical, off };
struct Routes {
    bool geometric, field, assistedSun, vertical;
    bool operator==(const Routes&) const = default;
};
// Fixed wing, capable device, otherwise eligible and in range. 'geometric'
// refers to controlled-aircraft casting. No radiance or local grant implied.
Routes resolve(Technique t,Cue c,bool beam) {
    const bool projected=t==Technique::projected;
    const bool allowsAid=t==Technique::automatic || projected;
    return {beam && (t==Technique::automatic || t==Technique::native),
            beam && t!=Technique::off,
            beam && projected && (c==Cue::automatic || c==Cue::sun),
            allowsAid && c==Cue::vertical};
}
void check_controls() {
    constexpr Routes full{true,true,false,false}, both{true,true,false,true},
        field{false,true,false,false}, projected{false,true,true,false},
        assisted{false,true,false,true}, disabled{}, aid{false,false,false,true};
    constexpr std::array<Routes,16> day{
        full,full,both,full, full,full,full,full,
        projected,projected,assisted,field, disabled,disabled,disabled,disabled};
    for (int i=0;i<16;++i) {
        const auto t=static_cast<Technique>(i/4);
        const auto c=static_cast<Cue>(i%4);
        require(resolve(t,c,true)==day[i],"day route");
        require(resolve(t,c,false)==((i==2 || i==10) ? aid : disabled),"zero-beam route");
    }
    std::cout<<"16 fixed-wing modes with and without a beam OK\n";
}

// Reproduce the old geometry-independent broadcast, not a renderer capture.
double cue_share(double depth) {
    const double t=std::clamp((depth-80.)/20.,0.,1.);
    return t*t*(3.-2.*t);
}
void check_wreck() {
    for (const bool reversed : {false,true}) {
        const std::array<double,2> depth=reversed ? std::array{101.,79.} : std::array{79.,101.};
        const double broadcast=cue_share(depth.front());
        require(broadcast!=cue_share(depth.back()),"broadcast must miss a fragment");
        for (int slot=0;slot<2;++slot) {
            const int id=reversed ? 1-slot : slot;
            require(cue_share(depth[slot])==double(id),"slot-dependent fragment weight");
        }
    }
    require(cue_share(79.)==0. && cue_share(79.+11.)==.5,
            "paused camera must update visibility");
    std::cout<<"wreck shares by object 0 1, legacy broadcast 0 0 or 1 1\n";
}

// A bit is one unoccluded direction on a co-registered solar sample set.
// Distinct owners do not imply independent (or nested) visibility.
void check_hybrid() {
    for (int n : {4,8,16}) {
        const unsigned full=(1u<<n)-1u;
        const unsigned half=(1u<<(n/2))-1u;
        require(std::popcount(half & (full^half))==0 && std::popcount(half & half)==n/2,
                "equal marginals lost overlap");
        if (n==16) continue; // exhaust only 4 and 8 rays
        unsigned failures=0;
        for (unsigned a=0;a<=full;++a) for (unsigned b=0;b<=full;++b) {
            const int va=std::popcount(a),vb=std::popcount(b),both=std::popcount(a&b);
            require(std::max(0,va+vb-n)<=both && both<=std::min(va,vb),"joint bounds");
            const bool nested=(a&b)==a || (a&b)==b;
            require((both==std::min(va,vb))==nested,"nested mask equality");
            failures+=static_cast<unsigned>(both!=std::min(va,vb));
        }
        // Each containment direction admits 3^n bit pairs. Equality counts twice.
        const unsigned comparable=2u*(n==4 ? 81u : 6561u)-(full+1u);
        require(failures==(full+1u)*(full+1u)-comparable,"hybrid mask census");
        std::cout<<n<<" rays, min differs on "<<failures<<" of "
                 <<(full+1u)*(full+1u)<<" ordered mask pairs\n";
    }
}
} // namespace

int main() {
    try {
        check_light_frame();
        check_footprint();
        check_lifetime();
        check_controls();
        check_wreck();
        check_hybrid();
        std::cout<<"PASS adversarial CPU contracts\n";
    } catch (const std::exception& e) {
        std::cerr<<"FAIL "<<e.what()<<'\n';
        return EXIT_FAILURE;
    }
}
