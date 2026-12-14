#pragma once

#include <chrono>
#include <cmath>
#include <cstdint>
#include <future>
#include <iomanip>
#include <ostream>
#include <sstream>
#include <stdexcept>

namespace shadows::lab {

// Confirm a single output generation in submission order. A submission fence
// provides no observation here. Only the platform can supply display time.
struct DisplaySample {
    std::uint64_t drawable;
    double hostSeconds;
};

// Check arrival time even if the consumer was occupied when feedback arrived.
struct DisplayReceipt {
    using Clock=std::chrono::steady_clock;
    struct Arrival {
        DisplaySample sample;
        Clock::time_point received;
    };
    std::future<Arrival> ready;
    Clock::time_point deadline;

    bool available(Clock::time_point now) const {
        if (ready.wait_for(std::chrono::seconds(0))==std::future_status::ready) return true;
        if (now>=deadline) throw std::runtime_error("presentation callback timeout");
        return false;
    }
    DisplaySample take() {
        if (!available(Clock::now())) throw std::runtime_error("missing presentation callback");
        const auto arrival=ready.get();
        if (arrival.received>deadline) throw std::runtime_error("presentation callback timeout");
        return arrival.sample;
    }
};

class DisplayOrder {
    std::uint64_t lastStamp = 0;
    DisplaySample last{};
public:
    void start(std::uint64_t expected, DisplaySample shown) {
        if (lastStamp || last.hostSeconds || shown.drawable!=expected ||
            !(std::isfinite(shown.hostSeconds) && shown.hostSeconds>0))
            throw std::runtime_error("invalid startup presentation");
        last = shown;
    }
    void confirm(std::ostream& out, std::uint64_t stamp, std::uint64_t expected, DisplaySample sample) {
        if (!stamp || stamp != lastStamp+1 || sample.drawable != expected ||
            (last.hostSeconds && sample.drawable <= last.drawable))
            throw std::runtime_error("wrong display identity");
        if (!std::isfinite(sample.hostSeconds) || sample.hostSeconds <= last.hostSeconds)
            throw std::runtime_error("missing or regressed display time");
        std::ostringstream row;
        row << "presented=" << stamp << " drawable=" << sample.drawable
            << " host_seconds=" << std::setprecision(17) << sample.hostSeconds;
        if (!(out << row.str() << std::endl)) throw std::runtime_error("display report failure");
        lastStamp = stamp;
        last = sample;
    }
    // An idle surface can discard several drawables before it resumes.
    // Retire only the drawable. Keep the pending stamp and last display time.
    void discard(std::ostream& out, std::uint64_t stamp, std::uint64_t expected, DisplaySample sample) {
        if (!last.hostSeconds || stamp!=lastStamp+1 || !stamp || sample.drawable!=expected ||
            sample.drawable<=last.drawable || sample.hostSeconds!=0)
            throw std::runtime_error("invalid discarded drawable");
        if (!(out << "unpresented=" << stamp << " drawable=" << sample.drawable
                  << " host_seconds=0" << std::endl))
            throw std::runtime_error("display report failure");
        last.drawable=sample.drawable;
    }
};

} // namespace shadows::lab
