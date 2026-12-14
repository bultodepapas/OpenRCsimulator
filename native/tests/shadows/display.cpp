#include "../../render/device/display.hpp"
#include <iostream>
#include <limits>
#include <sstream>
#include <stdexcept>

using namespace shadows::lab;

int main() try {
    using Clock=DisplayReceipt::Clock;
    const auto deadline=Clock::time_point{}+std::chrono::seconds(3);
    std::promise<DisplayReceipt::Arrival> first,second;
    DisplayReceipt a{first.get_future(),deadline}, b{second.get_future(),deadline};
    auto fails=[](auto check) {
        try { check(); }
        catch (const std::runtime_error&) { return; }
        throw std::runtime_error("missed display deadline");
    };
    second.set_value({{2,1.5},deadline+Clock::duration(1)});
    if (a.available(deadline-Clock::duration(1)) || !b.available(deadline))
        throw std::runtime_error("wrong pending display");
    fails([&]{ a.available(deadline); });
    fails([&]{ b.take(); });
    first.set_value({{1,1.25},deadline});
    if (a.take().drawable!=1) throw std::runtime_error("lost on-time callback");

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
    output.str("");
    fails([&]{ screen.discard(output,2,2,{2,0}); });
    fails([&]{ screen.discard(output,2,3,{4,0}); });
    fails([&]{ screen.discard(output,3,3,{3,0}); });
    fails([&]{ screen.discard(output,2,3,{3,11.}); });
    screen.discard(output,2,3,{3,0});
    reject(2,3,{3,12.});
    reject(2,4,{4,10.});
    reject(3,4,{4,12.});
    screen.discard(output,2,4,{4,0.});
    reject(2,5,{5,11.});
    screen.confirm(output,2,5,{5,13.});
    if (output.str()!="unpresented=2 drawable=3 host_seconds=0\nunpresented=2 drawable=4 host_seconds=0\npresented=2 drawable=5 host_seconds=13\n")
        throw std::runtime_error("discard reported as display");
    std::cout << "PASS synthetic display identity, gaps and host ordering\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
