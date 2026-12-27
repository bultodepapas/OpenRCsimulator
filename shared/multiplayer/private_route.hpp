// An invitation cannot opt a pilot into a routed network. Each operator
// independently selects the allowed peers on an existing point-to-point VPN.
#pragma once
#include "transport.hpp"
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <arpa/inet.h>
#endif
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdlib>
#include <string_view>

namespace openrc::mp {

inline bool vpn_host(std::uint32_t ip) {
    // Shared address space (100.64/10). Exclude the VPN service address.
    return ip > 0x64400000 && ip < 0x647fffff && ip != 0x64646464;
}

using VpnPeers = std::array<std::uint32_t, seat_limit - 1>;

// A client selects exactly one relay. The Linux host selects up to three
// distinct guest addresses. Reject the whole list if any entry is invalid.
inline bool vpn_relay(std::uint32_t ip, bool server, VpnPeers *authorized = nullptr) {
    const auto *value = std::getenv("OPENRC_CLUB_VPN_PEER");
    if (!value || !vpn_host(ip)) return false;
    std::string_view remaining(value);
    VpnPeers peers{};
    for (auto &peer : peers) {
        const auto comma = remaining.find(',');
        auto item = remaining.substr(0, comma);
        in_addr address{};
        if (item.empty() || item.size() >= INET_ADDRSTRLEN ||
            inet_pton(AF_INET, std::string(item).c_str(), &address) != 1) return false;
        const auto remote = ntohl(address.s_addr);
        if (!vpn_host(remote) || (server ? remote == ip : remote != ip) ||
            std::find(peers.begin(), peers.end(), remote) != peers.end()) return false;
        peer = remote;
        if (comma == std::string_view::npos) {
            if (authorized) *authorized = peers;
            return true;
        }
        if (!server) return false;
        remaining.remove_prefix(comma + 1);
    }
    return false;
}

} // namespace openrc::mp
