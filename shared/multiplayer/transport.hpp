// MP-PUB-02b. One I/O owner. No worker, timers or engine callbacks escape this object.
#pragma once
#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>

namespace openrc::mp {

inline constexpr std::size_t seat_limit = 4;

class QuicTransport {
public:
    // Every addressed room, including loopback, requires mutual TLS and
    // pinned leaf certificates. Zero selects a free server port.
    QuicTransport(bool server, std::uint16_t port, const std::string &cert_dir,
                  const std::string &address);
    // Transport tests only. Fixed localhost with server authentication.
    QuicTransport(bool server, std::uint16_t port, const std::string &cert_dir);
    ~QuicTransport();
    std::uint16_t port() const;

    // Call frequently from the same thread as all other methods. Never sleeps.
    // Slots [0, seat_limit) on a server, 0 on a client. Unused slots are neither
    // connected nor closed. A closed slot stays reserved until retired.
    void poll();
    // A handshake or a draining connection still occupies its slot.
    bool vacant(std::size_t i) const;
    bool connected(std::size_t i) const;
    bool closed(std::size_t i) const;

    // Enqueue all bytes or none. The client must open stream 0 with its first
    // control. A successful enqueue is not a peer receipt.
    bool send(std::size_t i, const std::uint8_t *data, std::size_t size, bool datagram);
    // Ask QUIC to elicit an ACK on its next paced send. Best effort.
    void request_ack(std::size_t i);
    // Provide at least 1200 bytes. Read one whole datagram or a stream chunk.
    bool receive(std::size_t i, std::uint8_t *data, std::size_t capacity,
                 std::size_t &size, bool &datagram);
    // Discard pending application writes. Keep polling to drain QUIC.
    void close(std::size_t i);
    // Server only. After clearing application state for a closed slot, allow
    // a new handshake once the old connection finishes draining.
    void retire(std::size_t i);

private:
    QuicTransport(bool server, std::uint16_t port, const std::string &cert_dir,
                  const std::string &address, bool mutual);
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

} // namespace openrc::mp
