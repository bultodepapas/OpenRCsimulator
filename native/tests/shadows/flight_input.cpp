#include "stik_stream.hpp"
#include "../../render/device/flight_pipe.hpp"
#include "stik_impact.hpp"
#include <algorithm>
#include <cmath>
#include <iostream>
#include <iomanip>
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
    const auto previous = model.current;
    if (!feed.next(row, model, std::cout)) return false;
    require(feed.reusesPose() ? model.current==previous : model.previous==previous);
    const auto& frame = model.frames.at(0);
    if (model.withdrawn) {
        require(feed.withdrawn() && !feed.reusesPose() && model.current==PoseBounds{} &&
                frame.empty() && model.indices.empty() && model.surfaces.empty());
        return true;
    }
    require(!feed.withdrawn());
    require(fitsFlightMap(model.current,frame,.70710678f,.70710678f));
    for (const auto& s : model.current)
        for (size_t i=0; i<s.count; ++i) {
            const auto p = frame.at(s.first+i);
            require(s.box.contains({p.x,p.y,p.z}));
        }
    return true;
}

void reject(FlightInput& feed, Fixture& model, const std::string& text) {
    const auto original = model.frames;
    const auto current = model.current, previous = model.previous;
    const auto indices = model.indices;
    const auto surfaces = model.surfaces;
    const auto map = model.map, previousMap = model.previousMap;
    const auto altitude = model.altitude;
    std::ostringstream before, after;
    feed.report(before, 1);
    bool rejected = false;
    // Only a rejection from the reader counts. An assertion in deliver()
    // after an incorrectly accepted packet must never satisfy this check.
    std::istringstream row(text);
    try { feed.next(row,model,std::cout); }
    catch (const std::runtime_error&) { rejected = true; }
    feed.report(after, 1);
    require(rejected && model.current==current && model.previous==previous &&
            original == model.frames && indices == model.indices && surfaces==model.surfaces &&
            map==model.map && previousMap==model.previousMap &&
            altitude == model.altitude && before.str() == after.str());
}

void transfer(const char* path) {
    std::array<double,32> band{};
    auto encoded = shadows::impact::pack(band);
    require(encoded.ends_with("==") && shadows::impact::unpack(encoded,band));
    encoded.back()='A';
    require(!shadows::impact::unpack(encoded,band));
    encoded.back()='=';
    encoded[encoded.size()-3]='B';
    require(!shadows::impact::unpack(encoded,band)); // nonzero padding bits
    FlightInput feed(path);
    Fixture model;
    const auto body = identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0 ";
    const auto start = "STIKS1 0 1 1 1 0 initialize"+body+"0\n";
    require(deliver(feed,model,start));
    const auto initial = model.frames;
    // Independent of the last delivered pose. Contact can push a spring
    // beyond the airborne 120 mm limit. Keep the actual endpoint.
    std::array<double,30> values{0,0,-.20,1,0,0,0, 0,0,7,0,.2,0,1.5, 0,0,0,
                                 .1,.2,.3,0,0,.14, 12,2,-1,3,4,5,7};
    const auto packet = [&](std::string prefix) {
        return prefix+" @"+shadows::impact::pack(values)+" 1\n";
    };
    const std::string prefix = "STIKX2 1 1 1 4 2 step hull_contact 24 1 2";
    const auto hit = packet(prefix);
    reject(feed,model,packet("STIKX2 1 1 1 4 2 step hull_contact 24 3 2"));
    reject(feed,model,packet("STIKX2 1 1 1 4 2 step hull_contact 24 1 1"));
    reject(feed,model,packet("STIKX2 1 1 1 4 2 step gear_limit 3 1 2"));
    reject(feed,model,packet("STIKX2 1 1 1 4 2 step gear_limit 0 1 2"));
    reject(feed,model,hit.substr(0,hit.size()-5)+" 1\n");
    reject(feed,model,hit.substr(0,hit.size()-4)+"! 1\n");
    reject(feed,model,std::string(160,' ')+hit);
    values[22]=.4;
    reject(feed,model,packet(prefix));
    values[22]=.14;
    values[29]=NAN;
    reject(feed,model,packet(prefix));
    values[29]=7;
    require(deliver(feed,model,hit) && feed.impact() && !feed.withdrawn());
    const auto& wreck = *feed.impact();
    require(!wreck.gear && wreck.point==24 && wreck.fragments==1 && wreck.cursor==2 &&
            wreck.velocity==std::array<double,3>{12,2,-1} && wreck.rates==std::array<double,3>{3,4,5} &&
            wreck.sink==7 && model.altitude==.20f && model.surfaces.size()==136);
    Asset reference(path);
    Pose pose;
    pose.broken = pose.impact = true;
    pose.degrees[2]=7;
    pose.throttle=.2f;
    pose.propeller=1.5f;
    pose.wheelAngle={.1f,.2f,.3f};
    pose.compression[2]=.14f;
    std::vector<Vertex> points;
    reference.positions(pose,points);
    require(model.frames.at(0)==points);
    reject(feed,model,hit);
    reject(feed,model,"STIKS1 2 1 1 5 3 step"+body+"1\n");
    require(deliver(feed,model,"STIKR1 2 1 1 4 2\n") && model.frames.front()==points);
    require(deliver(feed,model,"STIKS1 3 2 1 5 0 reset"+body+"0\n"));
    require(!feed.impact() && model.frames==initial && model.surfaces.size()==135);
    reject(feed,model,hit);
    values[13]=values[17]=values[18]=values[19]=0;
    require(deliver(feed,model,packet("STIKX2 4 2 2 6 2 restore gear_limit 2 1 0")));
    require(feed.impact()->gear && feed.impact()->cursor==0 && model.surfaces.size()==136);
    require(deliver(feed,model,"STIKS1 5 2 3 7 1 restore"+body+"1\n"));
    reject(feed,model,packet("STIKX2 6 2 3 8 2 step gear_limit 2 1 2"));
    require(deliver(feed,model,packet("STIKX2 6 2 3 8 2 step gear_limit 2 1 1")));
}

