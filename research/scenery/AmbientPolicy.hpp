#pragma once
// Reference contracts for offline study. No engine, mutable global state or I/O.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <tuple>

namespace scenery::ambient {
using U = std::uint64_t;
struct Instant { U tick; double fraction; };
enum class Span { invalid, held, continuous, cut };
struct Window { Span kind; double width; };
inline Window interval(Instant a,Instant b,unsigned limit) noexcept {
    const auto valid=[](Instant x) { return x.fraction>=0. && x.fraction<=1.; };
    if(!valid(a) || !valid(b)) return {Span::invalid,0.};
    // Canonicalize only for exposure comparisons. Never rewrite the accepted tick.
    if(a.fraction==1. && a.tick!=UINT64_MAX) { ++a.tick; a.fraction=0.; }
    if(b.fraction==1. && b.tick!=UINT64_MAX) { ++b.tick; b.fraction=0.; }
    if(b.tick<a.tick) return {Span::cut,0.};
    const U n=b.tick-a.tick;
    const double d=b.fraction-a.fraction;
    if(!n && !d) return {Span::held,0.};
    if((!n && d<0.) || n>limit || (n==limit && d>0.)) return {Span::cut,0.};
    return {Span::continuous,double(n)+d};
}

struct Stamp {
    U session,transition,field,settings,tick,view,serial,revision;
    auto values() const noexcept {
        return std::make_tuple(session,transition,field,settings,tick,view,serial,revision);
    }
};
inline bool operator==(Stamp a,Stamp b) noexcept { return a.values()==b.values(); }
struct Header { Stamp stamp; unsigned schema,count; };
// Fixed capacity of two slots. Demonstrate the fence using one scalar per slot.
struct Packet {
    Header ids,poses;
    U id[2];
    double weight[2];
};
enum class Action { ignore, hide, empty, apply };
inline Action validate(Stamp expected,Stamp ticket,const Packet& p) noexcept {
    if(!(ticket==expected)) return Action::ignore;
    const unsigned n=p.ids.count;
    if(!(p.ids.stamp==ticket) || !(p.poses.stamp==ticket) ||
       p.ids.schema!=1 || p.poses.schema!=1 || n!=p.poses.count || n>2 ||
       (n==2 && p.id[0]==p.id[1])) return Action::hide;
    bool visible=false;
    for(unsigned i=0;i<n;++i) {
        if(!(p.weight[i]>=0. && p.weight[i]<=1.)) return Action::hide;
        visible|=p.weight[i]>0.;
    }
    return visible?Action::apply:Action::empty;
}
struct Upload {
    U revision=0;
    bool attached=false;
    bool needed(Stamp s,bool visible) const noexcept {
        return visible && (!attached || revision!=s.revision);
    }
    void finish(Stamp expected,Stamp ticket,bool success) noexcept {
        if(success && ticket==expected) { attached=true; revision=ticket.revision; }
    }
    void detach() noexcept { attached=false; }
};

// LOD values are actual draw costs. Order the two slots by projected size and ID.
struct Wants {
    unsigned first,second;
    bool fallback,body,ice,visit,meteor,water,volume,habitat,sheet;
};
struct Grants {
    unsigned first=0,second=0;
    bool body=false,ice=false,visit=false,meteor=false,water=false;
    bool volume=false,habitat=false,sheet=false;
    unsigned total() const noexcept {
        return first+second+body+ice+visit+meteor+water+volume+habitat;
    }
};
inline Grants allocate(Wants w,unsigned spare) noexcept {
    Grants g{};
    unsigned left=std::min(8U,spare);
    const auto legal=[](unsigned x){ return x==0 || x==1 || x==2 || x==4; };
    if(legal(w.first) && legal(w.second)) {
        unsigned a=w.first,b=w.second;
        if(a>1 && b>1 && w.fallback) b=1;
        if(a+b>left && w.fallback) { a=a!=0; b=b!=0; }
        if(a+b<=left && (a<=1 || b<=1)) { g.first=a; g.second=b; left-=a+b; }
    }
    const auto grant=[&left](bool wanted) {
        if(!wanted || !left) return false;
        --left;
        return true;
    };
    g.body=grant(w.body);
    g.ice=grant(w.ice);
    g.visit=grant(w.visit);
    g.meteor=grant(w.meteor && !w.visit);
    g.water=grant(w.water);
    g.volume=grant(w.volume);
    g.sheet=w.sheet && !w.volume; // Only prequalified in-material shading.
    g.habitat=grant(w.habitat);
    return g;
}
struct Opportunity {
    U last=0;
    bool live=false;
    // Strictly positive sequence in one generation. Rebind on generation change.
    bool submit(U id,bool granted) noexcept {
        if(!id || id<last) return false;
        if(id>last) { last=id; live=true; }
        live=live && granted;
        return live;
    }
};
} // namespace scenery::ambient
