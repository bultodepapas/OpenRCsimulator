#include "src/ambient_habitat.hpp"
#include "src/mountain_shower.hpp"
#include <cassert>
#include <iostream>
using namespace openrc::ambient_habitat;

Input meadow() {
    Input in;
    in.fireflies = true;
    in.eye = {0.,1.,0.};
    in.wind = {.4,0.,0.};
    in.solar_elevation_deg = -5.;
    in.rain_mm_h = 0.;
    for (int i=0; i<4; ++i) in.anchors[i]={float(i-2)*8.,0.,-8.};
    return in;
}

std::array<double,2> emitted_energy(int hz) {
    State state;
    auto in = meadow();
    sample(state,in);
    std::array<double,2> totals{};
    for (int j=1; j<=hz*60; ++j) {
        in.tick = static_cast<unsigned>(j*240/hz);
        in.fraction = (j*240%hz)/static_cast<double>(hz);
        auto row = sample(state,in).packet;
        assert(row[0]<=27);
        for (int i=0; i<row[0]; ++i) {
            const double light = row[54+4*i];
            totals[light<0.] += std::abs(light)/hz;
        }
    }
    return totals;
}

int main() {
    // Seed 1's first 110-second shower arrives 181 seconds into the flight.
    for (auto [time, strength] : std::array<std::array<double,2>,7>{{
            {0,0},{181,0},{193,.5},{205,1},{267,1},{279,.5},{291,0}}})
        assert(mountain_shower_strength(1,time)==strength);
    assert(mountain_shower_strength(10,.05)==1 && mountain_shower_strength(10,60)==0);
    assert(mountain_shower_strength(1253,850)==1 && mountain_shower_strength(1253,60)==0);
    for (double seconds : {-1., std::numeric_limits<double>::quiet_NaN(),
                            std::numeric_limits<double>::infinity(), 1e20})
        assert(mountain_shower_strength(1,seconds)==0);
    assert(mountain_shower_strength(-1,230)==0 && mountain_shower_strength(INT64_MAX,230)==0);
    for (int seed=0; seed<32; ++seed) {
        int visible=0;
        double previous=mountain_shower_strength(seed,0);
        for (int second=1; second<=7200; ++second) {
            const double level=mountain_shower_strength(seed,second);
            assert(level>=0 && level<=1 && std::abs(level-previous)<=1.5/24.);
            visible+=level>0;
            previous=level;
        }
        // Ten windows have 75–135 s of water apiece, plus partial endpoints.
        assert(visible>610 && visible<1490);
    }
    auto reference = emitted_energy(240);
    assert(reference[0]>1. && reference[1]>0.);
    for (int hz : {24,30,50,60,90,120,144,165}) {
        auto e = emitted_energy(hz);
        assert(std::abs(e[0]-reference[0])<1e-10);
        assert(std::abs(e[1]-reference[1])<1e-10);
    }
    State state;
    auto in = meadow();
    Frame out;
    for (int j=0; j<1500 && out.packet[0]==0; ++j) {
        in.tick = static_cast<unsigned>(j);
        out=sample(state,in);
    }
    assert(out.packet[0]>0.);
    assert(sample(state,in).packet==out.packet);
    auto endpoint_state = state;
    auto endpoint = in;
    endpoint.fraction = 1.;
    auto held = sample(endpoint_state,endpoint);
    ++in.tick;
    out = sample(state,in);
    assert(held.packet == out.packet && endpoint_state.end == state.end);
    assert(sample(endpoint_state,endpoint).packet == held.packet);
    in.reduced_flashes=true;
    assert(sample(state,in).packet[0]==0.);
    in.reduced_flashes=false;
    in.anchors={};
    assert(sample(state,in).packet[0]==0.);
    in.anchors[4]={0.,0.,0.};
    in.spray=true;
    for (int j=0; j<300; ++j) { ++in.tick; out=sample(state,in); }
    assert(out.packet[2]==1 && out.packet[20]==0.);
    in.wind={-.4,0.,0.};
    ++in.tick;
    assert(sample(state,in).packet[2]==0.); // no retroactive acceleration of existing droplets
    in.rainbow=true;
    in.storm_center={0.,0.,-12.};
    in.storm_radii={2.,3.,2.};
    in.toward_sun={0.,std::sqrt(.5),std::sqrt(.5)};
    in.direct_rgb={.9,.8,.7};
    in.storm_incident=.8;
    in.storm_wetness=.5;
    assert(sample(state,in).packet[1]==1.);
    in.storm_incident=invalid;
    assert(sample(state,in).packet[1]==0.);
    in.storm_incident=.8;
    in.storm_center.z=12.;
    assert(sample(state,in).packet[1]==0.);
    in.eye.x=invalid;
    assert(sample(state,in).packet==Frame{}.packet);
    std::cout<<"Ambient habitat: cadence, replies, hold, clipped history, solar support and invalid input passed\n";
}