// Identity model frame with no release. The launch lift cancels against
// the view origin, so compare every indexed corner to the flight pose.
void articulated(const char* path) {
    using namespace shadows::impact;
    const auto start = "STIKG1 0 1 1 1 0 initialize"+identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0\n";
    const Articulation controls{8,-6,7,-9,.8f,-.17f,.8f,-1.2f,.36f,.03f,.016f,.14f};
    const std::array<double,articulatedWords(false)> values{
        0,0,-.2,1,0,0,0, 0,0,-.2,1,0,0,0, 1,.73, 12,2,-1,3,4,5,7, 0,0,3,1};
    const auto data = packValues<float>(controls)+pack(values);
    const auto tag = displayTag('A',1,1,2,1,'s',92,0,pack(std::array<double,3>{})+data);
    const auto packet = "STIKDA 1 1 1 2 1 step 92 0 @"+data+" "+tag+"\n";
    Asset asset(path);
    Pose pose;
    pose.impact = true;
    pose.degrees = {8,-6,7,-9};
    pose.throttle = .8f;
    pose.steering = -.17f;
    pose.propeller = .73f;
    pose.wheelAngle = {.8f,-1.2f,.36f};
    pose.compression = {.03f,.016f,.14f};
    std::vector<Vertex> points;
    asset.evaluate(pose,points);
    const auto source = asset.indices();
    FlightInput feed(path), off(path,false,false);
    Fixture model, clear;
    require(deliver(feed,model,start) && deliver(feed,model,packet) && feed.impact()->articulation &&
            model.indices.size()==source.size());
    const auto lift = feed.impact()->launch->bodies[0].lift;
    require(lift>0 && model.map.origin[1]==lift);
    for (size_t i=0; i<source.size(); ++i) {
        auto expected = points.at(source[i]);
        // Retain both binary32 roundings in the ground correction.
        expected.y = (expected.y+lift)-lift;
        require(model.frames.front().at(model.indices[i])==expected);
    }
    std::istringstream input(start+packet);
    require(off.next(input,clear,std::cout) && off.next(input,clear,std::cout) &&
            clear.frames==model.frames && clear.indices==model.indices && clear.current==PoseBounds{});

    // Keep an unbuffered reference through the decimal age transition.
    auto visual=[&](unsigned age,unsigned request=1) {
        return "STIKVA "+std::to_string(request)+" 1 1 2 1 s"+std::to_string(age)+" 92 0 @"+data+" "+tag+"\n";
    };
    std::string bytes;
    for (unsigned i=1; i<=11; ++i) bytes+=visual(i);
    bytes+=visual(11,2)+visual(12,3)+visual(14,3)+visual(15,3);
    std::istringstream pending(bytes), all(bytes);
    std::ostringstream notices;
    auto next=[&] {
        return feed.next(pending,model,notices,[&]{return std::string_view(bytes).substr(size_t(pending.tellg()));});
    };
    for (unsigned age : {1,11,11,12,15}) {
        require(next() && feed.impact()->visualFrame==age);
        do { require(off.next(all,clear,std::cout)); } while (off.impact()->visualFrame<age);
        require(model.frames==clear.frames && model.indices==clear.indices && model.map==clear.map &&
                feed.impact()->launch->frame==age && feed.reusesPose()==off.reusesPose());
    }
    require(!next() && notices.str()=="coalesced_visual=9 visual_frame=11 input=1 operation=2 tick=1\n"
                                     "coalesced_visual=1 visual_frame=15 input=3 operation=2 tick=1\n");
    auto bad=visual(17,3);
    bad[bad.size()-2]='!';
    bytes=visual(16,3)+bad+visual(18,3);
    pending.clear();
    pending.str(bytes);
    require(next() && feed.impact()->visualFrame==16);
    bool rejected=false;
    try { next(); } catch (const std::runtime_error&) { rejected=true; }
    require(rejected && feed.impact()->visualFrame==16);
}

void backlog(const char* path) {
    FlightInput feed(path);
    Fixture model;
    const auto start = "STIKA1 0 1 1 1 0 initialize" + identity;
    require(deliver(feed,model,start));
    const auto first = model.frames;
    auto step = [](int tick, int id=1) {
        return "STIKA1 "+std::to_string(id)+" 1 1 "+std::to_string(tick+1)+" "+
               std::to_string(tick)+" step"+identity;
    };
    std::ostringstream log;
    auto read = [&](std::istream& input,const std::string& bytes) {
        return feed.next(input,model,log,[&]() {
            return std::string_view(bytes).substr(size_t(input.tellg()));
        });
    };
    for (const int bad : {1,2,3}) {
        std::string rows;
        for (int t=1; t<=3; ++t) {
            auto line = step(t);
            if (t==bad) line.replace(line.find(" step")+5,identity.size()," 0 0 -45 1 0 0 0 22 0 0 0 .5 0 0 0 0 0\n");
            rows+=line;
        }
        std::istringstream input(rows);
        bool rejected=false;
        try { read(input,rows); }
        catch (const std::runtime_error&) { rejected=true; }
        require(rejected && model.frames==first && log.str().empty());
    }
    std::string rows;
    for (int t=1; t<=130; ++t) rows+=step(t);
    rows+=step(131,2)+step(133,2)+step(134,2)+"STIKR1 3 1 1 135 134\n"+
          "STIKA1 4 2 1 136 0 reset"+identity+"STIKA1 5 2 2 137 134 restore"+identity;
    std::istringstream input(rows);
    for (int t : {128,130,131,134,134,0,134}) {
        require(read(input,rows));
        std::ostringstream receipt;
        feed.report(receipt,1,false);
        require(receipt.str().ends_with(" tick="+std::to_string(t)+"\n"));
    }
    require(!read(input,rows));
    require(log.str()=="coalesced=127 input=1 operation=129 tick=128\n"
                       "coalesced=1 input=1 operation=131 tick=130\n"
                       "coalesced=1 input=2 operation=135 tick=134\n");
    const auto line = "STIKA1 6 2 2 138 135 step"+identity+"STIKA1 6 2 2 139 136 step";
    std::istringstream partial(line);
    require(read(partial,line) && partial.peek()=='S');
}

