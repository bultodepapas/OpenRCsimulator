#include "stik_stream.hpp"
#include <algorithm>
#include <cmath>
#include <iostream>
#include <sstream>
#include <stdexcept>

using namespace shadows::stik;
namespace {
void require(bool result) {
    if (!result) throw std::runtime_error("airborne transaction check failed");
}

const std::string identity = " 0 0 -45 1 0 0 0 0 0 0 0 0.5 0 0 0 0 0\n";

bool deliver(FlightInput& feed, Fixture& model, const std::string& text) {
    std::istringstream row(text);
    return feed.next(row, model);
}

void reject(FlightInput& feed, Fixture& model, const std::string& text) {
    const auto original = model.frames;
    const auto altitude = model.altitude;
    std::ostringstream before, after;
    feed.report(before, 1);
    bool rejected = false;
    try { deliver(feed,model,text); }
    catch (const std::runtime_error&) { rejected = true; }
    feed.report(after, 1);
    require(rejected && original == model.frames && altitude == model.altitude && before.str() == after.str());
}
} // namespace

int main(int argc, char** argv) try {
    require(argc == 2);
    FlightInput feed(argv[1]);
    Fixture model;
    const auto start = "STIKA1 0 1 1 1 0 initialize" + identity;
    reject(feed, model, "STIKA1 1 1 1 2 1 step" + identity);
    require(deliver(feed, model, start));
    const auto neutral = model.frames.front();
    reject(feed, model, start);
    reject(feed, model, "STIKA1 1 1 1 2 4 step" + identity);
    reject(feed, model, "STIKA1 1 1 1 2 1 step 0 0 -45 0 0 0 0 0 0 0 0 0.5 0 0 0 0 0\n");
    reject(feed, model, "STIKA1 1 1 1 2 1 step 0 0 -45 1 0 0 0 21 0 0 0 0.5 0 0 0 0 0\n");
    reject(feed, model, std::string(1024,'X'));
    reject(feed, model, "STIKA1 1 1 1 2 1 step" + identity.substr(0,identity.size()-1));
    // A positive 90 degree NED heading rotates the north-facing nose toward +X.
    require(deliver(feed, model,
        "STIKA1 1 1 1 3 2 step 3 4 -46 0.7071067811865476 0 0 0.7071067811865476 0 0 0 0 0.5 0 0 0 0 0\n"));
    require(model.altitude == 46 && model.frames.size() == 1);
    for (size_t i = 0; i < neutral.size(); ++i) {
        const auto p = neutral[i], q = model.frames[0][i];
        require(std::max({std::abs(p.z+q.x),std::abs(p.y-q.y),std::abs(p.x-q.z)}) < 1e-6f);
    }
    require(deliver(feed, model, "STIKA1 2 1 2 4 0 restore" + identity));
    reject(feed, model, "STIKA1 3 1 1 5 1 step" + identity);
    require(deliver(feed, model, "STIKA1 4 2 1 5 0 reset" + identity));
    reject(feed, model, "STIKA1 5 1 2 6 1 step" + identity);
    require(model.frames.front() == neutral && !deliver(feed,model,""));
    FlightInput runway(argv[1]);
    Fixture flat;
    const auto wheels = " 0 0 0 0 0 0\n";
    const auto clear = identity.substr(0,identity.size()-1);
    const std::string ground = "STIKG1 1 1 1 2 1 step 0 0 -0.24 1 0 0 0 0 0 0 0 0.5 0 0 0 0 0";
    require(deliver(runway, flat, "STIKG1 0 1 1 1 0 initialize" + clear + wheels));
    reject(runway, flat, "STIKA1 1 1 1 2 1 step" + identity);
    reject(runway, flat, "STIKG1 1 1 1 2 1 step" + clear + " 0 0 0 0 .01 0\n");
    for (auto tail : {" 0 0 0 0 0\n", " 7 0 0 0 0 0\n", " 0 0 0 -.01 0 0\n",
                      " 0 0 0 0 0 .12000000001\n", " 0 0 0 0 0 nan\n"})
        reject(runway, flat, ground + tail);
    require(deliver(runway, flat, ground + " -1 -2 -3 .02 .01 .03\n"));
    require(flat.altitude == .24f && flat.frames.front() != neutral);
    reject(runway, flat, "STIKG1 2 1 2 3 0 restore" + clear + " 0 0 .1 0 0 0\n");
    require(deliver(runway, flat, "STIKG1 2 2 1 3 0 reset" + clear + wheels));
    require(flat.frames.front() == neutral);
    std::cout << "PASS airborne and runway identity, heading, refusal, restore and reset\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
