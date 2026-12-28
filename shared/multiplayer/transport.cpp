// MP-PUB-02b. Loopback, one private subnet or an explicitly paired VPN.
#include "transport.hpp"
#include "private_route.hpp"
#include "pose.hpp"
#include "quic_config.hpp"
#ifdef _WIN32
#include <windows.h>
#include <bcrypt.h>
#include <iphlpapi.h>
#include <filesystem>
#include <vector>
#else
#include <arpa/inet.h>
#include <fcntl.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <sys/random.h>
#include <unistd.h>
#endif

#include <array>
#include <cerrno>
#include <chrono>
#include <cstring>
#include <fstream>
#include <stdexcept>
#include <string_view>

namespace openrc::mp {
namespace {
using Clock = std::chrono::steady_clock;
constexpr std::string_view protocol = "openrc-flight/2";
constexpr auto server_name = "relay.openrc.test";
constexpr std::size_t mtu = 1200;
static_assert(max_records >= seat_limit - 1, "A viewer needs one pose per remote pilot");
constexpr std::size_t stream_limit = 64 * 1024;
constexpr auto handshake_limit = std::chrono::seconds(5);

void require(bool condition, const char *message) {
    if (!condition) throw std::runtime_error(message);
}

#ifdef _WIN32
using Socket = SOCKET;
constexpr Socket invalid_socket = INVALID_SOCKET;

struct Winsock {
    Winsock() {
        WSADATA data{};
        require(WSAStartup(MAKEWORD(2, 2), &data) == 0, "Winsock unavailable");
    }
    ~Winsock() { WSACleanup(); }
};

bool retry_io() {
    const int error = WSAGetLastError();
    return error == WSAEWOULDBLOCK || error == WSAEINTR;
}

// quiche requires a UTF-8 string but its BoringSSL build uses narrow fopen.
// In a legacy Windows code page, use an ASCII alias of the same directory.
std::string pem_directory(const std::string &path) {
    const auto ascii = [](const std::string &name) {
        for (unsigned char c : name) if (c >= 128) return false;
        return true;
    };
    if (ascii(path) || GetACP() == CP_UTF8) return path;
    wchar_t alias[MAX_PATH];
    const auto n = GetShortPathNameW(std::filesystem::u8path(path).c_str(), alias, MAX_PATH);
    constexpr auto error = "Windows needs an ASCII path to the Club credentials.";
    require(n && n < MAX_PATH, error);
    auto name = std::filesystem::path(alias).u8string();
    require(ascii(name), error);
    return name;
}
#else
using Socket = int;
constexpr Socket invalid_socket = -1;
bool retry_io() { return errno == EAGAIN || errno == EINTR; }
#endif

sockaddr *addr(sockaddr_in &address) {
    return reinterpret_cast<sockaddr *>(&address);
}

bool same_endpoint(const sockaddr_in &a, const sockaddr_in &b) {
    return a.sin_addr.s_addr == b.sin_addr.s_addr && a.sin_port == b.sin_port;
}

bool private_ip(std::uint32_t ip) {
    // RFC 1918: 10/8, 172.16/12 and 192.168/16, in host byte order.
    return (ip >> 24) == 10 || (ip >> 20) == 0xac1 || (ip >> 16) == 0xc0a8;
}

bool test_ip(std::uint32_t ip) {
    return ip == INADDR_LOOPBACK || ip == INADDR_LOOPBACK + 1;
}

struct Subnet {
    std::uint32_t network{}, mask{};
    std::uint32_t vpn_local{};
    VpnPeers vpn_remote{};

    bool allows(in_addr candidate) const {
        const auto ip = ntohl(candidate.s_addr);
        if (vpn_local) return ip == vpn_local ||
            (ip && std::find(vpn_remote.begin(), vpn_remote.end(), ip) != vpn_remote.end());
        if (!mask) return test_ip(ip);
        return private_ip(ip) && (ip & mask) == network && ip != network && ip != (network | ~mask);
    }

