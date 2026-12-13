#pragma once
#include "stik_stream.hpp"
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
    std::function<void()> pump;
    const bool direct;
    char chunk[65536];
    std::istream input{this};

    int_type underflow() override {
#if defined(__unix__) || defined(__APPLE__)
        for (;;) {
            if (pump) pump();
            pollfd fd{STDIN_FILENO, POLLIN, 0};
            const int ready = poll(&fd, 1, 16);
            if (ready == 0 || (ready < 0 && errno == EINTR)) continue;
            if (ready < 0) throw std::runtime_error("flight pipe poll failed");
            auto n = ::read(STDIN_FILENO, chunk, sizeof(chunk));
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
    explicit FlightPipe(const std::filesystem::path& path, bool northLight, bool present)
        : feed(path, northLight), direct(present) {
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
    void report(std::ostream& out, unsigned stamp) const { feed.report(out, stamp); }
    void rendered(std::ostream& out, unsigned stamp, unsigned casterDraws, unsigned eyeDraws, unsigned groundDraws) const {
        if (casterDraws==0 || eyeDraws!=casterDraws+1)
            throw std::runtime_error("incomplete direct Stik draw");
        out << "submitted=" << stamp;
        if (groundDraws) out << " ground_draws=" << groundDraws;
        out << " caster_draws=" << casterDraws << " eye_draws=" << eyeDraws
            << " color_targets=1 readback_bytes=0\n";
        feed.report(out, stamp, false);
    }
    bool reusesPose() const { return feed.reusesPose(); }
};
} // namespace shadows::stik
