#include "stik_stream.hpp"
#include "stik_impact.hpp"

#include <algorithm>
#include <bit>
#include <charconv>
#include <cmath>
#include <iomanip>
#include <numbers>
#include <sstream>
#include <stdexcept>
#include <type_traits>

namespace shadows::stik {
namespace {
constexpr std::string_view bandDigest = "d57e670cebcf8ba3930b66b4e7fd4907421db05d63a1d20c9f9b5ee480b15e7f";

void require(bool valid) {
    if (!valid) throw std::runtime_error("invalid airborne Stik transaction");
}

template<class T>
T field(std::istream& row) {
    std::string token;
    require(bool(row >> token));
    T result{};
    if constexpr (std::is_floating_point_v<T>) {
        // Floating from_chars requires macOS 26. Keep the host's macOS 15 minimum.
        std::istringstream value(token);
        value.imbue(std::locale::classic());
        require((value >> result) && value.eof() && std::isfinite(result));
    } else {
        const auto end = token.data()+token.size();
        auto parsed = std::from_chars(token.data(), end, result);
        require(parsed.ec == std::errc{} && parsed.ptr == end);
    }
    return result;
}

Fixture::Map installWreck(const WreckLayout& layout, const Asset& asset, const WreckLayout::Plan& plan,
                          Impact& hit, WreckTransform root, Coord cg, float altitude, bool northLight,
                          bool shadows, Fixture& model, std::optional<PoseBounds>& current, bool motion,
                          const Impact* previous, std::unique_ptr<WreckMesh>& topology, WreckGround ground) {
    const auto& contact = *hit.contact;
    if (previous) hit.previous = previous->current;
    // Freeze the support tree on the first mesh build. Keep it through
    // later ownership changes, even if the first draw skipped releases.
    const bool freeze = !previous && ground==WreckGround::PosedMesh;
    if (freeze) require(motion && hit.articulation);
    std::unique_ptr<WreckMesh> candidate;
    if (!previous || hit.released!=previous->released)
        candidate = std::make_unique<WreckMesh>(layout,asset,plan,hit.released,hit.articulation.value_or(Pose{}),freeze);
    if (motion && previous) {
        hit.launch = std::make_unique<WreckLayout::Launch>(*previous->launch);
    } else {
        const auto order = plan.activationOrder(motion ? 0 : std::min(hit.visualFrame,impact::lastReleaseFrame));
        hit.launch = std::make_unique<WreckLayout::Launch>(
            layout.launch(plan,root,-altitude,order,cg,hit.velocity,hit.rates,contact,hit.detected,
                          freeze ? candidate->floor : nullptr));
    }
    if (motion) WreckLayout::advance(*hit.launch,plan,-altitude,contact.ground,hit.visualFrame);
    require(hit.launch->active==hit.released);

    const auto& mesh = candidate ? *candidate : *topology;
    std::vector<Vertex> points;
    const auto boxes = mesh.evaluate(hit.launch->visible,points);
    if (shadows) hit.current = boxes;

    Fixture::Map map;
    map.origin[1] = hit.launch->bodies[0].lift;
    if (motion && hit.visualFrame) {
        Box bounds;
        for (const auto& box : boxes) if (!box.empty()) {
            bounds.include(box.low);
            bounds.include(box.high);
        }
        for (unsigned k=0; k<3; ++k) map.origin[k] = (bounds.low[k]+bounds.high[k])*.5f;
        map.origin[1] = std::max(map.origin[1],.04f-altitude);
        // Enclose both horizontal orientations and every beam elevation.
        // Preserve the same scale with shadows off, including the runway.
        for (auto p : points) {
            const float x = p.x-map.origin[0], y = p.y-map.origin[1], z = p.z-map.origin[2];
            map.metres = std::max(map.metres,std::sqrt(y*y+std::max(x*x,z*z))/.98f);
        }
    }
    for (auto& p : points) {
        p.x = (p.x-map.origin[0])/map.metres;
        p.y = (p.y-map.origin[1])/map.metres;
        p.z = (p.z-map.origin[2])/map.metres;
        if (northLight) p = {-p.z,p.y,p.x,p.role};
    }
    const auto& surfaces = candidate ? mesh.surfaces : model.surfaces;
    const auto& indices = candidate ? mesh.indices : model.indices;
    if (shadows) {
        current.emplace();
        // Each draw range owns a contiguous span, in first-use order.
        // A split surface can have multiple runs under one ordinal.
        for (size_t i=0; i<surfaces.size(); ++i) {
            const auto& range = surfaces[i];
            auto& extent = current->at(range.slot);
            const auto first = indices[range.first];
            const auto end = i+1==surfaces.size() ? unsigned(points.size()) :
                             indices[surfaces[i+1].first];
            if (!extent.count) extent.first = first;
            require(extent.first+extent.count==first && first<end && end<=points.size());
            extent.count += end-first;
            for (auto j=first; j<end; ++j) {
                const auto& p = points[j];
                extent.box.include({p.x,p.y,p.z});
            }
        }
    }
    if (candidate) {
        model.indices = std::move(candidate->indices);
        model.surfaces = std::move(candidate->surfaces);
        topology = std::move(candidate);
    }
    model.frames.at(0).swap(points);
    return map;
}
} // namespace

bool FlightInput::next(std::istream& input, Fixture& model, std::ostream& notices, const Buffered& buffered) {
    unsigned replaced = 0;
    for (;;) {
        switch (read(input,model,notices,replaced<127 ? buffered : Buffered{})) {
        case Record::end: return false;
        case Record::replaced: ++replaced; continue;
        case Record::pose:
            if (replaced) {
                if (wreck && wreck->visualFrame)
                    notices << "coalesced_visual=" << replaced << " visual_frame=" << wreck->visualFrame;
                else notices << "coalesced=" << replaced;
                notices << " input=" << request << " operation=" << operation << " tick=" << tick << '\n';
            }
            return true;
        }
    }
}

FlightInput::Record FlightInput::read(std::istream& input, Fixture& model, std::ostream& notices,
                                      const Buffered& buffered) {
    char buffer[1024];
    if (!input.getline(buffer, sizeof(buffer))) {
        if (input.eof() && input.gcount() == 0 && operation) return Record::end;
        throw std::runtime_error("missing or oversized Stik transaction");
    }
    require(!input.eof() && std::char_traits<char>::length(buffer)+1 == size_t(input.gcount()));
    std::istringstream row(buffer);
    std::string header, kind;
    require(bool(row >> header));
    auto id = field<uint64_t>(row), r = field<uint64_t>(row), b = field<uint64_t>(row);
    auto op = field<uint64_t>(row), t = field<uint64_t>(row);
    ViewEdit nextEdit{};
    auto decodeEdit = [&](std::string_view token) {
        require(token.size()==1);
        nextEdit = ViewEdit(token.front());
        require(!name(nextEdit).empty());
    };
    if (header == "STIKR1" || header == "STIKR2") {
        if (header=="STIKR2") {
            std::string token;
            require(bool(row >> token));
            decodeEdit(token);
        }
        require((!wreck || !wreck->visualFrame) && operation && !withdrawn() && id > request && r == run && b == branch && op == operation &&
                t == tick && (row >> std::ws).eof());
        request = id;
        edit = nextEdit;
        redraw = true;
        continuous = false;
        return Record::pose;
    }
    const bool resumePose = header=="STIKG2" || header=="STIKS2" || header=="STIKL2" || header=="STIKW2";
    if (resumePose) header[5] = '1';
    const bool articulated = header.size()==6 && header[5]>='A' && header[5]<='C';
    const bool classified = articulated || (header.size()==6 && header[5]>='4' && header[5]<='9');
    const bool visual = classified && header.starts_with("STIKV");
    if (visual) header[4] = 'D';
    const bool breakup = classified && header.starts_with("STIKD");
    const bool displayed = breakup && header[5]>='7';
    if (breakup) require(input.gcount()<=512);
    const bool transfer = breakup || header=="STIKX1" || header=="STIKX2" || header=="STIKX3";
    const bool band = header == "STIKW1" || header == "STIKH3" || header=="STIKX3" || header=="STIKD6" || header=="STIKD9" || header=="STIKDC";
    const bool terminal = transfer || header == "STIKH1" || header == "STIKH2" || header == "STIKH3";
    // Calm Club uses the soft wire layout and inherits that incident
    // format. The launch fixes the receiver domain through wreck and reset.
    const bool calm = header=="STIKL1" || (terminal && calmClub);
    require(!operation || calm == calmClub);
    const bool flexible = band || header=="STIKL1" || header == "STIKS1" || header == "STIKH2" || header=="STIKX2" || header=="STIKD5" || header=="STIKD8" || header=="STIKDB";
    require(header == "STIKA1" || header == "STIKG1" || flexible || terminal);
    require(!operation || band == crosswind);
    require(!band || t <= impact::clubLastTick);
    const bool flat = header != "STIKA1";
    require(!operation || flat == runway);
    require(!operation || soft == flexible);
    require(bool(row >> kind) && r && b);
    if (resumePose) require(kind=="restore");
    unsigned frame = 0;
    if (visual) {
        if (kind.size()>=4 && kind[kind.size()-2]==':') {
            decodeEdit(std::string_view(kind).substr(kind.size()-1));
            require(id>request);
            kind.resize(kind.size()-2);
        }
        require(kind.size()>=2 && kind.size()<=4 && (kind[0]=='s' || kind[0]=='r') && kind[1]!='0');
        const auto end = kind.data()+kind.size();
        const auto parsed = std::from_chars(kind.data()+1,end,frame);
        require(parsed.ec==std::errc{} && parsed.ptr==end && frame && frame<=impact::lastMotionFrame);
        kind = kind[0]=='s' ? "step" : "restore";
    }
    const bool update = visual && op==operation;
    require(update || op>operation);
    require(t < op && r <= op && b <= op);
    const bool same = r == run && b == branch;
    if (update) {
        require(wreck && wreck->contact && same && t==tick && id>=request &&
                (frame>wreck->visualFrame || (frame==wreck->visualFrame && id>request)));
    } else if (!operation) {
        require(kind == "initialize" && !id && r == 1 && b == 1 && op == 1 && !t);
    } else {
        require(id && (id > request || (continuous && id == request)) &&
                r >= run && (r != run || b >= branch));
        if (kind == "strike") {
            require(flexible && !terminal && t && (!same || (!held && !strike && t >= tick)));
            if (!same) require(op-operation >= 2 && id > request);
        } else if (kind == "step") {
            require(!held || !same);
            require(t && (same ? (t > tick && (flexible || t-tick == op-operation)) :
                                 (op-operation >= 2 && id > request)));
            if (r != run && b == 1) require(t < op-operation);
        } else if (kind == "restore") {
            require(b > 1 && !same && id > request);
        } else {
            require(kind == "reset" && r > run && b == 1 && !t && id > request);
        }
    }
    std::optional<Impact> incoming;
    std::array<double,impact::classifiedWords(true)> endpoint;
    std::span<const double> unread;
    impact::Articulation controls{};
    std::uint64_t damageTick = 0;
    if (transfer) {
        std::string token;
        require(operation && t && (kind=="step" || kind=="restore"));
        auto& hit = incoming.emplace();
        if (breakup) {
            auto& info = hit.contact.emplace();
            require(info.decode(field<unsigned>(row),flexible));
            hit.gear = info.gear();
            hit.point = info.point-(hit.gear ? 26 : 0);
            hit.cursor = info.cursor;
            require((row >> token) && token.size()<=16 && (token=="0" || token.front()!='0') &&
                    token.find_first_not_of("0123456789abcdef")==token.npos);
            const auto end = token.data()+token.size();
            const auto parsed = std::from_chars(token.data(),end,damageTick,16);
            require(parsed.ec==std::errc{} && parsed.ptr==end && (flexible || !damageTick));
            hit.fragments = damageTick ? 1 : 3;
        } else {
            std::string cause;
            require(bool(row >> cause));
            hit.point = field<unsigned>(row);
            hit.gear = cause=="gear_limit";
            require(hit.gear ? hit.point<3 : cause=="hull_contact" && hit.point<26);
            hit.fragments = field<unsigned>(row);
            hit.cursor = field<unsigned>(row);
        }
        require(input.gcount()<=512 && (row >> token) && token.starts_with('@'));
        const auto bytes = std::string_view(token).substr(1);
        auto data = bytes;
        if (articulated) {
            require(impact::unpackValues<float>(data.substr(0,impact::articulationDigits),controls));
            data.remove_prefix(impact::articulationDigits);
        }
        auto values = std::span(endpoint).first(articulated ? impact::articulatedWords(band) :
                                                displayed ? impact::displayedWords(band) :
                                                breakup ? impact::classifiedWords(band) : impact::words(band));
        require(impact::unpack(data,values));
        if (breakup) {
            if (displayed) {
                std::string tag;
                const auto installation = articulated ? impact::pack(installedCg) : std::string{};
                require((row >> tag) && tag==impact::displayTag(header[5],r,b,op,t,kind[0],
                        hit.contact->code(),damageTick,installation+std::string(bytes)));
            }
            hit.visualFrame = frame;
            hit.payload = std::move(token);
            if (update) require(hit.payload==wreck->payload && hit.contact->code()==wreck->contact->code() &&
                                strike==damageTick);
        }
        unread = values;
    }
    // The live runway producer can pack all binary64 scalars in one
    // token to keep the whole transaction within the POSIX atomic limit.
    std::string payload;
    if (flat && !terminal && (row >> std::ws).peek()=='@') {
        if (resumePose) require(input.gcount()<=512);
        require(bool(row >> payload) && payload.size()==1+(band ? 25 : 23)*16);
        require(!flexible || row.peek()==' ');
    }
    size_t cursor = 1;
    auto real = [&] {
        if (transfer) {
            require(!unread.empty());
            const double value = unread.front();
            unread = unread.subspan(1);
            return value;
        }
        if (payload.empty()) return field<double>(row);
        require(cursor+16<=payload.size());
        const auto* word = payload.data()+cursor;
        std::uint64_t bits{};
        const auto parsed = std::from_chars(word,word+16,bits,16);
        require(parsed.ec==std::errc{} && parsed.ptr==word+16);
        const double value = std::bit_cast<double>(bits);
        require(std::isfinite(value));
        cursor+=16;
        return value;
    };
    auto readStrike = [&] {
        const auto value = breakup ? damageTick : field<uint64_t>(row);
        require(value <= t && (kind != "strike" || value == t));
        if (kind == "step" || terminal) require(value < t);
        if (same) {
            require(strike ? value == strike : !value || value >= tick);
            // A gap can cover at most one same-tick ownership change.
            require(op-operation == t-tick + (!strike && value ? 1 : 0));
        }
        return value;
    };
    auto accept = [&] {
        edit = nextEdit;
        redraw = false;
        continuous = kind == "step" || kind == "strike";
        runway = flat;
        rebind = breakup ? !update || incoming->released!=wreck->released :
                           withdrawn() || (wreck && wreck->contact);
        if (!breakup) topology.reset();
        held = terminal;
        wreck = std::move(incoming);
        model.shadows = shadows;
        model.withdrawn = withdrawn();
        if (!same) {
            if (kind=="restore" || b==1 || !strike || kind=="strike") brokenAtCheckpoint = kind=="restore" && strike;
            else brokenAtCheckpoint.reset(); // A restored, already broken pose could have been dropped.
        }
        request = id;
        run = r;
        branch = b;
        tick = t;
        operation = op;
    };
    if (terminal && !transfer) {
        std::string cause;
        require(operation && t && (kind == "step" || kind == "restore") && bool(row >> cause));
        const auto point = field<unsigned>(row);
        const auto speed = real(), sink = real();
        const auto damage = flexible ? readStrike() : 0;
        require((cause == "hull_contact" && point < 26) || (cause == "gear_limit" && point < 3));
        require(speed >= 0 && (row >> std::ws).eof());
        // There is no wreck pose in a hold. Invalidate the entire old
        // roster, even when a strike and every damaged pose were lost.
        model.previous = model.current;
        model.current = {};
        model.frames.at(0).clear();
        model.indices.clear();
        model.surfaces.clear();
        strike = damage;
        accept();
        notices << "held=" << cause << " input=" << id << " run=" << r << " branch=" << b
                << " operation=" << op << " tick=" << t << " point=" << point
                << " speed_mps=" << speed << " sink_mps=" << sink;
        if (flexible) notices << " strike=" << damage;
        notices << " action=reset_or_restore" << std::endl;
        return Record::pose;
    }
    const double north = real(), east = real(), altitude = -real();
    Sites observed{north,east,-altitude};
    if (altitude > 80) throw std::runtime_error("Stik diagnostic view limited to 80 m altitude");
    require(std::abs(north) < 1e6 && std::abs(east) < 1e6 && altitude > (flat ? 0 : 3.8135974743364063));
    const std::array attitude{real(),real(),real(),real()};
    auto unit = [](const std::array<double,4>& q) {
        const auto [w,x,y,z] = q;
        return std::abs(w*w+x*x+y*y+z*z-1)<1e-10;
    };
    require(unit(attitude));
    if (breakup) {
        const auto [w,x,y,z] = attitude;
        incoming->detected.rotation = {float(w),float(y),float(-z),float(-x)};
    }
    Pose pose;
    pose.impact = transfer;
    std::uint64_t strikeTick = 0;
    auto control = [&] {
        if (payload.empty() && !transfer) return field<float>(row);
        const auto value = real();
        require(std::abs(value)<100);
        return float(value);
    };
    if (displayed) {
        auto& view = incoming->display.emplace();
        for (double& v : view.position) v = real();
        for (double& v : view.attitude) v = real();
        view.fraction = real();
        require(view.fraction>0 && view.fraction<=1 && unit(view.attitude) &&
                view.position[2]<0 && view.position[2]>=-80);
        if (!incoming->contact->crossing)
            require(view.fraction==1 && view.position==std::array{north,east,-altitude} && view.attitude==attitude);
        if (articulated) {
            std::copy_n(controls.begin(),4,pose.degrees.begin());
            pose.throttle = controls[4];
            pose.steering = controls[5];
        }
    } else {
        for (auto& angle : pose.degrees) angle = control();
        pose.throttle = control();
        pose.steering = control();
    }
    const auto phase = real();
    require(std::abs(pose.steering) <= .35f && phase >= 0 && phase < 2*std::numbers::pi &&
            (kind == "step" || kind == "strike" || articulated || resumePose || phase == 0));
    pose.propeller = float(phase);
    const auto [cx,cy,cz] = articulated ? installedCg : std::array{real(),real(),real()};
    require(std::abs(cx)+std::abs(cy)+std::abs(cz) < .02);
    if (flat) {
        if (articulated) {
            std::copy_n(controls.begin()+6,3,pose.wheelAngle.begin());
            for (float spin : pose.wheelAngle) require(std::abs(spin)<=2*std::numbers::pi_v<float>);
        } else if (!displayed) for (auto& angle : pose.wheelAngle) {
            const double spin = real();
            require(std::abs(spin) < 2*std::numbers::pi && (kind == "step" || kind == "strike" || resumePose || spin == 0));
            angle = float(spin);
        }
        unsigned firstOvertravel = 3;
        for (unsigned i=0; i<pose.compression.size(); ++i) {
            const double travel = articulated ? controls[9+i] : real();
            // Club adds at most 7 mm of relief to the stock gear reach.
            const double reach = (band || calm) ? .358 : .351;
            const bool withinReach = articulated ? travel<=float(reach-altitude) : altitude+travel<=reach;
            require(travel >= 0 && (transfer ? (travel==0 || withinReach) :
                    travel<=.12 && (altitude<=reach || travel==0)));
            // Values on either side of the solver limit can round to .12f.
            const bool atLimit = articulated && incoming->gear && incoming->point==i && travel==.12f;
            if ((travel>.12 || atLimit) && firstOvertravel==3) firstOvertravel=i;
            pose.compression[i] = float(travel);
        }
        if (band) {
            require(std::abs(north)<=10000 && std::abs(east)<=10000);
            observed.aircraft = real();
            observed.mast = real();
            require(std::abs(observed.aircraft)<=5 && std::abs(observed.mast)<=5);
        }
        if (incoming) {
            if (incoming->gear) require(incoming->point==firstOvertravel);
            for (auto& v : incoming->velocity) v = real();
            for (auto& v : incoming->rates) v = real();
            incoming->sink = real();
            if (breakup) {
                auto& info = *incoming->contact;
                info.north = real();
                info.east = real();
                info.massKg = real();
                info.normalJ = real();
                require(std::hypot(info.north-north,info.east-east)<2 &&
                        info.ground==impact::surface(info.north,info.east));
                if (incoming->gear) require(info.north==north && info.east==east);
                if (displayed) {
                    const auto& view = *incoming->display;
                    const auto [n,e,d] = view.position;
                    require(std::hypot(info.north-n,info.east-e,d)<2 &&
                            std::abs(d+altitude+incoming->sink*(1-view.fraction)/240)<1e-10);
                }
            }
            require(unread.empty() && std::isfinite(std::hypot(incoming->velocity[0],
                    incoming->velocity[1],incoming->velocity[2])));
        }
        if (flexible) {
            strikeTick = readStrike();
            pose.broken = strikeTick != 0;
        }
        if (incoming) {
            require(incoming->fragments==(pose.broken ? 1u : 3u));
            if (kind=="restore") require(incoming->cursor==0);
            else if (!pose.broken || b==1) require(incoming->cursor==2);
            else if (same && brokenAtCheckpoint)
                require(incoming->cursor==(*brokenAtCheckpoint ? 1u : 2u));
            else require(incoming->cursor==1 || incoming->cursor==2);
        }
        if (band && !operation) {
            std::string digest;
            require((row >> digest) && digest==bandDigest && field<unsigned>(row)==0 && field<unsigned>(row)==240);
        }
    }
    require((payload.empty() || cursor==payload.size()) && (row >> std::ws).eof());

    // Same change of basis as Frames.quat_to_render. Model right, up, back map to
    // body right, negative down, negative forward. The camera tracks the CG in XZ.
    const auto [w,x,y,z] = displayed ? incoming->display->attitude : attitude;
    const auto [viewNorth,viewEast,down] = displayed ? incoming->display->position : std::array{north,east,-altitude};
    const double height = -down;
    const double matrix[3][3] = {
        {1-2*(x*x+z*z), -2*(y*z-w*x), -2*(x*y+w*z)},
        {-2*(y*z+w*x), 1-2*(x*x+y*y), 2*(x*z-w*y)},
        {-2*(x*y-w*z), 2*(x*z+w*y), 1-2*(y*y+z*z)}
    };
    pose.up = {float(matrix[1][0]),float(matrix[1][1]),float(matrix[1][2])};
    // Consume only consecutive steps of one held command. Each record still
    // passes admission. Only the last builds vertices and commits its cursor.
    if (buffered && !terminal && same && kind=="step" && strikeTick==strike) {
        const auto bytes = buffered();
        const auto newline = bytes.find('\n');
        if (newline<1023 && op<UINT64_MAX) {
            std::istringstream next{std::string(bytes.substr(0,newline))};
            std::string profile, action;
            uint64_t nextId, nr, nb, nextOp, nextTick;
            if ((next >> profile >> nextId >> nr >> nb >> nextOp >> nextTick >> action) &&
                profile==header && action=="step" && nextId==id && nr==r && nb==b &&
                nextOp==op+1 && nextTick==t+1) {
                asset.validate(pose);
                return Record::replaced;
            }
        }
    }
    std::vector<Vertex> initial;
    auto& points = operation ? model.frames.at(0) : initial;
    std::optional<PoseBounds> current;
    Fixture::Map map;
    if (breakup) {
        asset.validate(pose);
        if (articulated) incoming->articulation = pose;
        if (!layout) layout.emplace(layoutPath);
        const auto& hit = *incoming->contact;
        // Model origin in the CG-tracking view, before the optional north turn.
        WreckTransform root;
        root.rotation = {float(w),float(y),float(-z),float(-x)};
        const Coord cg{float(cx),float(cy),float(cz)};
        const double delta[]{hit.east-viewEast,.025-height,viewNorth-hit.north};
        Coord local = cg;
        for (unsigned i=0; i<3; ++i)
            for (unsigned j=0; j<3; ++j) {
                root.origin[i] -= float(matrix[i][j]*cg[j]);
                local[i] += float(matrix[j][i]*delta[j]);
            }
        const auto plan = layout->resolve(hit,pose.broken,local);
        incoming->scheduled = plan.scheduled;
        incoming->released = plan.at(double(frame)/impact::visualHz);
        // Keep the first moving frame, controls and both sides of every
        // ownership change. Only skip mesh emission when the next complete
        // packet differs solely by a consecutive age. advance() still
        // integrates every intervening contact and release at fixed cadence.
        // Limit the extra integration before returning to the window pump
        // to a group of 16 ages. A source gap can itself be larger.
        if (buffered && update && motion && frame>wreck->visualFrame && wreck->visualFrame &&
            frame-wreck->visualFrame<16 &&
            frame<impact::lastMotionFrame && id==request && nextEdit==ViewEdit::Default &&
            edit==ViewEdit::Default && incoming->released==wreck->released &&
            plan.at(double(frame+1)/impact::visualHz)==incoming->released) {
            const std::string age=" "+kind.substr(0,1)+std::to_string(frame)+" ";
            std::string next(buffer);
            const auto pos=next.find(age);
            if (pos!=std::string::npos) {
                next.replace(pos+2,age.size()-3,std::to_string(frame+1));
                next.push_back('\n');
                if (next.size()<=512 && buffered().starts_with(next)) return Record::replaced;
            }
        }
        if (update && (motion ? frame==wreck->visualFrame || wreck->launch->sleeping :
                                  incoming->released==wreck->released)) {
            // No body has moved or changed ownership in this interval.
            // The final contact window still expires on a sleeping advance.
            if (motion) WreckLayout::advance(*wreck->launch,plan,-float(height),hit.ground,frame);
            request = id;
            edit = nextEdit;
            wreck->visualFrame = frame;
            redraw = true;
            continuous = false;
            return Record::pose;
        }
        map = installWreck(*layout,asset,plan,*incoming,root,cg,float(height),northLight,shadows,
                           model,current,motion,update ? &*wreck : nullptr,topology,ground);
    } else {
        current = asset.evaluate(pose,points);
        auto transform = [&](Coord p) {
            const double a = p[0]-cx, h = p[1]-cy, d = p[2]-cz;
            auto rotate = [&](const double* v) { return float(v[0]*a + v[1]*h + v[2]*d); };
            Coord q{rotate(matrix[0]),rotate(matrix[1]),rotate(matrix[2])};
            // One fixed horizontal camera/light basis for both reciprocal
            // approaches. +X points north and +Z east in this diagnostic.
            return northLight ? Coord{-q[2],q[1],q[0]} : q;
        };
        if (current)
            for (auto& extent : *current) extent.box = extent.box.transformed(transform);
        for (auto& p : points) {
            const auto q = transform({p.x,p.y,p.z});
            p = {q[0],q[1],q[2],p.role};
        }
        if (!operation || held || pose.broken != bool(strike)) {
            auto indices = asset.indices(pose.broken);
            model.indices.assign(indices.begin(), indices.end());
            auto ranges = asset.surfaces(pose.broken);
            model.surfaces.assign(ranges.begin(),ranges.end());
        }
    }
    if (!operation) {
        model.digest = Asset::digest;
        model.frames.push_back(std::move(initial));
    }
    if (current) {
        model.previous = model.current;
        model.current = *current;
    }
    if (!operation) installedCg = {cx,cy,cz};
    soft = flexible;
    model.allowsGroundIntersection = flexible || transfer;
    crosswind = band;
    calmClub = calm;
    sites = observed;
    model.previousMap = model.map;
    model.map = map;
    if (band || calm) model.club = {viewNorth-map.origin[2],viewEast+map.origin[0],
                            northLight ? Fixture::Club::North : Fixture::Club::East,map.metres};
    strike = strikeTick;
    model.altitude = (float(height)+map.origin[1])/map.metres;
    accept();
    return Record::pose;
}

void FlightInput::report(std::ostream& output, unsigned stamp, bool compared) const {
    output << (compared ? "verified=" : "rendered=") << stamp << " input=" << request << " run=" << run << " branch=" << branch
           << " operation=" << operation << " tick=" << tick;
    if (edit!=ViewEdit::Default) output << " view_edit=" << name(edit);
    if (soft) output << " strike=" << strike;
    if (wreck) {
        output << " roster=wreck fragments=" << wreck->fragments << " cursor=" << wreck->cursor
               << " cause=" << (wreck->gear ? "gear_limit" : "hull_contact") << " point=" << wreck->point;
    }
    if (wreck && wreck->contact) {
        const auto& hit = *wreck->contact;
        output << " severity=C" << hit.level << " crossing=" << int(hit.crossing)-1
               << " scheduled=" << wreck->scheduled << " released=" << wreck->released
               << " visual_frame=" << wreck->visualFrame;
        if (wreck->display) {
            std::ostringstream view;
            view << std::setprecision(17) << " display_fraction=" << wreck->display->fraction
                 << " articulation=" << (wreck->articulation ? "live" : "prepared");
            output << view.str();
            if (wreck->launch && wreck->launch->support.mesh) output << " floor=mesh";
        }
    }
    if (withdrawn()) output << " roster=withdrawn";
    else if (crosswind) {
        std::ostringstream sample;
        sample << std::setprecision(17) << " weather_v3=" << bandDigest << " epoch_s=0 hz=240 weather_s="
               << double(tick)*(1./240) << " north_m=" << sites.north << " east_m=" << sites.east
               << " down_m=" << sites.down << " cg_wind_n=" << sites.aircraft << " mast_wind_n=" << sites.mast;
        output << sample.str();
    }
    output << std::endl;
}
} // namespace shadows::stik
