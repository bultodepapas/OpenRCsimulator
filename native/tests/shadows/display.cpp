#include "../../render/device/display.hpp"
#include <iostream>
#include <limits>
#include <sstream>
#include <stdexcept>

using namespace shadows::lab;

int main() try {
    DisplayOrder screen;
    std::ostringstream output;
    auto reject = [&](unsigned stamp, unsigned expected, DisplaySample sample) {
        const auto before = output.str();
        try { screen.confirm(output, stamp, expected, sample); }
        catch (const std::runtime_error&) {
            if (output.str() == before) return;
        }
        throw std::runtime_error("invalid display proof escaped");
    };
    reject(1, 0, {0, 0});
    reject(1, 0, {0, std::numeric_limits<double>::quiet_NaN()});
    reject(1, 0, {0, std::numeric_limits<double>::infinity()});
    screen.confirm(output, 1, 0, {0, 2.5});
    reject(2, 1, {1, 2.5});
    reject(2, 1, {1, 2.25});
    reject(2, 1, {0, 2.75});
    reject(2, 0, {0, 2.75});
    reject(1, 1, {1, 2.75});
    reject(3, 1, {1, 2.75});
    screen.confirm(output, 2, 3, {3, 2.75});
    reject(3, 1, {1, 3.0});
    if (output.str() != "presented=1 drawable=0 host_seconds=2.5\npresented=2 drawable=3 host_seconds=2.75\n")
        throw std::runtime_error("wrong display join");
    screen = {};
    for (DisplaySample invalid : {DisplaySample{1,0}, DisplaySample{2,1.5}}) {
        try { screen.start(1, invalid); }
        catch (const std::runtime_error&) { continue; }
        throw std::runtime_error("accepted invalid startup");
    }
    screen.start(1,{1,10.});
    reject(1,1,{1,11.});
    reject(1,2,{2,10.});
    screen.confirm(output,1,2,{2,11.});
    std::cout << "PASS synthetic display identity, gaps and host ordering\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
