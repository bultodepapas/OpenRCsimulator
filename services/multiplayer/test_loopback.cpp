// MP-PUB-02a/b. All traffic stays on loopback, including the mTLS path.
// Use the four private fixture directories prepared by test_echo.sh.
#include "transport.hpp"
#include <algorithm>
#include <array>
#include <fcntl.h>
#include <netinet/in.h>
#include <unistd.h>
#include <cerrno>
#include <chrono>
#include <cstdio>
#include <stdexcept>
#include <thread>

using openrc::mp::QuicTransport;
using namespace std::chrono_literals;

namespace {
void check(bool ok, const char *what) {
    if (!ok) throw std::runtime_error(what);
}

template<class Done>
void until(const char *phase, QuicTransport &relay, QuicTransport &a, QuicTransport &b, Done done) {
    auto end = std::chrono::steady_clock::now() + 2s;
    do {
        a.poll();
        b.poll();
        relay.poll();
        if (done()) return;
        std::this_thread::sleep_for(1ms);
    } while (std::chrono::steady_clock::now() < end);
    throw std::runtime_error(std::string("loopback timeout during ") + phase);
}
// A retired slot is neither connected nor closed while QUIC drains.
// Allow the transport's five-second deadline and one second for scheduling.
void retire_first(QuicTransport &relay, QuicTransport &peer) {
    check(!relay.vacant(0), "closed slot released before retirement");
    relay.retire(0);
    check(!relay.closed(0) && !relay.connected(0), "retired slot exposed");
    const auto end = std::chrono::steady_clock::now() + 6s;
    while (!relay.vacant(0)) {
        check(std::chrono::steady_clock::now() < end, "relay slot did not drain");
        peer.poll();
        relay.poll();
        std::this_thread::sleep_for(1ms);
    }
}

constexpr auto mutual = "127.0.0.1";

void refusal(const std::string &dir, const std::string &wrong, const std::string &missing) {
    for (const char *address : {"", "0.0.0.0", "localhost", "127.0.0.3", "127.1", "127.0.0.1 ",
                                "127.0.0.1:10", "169.254.0.1", "172.32.1.1", "192.0.2.1", "224.0.0.1",
                                "255.255.255.255", "::1", "10.0.0.256"}) {
        bool rejected = false;
        try { QuicTransport candidate(false, 1, dir, address); }
        catch (const std::runtime_error &) { rejected = true; }
        check(rejected, "accepted unsupported IPv4 address");
    }
    QuicTransport relay(true, 0, dir, mutual);
    bool rejected = false;
    try { QuicTransport candidate(false, relay.port(), missing, mutual); }
    catch (const std::runtime_error &) { rejected = true; }
    check(rejected, "client accepted missing pilot credentials");

    QuicTransport invalid(false, relay.port(), wrong, mutual), valid(false, relay.port(), dir, mutual);
    until("client certificate check", relay, invalid, valid, [&] {
        check(!relay.connected(0), "admitted unapproved pilot");
        return relay.closed(0) && relay.connected(1) && valid.connected(0);
    });
    QuicTransport duplicate(false, relay.port(), dir, mutual);
    until("duplicate pin check", relay, duplicate, valid, [&] {
        check(!relay.connected(2) && relay.connected(1), "concurrent use of one invite");
        return relay.closed(2);
    });
}

void wrong_relay_pin(const std::string &dir) {
    // Keep the relay CA, DNS name and both client credentials valid. Only
    // pilot 1's expected relay leaf is wrong, even over localhost.
    QuicTransport relay(true, 0, dir, mutual);
    QuicTransport wrong(false, relay.port(), dir + "/wrong-relay", mutual);
    QuicTransport valid(false, relay.port(), dir + "/pilot2", mutual);
    until("relay certificate pin check", relay, wrong, valid, [&] {
        check(!wrong.connected(0), "client accepted an unpinned relay");
        return wrong.closed(0) && valid.connected(0) && relay.connected(1);
    });
}

// The default client does not offer a certificate. A local UDP forwarder
// carries its unchanged handshake to the mTLS relay, independently exercising
// the server's certificate requirement without a test bypass in the transport.
void anonymous_handshake(const std::string &dir) {
    QuicTransport relay(true, 0, dir, mutual);
    struct Socket {
        int fd = socket(AF_INET, SOCK_DGRAM, 0);
        ~Socket() { if (fd >= 0) close(fd); }
    } proxy;
    sockaddr_in via{};
    via.sin_family = AF_INET;
    via.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t len = sizeof(via);
    check(proxy.fd >= 0 && fcntl(proxy.fd, F_SETFL, O_NONBLOCK) == 0 &&
          fcntl(proxy.fd, F_SETFD, FD_CLOEXEC) == 0 && bind(proxy.fd, reinterpret_cast<sockaddr *>(&via), len) == 0 &&
          getsockname(proxy.fd, reinterpret_cast<sockaddr *>(&via), &len) == 0, "proxy bind");
    QuicTransport anonymous(false, ntohs(via.sin_port), dir);
    auto forward = [&](bool to_relay, const std::uint8_t *bytes, ssize_t n) {
        sockaddr_in target{};
        target.sin_family = AF_INET;
        target.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        target.sin_port = htons(to_relay ? relay.port() : anonymous.port());
        check(sendto(proxy.fd, bytes, n, 0, reinterpret_cast<sockaddr *>(&target), sizeof(target)) == n,
              "proxy send");
    };
    const auto end = std::chrono::steady_clock::now() + 2s;
    std::array<std::uint8_t, 1200> initial{}, bytes{};
    bool captured = false, client_verified = false;
    while (!relay.closed(0)) {
        check(std::chrono::steady_clock::now() < end, "anonymous handshake did not close");
        anonymous.poll();
        client_verified |= anonymous.connected(0);
        relay.poll();
        check(!relay.connected(0), "relay accepted anonymous TLS peer");
        sockaddr_in from{};
        auto n = recvfrom(proxy.fd, bytes.data(), bytes.size(), 0, reinterpret_cast<sockaddr *>(&from), &len);
        if (n < 0 && errno == EAGAIN) {
            std::this_thread::sleep_for(1ms);
            continue;
        }
        check(n > 0, "proxy receive");
        if (!captured) {
            check(n == ssize_t(initial.size()), "missing initial");
            captured = true;
            initial = bytes;
        }
        forward(ntohs(from.sin_port) == anonymous.port(), bytes.data(), n);
    }
    check(captured && client_verified, "anonymous client did not authenticate relay");
    retire_first(relay, anonymous);
    // A replayed Initial from the old source must not claim the freed slot.
    forward(true, initial.data(), initial.size());
    relay.poll();
    check(relay.vacant(0), "replayed Initial reclaimed retired slot");
    QuicTransport fresh(false, relay.port(), dir, mutual);
    until("replacement after anonymous client", relay, fresh, anonymous, [&] { return fresh.connected(0) && relay.connected(0); });
    check(!relay.connected(1), "replayed Initial displaced replacement");
}

void mutual_echo(const std::string &dir) {
    QuicTransport relay(true, 0, dir, mutual);
    QuicTransport a(false, relay.port(), dir, mutual), b(false, relay.port(), dir + "/pilot2", mutual);
    until("mutual handshake", relay, a, b, [&] {
        return relay.connected(0) && relay.connected(1) && a.connected(0) && b.connected(0);
    });
    std::array<std::uint8_t, 1200> buf{};
    const std::uint8_t first = 1, second = 2;
    check(a.send(0, &first, 1, false) && b.send(0, &second, 1, false), "two mutual TLS streams");
    std::size_t n = 0;
    bool datagram = false;
    std::array<bool, 2> seen{};
    until("mutual transfer", relay, a, b, [&] {
        for (std::size_t i = 0; i < seen.size(); ++i) {
            if (!relay.receive(i, buf.data(), buf.size(), n, datagram)) continue;
            check(!datagram && n == 1 && buf[0] == i + 1, "mutual TLS slot binding");
            seen[i] = true;
        }
        return seen[0] && seen[1];
    });
    // Fill both remaining seats before retiring the first one. That way
    // the replacement must acquire that exact slot once QUIC drains.
    QuicTransport c(false, relay.port(), dir + "/pilot3", mutual), d(false, relay.port(), dir + "/pilot4", mutual);
    until("full room", relay, c, d, [&] {
        return relay.connected(2) && relay.connected(3) && c.connected(0) && d.connected(0);
    });
    const std::uint8_t third = 3, fourth = 4;
    check(c.send(0, &third, 1, false) && d.send(0, &fourth, 1, false), "additional pilot streams");
    seen.fill(false);
    until("additional streams", relay, c, d, [&] {
        for (std::size_t i = 0; i < seen.size(); ++i) {
            if (!relay.receive(i + 2, buf.data(), buf.size(), n, datagram)) continue;
            check(!datagram && n == 1 && buf[0] == i + 3, "additional pilot isolation");
            seen[i] = true;
        }
        return seen[0] && seen[1];
    });
    a.close(0);
    until("mutual close", relay, a, b, [&] { return relay.closed(0); });
    retire_first(relay, b);
    QuicTransport replacement(false, relay.port(), dir, mutual);
    until("mutual slot reuse", relay, replacement, b, [&] {
        return relay.connected(0) && replacement.connected(0) && relay.connected(1);
    });
    check(!relay.receive(0, buf.data(), buf.size(), n, datagram), "old application bytes crossed slot reuse");
    check(b.send(0, &second, 1, true), "surviving pilot after retirement");
    until("survivor transfer", relay, replacement, b, [&] { return relay.receive(1, buf.data(), buf.size(), n, datagram); });
    check(datagram && n == 1 && buf[0] == second, "peer rebound on slot reuse");
}

} // namespace

