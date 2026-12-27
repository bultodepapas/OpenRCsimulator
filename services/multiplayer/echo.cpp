// MP-PUB-00b. Two fixed loopback endpoints in one process, no game or room state.
#include "test_capture.hpp"
#include "lifecycle.hpp"
#include <fstream>
#include <cmath>
#include "quic_config.hpp"
#include <netinet/in.h>
#include <poll.h>
#include <fcntl.h>
#include <sys/random.h>
#include <unistd.h>

#include <array>
#include <chrono>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <string_view>

namespace {
using namespace std::chrono_literals;
namespace mp = openrc::mp;
using Clock = std::chrono::steady_clock;
constexpr std::string_view protocol = "openrc-flight/1";
constexpr auto server_name = "relay.openrc.test";
constexpr size_t udp_size = 1200;

void require(bool condition, const char *message) {
    if (!condition) throw std::runtime_error(message);
}

struct Endpoint {
    sockaddr_in address{};
    int fd = -1;
    std::unique_ptr<quiche_config, decltype(&quiche_config_free)> config{
        openrc_quiche_config_new(QUICHE_PROTOCOL_VERSION), quiche_config_free};
    std::unique_ptr<quiche_conn, decltype(&quiche_conn_free)> connection{nullptr, quiche_conn_free};

    sockaddr *local() { return reinterpret_cast<sockaddr *>(&address); }
    quiche_conn *conn() { return connection.get(); }
    ~Endpoint() { if (fd >= 0) close(fd); }

    void bind_local(bool datagrams) {
        fd = socket(AF_INET, SOCK_DGRAM, 0);
        require(fd >= 0 && fcntl(fd, F_SETFL, O_NONBLOCK) == 0 && fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
                "UDP socket setup failed");
        address.sin_family = AF_INET;
        address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        socklen_t len = sizeof(address);
        require(fd >= 0 && bind(fd, local(), len) == 0 && getsockname(fd, local(), &len) == 0,
                "loopback bind failed");
        auto *cfg = config.get();
        require(cfg, "quiche_config_new failed");
        std::array<uint8_t, 1 + protocol.size()> alpn{protocol.size()};
        protocol.copy(reinterpret_cast<char *>(alpn.data() + 1), protocol.size());
        require(quiche_config_set_application_protos(cfg, alpn.data(), alpn.size()) == 0, "ALPN setup failed");
        quiche_config_set_max_idle_timeout(cfg, 5000);
        quiche_config_set_max_recv_udp_payload_size(cfg, udp_size);
        quiche_config_set_max_send_udp_payload_size(cfg, udp_size);
        quiche_config_set_initial_max_data(cfg, 4096);
        quiche_config_set_initial_max_stream_data_bidi_local(cfg, 4096);
        quiche_config_set_initial_max_stream_data_bidi_remote(cfg, 4096);
        quiche_config_set_disable_active_migration(cfg, true);
        if (datagrams) quiche_config_enable_dgram(cfg, true, 4, 1);
    }

    void open(Endpoint &peer, const char *name = nullptr) {
        // Connected UDP filters out packets from outside this test pair.
        require(connect(fd, peer.local(), sizeof(address)) == 0, "UDP connect failed");
        std::array<uint8_t, 16> id{};
        require(getentropy(id.data(), id.size()) == 0, "connection ID unavailable");
        if (name) {
            connection.reset(quiche_connect(name, id.data(), id.size(), local(), sizeof(address),
                                             peer.local(), sizeof(address), config.get()));
        } else {
            connection.reset(quiche_accept(id.data(), id.size(), nullptr, 0, local(), sizeof(address),
                                            peer.local(), sizeof(address), config.get()));
        }
        require(conn(), "QUIC open failed");
    }