void calmClub(const char* path) {
    FlightInput feed(path);
    Fixture model;
    const auto body = identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0 0\n";
    require(deliver(feed,model,"STIKL1 0 1 1 1 0 initialize"+body));
    require(model.club.x==Fixture::Club::East);
    reject(feed,model,"STIKS1 1 1 1 2 1 step"+body);
    reject(feed,model,"STIKW1 1 1 1 2 1 step"+identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0 0 0 0\n");
    require(deliver(feed,model,"STIKL1 1 1 1 2 1 step"+body));
    require(deliver(feed,model,"STIKH2 2 1 1 3 2 step gear_limit 1 1 1 0\n"));
    require(deliver(feed,model,"STIKL1 3 2 1 4 0 reset"+body));
    require(deliver(feed,model,"STIKL2 4 2 2 5 1 restore"+body));
    require(model.club.x==Fixture::Club::East && !model.withdrawn);
}

void crosswind(const char* path) {
    FlightInput feed(path);
    Fixture model;
    const auto body = identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0 ";
    const auto start = "STIKW1 0 1 1 1 0 initialize"+body+"-1 -3 0 ";
    const std::string digest = "d57e670cebcf8ba3930b66b4e7fd4907421db05d63a1d20c9f9b5ee480b15e7f";
    reject(feed,model,start+"0"+digest.substr(1)+" 0 240\n");
    reject(feed,model,start+digest+" 1 240\n");
    reject(feed,model,start+digest+" 0 60\n");
    require(deliver(feed,model,start+digest+" 0 240\n"));
    reject(feed,model,"STIKS1 1 1 1 2 1 step"+body+"0\n");
    reject(feed,model,"STIKH2 1 1 1 2 1 step gear_limit 1 1 1 0\n");
    reject(feed,model,"STIKW1 1 1 1 2 1 step"+body+"-2 99 0\n");
    reject(feed,model,"STIKW1 1 1 1 20736002 20736001 step"+body+"-2 -3 0\n");
    require(deliver(feed,model,"STIKW1 1 1 1 241 240 step"+body+"-2 -3 0\n"));
    require(deliver(feed,model,"STIKR1 2 1 1 241 240\n"));
    std::ostringstream receipt;
    feed.report(receipt,3);
    require(receipt.str().find("weather_s=1 north_m=0 east_m=0 down_m=-45 cg_wind_n=-2 mast_wind_n=-3")!=std::string::npos);
    require(deliver(feed,model,"STIKH3 3 1 1 242 241 step gear_limit 1 1 1 0\n"));
    std::ostringstream retired;
    feed.report(retired,4);
    require(retired.str().ends_with("tick=241 strike=0 roster=withdrawn\n"));
    reject(feed,model,"STIKR1 4 1 1 242 241\n");
    require(deliver(feed,model,"STIKW1 4 1 2 243 0 restore"+body+"-1 -3 0\n"));
    std::ostringstream restored;
    feed.report(restored,4);
    require(restored.str().find("weather_s=0 north_m=0 east_m=0 down_m=-45 cg_wind_n=-1 mast_wind_n=-3")!=std::string::npos);
    auto climb = body;
    climb.replace(climb.find("-45"),3,"-80");
    require(deliver(feed,model,"STIKW1 5 1 2 244 1 step"+climb+"-2 -3 0\n"));
    climb.replace(climb.find("-80"),3,"-81");
    reject(feed,model,"STIKW1 6 1 2 245 2 step"+climb+"-2 -3 0\n");
    require(deliver(feed,model,"STIKW1 6 1 2 245 1 strike"+body+"-2 -3 1\n"));
    require(model.surfaces.size()==136);
    require(deliver(feed,model,"STIKH3 6 1 2 246 2 step gear_limit 1 1 1 1\n"));
    require(deliver(feed,model,"STIKW1 7 2 1 247 0 reset"+body+"-1 -3 0\n"));
    require(model.surfaces.size()==135);
    // Recover ownership from the first pose following an omitted strike.
    require(deliver(feed,model,"STIKW1 8 2 1 250 2 step"+body+"-2 -3 1\n"));
    require(model.surfaces.size()==136);
}

void damageBacklog(const char* path) {
    const std::string body = identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0 ";
    for (bool gap : {false,true}) {
        FlightInput feed(path);
        Fixture model;
        std::string rows;
        auto add = [&](const char* header, unsigned damage) {
            rows+=header+body+std::to_string(damage)+"\n";
        };
        add("STIKS1 0 1 1 1 0 initialize",0);
        add("STIKS1 1 1 1 2 1 step",0);
        add("STIKS1 1 1 1 3 2 step",0);
        if (!gap) add("STIKS1 1 1 1 4 2 strike",2);
        add("STIKS1 1 1 1 5 3 step",2);
        add("STIKS1 1 1 1 6 4 step",2);
        add("STIKS1 1 1 1 7 5 step",2);
        rows+="STIKH2 1 1 1 8 6 step gear_limit 2 18 1 2\n";
        add("STIKS1 2 2 1 9 0 reset",0);
        add("STIKS1 3 2 2 10 5 restore",2);
        std::istringstream input(rows);
        std::ostringstream notices;
        auto next = [&](unsigned op,bool broken) {
            require(feed.next(input,model,notices,[&]() {
                return std::string_view(rows).substr(size_t(input.tellg()));
            }));
            std::ostringstream receipt;
            feed.report(receipt,1,false);
            require(receipt.str().find(" operation="+std::to_string(op)+" ")!=std::string::npos);
            require(model.surfaces.size()==(op==8 ? 0 : broken ? 136 : 135));
        };
        next(1,false);
        next(3,false);
        // Even across a lost strike record, keep the first changed roster.
        if (gap) next(5,true);
        else next(4,true);
        next(7,true);
        next(8,true);
        next(9,false);
        next(10,true);
        require(notices.str().find("held=gear_limit input=1 run=1 branch=1 operation=8 tick=6 ")!=std::string::npos);
        require(input.peek()==std::char_traits<char>::eof());
    }
}

void cameraOnly(const char* path) {
    FlightInput lit(path), off(path,false,false);
    Fixture normal, clear;
    const auto body = identity.substr(0,identity.size()-1)+" 0 0 0 0 0 0 ";
    for (const auto& row : {"STIKS1 0 1 1 1 0 initialize"+body+"0\n",
                            "STIKS1 1 1 1 2 1 step"+body+"0\n",
                            "STIKS1 2 1 1 3 1 strike"+body+"1\n",
                            std::string("STIKR1 3 1 1 3 1\n"),
                            "STIKS1 4 2 1 4 0 reset"+body+"0\n"}) {
        std::istringstream input(row);
        require(deliver(lit,normal,row) && off.next(input,clear,std::cout));
        require(!clear.shadows && clear.current==PoseBounds{} && clear.previous==PoseBounds{} &&
                clear.frames==normal.frames && clear.indices==normal.indices);
    }
}

// Isolate nose travel without changing the incident or admitting an invalid
// gear-limit packet. Only compare before the first group detaches.
void noseTravel(const char* path, const Impact& hit, const Fixture& model) {
    require(hit.articulation && hit.launch && !hit.visualFrame && !hit.launch->active);
    auto pose = *hit.articulation;
    pose.compression[2] = 0;
    Asset asset(path);
    std::vector<Vertex> points;
    asset.evaluate(pose,points);
    const auto& root = hit.launch->visible[0];
    const auto up = root.basis()[1];
    float extended = Box::inf, submitted = Box::inf;
    for (auto i : asset.indices(pose.broken)) {
        const auto v = points.at(i);
        if (v.role==3)
            extended = std::min(extended,up[0]*v.x+up[1]*v.y+up[2]*v.z+root.origin[1]);
    }
    for (auto i : model.indices) {
        const auto v = model.frames.at(0).at(i);
        if (v.role==3) submitted = std::min(submitted,v.y*model.map.metres+model.map.origin[1]);
    }
    const float ground = model.map.origin[1]-model.altitude*model.map.metres;
    require(std::isfinite(extended) && std::isfinite(submitted));
    std::cout << "nose " << extended-ground << ' ' << submitted-ground << '\n';
}

// Use only submitted corners, after all view and ground corrections.
// Keep horizontal coordinates CG-relative and put the runway at y=0.
void measure(const FlightInput& feed, const Fixture& model, unsigned stamp, std::string_view mode) {
    require(feed.impact() && feed.impact()->contact && feed.impact()->launch);
    if (mode!="--measure") require(feed.impact()->launch->frame==feed.impact()->visualFrame);
    std::array<Box,WreckLayout::count> boxes;
    std::array<Vertex,WreckLayout::count> lowest{};
    std::array<unsigned,WreckLayout::count> counts{};
    for (const auto& range : model.surfaces) {
        counts.at(range.owner) += range.count/3;
        for (unsigned j=0; j<range.count; ++j) {
            const auto v = model.frames.at(0).at(model.indices.at(range.first+j));
            const auto& map = model.map;
            const auto& bounds = feed.impact()->current.at(range.owner);
            const Coord local{v.x*map.metres+map.origin[0],v.y*map.metres+map.origin[1],v.z*map.metres+map.origin[2]};
            for (unsigned k=0; k<3; ++k)
                require(local[k]>=bounds.low[k]-2e-6f && local[k]<=bounds.high[k]+2e-6f);
            const float height = (v.y+model.altitude)*map.metres;
            auto& box = boxes.at(range.owner);
            if (height<box.low[1]) lowest[range.owner]={local[0],height,local[2],v.role};
            box.include({local[0],height,local[2]});
        }
    }
    feed.report(std::cout,stamp);
    std::cout << std::setprecision(9);
    unsigned active = 0;
    for (unsigned i=0; i<boxes.size(); ++i) {
        const auto& body = feed.impact()->launch->bodies[i];
        require(bool(counts[i])==(body.kg>0));
        if (!counts[i]) continue;
        active |= 1u<<i;
        if (mode=="--mesh-floor") {
            const auto& state = *feed.impact()->launch;
            require(bool(state.support.mesh));
            const auto& pose = state.visible[i];
            const auto up = pose.basis()[1];
            const auto p = state.support.mesh->lowest(state.active,i,up).point;
            const float y = up[0]*p[0]+up[1]*p[1]+up[2]*p[2]+pose.origin[1]
                            +model.altitude*model.map.metres-model.map.origin[1];
            // Independent minimum over the actual indexed draw, including
            // every newly exposed fracture and every reparented group.
            require(std::abs(y-boxes[i].low[1])<2e-6f && boxes[i].low[1]>=-2e-6f);
        }
        if (mode=="--clearance") {
            // At launch the visual can inherit a parent's lift. The active
            // collision box can already have shrunk after a release.
            const auto& state = *feed.impact()->launch;
            require(!state.frame && model.map.metres==1 && model.map.origin[1]==state.bodies[0].lift);
            const float lift = state.visible[i].origin[1]-state.visible[0].origin[1]+state.bodies[0].lift;
            const auto up = body.pose.basis()[1];
            float floor = body.pose.origin[1]+model.altitude-model.map.origin[1];
            for (unsigned k=0; k<3; ++k)
                floor += up[k]*(up[k]<0 ? body.collision.high[k] : body.collision.low[k]);
            const auto v = lowest[i];
            std::cout << i << ' ' << v.role << ' ' << v.x << ' ' << v.y << ' ' << v.z
                      << ' ' << lift << ' ' << floor << '\n';
            continue;
        }
        std::cout << i << ' ' << counts[i];
        for (auto v : boxes[i].low) std::cout << ' ' << v;
        for (auto v : boxes[i].high) std::cout << ' ' << v;
        std::cout << ' ' << body.kg;
        for (auto v : body.center) std::cout << ' ' << v;
        for (auto v : body.velocity) std::cout << ' ' << v;
        for (auto v : body.angular) std::cout << ' ' << v;
        for (auto v : body.collision.low) std::cout << ' ' << v;
        for (auto v : body.collision.high) std::cout << ' ' << v;
        std::cout << ' ' << body.allocatedJ;
        if (mode!="--measure") {
            const auto& state = *feed.impact()->launch;
            std::cout << ' ' << body.pose.origin[0] << ' ' << body.pose.origin[1]+model.altitude*model.map.metres-model.map.origin[1]
                      << ' ' << body.pose.origin[2];
            for (auto x : body.pose.rotation) std::cout << ' ' << x;
            std::cout << ' ' << bool(state.pairContacts&(1u<<i)) << ' ' << bool(state.groundContacts&(1u<<i));
            if (mode=="--contacts" || mode=="--mesh-floor")
                for (const auto& tick : state.contacts) std::cout << ' ' << tick[i];
        }
        if (!i) std::cout << ' ' << feed.impact()->launch->usedJ;
        std::cout << '\n';
    }
    require(active==(feed.impact()->released|1u));
}

// The checkpoint holds a fully released rigid wreck. Compare the actual
// submitted geometry, independently of whether a different pose looks similar.
void recovery(const char* path, bool mesh) {
    FlightInput feed(path,false,true,true,mesh ? WreckGround::PosedMesh : WreckGround::PreparedBox);
    Fixture model;
    auto next = [&] {
        std::string row;
        require(bool(std::getline(std::cin,row)));
        require(deliver(feed,model,row+"\n"));
        return row+"\n";
    };
    auto samePose = [&](const Fixture& saved) {
        require(model.frames==saved.frames && model.indices==saved.indices && model.current==saved.current &&
                model.map==saved.map && model.altitude==saved.altitude && model.surfaces==saved.surfaces);
    };
    next();
    const Fixture initial = model;
    next();
    require(feed.impact() && feed.impact()->launch && feed.impact()->released==WreckLayout::all && feed.rebuildMesh());
    const auto launch = *feed.impact()->launch;
    require(bool(launch.support.mesh)==mesh);
    const Fixture saved = model;
    const auto owners = feed.impact()->current;
    const auto age = feed.impact()->visualFrame;
    const auto later = next();
    require(feed.impact() && feed.impact()->visualFrame>age && !feed.reusesPose() && !feed.rebuildMesh() &&
            model.frames!=saved.frames && feed.impact()->previous==owners && feed.impact()->current!=owners &&
            model.previousMap==saved.map);
    next();
    require(!feed.impact() && feed.rebuildMesh());
    reject(feed,model,later);
    require(!feed.impact() && feed.rebuildMesh());
    samePose(initial);
    auto restored = [&] {
        samePose(saved);
        require(feed.impact() && !feed.impact()->cursor && feed.impact()->visualFrame==age &&
                feed.impact()->current==owners && feed.impact()->previous==WreckMesh::Bounds{} &&
                feed.impact()->launch && *feed.impact()->launch==launch);
        if (mesh) {
            auto a = launch, b = *feed.impact()->launch;
            require(a.support.mesh!=b.support.mesh);
            const auto surface = feed.impact()->contact->ground;
            const float ground = model.map.origin[1]-model.altitude*model.map.metres;
            a.step(ground,surface);
            b.step(ground,surface);
            require(a==b);
        }
    };
    next();
    restored();
    reject(feed,model,later);
    require(feed.rebuildMesh());
    restored();
    next();
    require(feed.reusesPose() && !feed.rebuildMesh());
    restored();
    next();
    require(!feed.impact() && feed.rebuildMesh() && std::cin.peek()==std::char_traits<char>::eof());
    samePose(initial);
    std::cout << "PASS recovered geometry and rejected stale poses at visual frame " << age << '\n';
}

// Replay the same seven inputs as recovery() through the direct viewer
// boundary. Inject old completions both before and after the new one.
void completions(const char* path, bool delayed) {
    FlightPipe pipe(path,false,false,true);
    Fixture model;
    constexpr std::array batches{5u,14u,14u,5u,14u,14u,5u};
    const auto reuse = [=](unsigned stamp) { return stamp==6 && !delayed; };
    auto finish = [&](std::ostream& out, unsigned stamp) {
        const auto count = batches.at(stamp-1);
        return pipe.rendered(out,stamp,count,reuse(stamp) ? 0 : count,count+1,false,0);
    };
    for (unsigned stamp=1; stamp<=batches.size(); ++stamp) {
        require(pipe.next(model) && pipe.retainsDepth()==reuse(stamp));
        const auto current = model.current;
        const auto indices = model.indices;
        const auto surfaces = model.surfaces;
        const auto vertices = model.frames;
        std::ostringstream rejected;
        for (unsigned old=1; old<stamp; ++old) require(!finish(rejected,old));
        if (stamp<batches.size()) require(!finish(rejected,stamp+1));
        // On the second replay the first notification for each of 3–5
        // arrives only in the next iteration, after reset, restore or hold.
        // An unacknowledged restore forces a fresh depth pass on the hold.
        if (delayed && stamp>=3 && stamp<=5) {
            require(rejected.str().empty() && !pipe.retainsDepth());
            continue;
        }
        require(pipe.retainsDepth()==reuse(stamp) && finish(std::cout,stamp));
        for (unsigned old=1; old<=stamp; ++old) require(!finish(rejected,old));
        require(rejected.str().empty() && current==model.current && vertices==model.frames &&
                indices==model.indices && surfaces==model.surfaces);
    }
    require(!pipe.next(model));
}

void viewEdits(const char* path) {
    FlightPipe pipe(path,false,false,true);
    Fixture model;
    std::vector<Vertex> vertices;
    // Standard, wide twice, high twice, wide-high, standard twice,
    // high, restored standard, held standard. Do not acknowledge the
    // first high view. Its delayed result cannot validate the second.
    constexpr std::array widths{4.8f,6.f,6.f,4.8f,4.8f,6.f,4.8f,4.8f,4.8f,4.8f,4.8f};
    for (unsigned stamp=1; stamp<=widths.size(); ++stamp) {
        require(pipe.next(model));
        if (stamp==1) vertices = model.frames.front();
        const bool high = stamp==4 || stamp==5 || stamp==6 || stamp==9;
        const bool reuse = stamp==3 || stamp==8 || stamp==11;
        require(model.frames.front()==vertices && pipe.retainsDepth()==reuse &&
                pipe.reusesPose()==(stamp!=1 && stamp!=10) && model.camera.width==widths[stamp-1] &&
                model.camera.lightX==(high ? .5f : .70710678f) &&
                model.camera.lightY==(high ? .8660254f : .70710678f));
        if (stamp==4) continue;
        if (stamp==5) {
            std::ostringstream ignored;
            require(!pipe.rendered(ignored,4,5,5,6,false,0) && ignored.str().empty() && !pipe.retainsDepth());
        }
        require(pipe.rendered(std::cout,stamp,5,reuse ? 0 : 5,6,false,0));
    }
    require(!pipe.next(model));
}

void resumePose(const char* path) {
    FlightInput feed(path);
    Fixture model;
    auto row = [] {
        std::string line;
        require(bool(std::getline(std::cin,line)));
        return line+"\n";
    };
    require(deliver(feed,model,row()));
    auto flying = row();
    auto invalid = flying;
    invalid[5] = '2';
    reject(feed,model,invalid);
    require(deliver(feed,model,flying));
    const Fixture saved = model;
    require(deliver(feed,model,row()));
    auto restored = row();
    invalid = restored;
    invalid[5] = '1';
    reject(feed,model,invalid);
    require(deliver(feed,model,restored) && model.frames==saved.frames && model.indices==saved.indices &&
            model.surfaces==saved.surfaces && model.current==saved.current && model.map==saved.map);
    require(deliver(feed,model,row()) && feed.impact() && feed.impact()->articulation);
    measure(feed,model,1,"--contacts");
}

void visualBacklog(const char* path) {
    std::ostringstream stream;
    stream << std::cin.rdbuf();
    const auto bytes = stream.str();
    for (auto ground : {WreckGround::PreparedBox,WreckGround::PosedMesh}) {
        FlightInput grouped(path,false,true,true,ground), reference(path,false,false,true,ground);
        Fixture model,clear;
        std::istringstream pending(bytes), all(bytes);
        std::ostringstream notices;
        unsigned largest=0, changes=0, skipped=0;
        bool finalAge=false, sleep=false;
        auto buffered = [&] { return std::string_view(bytes).substr(size_t(pending.tellg()),65536); };
        while (grouped.next(pending,model,notices,buffered)) {
            const auto end=pending.tellg();
            unsigned count=0;
            do {
                const auto mask=reference.impact() ? reference.impact()->released : 0;
                const auto request=reference.requestId();
                require(reference.next(all,clear,notices) && ++count<=16);
                if (reference.impact() && mask!=reference.impact()->released) {
                    require(count==1 && all.tellg()==end);
                    ++changes;
                }
                if (request!=reference.requestId()) require(count==1 && all.tellg()==end);
            } while (all.tellg()<end);
            largest=std::max(largest,count);
            skipped+=count-1;
            if (all.tellg()!=end || grouped.requestId()!=reference.requestId() ||
                bool(grouped.impact())!=bool(reference.impact()) || model.frames!=clear.frames ||
                model.indices!=clear.indices || model.surfaces!=clear.surfaces || model.map!=clear.map)
                throw std::runtime_error("wreck output mismatch at byte "+std::to_string(end));
            if (grouped.impact()) {
                if (*grouped.impact()->launch!=*reference.impact()->launch)
                    throw std::runtime_error("wreck motion mismatch at byte "+std::to_string(end));
                const auto& state=*grouped.impact()->launch;
                if (state.frame==shadows::impact::lastMotionFrame) {
                    finalAge=true;
                    sleep=state.sleeping;
                    if (!sleep) for (unsigned i=0; i<state.bodies.size(); ++i) {
                        const auto& body=state.bodies[i];
                        const auto& v=body.velocity;
                        const auto& w=body.angular;
                        if (body.kg) std::cout << "final group=" << i << " m/s=" << std::hypot(v[0],v[1],v[2])
                            << " rad/s=" << std::hypot(w[0],w[1],w[2]) << " contacts=" << state.contacts[1][i] << '\n';
                    }
                }
            }
        }
        std::cout << "wreck backlog, skipped=" << skipped << " ownership changes=" << changes
                  << " sleeping=" << sleep << " largest=" << largest << '\n';
        // The prepared reference sleeps within eight seconds. A mesh
        // can still be moving at cutoff. Require equal states either way.
        require(finalAge && largest==16 && changes==9 && skipped>700 && (sleep || ground==WreckGround::PosedMesh) &&
                grouped.requestId()==12 && !grouped.impact() && !reference.next(all,clear,notices));
    }
}

void breakup(const char* path) {
    FlightInput feed(path);
    Fixture model;
    auto row = [] {
        std::string text;
        require(bool(std::getline(std::cin,text)));
        return text+"\n";
    };
    require(deliver(feed,model,row()));
    const auto initial = model.frames.front();
    const auto topology = model.indices;
    for (unsigned i=0; i<4; ++i) reject(feed,model,row());
    for (unsigned cycle=0; cycle<2; ++cycle) {
        require(deliver(feed,model,row()) && feed.rebuildMesh() && feed.impact() && feed.impact()->contact);
        feed.report(std::cout,1);
        size_t count = 0;
        for (const auto& extent : model.current) count += extent.count;
        require(count==model.frames.front().size());
        require(deliver(feed,model,row()) && feed.reusesPose() && !feed.rebuildMesh());
        feed.report(std::cout,2);
        require(deliver(feed,model,row()) && feed.rebuildMesh() && !feed.impact() &&
                model.indices==topology && model.frames.front()==initial);
    }
}
} // namespace