int main(int argc, char **argv) try {
    check(argc == 5, "expected fixture, wrong CA, wrong pilot and missing pilot directories");
    refusal(argv[1], argv[3], argv[4]);
    wrong_relay_pin(argv[1]);
    anonymous_handshake(argv[1]);
    mutual_echo(argv[1]);
    QuicTransport relay(true, 0, argv[1]);
    QuicTransport a(false, relay.port(), argv[1]), b(false, relay.port(), argv[1]);
    check(relay.port() && a.port() != b.port() && !relay.closed(0) && !relay.connected(1), "initial slots");
    std::array<std::uint8_t, 64 * 1024> controls{};
    for (std::size_t i = 0; i < controls.size(); ++i) controls[i] = i % 251;
    check(!a.send(0, controls.data(), 64, true), "early data");
    until("handshake", relay, a, b, [&] {
        return relay.connected(0) && relay.connected(1) && a.connected(0) && b.connected(0);
    });
    auto transfer_start = std::chrono::steady_clock::now();
    check(a.send(0, controls.data(), controls.size(), false) &&
          !a.send(0, controls.data(), 1, false), "bounded stream");
    check(!b.send(0, controls.data(), 977, true) && b.send(0, controls.data(), 976, true) &&
          !b.send(0, controls.data(), 64, true), "bounded DATAGRAM");
    std::array<std::uint8_t, 1200> buffer{};
    std::size_t size = 0, total = 0;
    bool datagram = false, received = false;
    until("stream and datagram transfer", relay, a, b, [&] {
        while (relay.receive(0, buffer.data(), buffer.size(), size, datagram)) {
            check(!datagram && total + size <= controls.size() &&
                  std::equal(buffer.begin(), buffer.begin() + size, controls.begin() + total), "stream bytes");
            total += size;
        }
        if (relay.receive(1, buffer.data(), buffer.size(), size, datagram)) {
            check(datagram && size == 976 && std::equal(buffer.begin(), buffer.begin() + size, controls.begin()),
                  "peer isolation");
            received = true;
        }
        return received && total == controls.size();
    });
    const auto elapsed = std::chrono::steady_clock::now() - transfer_start;
#ifdef __APPLE__
    // At least 55 UDP packets are required even ignoring QUIC headers.
    check(elapsed >= 54ms, "Darwin transfer exceeded the trial pacing ceiling");
#endif
    std::printf("MP-PUB loopback stream %zu bytes in %lld us\n", total,
                static_cast<long long>(std::chrono::duration_cast<std::chrono::microseconds>(elapsed).count()));
    a.close(0);
    until("close", relay, a, b, [&] { return relay.closed(0); });
    check(!a.send(0, controls.data(), 1, false) && !relay.connected(0) && relay.connected(1), "local close");
    QuicTransport extra(false, relay.port(), argv[1]);
    check(relay.send(1, controls.data(), 64, true), "surviving peer");
    until("survivor datagram", relay, extra, b, [&] { return b.receive(0, buffer.data(), buffer.size(), size, datagram); });
    until("new slot", relay, extra, b, [&] { return extra.connected(0) && relay.connected(2); });
    check(datagram && size == 64 && relay.closed(0), "unretired slot reused");
    relay.close(1);
    until("relay close", relay, extra, b, [&] { return b.closed(0); });

    QuicTransport fresh(true, 0, argv[1]), rejected(false, fresh.port(), argv[2]), valid(false, fresh.port(), argv[1]);
    until("wrong CA check", fresh, rejected, valid, [&] {
        check(!rejected.connected(0) && !fresh.connected(0), "accepted wrong CA");
        return rejected.closed(0) && fresh.connected(1) && valid.connected(0);
    });
    QuicTransport silent(true, 0, argv[1]), blocked(false, silent.port(), argv[1]);
    // Leave the destination bound and unpolled. No ICMP error or immediate
    // refusal can stand in for the handshake timeout.
    auto deadline = std::chrono::steady_clock::now() + 6s;
    while (!blocked.closed(0)) {
        check(!blocked.connected(0) && std::chrono::steady_clock::now() < deadline, "handshake timeout");
        blocked.poll();
        std::this_thread::sleep_for(2ms);
    }
    std::puts("MP-PUB-02a transport PASS. MP-PUB-02b mutual TLS, pins and slot reuse PASS. "
              "Peer isolation, backpressure, close, invalid CA and timeout.");
    return 0;
} catch (const std::exception &error) {
    std::fprintf(stderr, "MP-PUB-02a/b transport FAIL. %s\n", error.what());
    return 1;
}