    void flush(bool discard = false) {
        std::array<uint8_t, udp_size> buf{};
        quiche_send_info info{};
        for (;;) {
            ssize_t n = quiche_conn_send(conn(), buf.data(), buf.size(), &info);
            if (n == QUICHE_ERR_DONE) return;
            require(n > 0, "QUIC send failed");
            if (discard) continue;
#ifdef __APPLE__
            // quiche 0.30.2 FFI returns zero on Darwin. Only this stop-and-wait
            // fixture may run without a pacing deadline. No load evidence.
            require(info.at.tv_sec == 0 && info.at.tv_nsec == 0, "review Darwin pacing support");
#else
            require(clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &info.at, nullptr) == 0,
                    "pacing failed");
#endif
            require(send(fd, buf.data(), n, 0) == n, "UDP send failed");
        }
    }

    bool receive(Endpoint &peer) {
        std::array<uint8_t, udp_size + 1> buf{};
        ssize_t n = recv(fd, buf.data(), buf.size(), 0);
        require(n > 0 && size_t(n) <= udp_size, "UDP receive failed");
        quiche_recv_info info{peer.local(), sizeof(address), local(), sizeof(address)};
        ssize_t result = quiche_conn_recv(conn(), buf.data(), n, &info);
        if (result == QUICHE_ERR_TLS_FAIL) return false;
        require(result >= 0 || result == QUICHE_ERR_DONE, "QUIC receive failed");
        return true;
    }

    void verify_handshake(Endpoint &peer) {
        const uint8_t *data = nullptr;
        size_t size = 0;
        quiche_conn_application_proto(conn(), &data, &size);
        require(data && std::string_view(reinterpret_cast<const char *>(data), size) == protocol,
                "ALPN mismatch");
        require(quiche_conn_is_path_validated(conn(), local(), sizeof(address), peer.local(), sizeof(address)) == 1,
                "unvalidated path");
        require(!quiche_conn_is_resumed(conn()) && !quiche_conn_is_in_early_data(conn()), "unexpected early data");
    }

    void send_group(const mp::Group &group) {
        auto limit = quiche_conn_dgram_max_writable_len(conn());
        require(limit > 0, "DATAGRAM unavailable");
        auto packet = mp::encode(group, limit);
        require(packet.has_value(), "pose encoding failed");
        require(quiche_conn_dgram_send(conn(), packet->bytes.data(), packet->size) == ssize_t(packet->size),
                "DATAGRAM send failed");
    }

    mp::Group read_group(mp::Direction direction, size_t count, uint32_t number, bool synthetic = true,
                         std::ostream *capture = nullptr) {
        mp::Datagram packet{};
        auto n = quiche_conn_dgram_recv(conn(), packet.bytes.data(), packet.bytes.size());
        require(n == ssize_t(mp::header_size + count * mp::record_size), "unexpected DATAGRAM size");
        auto group = mp::decode(packet.bytes.data(), n, mp::max_payload);
        require(group && group->direction == direction && group->count == count &&
                group->room == 1 && group->number == number, "unexpected group or recovered old pose");
        if (capture) capture->write(reinterpret_cast<const char *>(packet.bytes.data()), n);
        for (size_t i = 0; synthetic && i < count; ++i) {
            const auto &pose = group->records[i];
            require(pose.subject == i + 1 && pose.sequence == number && pose.position_m[2] == -3 &&
                    pose.surface_deg[1] == -1, "pose echo mismatch");
        }
        return *group;
    }
};

struct Pair {
    Endpoint client, server;

    // Only a client TLS error qualifies as a negative certificate result.
    template<class Done>
    bool drive(Done done) {
        auto deadline = Clock::now() + 5s;
        while (!done()) {
            require(Clock::now() < deadline, "loopback deadline exceeded");
            for (Endpoint *side : {&client, &server}) {
                if (quiche_conn_timeout_as_nanos(side->conn()) == 0) quiche_conn_on_timeout(side->conn());
                side->flush();
            }
            pollfd fds[]{{client.fd, POLLIN, 0}, {server.fd, POLLIN, 0}};
            require(poll(fds, 2, 1) >= 0, "UDP poll failed");
            if (fds[0].revents && !client.receive(server)) return false;
            if (fds[1].revents) require(server.receive(client), "server TLS error");
        }
        return true;
    }

