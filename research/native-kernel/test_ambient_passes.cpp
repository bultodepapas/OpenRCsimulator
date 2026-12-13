#include "src/ambient_passes.hpp"
#include <cassert>
#include <cstdio>

int main() {
    using namespace ambient_passes;
    Input in;
    in.clear=true; in.grants=2; in.reduced_flashes=false; in.fixture=eastbound;
    State s;
    auto f=sample(s,in);
    assert(f[0]==1 && f[1]==6 && f[5]==-20500.);
    assert(std::abs(f[4]-(1.7+(10668.-1.7)*20500./24000.))<1e-8);
    assert(f[6]>.999 && f[9]==1.);
    in.fixture=old_ice; in.tick=180; s={};
    f=sample(s,in);
    assert(f[0]==0 && f[1]>=6 && f[1]<=18);
    double min_age=90., max_age=0.;
    for (int i=0;i<int(f[1]);++i) {
        const int j=ice_offset+i*stride;
        const double age=f[j+3]/f[j+4];
        assert(-f[j+2]<=20500.000001 && -f[j+2]>=.999999);
        min_age=std::min(age,min_age); max_age=std::max(age,max_age);
    }
    assert(max_age>=89.99 && min_age<1.);
    in.fixture=blackbird; in.seed=1; in.tick=0; in.history=true; in.sound_allowed=true; in.witness=true; s={};
    // Independently minimize emission time plus acoustic travel time.
    double first_wave=100.;
    for (int ms=-1600;ms<=1600;++ms) {
        const double t=ms/1000.;
        first_wave=std::min(first_wave,t+std::hypot(std::hypot(410.*t,380.),115.-1.7)/in.sound_speed);
    }
    assert(arrival(in,blackbird_route(1))==std::ceil((12.+first_wave)*hz));
    assert(arrival(in,blackbird_route(1))==3036);
    int sounds=0;
    for (int t=0;t<5759;t+=4) {
        in.clear=t>=2200; in.tick=t; auto p=sample(s,in);
        if (p[29]) { ++sounds; assert(t==3036); }
    }
    assert(sounds==1);
    for (int credit : {59, 60}) {
        s={}; sounds=0;
        for (int t=2900;t<=3040;++t) {
            in.tick=t; in.witness=t>=3036-credit;
            sounds+=int(sample(s,in)[29]);
        }
        assert(sounds==(credit==60));
    }
    for (int fps : {30,60,144}) {
        s={}; sounds=0; in.witness=true;
        for (int i=0;i<14*fps;++i) {
            in.tick=(i*hz)/fps; in.fraction=double((i*hz)%fps)/fps;
            const auto frame=sample(s,in);
            if (frame[29]) { ++sounds; assert(in.tick>=3036 && in.tick<3036+hz/fps+1); }
            assert(sample(s,in)[29]==0);
        }
        assert(sounds==1);
    }
    in.fraction=0.;
    // A cut, a moved listener or a muted deadline retires the receipt.
    for (int veto=0;veto<3;++veto) {
        s={}; sounds=0;
        for (int t=2770;t<3050;++t) {
            in.tick=t;
            in.history=!(veto==0 && t==2950);
            in.listener[0]=(veto==1 && t>=2950) ? 1. : 0.;
            in.sound_allowed=!(veto==2 && t==3036);
            sounds+=int(sample(s,in)[29]);
        }
        assert(sounds==0);
    }
    in.history=true; in.sound_allowed=true; in.listener[0]=0.;
    in.tick=2700; in.fixture=blackbird; in.witness=false; s={}; sounds=0;
    for (int t=2700;t<3470;++t) { in.tick=t; sounds+=int(sample(s,in)[29]); }
    assert(sounds==0);
    // The deadline follows the actual listener, including a new listener
    // after an incomplete qualification has fully lapsed.
    for (bool invalidate_first : {false,true}) {
        Input ear;
        ear.seed=1; ear.fixture=blackbird; ear.history=true; ear.sound_allowed=true; ear.clear=true; ear.grants=1;
        State pending;
        const auto route=blackbird_route(ear.seed);
        int starts=0;
        for (int t=2500;t<3240;++t) {
            ear.tick=t;
            ear.witness=(invalidate_first && t<2550) || t>=2780;
            ear.listener={t<2700 ? 0. : -5.,1.7,0.};
            ear.sound_speed=t<2700 ? 340. : 354.;
            const auto frame=sample(pending,ear);
            if (frame[29]) {
                ++starts;
                assert(t==arrival(ear,route));
            }
        }
        assert(starts==1);
    }
    // A tick alone cannot decide the first exposed sample. The exact
    // endpoints are dark; fractions immediately inside are exposed.
    Input edge; State edge_state; edge.seed=1; edge.fixture=blackbird; edge.clear=true; edge.grants=1;
    edge.eye={656.,115.,-350.};
    edge.tick=pass_first_tick-1; edge.fraction=1.;
    assert(sample(edge_state,edge)[0]==0.);
    edge.tick=pass_first_tick; edge.fraction=0.;
    assert(sample(edge_state,edge)[0]==0.);
    edge.fraction=.5;
    assert(sample(edge_state,edge)[0]==2.);
    edge.eye[0]=-656.;
    edge.tick=pass_end_tick-1; edge.fraction=.5;
    assert(sample(edge_state,edge)[0]==2.);
    edge.fraction=1.;
    assert(sample(edge_state,edge)[0]==0.);
    edge.tick=pass_end_tick; edge.fraction=0.;
    assert(sample(edge_state,edge)[0]==0.);
    // All headings stay inside the Club disk including the 19 m bounding sphere.
    // A stationary listener hears exactly once, even while looking straight down.
    std::array<int,8> sectors{};
    double low=155., high=90.;
    for (unsigned i=0;i<512;++i) {
        // Traverse all seed quarters, including representative low legacy seeds.
        const uint32_t seed=i<4 ? i : uint32_t(i*UINT32_C(2654435761));
        const unsigned profile=seed>>30;
        const auto route=blackbird_route(seed);
        const auto start=pass_position(route,-pass_half_time), end=pass_position(route,pass_half_time);
        assert(std::hypot(start[0],start[2])+19.<800. && std::hypot(end[0],end[2])+19.<800.);
        assert(std::abs(dot(route.heading,route.heading)-1.)<1e-12);
        assert(std::abs(route.heading[0]*route.center[0]+route.heading[2]*route.center[2])<1e-10);
        const bool sloped=profile==1 || profile==2;
        assert((profile==3 && route.center[2]>=0.) || (profile!=3 && route.center[2]<=0.));
        if (sloped) {
            const double pitch=std::asin(route.heading[1])*180./pi;
            assert((profile==1 && pitch>=2. && pitch<=4.) || (profile==2 && pitch>=-4. && pitch<=-2.));
            assert(std::min(start[1],end[1])>82. && std::max(start[1],end[1])<182.);
        } else {
            assert(route.heading[1]==0. && start[1]==end[1]);
        }
        assert(std::abs(dot(sub(end,start),route.heading)-1312.)<1e-9);
        assert(route.center[1]>=90. && route.center[1]<=155.);
        const double offset=std::hypot(route.center[0],route.center[2]);
        assert(offset>=250. && offset<=(seed==1 ? 380. : 370.));
        low=std::min(low,route.center[1]); high=std::max(high,route.center[1]);
        const double angle=std::atan2(route.heading[2],route.heading[0]);
        ++sectors[int(std::floor((angle+2*pi)/(pi/4.)))%8];
        if (i>=32) continue;
        Input ear;
        ear.fixture=blackbird; ear.seed=seed; ear.history=true; ear.sound_allowed=true;
        ear.clear=true; ear.grants=1; ear.witness=true; ear.listener={3.,1.7,-7.};
        // Alternate cold and hot still-air installations. Seed 1 at 45 °C
        // reaches its earliest arrival from the first exposed endpoint.
        ear.sound_speed=std::sqrt(1.4*287.05*(seed%2 ? 318.15 : 253.15));
        ear.forward={0,-1,0}; ear.up={0,0,-1};
        double first=100.;
        for (int i=-16000;i<=16000;++i) {
            const double t=i/10000.;
            const auto relative=sub(pass_position(route,t),ear.listener);
            first=std::min(first,t+std::sqrt(dot(relative,relative))/ear.sound_speed);
        }
        const int expected=int(std::ceil((12.+first)*hz));
        assert(arrival(ear,route)==expected);
        State hidden;
        int receipts=0;
        for (int t=2496;t<3264;++t) {
            ear.tick=t;
            const auto frame=sample(hidden,ear);
            assert(frame[0]==0);
            if (frame[29]) { ++receipts; assert(t==expected); }
        }
        assert(receipts==1);
        // The published model points along the same line used by acoustics.
        ear.tick=12*hz;
        ear.forward=unit(sub(route.center,ear.eye));
        ear.right=unit(cross(ear.forward,{0.,1.,0.}));
        ear.up=cross(ear.right,ear.forward);
        const auto midpoint=sample(hidden,ear);
        assert(midpoint[0]==2 && midpoint[33]==route.bank);
        for (int axis=0;axis<3;++axis) {
            assert(midpoint[3+axis]==route.center[axis]);
            assert(midpoint[6+axis]==route.heading[axis]);
        }
    }
    for (int count:sectors) assert(count>0);
    assert(low<91. && high>154.);
    in.fixture=shooting_star; in.sun_deg=-18.; in.tick=81; in.fraction=2./3.; s={};
    f=sample(s,in); assert(f[2]==1 && std::abs(f[24]-81.-2./3.)<1e-12);
    in.tick=174; assert(sample(s,in)[2]==0);
    in.tick=80; in.reduced_flashes=true; assert(sample(s,in)[2]==0);
    in.fixture=saucer; in.tick=960; assert(sample(s,in)[0]==3);
    // Crosswind affects the aircraft heading and the old parcel independently.
    in.fixture=eastbound; in.wind_n=12.;
    const auto calm_crossing=route(in,0);
    assert(std::abs(calm_crossing.ground[2])<1e-10 && std::abs(calm_crossing.air[2]-12.)<1e-10);
    const auto parcel=sub(calm_crossing.center,mul(calm_crossing.air,60.));
    const auto emission=sub(calm_crossing.center,mul(calm_crossing.ground,60.));
    assert(std::abs(parcel[2]-emission[2]+720.)<1e-8);
    for (double wind : {-50.,0.,50.}) {
        in.wind_e=wind; in.wind_n=0.; in.fixture=natural;
        for (int slot=0;slot<512;++slot) {
            const auto r=route(in,slot);
            assert(std::abs(std::sqrt(dot(r.air,r.air))-cruise_speed)<1.e-10);
            // Every passenger reservation clears the next one before any old ice can end.
            assert(center(in.seed,slot)+270 < 600+center(in.seed,slot+1)-180);
        }
    }
    // Analytical flash duty keeps the energy at 30, 60 and 144 Hz and resumes
    // after a hold. Reversing direction uses the same time tape.
    for (int fps : {30,60,144}) {
        in=Input{}; in.fixture=westbound; in.clear=true; in.grants=1;
        in.history=true; in.reduced_flashes=false; s={};
        double white=0., red=0.;
        for (int i=0;i<=fps;++i) {
            int numerator=i*240;
            in.tick=numerator/fps; in.fraction=double(numerator%fps)/fps;
            const auto p=sample(s,in);
            assert(p[0]==1 && p[6]<-.99);
            white+=p[11]/fps; red+=p[12]/fps;
            assert(sample(s,in)[11]==p[11]);
        }
        assert(std::abs(white-.12)<1.e-10 && std::abs(red-.08)<1.e-10);
    }
    in.eye[0]=std::numeric_limits<double>::quiet_NaN(); f=sample(s,in);
    assert(f==Frame{});
    std::puts("PASS native ambient pass schedule, clipping, meteor and flyby");
}
