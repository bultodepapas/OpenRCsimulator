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
    // q=(1+a.b, a cross b), normalized, independently rotates X from the -Y frame.
    for (double z : {-1e-8,0.,1e-8}) {
        const Vec a{0,-1,0}, x{1,0,0}, b=unit({.6,-.8,z});
        const double w=1+dot(a,b);
        const Vec v=cross(a,b);
        const Vec rotated=x+(cross(v,x)*w+cross(v,cross(v,x)))*(2/(w*w+dot(v,v)));
        const Vec residual=canonical(b)+rotated*(-1);
        require(dot(residual,residual)<1e-24,"signed light frame");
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

// One writer. A bounded two-snapshot history with a separate accepted-event
// cursor. Reliable consumers must invalidate a gap even when state can recover.
struct Snapshot {
    int epoch, sequence, cursor, broken;
};
struct Event { int id=0, part=0; };
struct Publisher {
    Snapshot current{1,0,0,0};
    std::array<Snapshot,2> slots{};
    std::array<Event,2> journal{};
    bool fault=false, pending=false;
    std::array<bool,2> leased{};
    int checkpoint=0;
    bool apply(int epoch,int id,int part) {
        if(fault || epoch!=current.epoch) return false;
        if(id<=0) { fault=true; return false; }
        auto& event=journal[id%journal.size()];
        if(id<=current.cursor && event.id==id && event.part==part) return true;
        if(id!=current.cursor+1) { fault=true; return false; }
        event={id,part};
        current.broken|=part;
        current.cursor=id;
        return true;
    }
    bool publish() {
        if(fault) return false;
        if(leased[0] && leased[1]) { pending=true; return false; }
        ++current.sequence;
        if(leased[current.sequence%slots.size()]) slots[1-current.sequence%2]=current;
        else slots[current.sequence%slots.size()]=current;
        pending=false;
        return true;
    }
    bool release(unsigned slot, Snapshot token) {
        const auto& s=slots.at(slot);
        if(!leased.at(slot) || s.epoch!=token.epoch || s.sequence!=token.sequence) return false;
        leased[slot]=false;
        if(pending) publish();
        return true;
    }
    bool recover(Snapshot sealed) { // external trusted checkpoint, new epoch
        if(sealed.epoch<=current.epoch) return false;
        current=sealed;
        pending=true;
        for(unsigned i=0;i<slots.size();++i)
            if(!leased[i]) slots[i]={};
        journal={};
        checkpoint=sealed.cursor;
        fault=false;
        return true;
    }
    bool accepts(const Snapshot& s) const {
        return !fault && !pending && s.epoch==current.epoch && s.sequence==current.sequence &&
               s.cursor==current.cursor && s.broken==current.broken;
    }
    bool in_window(int epoch,int acknowledged) const {
        return !fault && epoch==current.epoch && acknowledged>=checkpoint &&
               acknowledged<=current.cursor && current.cursor-acknowledged<=2;
    }
    struct Batch { std::array<Event,2> events{}; int count=0; };
    std::optional<Batch> read(int epoch,int acknowledged) const {
        if(!in_window(epoch,acknowledged)) return std::nullopt;
        Batch result;
        for(int i=acknowledged+1;i<=current.cursor;++i) {
            const Event e=journal[i%journal.size()];
            if(e.id!=i || result.count==2) return std::nullopt;
            result.events[result.count++]=e;
        }
        return result;
    }
    bool can_replay(int epoch,int ack) const { return read(epoch,ack).has_value(); }
};
void check_overrun() {
    Publisher p;
    require(p.apply(1,1,1) && p.publish(),"first break");
    const auto old=p.current;
    require(p.apply(1,1,1) && p.current.cursor==1 && p.can_replay(1,0),"replay identical");
    for(int wrong : {1,3}) { // conflicting duplicate or gap
        auto bad=p;
        require(!bad.apply(1,wrong,4) && !bad.publish() && !bad.apply(1,2,2) &&
                !bad.accepts(old) && !bad.can_replay(1,0),"fault not latched");
        require(!bad.recover(old) && bad.recover({2,0,1,1}) && bad.apply(2,2,2) &&
                bad.publish() && !bad.can_replay(2,0),"checkpoint");
        require(bad.current.broken==3,"checkpoint lost damage");
    }
    require(p.apply(1,2,2) && p.publish(),"second break");
    require(p.in_window(1,0) && !p.can_replay(1,3),"boundary replay");
    // Third accepted event is an unrelated edit. Consumer has been suspended.
    require(p.apply(1,3,0) && p.publish(),"edit");
    const auto last=p.slots[1];
    require(last.broken==3 && last.cursor==3 && p.accepts(last),"snapshot lost damage");
    require(p.slots[0].sequence==2 && p.slots[0].broken==3,"snapshot ring");
    const auto tail=p.read(1,1);
    require(tail && tail->count==2 && tail->events[0].id==2 && tail->events[0].part==2 &&
            tail->events[1].id==3 && tail->events[1].part==0,"retained payloads");
    const auto empty=p.read(1,3);
    require(!p.in_window(1,0) && !p.read(1,0) && empty && empty->count==0,"overflow called reliable");
    auto lost=p;
    lost.journal[0]={};
    require(!lost.read(1,1),"gap disguised as replay");
    for (int i=0;i<64;++i) {
        require(p.publish() && p.current.broken==3 && p.current.cursor==3 &&
                p.slots[(i+4)%2].broken==3 && !p.accepts(last),"held ownership");
    }
    require(p.slots[1].sequence==67 && p.slots[0].sequence==66 && p.accepts(p.slots[1]),
            "stale held snapshot");
    auto stalled=p;
    stalled.leased={true,true};
    require(stalled.apply(1,4,4) && !stalled.publish() && stalled.apply(1,5,8) && !stalled.publish() &&
            stalled.slots[0].cursor==3 && stalled.slots[1].cursor==3,"leased overwrite");
    stalled.release(1,stalled.slots[1]); // slot 0 would normally be next. A held redraw needs no new tick.
    require(stalled.slots[0].sequence==66 && stalled.slots[1].sequence==68 &&
            stalled.slots[1].cursor==5 && stalled.slots[1].broken==15 &&
            stalled.accepts(stalled.slots[1]) && !stalled.pending,"held retry");
    Publisher reset;
    require(reset.apply(1,1,1) && reset.publish() && reset.apply(1,2,2) && reset.publish(),"lease setup");
    reset.leased={true,true};
    const auto held=reset.slots;
    require(reset.apply(1,3,4) && !reset.publish() && reset.recover({2,0,0,0}),"restore while leased");
    require(!reset.can_replay(1,0) && reset.can_replay(2,0),"stale acknowledgement");
    require(!reset.accepts(held[0]) &&
            reset.slots[0].broken==3 && reset.slots[1].broken==1,"restore clobbered lease");
    require(reset.release(0,held[0]) && reset.accepts(reset.slots[0]) &&
            reset.slots[0].epoch==2 && reset.slots[0].broken==0 &&
            reset.slots[1].epoch==1 && reset.slots[1].broken==1,"stale state after restore");
    reset.leased[0]=true; // The released storage now belongs to a newer frame.
    require(!reset.release(0,held[0]) && reset.leased[0] && reset.release(1,held[1]),
            "duplicate old release");
    require(p.recover({2,0,0,0}) && p.publish(),"same-tick reset");
    auto old_clean=p.current;
    old_clean.epoch=1;
    require(!p.accepts(old_clean) && !p.accepts(old) && !p.apply(1,1,1) &&
            p.current.broken==0,"old epoch delivery");
    require(!p.can_replay(1,0) && p.can_replay(2,0),"stale acknowledgement");
}

// Within one display epoch only an advancing rendered ID earns fresh credit.
// Report stale order separately. An old unseen ID after a newer one is stale.
struct Display {
    int last=-1, fresh=0, stale=0;
    void observe(int displayed) {
        if(displayed>last) {
            ++fresh;
            last=displayed;
        } else if(displayed<last) ++stale;
    }
};
void check_delivery() {
    Display unique, repeated, alternating, delayed;
    for (int tick=0;tick<60;++tick) {
        unique.observe(tick);
        repeated.observe(tick/2);
        alternating.observe(tick%2);
    }
    for (int id : {0,3,1,2,3,4}) delayed.observe(id);
    require(repeated.fresh==30 && repeated.stale==0,"repeated presents counted");
    require(unique.fresh==60 && unique.stale==0,"unique render count");
    require(alternating.fresh==2 && alternating.stale==29,"nonadjacent repeat");
    require(delayed.fresh==3 && delayed.stale==2,"stale display");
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
        check_overrun();
        check_delivery();
        check_controls();
        check_wreck();
        check_hybrid();
        std::cout<<"PASS adversarial CPU contracts\n";
    } catch (const std::exception& e) {
        std::cerr<<"FAIL "<<e.what()<<'\n';
        return EXIT_FAILURE;
    }
}
