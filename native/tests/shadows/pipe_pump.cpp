// The driver sends the next bytes only when the window pump runs.
#include "../../render/device/flight_pipe.hpp"

int main(int argc,char **argv) try {
    if (argc!=2) return 2;
    shadows::stik::FlightPipe pipe(argv[1],false,true,true);
    shadows::stik::Fixture model;
    unsigned pulses = 0;
    auto pump = [&] { std::cout << "pump " << ++pulses << std::endl; };
    if (!pipe.next(model,pump)) return 1;
    std::cout << "accepted" << std::endl;
    if (pipe.next(model,pump)) return 1;
    return 0;
} catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
}
