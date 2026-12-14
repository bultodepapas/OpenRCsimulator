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
// Keep event delivery alive when the producer is paused or a line is incomplete.
// Only the two POSIX lab hosts currently have a clocked producer.
class FlightPipe : private std::streambuf {
    FlightInput feed;
    lab::Pilot pilot;
    std::function<void()> pump;
    const bool direct, shadows;
    unsigned depthSource = 0;
    char chunk[65536];
    std::istream input{this};

    int_type underflow() override {
#if defined(__unix__) || defined(__APPLE__)
        for (;;) {
            if (pump) pump();
            pilot.pollWindow(bool(pump));
            pollfd fd{pilot.input(), POLLIN, 0};
            const int ready = poll(&fd, 1, 16);
            if (ready == 0 || (ready < 0 && errno == EINTR)) continue;
            if (ready < 0) throw std::runtime_error("flight pipe poll failed");
            auto n = ::read(pilot.input(), chunk, sizeof(chunk));
            if (n == 0) return traits_type::eof();
            if (n < 0 && (errno == EINTR || errno == EAGAIN)) continue;
            if (n < 0) throw std::runtime_error("flight pipe read failed");
            setg(chunk,chunk,chunk+n);
            return traits_type::to_int_type(*gptr());
        }
#else
        return traits_type::eof();
#endif
    }
public:
    explicit FlightPipe(const std::filesystem::path& path, bool northLight, bool present, bool enabled)
        : feed(path, northLight, enabled), direct(present), shadows(enabled) {
        input.exceptions(std::ios::badbit);
    }
    bool next(Fixture& model, std::function<void()> events = {}) {
#if defined(__unix__) || defined(__APPLE__)
        pump = std::move(events);
        if (direct) return feed.next(input, model, std::cout, [this] {
            return std::string_view(gptr(),size_t(egptr()-gptr()));
        });
        return feed.next(input, model, std::cout);
#else
        return feed.next(std::cin, model, std::cout);
#endif
    }
    lab::Pilot& controller() { return pilot; }
    void report(std::ostream& out, unsigned stamp) const { feed.report(out, stamp); }
    // One completed slot, fixed light, pose-relative view and immutable targets.
    // STIKR1 alone preserves every depth input. The checked path always rewrites.
    bool retainsDepth() const { return direct && depthSource && feed.reusesPose(); }
    void rendered(std::ostream& out, unsigned stamp, unsigned ranges, unsigned casterDraws,
                  unsigned eyeDraws, bool ground, unsigned groundDraws, size_t auditBytes = 0) {
        const auto writes = !shadows || retainsDepth() ? 0u : ranges;
        if ((ranges==0)!=feed.withdrawn() || eyeDraws!=ranges+1 || casterDraws!=writes || groundDraws!=(ground ? writes : 0u))
            throw std::runtime_error("incomplete direct Stik draw");
        if (feed.withdrawn()) depthSource = 0;
        if (writes) depthSource = stamp;
        out << "submitted=" << stamp << " depth_source=" << depthSource;
        if (ground) out << " ground_draws=" << groundDraws;
        out << " caster_draws=" << casterDraws << " eye_draws=" << eyeDraws
            << " color_targets=1 readback_bytes=" << auditBytes << '\n';
        feed.report(out, stamp, false);
    }
    bool reusesPose() const { return feed.reusesPose(); }
};
} // namespace shadows::stik
