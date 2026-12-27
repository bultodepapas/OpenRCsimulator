// MP-PUB-02b. Pilot invitations contain data only. The transport sees
// a private snapshot for one client, never the user-selected directory.
#pragma once
#include "private_route.hpp"

#ifdef _WIN32
#include "windows_invitation.hpp"
#else
#include <fcntl.h>
#include <limits.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#include <charconv>
#include <cstdint>
#include <cstdlib>
#include <stdexcept>
#include <string>

namespace openrc::mp {

class Invitation {
    static constexpr const char *files[] = {"ca.pem", "pilot.pem", "pilot.key", "server.der"};
    static constexpr const char *invalid = "Missing or invalid files. Request a fresh Club invitation.";
    static constexpr const char *staging = "Cannot prepare private credentials. Restart the Club launcher.";
#ifdef _WIN32
    win::Snapshot snapshot_;
#else
#ifdef __APPLE__
    static constexpr int folder_flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
#else
    static constexpr int folder_flags = O_PATH | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
#endif

    struct Fd {
        int value;
        explicit Fd(int fd) : value(fd) {}
        Fd(const Fd &) = delete;
        Fd &operator=(const Fd &) = delete;
        ~Fd() { if (value >= 0) ::close(value); }
    };

    // This member also cleans a partially copied invitation if construction fails.
    struct Snapshot {
        std::string path;
        Fd folder{-1};
        ~Snapshot() {
            if (folder.value >= 0)
                for (auto name : files) ::unlinkat(folder.value, name, 0);
            if (!path.empty()) ::rmdir(path.c_str());
        }
    } snapshot_;

    // Resolve each component separately so an intermediate link, including
    // one followed by a trailing slash, cannot redirect the selection.
    static int open_folder(const std::string &path, const char *message) {
        if (path.empty() || path.front() != '/' || path.size() >= PATH_MAX ||
            path.find('\0') != std::string::npos) throw std::runtime_error(message);
        Fd folder(::open("/", folder_flags));
        for (std::size_t start = 1; start < path.size();) {
            auto end = path.find('/', start);
            auto part = path.substr(start, end - start);
            if (!part.empty()) {
                if (part == "..") throw std::runtime_error(message);
                int next = ::openat(folder.value, part.c_str(), folder_flags);
                if (next < 0) throw std::runtime_error(message);
                ::close(folder.value);
                folder.value = next;
            }
            if (end == std::string::npos) break;
            start = end + 1;
        }
        int result = folder.value;
        folder.value = -1;
        return result;
    }

    static timespec changed(const struct stat &info) {
#ifdef __APPLE__
        return info.st_ctimespec;
#else
        return info.st_ctim;
#endif
    }

    static bool unchanged(int fd, const struct stat &before) {
        struct stat after{};
        return !::fstat(fd, &after) && after.st_dev == before.st_dev && after.st_ino == before.st_ino &&
               after.st_size == before.st_size && S_ISREG(after.st_mode) && after.st_nlink == 1 &&
               changed(after).tv_sec == changed(before).tv_sec && changed(after).tv_nsec == changed(before).tv_nsec;
    }

    static std::string read_file(int directory, const char *name) {
        struct stat info{};
#ifdef __APPLE__
        // Darwin has no procfs. Inspect without following a link, then
        // verify the opened file against that identity before reading.
        if (::fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW)) throw std::runtime_error(invalid);
#else
        // O_PATH inspects the inode without opening a device or waiting on
        // a pipe. Reopen this same inode, even if its name has been replaced.
        Fd pinned(::openat(directory, name, O_PATH | O_NOFOLLOW | O_CLOEXEC));
        if (::fstat(pinned.value, &info)) throw std::runtime_error(invalid);
#endif
        if (!S_ISREG(info.st_mode) || info.st_nlink != 1 ||
            info.st_size < 1 || info.st_size > 8192) throw std::runtime_error(invalid);
#ifdef __APPLE__
        Fd input(::openat(directory, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK | O_NOCTTY));
#else
        auto path = "/proc/self/fd/" + std::to_string(pinned.value);
        Fd input(::open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY));
#endif
        std::string bytes(info.st_size + 1, '\0');
        if (!unchanged(input.value, info) || ::read(input.value, bytes.data(), bytes.size()) != info.st_size ||
            !unchanged(input.value, info))
            throw std::runtime_error(invalid);
        bytes.resize(info.st_size);
        return bytes;
    }