    bool matches(in_addr local, in_addr relay, std::uint32_t netmask, bool point_to_point) {
        mask = netmask;
        if (point_to_point) {
            if (mask != UINT32_MAX || !vpn_host(ntohl(local.s_addr)) || !vpn_remote.front())
                return false;
            vpn_local = ntohl(local.s_addr);
            return true;
        }
        // Require a contiguous subnet with usable host and broadcast addresses.
        const auto hosts = ~mask;
        if (!mask || hosts < 3 || (hosts & (hosts + 1))) return false;
        network = ntohl(local.s_addr) & mask;
        return allows(local) && allows(relay);
    }

    // On a client, getsockname after UDP connect supplies the route's source.
    // A routed VPN requires an explicit peer and a live point-to-point /32.
    void select(in_addr local, in_addr relay) {
        if (test_ip(ntohl(relay.s_addr))) {
            require(test_ip(ntohl(local.s_addr)), "unexpected loopback source");
            return;
        }
#ifdef _WIN32
        ULONG size = 15360;
        std::vector<unsigned char> storage;
        ULONG status = ERROR_BUFFER_OVERFLOW;
        IP_ADAPTER_ADDRESSES *head = nullptr;
        for (int attempt = 0; status == ERROR_BUFFER_OVERFLOW && attempt < 3 && size <= 1024 * 1024; ++attempt) {
            storage.resize(size);
            head = reinterpret_cast<IP_ADAPTER_ADDRESSES *>(storage.data());
            status = GetAdaptersAddresses(AF_INET, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST |
                                         GAA_FLAG_SKIP_DNS_SERVER, nullptr, head, &size);
        }
        require(status == NO_ERROR, "cannot enumerate private interfaces");
        for (auto *adapter = head; adapter; adapter = adapter->Next) {
            if (adapter->OperStatus != IfOperStatusUp || adapter->IfType == IF_TYPE_SOFTWARE_LOOPBACK) continue;
            const bool tunnel = adapter->IfType == IF_TYPE_TUNNEL || adapter->IfType == IF_TYPE_PPP ||
                                (adapter->IfType == IF_TYPE_PROP_VIRTUAL && !adapter->PhysicalAddressLength);
            for (auto *item = adapter->FirstUnicastAddress; item; item = item->Next) {
                auto *sa = item->Address.lpSockaddr;
                if (!sa || sa->sa_family != AF_INET ||
                    reinterpret_cast<sockaddr_in *>(sa)->sin_addr.s_addr != local.s_addr) continue;
                const auto bits = item->OnLinkPrefixLength;
                if (bits && bits <= 32 && matches(local, relay, UINT32_MAX << (32 - bits), tunnel)) return;
            }
        }
#else
        ifaddrs *head = nullptr;
        require(getifaddrs(&head) == 0, "cannot enumerate private interfaces");
        std::unique_ptr<ifaddrs, decltype(&freeifaddrs)> list(head, freeifaddrs);
        for (auto *iface = head; iface; iface = iface->ifa_next) {
            if (!iface->ifa_addr || !iface->ifa_netmask || iface->ifa_addr->sa_family != AF_INET ||
                !(iface->ifa_flags & IFF_UP) || (iface->ifa_flags & IFF_LOOPBACK)) continue;
            auto ip = reinterpret_cast<sockaddr_in *>(iface->ifa_addr)->sin_addr;
            if (ip.s_addr != local.s_addr) continue;
            const auto netmask = ntohl(reinterpret_cast<sockaddr_in *>(iface->ifa_netmask)->sin_addr.s_addr);
            if (matches(local, relay, netmask, iface->ifa_flags & IFF_POINTOPOINT)) return;
        }
#endif
        throw std::runtime_error("relay must be a private unicast address on the selected LAN");
    }
};

// Authorize specific invitation holders within the trusted chain. Reject
// anonymous clients even when TLS allows them.
struct Pins {
    std::array<std::string, seat_limit> leaf;