    bool start(const char *ca, const char *cert, const char *name, bool datagrams,
               const char *key = "server.key") {
        client.bind_local(true);
        server.bind_local(datagrams);
        auto *cfg = server.config.get();
        quiche_config_set_initial_max_streams_bidi(cfg, 1);
        require(quiche_config_load_cert_chain_from_pem_file(cfg, cert) == 0, "server certificate failed");
        require(quiche_config_load_priv_key_from_pem_file(cfg, key) == 0, "server key failed");
        quiche_config_verify_peer(client.config.get(), true);
        require(quiche_config_load_verify_locations_from_file(client.config.get(), ca) == 0, "CA load failed");
        server.open(client);
        client.open(server, name);
        if (!drive([&] { return quiche_conn_is_established(client.conn()) &&
                                quiche_conn_is_established(server.conn()); })) {
            require(!quiche_conn_is_established(client.conn()), "late TLS error");
            return false;
        }
        client.verify_handshake(server);
        server.verify_handshake(client);
        return true;
    }

    void blocked_udp() {
        // Test the handshake timer even when every outgoing UDP packet is lost.
        client.bind_local(true);
        server.bind_local(true);
        quiche_config_set_max_idle_timeout(client.config.get(), 250);
        quiche_config_verify_peer(client.config.get(), true);
        require(quiche_config_load_verify_locations_from_file(client.config.get(), "ca.pem") == 0, "CA load failed");
        client.open(server, server_name);
        const auto deadline = Clock::now() + 5s;
        while (!quiche_conn_is_closed(client.conn())) {
            require(Clock::now() < deadline, "blocked connection did not time out");
            client.flush(true);
            require(poll(nullptr, 0, 1) >= 0, "timer wait failed");
            if (quiche_conn_timeout_as_nanos(client.conn()) == 0) quiche_conn_on_timeout(client.conn());
        }
        require(!quiche_conn_is_established(client.conn()) && quiche_conn_is_timed_out(client.conn()),
                "wrong blocked UDP outcome");
        std::puts("Simulated blocked UDP: handshake timed out without admission.");
    }

    void shutdown() {
        require(quiche_conn_close(client.conn(), true, 0, nullptr, 0) == 0, "close failed");
        require(drive([&] { return quiche_conn_is_closed(server.conn()) &&
                                   quiche_conn_is_closed(client.conn()); }), "TLS error during close");
        bool app = false;
        uint64_t code = 1;
        const uint8_t *reason = nullptr;
        size_t size = 0;
        require(quiche_conn_peer_error(server.conn(), &app, &code, &reason, &size) && app && code == 0,
                "server missed clean close");
    }