int main(int argc, char** argv) try {
    const std::string_view mode = argc==3 ? argv[2] : "";
    if (mode=="--visual-backlog") {
        visualBacklog(argv[1]);
        return 0;
    }
    if (mode=="--measure" || mode=="--probe" || mode=="--contacts" || mode=="--clearance" || mode=="--mesh-floor") {
        const bool moving = mode!="--measure";
        FlightInput feed(argv[1],false,true,moving,
                         mode=="--mesh-floor" ? WreckGround::PosedMesh : WreckGround::PreparedBox);
        std::optional<FlightInput> off;
        Fixture model,clear;
        if (mode=="--mesh-floor") off.emplace(argv[1],false,false,true,WreckGround::PosedMesh);
        std::string line;
        unsigned stamp = 0;
        while (std::getline(std::cin,line)) {
            if (moving && line.starts_with("reject ")) {
                reject(feed,model,line.substr(7)+"\n");
                continue;
            }
            const auto previous = feed.impact() ? feed.impact()->current : WreckMesh::Bounds{};
            const auto mask = feed.impact() ? feed.impact()->released : 0;
            require(deliver(feed,model,line+"\n"));
            if (off) {
                std::istringstream row(line+"\n");
                require(off->next(row,clear,std::cout) && !clear.shadows && clear.frames==model.frames &&
                        clear.indices==model.indices && clear.surfaces==model.surfaces && clear.map==model.map &&
                        clear.altitude==model.altitude && off->reusesPose()==feed.reusesPose());
            }
            if (moving && !feed.reusesPose() && feed.impact() && feed.impact()->cursor && stamp>1) {
                require(feed.impact()->previous==previous);
                require(feed.rebuildMesh()==(mask!=feed.impact()->released));
            }
            if (++stamp>1) {
                measure(feed,model,stamp,mode);
                if (mode=="--clearance" && feed.impact()->articulation && !feed.impact()->released)
                    noseTravel(argv[1],*feed.impact(),model);
            }
        }
        require(stamp>=2);
        return 0;
    }
    if (mode=="--completions" || mode=="--delayed") {
        completions(argv[1],mode=="--delayed");
        return 0;
    }
    if (mode=="--view-edits") {
        viewEdits(argv[1]);
        return 0;
    }
    if (mode=="--resume-pose") {
        resumePose(argv[1]);
        return 0;
    }
    if (mode=="--recovery" || mode=="--mesh-recovery") {
        recovery(argv[1],mode=="--mesh-recovery");
        return 0;
    }
    if (mode=="--breakup") {
        breakup(argv[1]);
        return 0;
    }
    require(argc == 2);
    backlog(argv[1]);
    cameraOnly(argv[1]);
    articulated(argv[1]);
    transfer(argv[1]);
    calmClub(argv[1]);
    crosswind(argv[1]);
    damageBacklog(argv[1]);
    FlightInput feed(argv[1]);
    Fixture model;
    reject(feed, model, "STIKR1 1 1 1 1 0\n");
    const auto start = "STIKA1 0 1 1 1 0 initialize" + identity;
    reject(feed, model, "STIKA1 1 1 1 2 1 step" + identity);
    require(deliver(feed, model, start));
    for (auto invalid : {"STIKR2 1 1 1 1 0\n","STIKR2 1 1 1 1 0 x\n","STIKR2 1 1 1 1 0 wh\n",
                         "STIKR2 1 1 1 1 0 w h\n","STIKR2 1 1 1 2 0 h\n","STIKR2 1 1 2 1 0 b\n"})
        reject(feed,model,invalid);
    const auto neutral = model.frames.front();
    FlightInput cross(argv[1],true);
    Fixture rotated;
    require(deliver(cross, rotated, start));
    for (size_t i = 0; i < neutral.size(); ++i) {
        const auto p = neutral[i], q = rotated.frames.front()[i];
        require(q.x == -p.z && q.y == p.y && q.z == p.x && q.role == p.role);
    }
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
    for (auto stale : {"STIKR1 5 2 1 4 0\n", "STIKR1 5 2 1 5 1\n", "STIKR1 5 2 2 5 0\n",
                       "STIKR1 5 1 1 5 0\n", "STIKR1 5 2 1 5 0 extra\n"})
        reject(feed, model, stale);
    const auto* storage = model.frames.front().data();
    require(deliver(feed,model,"STIKR1 5 2 1 5 0\n") && feed.reusesPose());
    require(storage == model.frames.front().data() && model.frames.front() == neutral);
    reject(feed, model, "STIKR1 5 2 1 5 0\n");
    reject(feed, model, "STIKA1 5 2 1 6 1 step" + identity);
    require(deliver(feed,model,"STIKA1 6 2 1 6 1 step" + identity) && !feed.reusesPose());
    require(deliver(feed,model,"STIKA1 6 2 1 7 2 step" + identity));
    FlightInput runway(argv[1]);
    Fixture flat;
    const auto wheels = " 0 0 0 0 0 0\n";
    const auto clear = identity.substr(0,identity.size()-1);
    for (bool north : {false,true}) {
        for (const auto& orientation : {"0.5 0.5 -0.5 0.5","0.8 0.2 0.4 -0.4","0.2 -0.8 0.4 0.4"}) {
            FlightInput turn(argv[1],north);
            Fixture loaded;
            require(deliver(turn,loaded,"STIKG1 0 1 1 1 0 initialize"+clear+wheels));
            require(deliver(turn,loaded,std::string("STIKG1 1 1 1 2 1 step 0 0 -0.25 ")+orientation+
                " 15 -15 8 -9 0.8 -0.29 1.7 0.003 -0.001 0.002 1 2 3 .02 .01 .06\n"));
        }
    }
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
    const std::string hold = "STIKH1 3 2 1 4 1 step ";
    for (auto tail : {"hull_contact 26 10 3\n", "gear_limit 3 10 3\n", "gear_limit 2 -1 3\n",
                      "gear_limit 2 2 nan\n", "bogus 0 1 1\n", "hull_contact 1 2 3 extra\n"})
        reject(runway, flat, hold + tail);
    std::ostringstream alerts;
    std::istringstream stopped(hold + "gear_limit 2 18 1\n");
    require(runway.next(stopped, flat, alerts) && flat.withdrawn && flat.frames.front().empty());
    require(alerts.str().find("held=gear_limit input=3 run=2 branch=1 operation=4 tick=1 point=2 ") == 0);
    bool blocked = false;
    try { deliver(runway, flat, "STIKG1 4 2 1 5 2 step" + clear + wheels); }
    catch (const std::runtime_error&) { blocked = true; }
    require(blocked && flat.withdrawn && flat.frames.front().empty());
    require(deliver(runway, flat, "STIKG1 4 2 2 5 0 restore" + clear + wheels));
    FlightInput soft(argv[1]);
    Fixture plane;
    const auto payload = clear + " 0 0 0 0 0 0 ";
    require(deliver(soft, plane, "STIKS1 0 1 1 1 0 initialize" + payload + "0\n"));
    const auto intact = plane.indices;
    const auto intactBoxes = plane.current;
    auto ranges = [&](unsigned count) {
        require(plane.surfaces.size()==count);
        require(std::count_if(plane.surfaces.begin(),plane.surfaces.end(),[](auto s){return s.twoSided;})==15);
        uint32_t end = 0;
        for (auto s : plane.surfaces) {
            require(s.first==end && s.count && s.count%3==0);
            end += s.count;
        }
        require(end==plane.indices.size());
    };
    ranges(135);
    require(deliver(soft, plane, "STIKS1 2 1 1 3 2 step" + payload + "0\n"));
    reject(soft, plane, "STIKS1 3 1 1 4 3 step" + payload + "3\n");
    reject(soft, plane, "STIKS1 3 1 1 4 3 step" + payload + "2\n");
    reject(soft, plane, "STIKS1 3 1 1 4 2 strike" + payload + "1\n");
    require(deliver(soft, plane, "STIKS1 3 1 1 4 2 strike" + payload + "2\n"));
    require(plane.indices != intact && plane.frames.front().size() == 250072);
    unsigned removed=0, added=0;
    for (size_t i=0; i<plane.current.size(); ++i) {
        const auto& old = plane.previous[i];
        const auto& now = plane.current[i];
        if (old.count && !now.count) {
            ++removed;
            require(endpoints(old,now)==old.box);
        } else if (now.count && !old.count) {
            ++added;
            require(endpoints(old,now)==now.box);
        }
    }
    require(removed==1 && added==2);
    ranges(136);
    reject(soft, plane, "STIKS1 3 1 1 5 2 strike" + payload + "2\n");
    reject(soft, plane, "STIKS1 3 1 1 5 3 step" + payload + "0\n");
    reject(soft, plane, "STIKS1 3 1 1 5 3 step" + payload + "1\n");
    reject(soft, plane, "STIKH1 3 1 1 5 3 step gear_limit 2 18 1\n");
    reject(soft, plane, "STIKH2 3 1 1 5 3 step gear_limit 2 18 1 0\n");
    require(deliver(soft, plane, "STIKH2 3 1 1 5 3 step gear_limit 2 18 1 2\n"));
    require(deliver(soft, plane, "STIKS1 4 2 1 6 0 reset" + payload + "0\n"));
    require(plane.indices == intact && plane.frames.front() == neutral && plane.current==intactBoxes);
    ranges(135);
    // A lost strike and all intervening poses leave no aircraft.
    require(deliver(soft,plane,"STIKH2 5 2 1 10 3 step gear_limit 2 18 1 2\n"));
    require(plane.withdrawn && plane.previous==intactBoxes);
    reject(soft,plane,"STIKS1 6 2 1 11 4 step"+payload+"2\n");
    require(deliver(soft,plane,"STIKS1 6 2 2 11 3 restore"+payload+"2\n"));
    ranges(136);
    require(deliver(soft,plane,"STIKH2 7 2 3 12 3 restore gear_limit 2 18 1 2\n"));
    require(deliver(soft,plane,"STIKS1 8 2 4 13 0 restore"+payload+"0\n"));
    ranges(135);
    std::cout << "PASS airborne and runway identity, heading, refusal, restore and reset\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