    void load(std::size_t index, const std::string &path) {
#ifdef _WIN32
        std::ifstream in(std::filesystem::u8path(path), std::ios::binary | std::ios::ate);
#else
        std::ifstream in(path, std::ios::binary | std::ios::ate);
#endif
        auto length = in.tellg();
        require(length > 0 && length <= 16384, "invalid QUIC certificate pin");
        leaf[index].resize(static_cast<std::size_t>(length));
        require(bool(in.seekg(0).read(leaf[index].data(), length)), "unreadable QUIC certificate pin");
        for (std::size_t i = 0; i < index; ++i)
            require(leaf[i] != leaf[index], "pilot certificates must differ");
    }

    int identify(quiche_conn *conn) const {
        if (leaf[0].empty()) return -1; // Original local echo fixture.
        const std::uint8_t *data = nullptr;
        std::size_t length = 0;
        quiche_conn_peer_cert(conn, &data, &length);
        if (!data || !length) return 0;
        std::string_view cert(reinterpret_cast<const char *>(data), length);
        for (std::size_t i = 0; i < leaf.size(); ++i)
            if (cert == leaf[i]) return int(i + 1);
        return 0;
    }
};

bool initial(std::uint8_t *data, std::size_t size) {
    std::uint32_t version = 0;
    std::uint8_t type = 0, src[QUICHE_MAX_CONN_ID_LEN], dst[QUICHE_MAX_CONN_ID_LEN], token{};
    std::size_t src_len = sizeof(src), dst_len = sizeof(dst), token_len = 0;
    // Neither peer uses Retry or resumption. Ignore unrelated UDP traffic
    // before allocating a connection slot.
    return size >= QUICHE_MIN_CLIENT_INITIAL_LEN &&
           quiche_header_info(data, size, 0, &version, &type, src, &src_len, dst, &dst_len,
                              &token, &token_len) == 0 &&
           version == QUICHE_PROTOCOL_VERSION && type == 1 && dst_len >= 8 && token_len == 0;
}

struct Slot {
    sockaddr_in peer{};
    std::unique_ptr<quiche_conn, decltype(&quiche_conn_free)> conn{nullptr, quiche_conn_free};
    Clock::time_point deadline{};
    bool ready = false;
    bool ended = false;
    bool stream_open = false;
    bool retiring = false;
    int identity = 0;

    std::array<std::uint8_t, stream_limit> stream{};
    std::size_t begin = 0, end = 0;
    std::array<std::uint8_t, mtu> packet{};
    std::size_t pending = 0;
#if defined(__APPLE__) || defined(_WIN32)
    Clock::time_point next_send{};
#else
    timespec at{};
#endif

    void open(bool server, quiche_config *cfg, sockaddr_in &local, sockaddr_in remote) {
        peer = remote;
        std::array<std::uint8_t, 16> id{};
#ifdef _WIN32
        require(BCryptGenRandom(nullptr, id.data(), ULONG(id.size()), BCRYPT_USE_SYSTEM_PREFERRED_RNG) == 0,
                "QUIC connection ID unavailable");
#else
        require(getentropy(id.data(), id.size()) == 0, "QUIC connection ID unavailable");
#endif
        if (server) {
            conn.reset(quiche_accept(id.data(), id.size(), nullptr, 0, addr(local), sizeof(local),
                                     addr(peer), sizeof(peer), cfg));
        } else {
            conn.reset(quiche_connect(server_name, id.data(), id.size(), addr(local), sizeof(local),
                                      addr(peer), sizeof(peer), cfg));
        }
        require(conn != nullptr, "QUIC connection setup failed");
        stream_open = !server;
        deadline = Clock::now() + handshake_limit;
    }

    bool verified(sockaddr_in &local) {
        const std::uint8_t *alpn = nullptr;
        std::size_t length = 0;
        quiche_conn_application_proto(conn.get(), &alpn, &length);
        return alpn && std::string_view(reinterpret_cast<const char *>(alpn), length) == protocol &&
               !quiche_conn_is_resumed(conn.get()) && !quiche_conn_is_in_early_data(conn.get()) &&
               quiche_conn_is_path_validated(conn.get(), addr(local), sizeof(local), addr(peer), sizeof(peer)) == 1 &&
               quiche_conn_dgram_max_writable_len(conn.get()) >= ssize_t(max_payload);
    }

