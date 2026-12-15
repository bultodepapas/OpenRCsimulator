#pragma once
#include <chrono>
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace shadows::session {
#ifdef _WIN32
// A shared monotonic epoch for dispatch, sampling and expiry. The MinGW
// steady_clock epoch differs from the Windows performance counter.
struct Clock {
    using duration = std::chrono::nanoseconds;
    using rep = duration::rep;
    using period = duration::period;
    using time_point = std::chrono::time_point<Clock>;
    static constexpr bool is_steady = true;

    static time_point now() noexcept {
        static const auto hz = [] {
            LARGE_INTEGER frequency;
            QueryPerformanceFrequency(&frequency);
            return frequency.QuadPart;
        }();
        LARGE_INTEGER sample;
        QueryPerformanceCounter(&sample);
        const auto ticks = sample.QuadPart;
        // Split first to avoid overflowing a nanosecond product at long uptimes.
        return time_point(std::chrono::seconds(ticks/hz) + duration((ticks%hz)*1'000'000'000/hz));
    }
};
#else
using Clock = std::chrono::steady_clock;
#endif
} // namespace shadows::session
