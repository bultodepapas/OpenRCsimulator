#pragma once
#include "stik_stream.hpp"
#include "station.hpp"
#include "../../apps/shadow_lab/pilot.hpp"
#include <algorithm>
#include <cmath>
#include <functional>
#include <iostream>
#include <numbers>
#include <stdexcept>
#if defined(__unix__) || defined(__APPLE__)
#include <cerrno>
#include <poll.h>
#include <unistd.h>
#endif

namespace shadows::stik {
inline WreckGround flightSupport(std::string_view mode) {
    return mode=="flight-mesh" || mode=="flight-off-mesh" || mode=="flight-contact-mesh" ||
           lab::stationMode(mode) || mode=="flight-low-mesh-north"
        ? WreckGround::PosedMesh : WreckGround::PreparedBox;
}

// Keep event delivery alive when the producer is paused or a line is incomplete.
class FlightPipe : private std::streambuf {
    FlightInput feed;
    lab::Pilot pilot;
    std::function<void()> pump;
    const bool coalesce, shadows, lowSun, sideView, station, stationDetail, stationAA;
    const int elevation;
    Fixture::Camera current{};
    Fixture::Camera camera(const Fixture& model) const {
        const float h=model.altitude;
        const auto edit = feed.viewEdit();
        const bool wide = edit==ViewEdit::Wide || edit==ViewEdit::WideHigh;
        const bool high = edit==ViewEdit::High || edit==ViewEdit::WideHigh;
        if (station) {
            const auto& site=model.club;
            if (site.x==Fixture::Club::None)
                throw std::runtime_error("expected Club station input");
            // World-up roll, Club NED origin and the final displayed centre.
            // Use physical metres for FOV even after a wreck tile grows.
            const bool north=site.x==Fixture::Club::North;
            const double x=north ? site.north : site.east;
            const double z=north ? site.east : -site.north;
            const double ground=std::hypot(x,z);
            const double up=1.7-double(h)*site.metres;
            const double range=std::hypot(ground,up);
            if (!(ground>.001 && range>=4*site.metres))
                throw std::runtime_error("unsupported close or vertical Club view");
            const double base=2*range*std::tan(25*std::numbers::pi/180);
            const double height=wide ? base : std::clamp(1.524*1080/30,
                2*range*std::tan(3*std::numbers::pi/180),base);
            const int degrees=high ? 60 : (elevation ? elevation : 45);
            const double angle=degrees*std::numbers::pi/180;
            return {degrees==90 ? 0.f : float(std::cos(angle)),float(std::sin(angle)),0,
                    float(height*lab::outputWidth/lab::outputHeight/site.metres),0,
                    float(range/site.metres),float(-x/ground),float(-z/ground),
                    float(up/range),float(ground/range),stationDetail};
        }
        if (lowSun && !high) {
            // Keep the projected separation bounded at grazing incidence.
            constexpr float x=.9961947f, y=.08715574f, k=1.6f*y;
            return {x,y,-.8f*h/std::hypot(h,k),wide ? 7.5f : 6.f,(x*h-y*k)/(y*h+x*k)};
        }
        // Ease away from the beam during final approach so that the
        // aircraft does not hide its shadow during a bounce.
        constexpr float diagonal = .70710678f;
        const float x = high ? .5f : diagonal, y = high ? .8660254f : diagonal;
        const float t = std::clamp((h-.35f)/1.75f,0.f,1.f);
        // Inspect the wheels from the shadow side at ~15 degrees above
        // the runway. Return to the tracking view at approach height.
        const float slope = std::lerp(sideView ? -3.75f : -.65f,.96f*(x/y),t*t*(3-2*t));
        return {x,y,-.5f*(x/y-slope)*h/std::hypot(1.f,slope),wide ? 6.f : 4.8f,slope};
    }
    // One receipt per accepted pose in this viewer. The submission stamp
    // never resets at a branch boundary, even for a same-tick redraw.
    std::uint64_t issued = 0;
    bool completed = true;
    unsigned depthSource = 0;
    char chunk[65536];
    std::istream input{this};