    void finish(std::uint64_t code) {
        if (!conn || ended) return;
        ended = true;
        ready = false;
        pending = begin = end = 0;
        quiche_conn_close(conn.get(), true, code, nullptr, 0);
    }

    void advance() {
        if (!conn) return;
        if (!quiche_conn_is_closed(conn.get()) && quiche_conn_timeout_as_nanos(conn.get()) == 0)
            quiche_conn_on_timeout(conn.get());
        if (quiche_conn_is_closed(conn.get()) || quiche_conn_is_draining(conn.get()) ||
            (!ready && Clock::now() >= deadline)) finish(1);
    }

    void ingest(sockaddr_in &local, std::uint8_t *data, std::size_t size, const Pins &pins) {
        if (ended) return;
        quiche_recv_info info{addr(peer), sizeof(peer), addr(local), sizeof(local)};
        auto n = quiche_conn_recv(conn.get(), data, size, &info);
        if ((n < 0 && n != QUICHE_ERR_DONE) || quiche_conn_is_draining(conn.get()) ||
            quiche_conn_is_closed(conn.get())) {
            finish(1);
            return;
        }
        if (!ready && quiche_conn_is_established(conn.get())) {
            identity = pins.identify(conn.get());
            if (!identity || Clock::now() >= deadline || !verified(local)) {
                finish(1);
                return;
            }
            ready = true;
        }
        if (ready && quiche_conn_stream_readable(conn.get(), 0)) stream_open = true;
    }

    void flush(Socket socket, bool server) {
        if (!conn || quiche_conn_is_closed(conn.get()) || quiche_conn_is_draining(conn.get())) return;
        if (ready && stream_open && begin < end) {
            std::uint64_t error = 0;
            auto n = quiche_conn_stream_send(conn.get(), 0, stream.data() + begin, end - begin, false, &error);
            if (n > 0) {
                begin += static_cast<std::size_t>(n);
                if (begin == end) begin = end = 0;
            } else if (n != QUICHE_ERR_DONE) {
                finish(1);
            }
        }
        // Hold at most one paced UDP packet. One busy connection cannot block
        // the other's timers or send work, even when the socket is full.
        for (int budget = 0; budget < 16; ++budget) {
#if defined(__APPLE__) || defined(_WIN32)
            // quiche 0.30.2 exposes no Darwin or Windows deadline. Space even
            // control and ACK packets, with no catch-up burst after a stall.
            if (Clock::now() < next_send) return;
#endif
            if (!pending) {
                quiche_send_info info{};
                auto n = quiche_conn_send(conn.get(), packet.data(), packet.size(), &info);
                if (n == QUICHE_ERR_DONE) return;
                if (n <= 0) {
                    finish(1);
                    return;
                }
                pending = static_cast<std::size_t>(n);
#if defined(__APPLE__) || defined(_WIN32)
                require(!info.at.tv_sec && !info.at.tv_nsec, "review platform QUIC pacing");
#else
                at = info.at;
#endif
            }
#if !defined(__APPLE__) && !defined(_WIN32)
            timespec now{};
            require(clock_gettime(CLOCK_MONOTONIC, &now) == 0, "QUIC pacing clock unavailable");
            if (at.tv_sec > now.tv_sec || (at.tv_sec == now.tv_sec && at.tv_nsec > now.tv_nsec)) return;
#endif
            auto *data = reinterpret_cast<const char *>(packet.data());
            auto n = server ? sendto(socket, data, int(pending), 0, addr(peer), sizeof(peer))
                            : ::send(socket, data, int(pending), 0);
            if (n < 0 && retry_io()) return;
            require(n == int(pending), "QUIC UDP send failed");
            pending = 0;
#if defined(__APPLE__) || defined(_WIN32)
            next_send = Clock::now() + std::chrono::milliseconds(1);
            return;
#endif
        }
    }
};
} // namespace

struct QuicTransport::Impl {
#ifdef _WIN32
    Winsock winsock;
#endif
    Socket fd = invalid_socket;
    bool server = false;
    sockaddr_in local{};
    Subnet subnet;
    Pins pins;
    struct Retired { sockaddr_in peer; Clock::time_point expires; };
    std::array<Retired, 64> recent{};
    std::unique_ptr<quiche_config, decltype(&quiche_config_free)> config{
        openrc_quiche_config_new(QUICHE_PROTOCOL_VERSION), quiche_config_free};
    std::array<Slot, seat_limit> slots{};