    // One control stream per connection. Deliberately read shorter chunks
    // than a frame so message handling cannot assume a QUIC read boundary.
    mp::Control transfer(const mp::Control &message, std::ostream *capture = nullptr, bool drop = false) {
        const bool upstream = message.kind == mp::Kind::proposal || message.kind == mp::Kind::applied;
        auto &writer = upstream ? client : server;
        auto &reader = upstream ? server : client;
        const auto frame = mp::encode_control(message);
        require(bool(frame), "could not encode control");
        uint64_t error = 0;
        require(quiche_conn_stream_send(writer.conn(), 0, frame->bytes.data(), frame->size, false, &error)
                == ssize_t(frame->size), "control stream full");
        if (drop) writer.flush(true);
        mp::ControlStream stream(upstream ? mp::Direction::upstream : mp::Direction::downstream);
        mp::Control out;
        std::array<uint8_t, 7> bytes{};
        for (size_t total = 0; total < frame->size;) {
            require(drive([&] { return quiche_conn_stream_readable(reader.conn(), 0); }), "missing control");
            bool fin = false;
            auto n = quiche_conn_stream_recv(reader.conn(), 0, bytes.data(), bytes.size(), &fin, &error);
            require(n > 0 && !fin, "control stream ended early");
            if (capture) capture->write(reinterpret_cast<const char *>(bytes.data()), n);
            const auto now = std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch());
            for (ssize_t i = 0; i < n; ++i) {
                auto result = stream.push(bytes[size_t(i)], uint64_t(now.count()), out);
                const auto expected = ++total == frame->size ? mp::ControlStream::Result::complete
                                                             : mp::ControlStream::Result::partial;
                require(result == expected, "invalid lifecycle stream");
            }
        }
        require(stream.finished(), "incomplete control");
        return out;
    }

    void exchange() {
        // Drop encrypted output after framing so only stream bytes should recover.
        const std::array<uint8_t, 8> control{0, 6, 1, 1, 0, 0, 0, 1};
        uint64_t error = 0;
        require(quiche_conn_stream_send(client.conn(), 0, control.data(), control.size(), true, &error)
                == ssize_t(control.size()), "control write failed");
        mp::Group sample{mp::Direction::upstream, 1, 1, 1};
        sample.records[0] = {1, 1, 1, 950, 228, {0, -2, -3}, {1, 0, 0, 0}, 6000, {1, -1, 1.5, 0}};
        client.send_group(sample);
        client.flush(true);
        require(quiche_conn_dgram_send_queue_len(client.conn()) == 0, "loss injection missed DATAGRAM");

        sample.number = 2;
        sample.records[0] = {1, 1, 2, 1000, 240, {1, -2, -3}, {1, 0, 0, 0}, 6000, {1, -1, 1.5, 0}};
        client.send_group(sample);
        require(drive([&] { return quiche_conn_dgram_recv_queue_len(server.conn()) > 0; }), "DATAGRAM failed");
        auto echo = server.read_group(mp::Direction::upstream, 1, 2);
        echo.direction = mp::Direction::downstream;
        server.send_group(echo);
        require(drive([&] { return quiche_conn_dgram_recv_queue_len(client.conn()) > 0; }), "echo failed");
        client.read_group(mp::Direction::downstream, 1, 2);

        for (Endpoint *side : {&server, &client}) {
            require(drive([&] { return quiche_conn_stream_readable(side->conn(), 0); }), "control lost");
            std::array<uint8_t, control.size()> bytes{};
            bool fin = false;
            require(quiche_conn_stream_recv(side->conn(), 0, bytes.data(), bytes.size(), &fin, &error)
                    == ssize_t(control.size()) && fin && bytes == control, "control mismatch");
            if (side == &server)
                require(quiche_conn_stream_send(side->conn(), 0, bytes.data(), bytes.size(), true, &error)
                        == ssize_t(bytes.size()), "control echo failed");
        }
        echo.number = 3;
        echo.count = mp::max_records;
        echo.records.fill({1, 1, 3, 1050, 252, {2, -2, -3}, {1, 0, 0, 0}, 6000, {1, -1, 1.5, 0}});
        for (size_t i = 0; i < echo.count; ++i) echo.records[i].subject = i + 1;
        server.send_group(echo);
        require(drive([&] { return quiche_conn_dgram_recv_queue_len(client.conn()) > 0; }), "batch lost");
        client.read_group(mp::Direction::downstream, mp::max_records, 3);

        quiche_stats stats{};
        quiche_conn_stats(client.conn(), &stats);
        require(stats.stream_retrans_bytes >= control.size() && stats.dgram_sent == 2 &&
                quiche_conn_dgram_recv_queue_len(server.conn()) == 0, "unexpected loss recovery");
        std::printf("Stream retransmitted %llu bytes. Two DATAGRAMs sent, one lost. Echo 64 B, batch 976 B.\n",
                    static_cast<unsigned long long>(stats.stream_retrans_bytes));
    }
};
// Two authenticated connections. The fixture supplies the roster, motion
// limits and a scripted 20 Hz room clock. Baselines travel on stream zero.
void club_pass(const char *path) {
    Pair pilot, viewer;
    require(pilot.start("ca.pem", "server.pem", server_name, true), "pilot handshake failed");
    require(viewer.start("ca.pem", "server.pem", server_name, true), "viewer handshake failed");
    const mp::Seat from_pilot{1, 1, 1, mp::Direction::upstream, 31, 100, 12};
    const mp::Seat to_viewer{2, 1, 1, mp::Direction::downstream, 31, 100, 12};
    mp::Lifecycle ingress(from_pilot, 1), display(to_viewer, 1);
    mp::Publisher publisher(from_pilot, 1);
    std::ifstream file(path);
    std::ofstream capture("viewer.bin", std::ios::binary), states("states.bin", std::ios::binary);
    std::string line;
    require(bool(std::getline(file, line)), "missing Club baseline");
    auto start = mp::fixture::row(line);
    require(start && !start->tick, "invalid Club baseline");
    start->subject = start->epoch = start->sequence = 1;
    start->capture_ms = 1000;
    mp::Pose local = *start;

    // A viewer also opens the client-initiated stream with its own held flight.
    mp::Lifecycle second({2, 1, 2, mp::Direction::upstream, 31, 100, 12}, 1);
    mp::Control second_ready{mp::Kind::proposal, 1, 1, 0, 0, 1, 1, mp::Status::held, mp::Action::ready, *start};
    second_ready.pose.subject = 2;
    require(bool(second.propose(2, viewer.transfer(second_ready), 1, 1000)), "viewer READY refused");
    uint32_t revision = 1;
    const auto publish = [&](const mp::Control &state, uint32_t now) {
        auto seen = viewer.transfer(state, &states);
        auto applied = display.apply(2, seen, now);
        require(applied && applied->changed, "viewer rejected lifecycle");
        quiche_stats before{}, after{};
        quiche_conn_stats(viewer.client.conn(), &before);
        auto ack = viewer.transfer(applied->reply, nullptr, state.action == mp::Action::hold);
        require(mp::acknowledges(2, 2, ack, state), "bad APPLIED receipt");
        if (state.action == mp::Action::hold) {
            quiche_conn_stats(viewer.client.conn(), &after);
            require(after.stream_retrans_bytes >= before.stream_retrans_bytes + 24, "hold ACK never retransmitted");
        }
    };
    const auto transition = [&](mp::Action action, uint32_t now) {
        require(publisher.begin(action, local) && publisher.pending(), "pilot failed to queue transition");
        const auto request = *publisher.pending();
        auto message = pilot.transfer(request);
        auto accepted = ingress.propose(1, message, ++revision, now);
        require(accepted && accepted->changed, "relay rejected lifecycle");
        auto receipt = pilot.transfer(accepted->reply);
        require(publisher.confirm(1, receipt, now) && receipt.id == revision, "wrong transition receipt");
        if (request.action == mp::Action::resume) {
            auto retry = ingress.propose(1, pilot.transfer(request), revision + 1, now);
            require(retry && !retry->changed && pilot.transfer(retry->reply).id == revision,
                    "retry changed flight");
        }
        publish(accepted->reply, now);
    };
    transition(mp::Action::ready, 1000);
    local.capture_ms = 2000;
    transition(mp::Action::resume, 2000);
    require(display.last() && display.last()->epoch == 2 && display.status() == mp::Status::active,
            "held start did not resume");
    for (uint32_t i = 1; i <= 80; ++i) {
        require(bool(std::getline(file, line)), "short Club capture");
        auto sample = mp::fixture::row(line);
        require(sample && sample->tick == i * 12, "unexpected Club capture");
        const uint32_t now = sample->capture_ms = 2000 + i * 50;
        local = *sample; // Hold the pilot's original observation, before either quantization.
        require(publisher.observe(local), "pilot sample refused");
        auto outgoing = publisher.take_motion();
        require(outgoing && !publisher.take_motion(), "motion mailbox did not drain");
        mp::Group group{mp::Direction::upstream, 1, i + 3, 1};
        group.records[0] = *outgoing;
        pilot.client.send_group(group);
        require(pilot.drive([&] { return quiche_conn_dgram_recv_queue_len(pilot.server.conn()) > 0; }),
                "Club uplink failed");
        auto received = pilot.server.read_group(mp::Direction::upstream, 1, group.number, false);
        require(ingress.motion(1, received, 0, now), "Club ingress refused");
        received.direction = mp::Direction::downstream;
        received.number = i;
        viewer.server.send_group(received);
        require(viewer.drive([&] { return quiche_conn_dgram_recv_queue_len(viewer.client.conn()) > 0; }),
                "Club downlink failed");
        const auto seen = viewer.client.read_group(mp::Direction::downstream, 1, i, false, &capture);
        require(display.motion(2, seen, 0, now), "Club display refused");
        const auto &pose = *display.last();
        require(pose.tick == sample->tick && pose.sequence == i + 1 && pose.capture_ms == now &&
                pose.prop_rpm && std::abs(*pose.prop_rpm - *sample->prop_rpm) <= 0.5, "changed sample");
        for (size_t k = 0; k < 4; ++k) {
            if (k < 3) require(std::abs(pose.position_m[k] - sample->position_m[k]) <= 0.000501,
                               "changed position");
            require(std::abs(pose.attitude[k] - sample->attitude[k]) < 0.0001 && pose.surface_deg[k] &&
                    std::abs(*pose.surface_deg[k] - *sample->surface_deg[k]) <= 0.25, "changed pose");
        }
    }
    require(file.peek() == EOF && !file.bad(), "extra Club rows");
    transition(mp::Action::hold, 6000);
    mp::Group delayed{mp::Direction::downstream, 1, 81, 1};
    delayed.records[0] = *display.last();
    delayed.records[0].tick += 12;
    delayed.records[0].sequence++;
    delayed.records[0].capture_ms += 50;
    viewer.server.send_group(delayed);
    require(viewer.drive([&] { return quiche_conn_dgram_recv_queue_len(viewer.client.conn()) > 0; }),
            "missing delayed group");
    auto old = viewer.client.read_group(mp::Direction::downstream, 1, 81, false);
    require(!display.motion(2, old, 0, 6050), "held aircraft moved");
    // The late viewer has a separate authenticated connection and generation.
    Pair joining;
    require(joining.start("ca.pem", "server.pem", server_name, true), "late viewer handshake failed");
    mp::Lifecycle third({3, 1, 3, mp::Direction::upstream, 31, 100, 12}, 1);
    auto late_ready = second_ready;
    late_ready.pose.subject = 3;
    late_ready.pose.capture_ms = 15000;
    require(bool(third.propose(3, joining.transfer(late_ready), ++revision, 15000)), "late READY refused");
    auto snapshot = ingress.snapshot(revision);
    require(snapshot && snapshot->pose.capture_ms == 6000, "hold was restamped");
    mp::Lifecycle late({3, 1, 1, mp::Direction::downstream, 31, 100, 12}, 1);
    auto paused = late.apply(3, joining.transfer(*snapshot), 15000);
    require(paused && mp::acknowledges(3, 3, joining.transfer(paused->reply), *snapshot) &&
            late.status() == mp::Status::held && late.last()->capture_ms == 6000, "late join lost hold");
    joining.shutdown();
    local.capture_ms = 15050;
    transition(mp::Action::resume, 15050);
    require(!display.motion(2, old, 0, 15050), "prior epoch moved after resume");
    transition(mp::Action::crash, 15050);
    local = *start;
    local.capture_ms = 15100;
    transition(mp::Action::reset, 15100);
    require(display.status() == mp::Status::held && display.last()->epoch == 4 && !display.last()->tick,
            "reset baseline missing");
    mp::Control remove{};
    remove.kind = mp::Kind::remove;
    remove.room = 1;
    remove.id = ++revision;
    remove.pose.subject = 1;
    remove.pose.epoch = 4;
    publish(remove, 15100);
    require(!display.last(), "removed subject retained");
    capture.close();
    states.close();
    require(capture.good() && states.good(), "failed to save receiver packets");
    viewer.shutdown();
    pilot.shutdown();
    std::puts("Club pass: reliable start, 80 two-hop poses, held snapshot, resume, crash, reset and removal passed.");
}

