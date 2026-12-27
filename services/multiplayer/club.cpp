// MP-PUB-02a. The test launcher owns this process and its fixture directory.
#include "room.hpp"
#include <cstdlib>
#include <thread>

int main(int argc, char **argv) {
    try {
        if (argc > 2) throw std::runtime_error("Expected an optional private bind address");
        openrc::mp::QuicTransport net(true, 0, ".", argc == 2 ? argv[1] : "127.0.0.1");
        openrc::mp::club::Room trial(net, argc == 2);
        const char *timing = std::getenv("OPENRC_MP_TIMING");
        trial.trace_start = timing && std::string(timing) == "1";
        std::printf("PORT %u\n", unsigned(net.port()));
        std::printf("ORIGIN %lld\n", static_cast<long long>(trial.start));
        std::fflush(stdout);
        while (trial.poll()) std::this_thread::sleep_for(std::chrono::milliseconds(1));
        return 0;
    } catch (const std::exception &e) {
        std::fprintf(stderr, "Club trial failed: %s\n", e.what());
        return 1;
    }
}