    ~Impl() {
        if (fd == invalid_socket) return;
#ifdef _WIN32
        closesocket(fd);
#else
        ::close(fd);
#endif
    }

    void setup(const std::string &dir, bool mutual) {
        auto *cfg = config.get();
        require(cfg && std::string_view(quiche_version()) == "0.30.2", "expected quiche 0.30.2");
#ifdef _WIN32
        const bool absolute = std::filesystem::u8path(dir).is_absolute();
#else
        const bool absolute = !dir.empty() && dir.front() == '/';
#endif
        require((server && dir == ".") || (absolute && dir.find('\0') == std::string::npos),
                "absolute QUIC fixture directory required");
#ifdef _WIN32
        const auto pem = pem_directory(dir);
#else
        const auto &pem = dir;
#endif
        if (server || mutual) {
            auto file = pem + (server ? "/server" : "/pilot");
            require(quiche_config_load_cert_chain_from_pem_file(cfg, (file + ".pem").c_str()) == 0 &&
                    quiche_config_load_priv_key_from_pem_file(cfg, (file + ".key").c_str()) == 0,
                    "QUIC credentials unavailable");
        }
        if (!server || mutual) {
            quiche_config_verify_peer(cfg, true);
            require(quiche_config_load_verify_locations_from_file(cfg, (pem + "/ca.pem").c_str()) == 0,
                    "QUIC CA unavailable");
        }
        if (server) quiche_config_set_initial_max_streams_bidi(cfg, 1);
        if (mutual) {
            pins.load(0, dir + (server ? "/pilot.der" : "/server.der"));
            if (server) {
                for (std::size_t i = 1; i < seat_limit; ++i)
                    pins.load(i, dir + "/pilot" + std::to_string(i + 1) + ".der");
            }
        }
        std::array<std::uint8_t, 1 + protocol.size()> alpn{protocol.size()};
        protocol.copy(reinterpret_cast<char *>(alpn.data() + 1), protocol.size());
        require(quiche_config_set_application_protos(cfg, alpn.data(), alpn.size()) == 0, "QUIC ALPN failed");
        quiche_config_set_max_idle_timeout(cfg, 5000);
        quiche_config_set_max_recv_udp_payload_size(cfg, mtu);
        quiche_config_set_max_send_udp_payload_size(cfg, mtu);
        quiche_config_set_initial_max_data(cfg, stream_limit);
        quiche_config_set_initial_max_stream_data_bidi_local(cfg, stream_limit);
        quiche_config_set_initial_max_stream_data_bidi_remote(cfg, stream_limit);
        quiche_config_set_max_connection_window(cfg, stream_limit);
        quiche_config_set_max_stream_window(cfg, stream_limit);
        quiche_config_set_disable_active_migration(cfg, true);
#if defined(__APPLE__) || defined(_WIN32)
        // Congestion control stays enabled. Slot::flush paces the UDP sends.
        quiche_config_enable_pacing(cfg, false);
#endif
        quiche_config_enable_dgram(cfg, true, 4, 1);
    }

    void advance() {
        const auto now = Clock::now();
        for (auto &slot : slots) {
            slot.advance();
            if (!slot.retiring || (!quiche_conn_is_closed(slot.conn.get()) && now < slot.deadline)) continue;
            // Quarantine the old tuple before clearing any remaining wire state.
            // If the fixed table is full, wait for an entry instead of evicting one.
            for (auto &entry : recent) {
                if (entry.expires > now) continue;
                entry = {slot.peer, now + handshake_limit};
                slot = Slot{};
                break;
            }
        }
    }