void rotate_trust() {
    require(!Pair{}.start("ca.pem", "next.pem", server_name, true, "next.key"), "successor trusted too soon");
    Pair old_overlap, new_overlap, replacement;
    require(old_overlap.start("overlap.pem", "server.pem", server_name, true), "old chain refused during overlap");
    old_overlap.shutdown();
    require(new_overlap.start("overlap.pem", "next.pem", server_name, true, "next.key"),
            "new chain refused during overlap");
    new_overlap.shutdown();
    require(!Pair{}.start("next-ca.pem", "server.pem", server_name, true), "retired root still trusted");
    require(replacement.start("next-ca.pem", "next.pem", server_name, true, "next.key"), "new chain refused");
    replacement.exchange();
    replacement.shutdown();
    std::puts("MP-PUB trust rotation PASS. Overlap accepted both chains. Retired root refused.");
}
} // namespace

int main(int argc, char **argv) try {
    alarm(45);
    require(argc == 2, "expected Club tape path");
    std::printf("quiche %s\n", quiche_version());
    require(std::string_view(quiche_version()) == "0.30.2", "unexpected quiche version");
    Pair{}.blocked_udp();
    Pair valid;
    require(valid.start("ca.pem", "server.pem", server_name, true), "valid handshake refused");
    std::printf("Writable DATAGRAM bytes, client %zd, server %zd\n",
                quiche_conn_dgram_max_writable_len(valid.client.conn()),
                quiche_conn_dgram_max_writable_len(valid.server.conn()));
    valid.exchange();
    valid.shutdown();
    club_pass(argv[1]);
#ifndef OPENRC_BOTTLE_TRIAL
    // The runner points SSL_CERT_FILE at the real issuer. With an unrelated
    // explicit CA, only upstream's default configuration should accept it.
    Pair ambient;
    ambient.client.config.reset(quiche_config_new(QUICHE_PROTOCOL_VERSION));
    require(ambient.start("other.pem", "server.pem", server_name, true), "ambient trust control did not load");
    ambient.shutdown();
#endif
    require(!Pair{}.start("other.pem", "server.pem", server_name, true), "accepted unrelated CA");
#ifndef OPENRC_BOTTLE_TRIAL
    std::puts("MP-PUB private trust PASS. Only the upstream control accepted the ambient issuer.");
#endif
    require(!Pair{}.start("ca.pem", "server.pem", "wrong.openrc.test", true), "accepted wrong name");
    require(!Pair{}.start("ca.pem", "expired.pem", server_name, true), "accepted expired certificate");
    require(!Pair{}.start("ca.pem", "client-only.pem", server_name, true), "accepted client-only certificate");
    rotate_trust();
    Pair unsupported;
    require(unsupported.start("ca.pem", "server.pem", server_name, false), "capability handshake failed");
    require(quiche_conn_dgram_max_writable_len(unsupported.client.conn()) < 0, "missing DATAGRAM support undetected");
    unsupported.shutdown();
    std::puts("MP-PUB-00b loopback PASS. Invalid CA, name, time and purpose refused. Missing DATAGRAM detected. Clean close.");
    return 0;
} catch (const std::exception &e) {
    std::fprintf(stderr, "MP-PUB-00b FAIL. %s\n", e.what());
    return 1;
}