#endif

    void parse_endpoint(const std::string &data) {
        // serve_lan.sh writes exactly two LF-terminated lines.
        auto split = data.find('\n');
        if (data.size() > 22 || split == std::string::npos || data.back() != '\n')
            throw std::runtime_error(invalid);
        address = data.substr(0, split);
        in_addr parsed{};
        char canonical[INET_ADDRSTRLEN]{};
        if (inet_pton(AF_INET, address.c_str(), &parsed) != 1 ||
            !inet_ntop(AF_INET, &parsed, canonical, sizeof canonical) || address != canonical)
            throw std::runtime_error("Invalid Club address. Select a private IPv4 invitation.");
        // Reject the private block boundaries here. The transport checks the
        // actual interface mask and rejects subnet and broadcast addresses.
        auto ip = ntohl(parsed.s_addr);
        if (!(ip == INADDR_LOOPBACK || ip == INADDR_LOOPBACK + 1 || vpn_relay(ip, false) ||
              (ip > 0x0a000000 && ip < 0x0affffff) ||
              (ip > 0xac100000 && ip < 0xac1fffff) ||
              (ip > 0xc0a80000 && ip < 0xc0a8ffff)))
            throw std::runtime_error("Invalid Club address. Select a private IPv4 invitation.");
        const auto *first = data.data() + split + 1;
        const auto *end = data.data() + data.size() - 1;
        if (first >= end || *first == '0') throw std::runtime_error(invalid);
        auto result = std::from_chars(first, end, port);
        if (result.ec != std::errc() || result.ptr != end || !port)
            throw std::runtime_error("Invalid Club port. Request a fresh invitation.");
    }

public:
    std::string address, credentials;
    std::uint16_t port{};

    // work is the launcher's trusted temporary directory. Keep this object
    // alive until the transport worker has closed.
    Invitation(const std::string &directory, const std::string &work)
#ifdef _WIN32
        : snapshot_(work, staging) {
        win::Folder source(directory, "Select a local invitation folder without symbolic links.");
        if (source.same(snapshot_.parent)) throw std::runtime_error(staging);
        parse_endpoint(source.read("endpoint", invalid));
        snapshot_.create(staging);
        credentials = snapshot_.path.u8string();
        for (auto name : files) snapshot_.write(name, source.read(name, invalid), staging);
    }
#else
    {
        Fd source(open_folder(directory, "Select an invitation folder without symbolic links."));
        Fd parent(open_folder(work, staging));
        struct stat a{}, b{};
        if (::fstat(source.value, &a) || ::fstat(parent.value, &b) ||
            (a.st_dev == b.st_dev && a.st_ino == b.st_ino)) throw std::runtime_error(staging);
        parse_endpoint(read_file(source.value, "endpoint"));

        auto pattern = work + "/club-XXXXXX";
        if (!::mkdtemp(pattern.data())) throw std::runtime_error(staging);
        snapshot_.path.swap(pattern);
        credentials = snapshot_.path;
        snapshot_.folder.value = ::open(credentials.c_str(), folder_flags);
        if (snapshot_.folder.value < 0) throw std::runtime_error(staging);
        for (auto name : files) {
            auto bytes = read_file(source.value, name);
            Fd dest(::openat(snapshot_.folder.value, name, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600));
            if (::write(dest.value, bytes.data(), bytes.size()) != ssize_t(bytes.size()))
                throw std::runtime_error(staging);
        }
    }
#endif
};

} // namespace openrc::mp
