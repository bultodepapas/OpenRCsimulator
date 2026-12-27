// MP-PUB-02b. Exercise the Windows DLL and the actual invitation-to-UDP path
// with a disposable trial_credentials.sh fixture. No relay is exposed off-host.
#include "invitation.hpp"
#include "transport.hpp"

#include <array>
#include <chrono>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <memory>
#include <thread>

using openrc::mp::Invitation;
using openrc::mp::QuicTransport;
namespace fs = std::filesystem;
using namespace std::chrono_literals;

namespace {
constexpr auto local = "127.0.0.1";

void check(bool ok, const char *what) {
    if (!ok) throw std::runtime_error(what);
}

template <class Done>
void wait_for(QuicTransport &relay, QuicTransport &pilot, const char *what, Done done) {
    const auto end = std::chrono::steady_clock::now() + 6s;
    do {
        pilot.poll();
        relay.poll();
        if (done()) return;
        std::this_thread::sleep_for(1ms);
    } while (std::chrono::steady_clock::now() < end);
    throw std::runtime_error(what);
}

void run(const fs::path &root, bool wrong_pin) {
    QuicTransport relay(true, 0, root.u8string(), local);
    std::array<std::unique_ptr<QuicTransport>, openrc::mp::seat_limit> pilots;
    // Connect in order so the relay slot is known. Keep every earlier client
    // alive while opening the next one, then check traffic with all seats full.
    for (std::size_t i = 0; i < pilots.size(); ++i) {
        auto folder = root / ("pilot" + std::to_string(i + 1));
        {
            std::ofstream endpoint(folder / "endpoint", std::ios::binary);
            endpoint << local << '\n' << relay.port() << '\n';
            check(bool(endpoint), "writing temporary endpoint");
        }
        Invitation invite(folder.u8string(), root.u8string());
        if (wrong_pin) {
            // All credentials are valid except the expected server leaf.
            fs::copy_file(root / "pilot.der", fs::u8path(invite.credentials) / "server.der",
                          fs::copy_options::overwrite_existing);
        }
        pilots[i] = std::make_unique<QuicTransport>(false, invite.port, invite.credentials, invite.address);
        auto &pilot = *pilots[i];
        if (wrong_pin) {
            wait_for(relay, pilot, "wrong pin timeout", [&] {
                check(!pilot.connected(0), "accepted an unpinned relay");
                return pilot.closed(0);
            });
            return;
        }
        wait_for(relay, pilot, "mutual TLS timeout", [&] { return relay.connected(i) && pilot.connected(0); });
    }
    for (std::size_t i = 0; i < pilots.size(); ++i) {
        auto &pilot = *pilots[i];
        std::array<std::uint8_t, 1200> packet{};
        std::size_t size = 0;
        bool datagram = false;
        const std::uint8_t control = 41 + i, movement = 51 + i;
        check(pilot.send(0, &control, 1, false), "stream enqueue");
        wait_for(relay, pilot, "control timeout", [&] {
            return relay.receive(i, packet.data(), packet.size(), size, datagram);
        });
        check(!datagram && size == 1 && packet[0] == control, "unexpected control");
        check(relay.send(i, &movement, 1, true), "datagram enqueue");
        wait_for(relay, pilot, "motion timeout", [&] {
            return pilot.receive(0, packet.data(), packet.size(), size, datagram);
        });
        check(datagram && size == 1 && packet[0] == movement, "unexpected motion");
    }
    for (std::size_t i = 0; i < pilots.size(); ++i) {
        auto &pilot = *pilots[i];
        pilot.close(0);
        wait_for(relay, pilot, "close timeout", [&] { return relay.closed(i); });
    }
}
} // namespace

int main(int argc, char **argv) try {
    check(argc == 2, "expected a private fixture directory");
    run(argv[1], false);
    run(argv[1], true);
    std::puts("MP-PUB Windows loopback PASS. Four pilots, mutual TLS, stream, DATAGRAM, close and wrong pin.");
    return 0;
} catch (const std::exception &error) {
    std::fprintf(stderr, "MP-PUB Windows loopback FAIL. %s\n", error.what());
    return 1;
}
