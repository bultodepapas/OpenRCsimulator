// Offline policy examples for the shared presenter.
#include "AmbientPolicy.hpp"
#include <array>
#include <cstdio>
#include <cstdlib>

namespace {
using namespace scenery::ambient;
void check(bool ok,const char* why) {
    if(!ok) { std::fprintf(stderr,"FAIL %s\n",why); std::exit(1); }
}
void allocation() {
    unsigned count=0;
    for(unsigned a:{0U,1U,2U,4U}) for(unsigned b:{0U,1U,2U,4U})
    for(unsigned mask=0;mask<512;++mask) for(unsigned cap=0;cap<=10;++cap) {
        const auto has=[mask](int i){return (mask & (1U<<i))!=0;};
        Wants w{a,b,has(0),has(1),has(2),has(3),has(4),has(5),has(6),has(7),has(8)};
        auto g=allocate(w,cap);
        const unsigned limit=std::min(cap,8U);
        check(g.total()<=limit && !(g.first>1 && g.second>1),"cap and detail");
        check(g.first<=a && g.second<=b && !(g.visit && g.meteor),"identity");
        check(!g.first || !b || g.second,"lost second");
        check(!g.second || !a || g.first,"lost first");
        if(!w.fallback && (g.first || g.second))
            check(g.first==a && g.second==b,"uncertified fallback");
        const unsigned need=(a!=0)+(b!=0);
        if(w.fallback && need<=limit)
            check((g.first!=0)==(a!=0) && (g.second!=0)==(b!=0),"pair admission");
        if(a+b<=limit && (a<=1 || b<=1))
            check(g.first==a && g.second==b,"unnecessary demotion");
        unsigned used=g.first+g.second;
        const auto verify=[&](bool wanted,bool granted) {
            check(granted==(wanted && used<limit),"priority");
            used+=granted;
        };
        verify(w.body,g.body); verify(w.ice,g.ice);
        verify(w.visit,g.visit); verify(w.meteor && !w.visit,g.meteor);
        verify(w.water,g.water); verify(w.volume,g.volume); verify(w.habitat,g.habitat);
        check(g.sheet==(w.sheet && !w.volume) && used==g.total(),"storm or count");
        ++count;
    }
    check(count==90112,"matrix");
    Opportunity m;
    check(m.submit(1,true) && !m.submit(1,false) && !m.submit(1,true) &&
          m.submit(2,true) && !m.submit(1,true) && m.submit(2,true),"terminal event");
    std::printf("Frame requests %u\n",count);
}

struct Sample { unsigned tick; double sun,wind; };
struct History {
    unsigned accepted=0,dark=0,due=0;
    double wind=0.;
    bool append(const Sample* s,unsigned n,bool committed) {
        if(!committed || !n || n>12) return false;
        History next=*this;
        for(unsigned i=0;i<n;++i) {
            if(s[i].tick!=next.accepted+1 || !std::isfinite(s[i].sun) ||
               !std::isfinite(s[i].wind)) return false;
            ++next.accepted;
            if(s[i].sun<=-12. && ++next.dark==3) next.due=next.accepted;
            next.wind+=s[i].wind/240.;
        }
        *this=next;
        return true;
    }
};
void history() {
    std::array<Sample,12> s{};
    for(unsigned t=1;t<=12;++t)
        s[t-1]={t,(t>=3 && t<=8)?-12.:-11.,t==7?6.:0.};
    for(unsigned mask=0;mask<2048;++mask) {
        History h;
        unsigned start=0;
        for(unsigned i=1;i<=12;++i) if(i==12 || (mask & (1U<<(i-1)))) {
            check(h.append(s.data()+start,i-start,true),"accepted");
            start=i;
        }
        check(h.accepted==12 && h.dark==6 && h.due==5 &&
              std::abs(h.wind-.025)<1e-12,"history depends on grouping");
    }
    History h;
    s.back().wind=NAN;
    check(!h.append(s.data(),12,true) && h.accepted==0 && h.dark==0 &&
          !h.append(s.data(),1,false) && !h.append(s.data()+1,1,true) &&
          h.append(s.data(),1,true) && !h.append(s.data(),1,true) &&
          h.accepted==1,"atomicity, refusal, gap, duplicate");
    std::puts("History partitions 2048, deadline 5, wind integral 0.025 m");
}
void boundaries() {
    const auto a=interval({8,.02},{32,.02},24);
    check(a.kind==Span::continuous && a.width==24. &&
          interval({8,.02},{32,.02001},24).kind==Span::cut &&
          interval({8,.1},{8,.2},24).kind==Span::continuous &&
          interval({8,NAN},{8,.1},24).kind==Span::invalid,"fractional bounds");
    const Instant before{118411,1.},after{118412,0.};
    check(interval(before,after,12).kind==Span::held &&
          before.tick<118412 && after.tick>=118412,"retirement clock");
    for(Instant t:{before,after}) {
        Stamp id{1,1,1,1,t.tick,1,1,1};
        const Header hdr{id,1,t.tick<118412?1U:0U};
        const Packet p{hdr,hdr,{17,0},{0.,0.}};
        check(validate(id,id,p)==Action::empty,"invisible slot");
    }
    const Instant held{123,.9},resume{123,.1};
    const auto cursor=resume.tick==held.tick && resume.fraction<held.fraction?held:resume;
    check(interval(held,cursor,12).kind==Span::held,"resume rewind");
    constexpr unsigned travel=(495+245)*240/3;
    static_assert(travel==59200 && travel+12==59212);
    check(std::abs(-245.+3.*(travel+12)/240.-495.15)<1e-10,"ideal steady drain");
}
}
int main() {
    allocation();
    history();
    boundaries();
    std::puts("PASS shared offline policy");
}
