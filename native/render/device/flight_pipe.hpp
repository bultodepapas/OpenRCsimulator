#pragma once
#include "stik_stream.hpp"
#include "../../apps/shadow_lab/pilot.hpp"
#include <functional>
#include <iostream>
#include <stdexcept>
#if defined(__unix__) || defined(__APPLE__)
#include <cerrno>
#include <poll.h>
#include <unistd.h>
#endif

namespace shadows::stik {
inline WreckGround flightSupport(std::string_view mode) {
    return mode=="flight-mesh" || mode=="flight-off-mesh" || mode=="flight-low-mesh-north"
        ? WreckGround::PosedMesh : WreckGround::PreparedBox;
}

// Keep event delivery alive when the producer is paused or a line is incomplete.
class FlightPipe : private std::streambuf {
    FlightInput feed;
    lab::Pilot pilot;
    std::function<void()> pump;
    const bool coalesce, shadows;
    // One draw per accepted pose in this viewer. The submission stamp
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
                        bool motion = true, WreckGround support = WreckGround::PreparedBox)
        : feed(path, northLight, enabled, motion, support), coalesce(allowCoalescing), shadows(enabled) {
        input.exceptions(std::ios::badbit);
    }
    bool next(Fixture& model, std::function<void()> events = {}) {
        if (!readPose(model,std::move(events))) return false;
        if (++issued>UINT32_MAX) throw std::runtime_error("flight submission stamp exhausted");
        completed = false;
        if (!feed.reusesPose()) depthSource = 0;
        return true;
    }
    lab::Pilot& controller() { return pilot; }
    void report(std::ostream& out, unsigned stamp) {
        if (completed || stamp!=issued) throw std::runtime_error("unexpected checked flight stamp");
        completed = true;
        feed.report(out,stamp);
    }
    // One completed slot, fixed light, pose-relative view and immutable targets.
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