    Slot *route(sockaddr_in peer, std::uint8_t *data, std::size_t size) {
        Slot *free_slot = nullptr;
        for (auto &slot : slots) {
            if (slot.conn && same_endpoint(slot.peer, peer)) return &slot;
            if (!slot.conn && !free_slot) free_slot = &slot;
        }
        if (!server || !free_slot || !initial(data, size)) return nullptr;
        auto now = Clock::now();
        for (const auto &entry : recent)
            if (entry.expires > now && same_endpoint(entry.peer, peer)) return nullptr;
        free_slot->open(true, config.get(), local, peer);
        return free_slot;
    }

    void read_packets() {
        // A one-byte sentinel also rejects truncated packets on platforms
        // that do not return the original length with MSG_TRUNC.
        std::array<std::uint8_t, mtu + 1> packet{};
        for (int budget = 0; budget < 64; ++budget) {
            sockaddr_in peer{};
            socklen_t len = sizeof(peer);
#ifdef _WIN32
            auto *data = reinterpret_cast<char *>(packet.data());
            if (!server) peer = slots[0].peer;
            auto n = server ? recvfrom(fd, data, int(packet.size()), 0, addr(peer), &len)
                            : recv(fd, data, int(packet.size()), 0);
            if (n < 0 && WSAGetLastError() == WSAEMSGSIZE) continue;
#else
            auto n = recvfrom(fd, packet.data(), packet.size(), 0, addr(peer), &len);
#endif
            if (n < 0 && retry_io()) return;
            require(n >= 0, "QUIC UDP receive failed");
            if (!n || n > ssize_t(mtu) || len != sizeof(peer) || peer.sin_family != AF_INET ||
                !subnet.allows(peer.sin_addr) || !peer.sin_port || same_endpoint(peer, local)) continue;
            const auto size = static_cast<std::size_t>(n);
            auto *slot = route(peer, packet.data(), size);
            if (!slot) continue;
            slot->ingest(local, packet.data(), size, pins);
            if (server && slot->ready && slot->identity > 0) {
                for (const auto &other : slots)
                    if (&other != slot && other.ready && other.identity == slot->identity) slot->finish(1);
            }
        }
    }
};

QuicTransport::QuicTransport(bool server, std::uint16_t port, const std::string &cert_dir,
                             const std::string &address)
    : QuicTransport(server, port, cert_dir, address, true) {}

QuicTransport::QuicTransport(bool server, std::uint16_t port, const std::string &cert_dir)
    : QuicTransport(server, port, cert_dir, "127.0.0.1", false) {}

QuicTransport::QuicTransport(bool server, std::uint16_t port, const std::string &cert_dir,
                             const std::string &address, bool mutual)
    : impl_(std::make_unique<Impl>()) {
    require(server || port, "missing QUIC relay port");
    sockaddr_in relay{};
#ifdef __APPLE__
    relay.sin_len = sizeof(relay);
#endif
    relay.sin_family = AF_INET;
    relay.sin_port = htons(port);
    require(address.size() < INET_ADDRSTRLEN && address.find('\0') == std::string::npos &&
            inet_pton(AF_INET, address.c_str(), &relay.sin_addr) == 1, "expected numeric IPv4 relay address");
    const auto ip = ntohl(relay.sin_addr.s_addr);
    auto &io = *impl_;
    require(test_ip(ip) || private_ip(ip) || (mutual && vpn_relay(ip, server, &io.subnet.vpn_remote)),
            "expected local LAN, paired VPN or test loopback address");
    io.server = server;
    io.setup(cert_dir, mutual);
#ifdef _WIN32
    io.fd = WSASocketW(AF_INET, SOCK_DGRAM, IPPROTO_UDP, nullptr, 0, WSA_FLAG_NO_HANDLE_INHERIT);
    u_long nonblocking = 1;
    require(io.fd != invalid_socket && ioctlsocket(io.fd, FIONBIO, &nonblocking) == 0, "cannot configure QUIC socket");
#elif defined(__APPLE__)
    io.fd = socket(AF_INET, SOCK_DGRAM, 0);
    require(io.fd >= 0 && fcntl(io.fd, F_SETFD, FD_CLOEXEC) == 0 &&
            fcntl(io.fd, F_SETFL, O_NONBLOCK) == 0, "cannot configure QUIC socket");
#else
    io.fd = socket(AF_INET, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
#endif
    require(io.fd != invalid_socket, "cannot open QUIC socket");
    if (server) {
        io.subnet.select(relay.sin_addr, relay.sin_addr);
        require(bind(io.fd, addr(relay), sizeof(relay)) == 0, "QUIC relay bind failed");
    } else {
        require(connect(io.fd, addr(relay), sizeof(relay)) == 0, "QUIC relay route failed");
    }
    socklen_t len = sizeof(io.local);
    require(getsockname(io.fd, addr(io.local), &len) == 0, "QUIC local address unavailable");
    if (!server) {
        io.subnet.select(io.local.sin_addr, relay.sin_addr);
        io.slots[0].open(false, io.config.get(), io.local, relay);
    }
}

QuicTransport::~QuicTransport() = default;

std::uint16_t QuicTransport::port() const { return ntohs(impl_->local.sin_port); }

void QuicTransport::poll() {
    impl_->advance();
    impl_->read_packets();
    for (auto &slot : impl_->slots) slot.flush(impl_->fd, impl_->server);
}

bool QuicTransport::vacant(std::size_t i) const { return !impl_->slots.at(i).conn; }
bool QuicTransport::connected(std::size_t i) const { return impl_->slots.at(i).ready; }
bool QuicTransport::closed(std::size_t i) const {
    const auto &slot = impl_->slots.at(i);
    return slot.ended && !slot.retiring;
}

void QuicTransport::request_ack(std::size_t i) {
    auto &slot = impl_->slots.at(i);
    if (slot.ready) quiche_conn_send_ack_eliciting(slot.conn.get());
}

bool QuicTransport::send(std::size_t i, const std::uint8_t *data, std::size_t size, bool datagram) {
    auto &slot = impl_->slots.at(i);
    if (!slot.ready || !data || !size) return false;
    if (datagram) {
        if (size > max_payload || quiche_conn_dgram_send_queue_len(slot.conn.get()) != 0) return false;
        return quiche_conn_dgram_send(slot.conn.get(), data, size) == ssize_t(size);
    }
    if (size > slot.stream.size() - (slot.end - slot.begin)) return false;
    if (size > slot.stream.size() - slot.end) {
        std::memmove(slot.stream.data(), slot.stream.data() + slot.begin, slot.end - slot.begin);
        slot.end -= slot.begin;
        slot.begin = 0;
    }
    std::memcpy(slot.stream.data() + slot.end, data, size);
    slot.end += size;
    return true;
}

bool QuicTransport::receive(std::size_t i, std::uint8_t *data, std::size_t capacity,
                            std::size_t &size, bool &datagram) {
    size = 0;
    datagram = false;
    auto &slot = impl_->slots.at(i);
    if (!slot.ready || !data || capacity < mtu) return false;
    auto *conn = slot.conn.get();
    if (quiche_conn_stream_readable(conn, 0)) {
        bool fin = false;
        std::uint64_t error = 0;
        auto n = quiche_conn_stream_recv(conn, 0, data, capacity, &fin, &error);
        if (fin || n <= 0) {
            slot.finish(1);
            return false;
        }
        size = static_cast<std::size_t>(n);
        return true;
    }
    auto n = quiche_conn_dgram_recv(conn, data, capacity);
    if (n == QUICHE_ERR_DONE) return false;
    if (n <= 0 || n > ssize_t(max_payload)) {
        slot.finish(1);
        return false;
    }
    datagram = true;
    size = static_cast<std::size_t>(n);
    return true;
}

void QuicTransport::close(std::size_t i) {
    auto &slot = impl_->slots.at(i);
    slot.finish(0);
    slot.flush(impl_->fd, impl_->server);
}

void QuicTransport::retire(std::size_t i) {
    auto &slot = impl_->slots.at(i);
    require(impl_->server && slot.ended, "only closed relay slots can be retired");
    if (!slot.retiring) {
        slot.retiring = true;
        slot.deadline = Clock::now() + handshake_limit;
    }
}

} // namespace openrc::mp