    int_type underflow() override {
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
        for (;;) {
            if (pump) pump();
            pilot.pollWindow(bool(pump));
#ifdef _WIN32
            const int n = lab::readPoses(pilot.input(),chunk,sizeof(chunk),16);
            if (n<0) continue;
            if (!n) return traits_type::eof();
#else
            pollfd fd{pilot.input(), POLLIN, 0};
            const int ready = poll(&fd, 1, 16);
            if (ready == 0 || (ready < 0 && errno == EINTR)) continue;
            if (ready < 0) throw std::runtime_error("flight pipe poll failed");
            auto n = ::read(pilot.input(), chunk, sizeof(chunk));
            if (n == 0) return traits_type::eof();
            if (n < 0 && (errno == EINTR || errno == EAGAIN)) continue;
            if (n < 0) throw std::runtime_error("flight pipe read failed");
#endif
            setg(chunk,chunk,chunk+n);
            return traits_type::to_int_type(*gptr());
        }
#else
        return traits_type::eof();
#endif
    }
    bool readPose(Fixture& model, std::function<void()> events) {
#ifdef _WIN32
        // Preserve redirected tape files, but never block on a console.
        if (!pilot.enabled() && GetFileType(pilot.input())==FILE_TYPE_DISK)
            return feed.next(std::cin, model, std::cout);
#endif
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
        pump = std::move(events);
        if (coalesce) return feed.next(input, model, std::cout, [this] {
            return std::string_view(gptr(),size_t(egptr()-gptr()));
        });
        return feed.next(input, model, std::cout);
#else
        return feed.next(std::cin, model, std::cout);
#endif
    }
public:
    explicit FlightPipe(const std::filesystem::path& path, bool northLight, bool allowCoalescing, bool enabled,
                        bool motion = true, WreckGround support = WreckGround::PreparedBox, std::string_view mode = {})
        : feed(path, northLight, enabled, motion, support), coalesce(allowCoalescing), shadows(enabled),
          lowSun(mode.starts_with("flight-low")), sideView(mode.starts_with("flight-contact-side")),
          station(lab::stationMode(mode)), stationDetail(mode=="flight-station-detail-north"),
          stationAA(lab::stationAA(mode)), elevation(lab::stationSun(mode)) {
        input.exceptions(std::ios::badbit);
    }
    bool next(Fixture& model, std::function<void()> events = {}) {
        if (!readPose(model,std::move(events))) return false;
        if (++issued>UINT32_MAX) throw std::runtime_error("flight submission stamp exhausted");
        completed = false;
        auto next = camera(model);
        if (stationAA || stationDetail) {
            // Use identical visible vertices even when Off skips caster bounds.
            stik::Box bounds;
            for (const auto& p:model.frames.at(0)) bounds.include({p.x,p.y,p.z});
            next.grid=lab::stationRate(next,bounds);
            if (stationDetail) next.width/=float(next.grid);
        }
        // A paused camera edit keeps the mesh but changes the projected
        // runway. A changed light also invalidates the aircraft map.
        if (!feed.reusesPose() || next!=current) depthSource = 0;
        model.camera = current = next;
        pilot.poseReady();
        return true;
    }
    lab::Pilot& controller() { return pilot; }
    void armPilot() {
        pilot.afterFrame(feed.requestId(),feed.impact() ? feed.impact()->visualFrame : 0);
    }
    // A grouped audit reports the pose only after its last comparison.
    void report(std::ostream& out, unsigned stamp, unsigned views = 1) {
        if (completed || !views || stamp!=issued*views) throw std::runtime_error("unexpected checked flight stamp");
        completed = true;
        feed.report(out,stamp);
    }
    // One completed slot, sealed light and view, immutable targets.
    // Only identical holds preserve every depth input. The checked path always rewrites.
    // Only rendered() can establish a direct depth source. A direct audit
    // keeps this reuse rule even though it must consume every input.
    bool retainsDepth() const { return depthSource && feed.reusesPose(); }
    [[nodiscard]] bool rendered(std::ostream& out, unsigned stamp, unsigned ranges, unsigned casterDraws,
                                unsigned eyeDraws, bool ground, unsigned groundDraws, size_t auditBytes = 0) {
        // A delayed notification cannot publish a receipt for the new pose
        // or install its old depth as the source of the next held redraw.
        if (completed || stamp!=issued) return false;
        const auto writes = !shadows || retainsDepth() ? 0u : ranges;
        if ((ranges==0)!=feed.withdrawn() || eyeDraws!=ranges+1 || casterDraws!=writes || groundDraws!=(ground ? writes : 0u))
            throw std::runtime_error("incomplete direct Stik draw");
        completed = true;
        if (writes) depthSource = stamp;
        pilot.reportFrame(out,stamp);
        out << "submitted=" << stamp << " depth_source=" << depthSource;
        if (ground) out << " ground_draws=" << groundDraws;
        out << " caster_draws=" << casterDraws << " eye_draws=" << eyeDraws
            << " color_targets=1 readback_bytes=" << auditBytes << '\n';
        feed.report(out, stamp, false);
        return true;
    }
    bool rebuildMesh() const { return feed.rebuildMesh(); }
    bool reusesPose() const { return feed.reusesPose(); }
};
} // namespace shadows::stik
