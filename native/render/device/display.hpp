#pragma once

#include <cmath>
#include <cstdint>
#include <iomanip>
#include <ostream>
#include <sstream>
#include <stdexcept>

namespace shadows::lab {

// One output generation, one outstanding presentation. A submission fence
// provides no observation here. Only the platform can supply display time.
struct DisplaySample {
    std::uint64_t drawable;
    double hostSeconds;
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
};

} // namespace shadows::lab
