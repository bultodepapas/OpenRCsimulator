// Run from test_echo.sh after trial_credentials.sh has produced pilot1/.
#include "invitation.hpp"

#include <cstdio>
#include <filesystem>
#include <fstream>

using openrc::mp::Invitation;
namespace fs = std::filesystem;

namespace {
constexpr const char *files[] = {"ca.pem", "pilot.pem", "pilot.key", "server.der"};
int checks = 0;

void expect(bool ok) {
    if (!ok) throw std::runtime_error("Check failed at " + std::to_string(checks + 1));
    ++checks;
}

struct Temp {
    fs::path path;
#ifdef _WIN32
    explicit Temp(const std::string &base) : path(fs::path(base) / openrc::mp::win::random_name("No test ID")) {
        expect(fs::create_directory(path));
    }
#else
    explicit Temp(const std::string &base) {
        std::string pattern = base + "/test-invite-XXXXXX";
        expect(::mkdtemp(pattern.data()) != nullptr);
        path = pattern;
    }
#endif
    ~Temp() {
        std::error_code ignored;
#ifdef _WIN32
        // MinGW remove_all can traverse links, including on test failure.
        for (const auto name : {"alias", "link"})
            RemoveDirectoryW((path / name).c_str());
#endif
        fs::remove_all(path, ignored);
    }
};

void peer_option(const char *value) {
#ifdef _WIN32
    if (_putenv_s("OPENRC_CLUB_VPN_PEER", value ? value : "")) throw std::runtime_error("Can't set VPN peer");
#else
    if (value) setenv("OPENRC_CLUB_VPN_PEER", value, 1);
    else unsetenv("OPENRC_CLUB_VPN_PEER");
#endif
}

std::string read_file(const fs::path &path) {
    std::ifstream in(path, std::ios::binary);
    return {std::istreambuf_iterator<char>(in), {}};
}

void put(const fs::path &path, const std::string &bytes) {
    std::ofstream out(path, std::ios::binary);
    expect(bool(out.write(bytes.data(), bytes.size())));
}

void rejects(const fs::path &dir, const fs::path &work) {
    try {
        Invitation bad(dir.u8string(), work.u8string());
    } catch (const std::runtime_error &e) {
        std::string message = e.what();
        expect(!message.empty() && message.find('/') == std::string::npos);
        return;
    }
    throw std::runtime_error("Invalid invitation accepted");
}
} // namespace

int main(int argc, char **argv) try {
    expect(argc == 2);
    Temp test(argv[1]);
    fs::path base = test.path;
    auto target = base / "target";
    fs::create_directory(target);
    auto dir = target / "selected";
    auto work = base / "work";
    fs::create_directory(dir);
    fs::create_directory(work);
    for (auto name : files) fs::copy_file(fs::path(argv[1]) / "pilot1" / name, dir / name);
    auto endpoint = dir / "endpoint";
    put(dir / "ignored.gd", "ignored");
    for (auto host : {"127.0.0.1", "127.0.0.2", "10.1.2.3", "172.16.0.1", "172.31.255.254", "192.168.2.3"}) {
        put(endpoint, std::string(host) + "\n65535\n");
        Invitation a(dir.u8string(), work.u8string()), b(dir.u8string(), work.u8string());
        expect(a.address == host && a.port == 65535 && a.credentials != b.credentials);
        auto copy = fs::u8path(a.credentials);
#ifdef _WIN32
        expect(copy.parent_path() == work && fs::is_directory(copy));
#else
        expect(copy.parent_path() == work && fs::status(copy).permissions() == fs::perms::owner_all);
#endif
        expect(std::distance(fs::directory_iterator(copy), fs::directory_iterator{}) == 4);
        for (auto name : files) {
#ifndef _WIN32
            expect(fs::status(copy / name).permissions() == (fs::perms::owner_read | fs::perms::owner_write));
#endif
            expect(read_file(copy / name) == read_file(dir / name) && !fs::equivalent(copy / name, dir / name));
        }
        auto key = dir / "pilot.key";
        fs::rename(key, dir / "original");
        put(key, "replacement");
        expect(read_file(copy / "pilot.key") == read_file(dir / "original"));
        fs::remove(key);
        fs::rename(dir / "original", key);
    }
    expect(fs::is_empty(work));
    // Selecting a folder never opts the process into the VPN. A client
    // must name its exact relay. The server must name distinct guests.
    peer_option(nullptr);
    put(endpoint, "100.75.2.8\n42\n");
    rejects(dir, work);
    for (auto peer : {"100.75.2.9", "100.75.2.8/32", "100.75.2.8 ", "invalid"}) {
        peer_option(peer);
        rejects(dir, work);
    }
    peer_option("100.75.2.8");
    expect(Invitation(dir.u8string(), work.u8string()).address == "100.75.2.8");
    expect(!openrc::mp::vpn_relay(0x644b0208, true));
    expect(openrc::mp::vpn_relay(0x644b0209, true));
    peer_option("100.75.2.8,100.75.2.9,100.75.2.10");
    rejects(dir, work); // A relay allowlist never authorizes a client.
    openrc::mp::VpnPeers guests{};
    expect(openrc::mp::vpn_relay(0x644b020b, true, &guests));
    expect(guests == openrc::mp::VpnPeers{0x644b0208, 0x644b0209, 0x644b020a});
    expect(!openrc::mp::vpn_relay(0x644b020a, true));
    for (auto peers : {"100.75.2.8,100.75.2.8", "100.75.2.8,100.75.2.9,100.75.2.10,100.75.2.12",
                       "100.75.2.8,", ",100.75.2.8", "100.75.2.8,,100.75.2.9", "100.75.2.8,8.8.8.8",
                       "100.75.2.8,100.100.100.100", "100.75.2.8, 100.75.2.9"}) {
        peer_option(peers);
        expect(!openrc::mp::vpn_relay(0x644b020b, true));
    }
    for (auto host : {"100.64.0.0", "100.127.255.255", "100.100.100.100", "100.128.0.1", "8.8.8.8"}) {
        peer_option(host);
        put(endpoint, std::string(host) + "\n42\n");
        rejects(dir, work);
    }
    peer_option(nullptr);
    for (auto host : {"", "127.0.0.3", "localhost", "0.0.0.0", "8.8.8.8", "10.0.0.0",
                      "172.15.1.1", "172.32.1.1", "192.168.255.255", "192.168.0.256", "10.1.02.3",
                      "::1", "224.0.0.1", "10.1.2.3 ", "10.0.1.2:9999", "10.1.1.1\r"}) {
        put(endpoint, std::string(host) + "\n42\n");
        rejects(dir, work);
    }
    for (auto port : {"", "0", "02", "65536", "-1", "+1", "1 ", " 1", "1\n2", "1\r", "2\n"}) {
        put(endpoint, std::string("10.1.2.3\n") + port + "\n");
        rejects(dir, work);
    }
    put(endpoint, std::string("10.1.2.3\0a\n1\n", 13));
    rejects(dir, work);
    put(endpoint, "10.1.2.3\n1");
    rejects(dir, work);
    put(endpoint, "10.1.2.3\n1\n");
    rejects("relative", work);
    rejects(dir, "relative");
    rejects(dir, dir);
    rejects(dir.string() + std::string("\0x", 2), work);
    rejects(dir, work.string() + std::string("\0x", 2));
    bool symlinks = true;
    const auto alias = base / "alias";
#ifdef _WIN32
    rejects("//server/share/invitation", work);
    rejects("C:relative", work);
    rejects(dir.string() + ":stream", work);
    rejects(base / ".." / base.filename() / "target" / "selected", work);
    rejects(dir.string() + ".", work);
    rejects(dir.string() + " ", work);
    const auto unicode = base / L"\u6d4b\u8bd5";
    fs::create_directory(unicode);
    {
        Invitation invitation(dir.u8string(), unicode.u8string());
        expect(fs::u8path(invitation.credentials).parent_path() == unicode);
    }
    expect(fs::is_empty(unicode));
    // A temporary path's destructor can overwrite GetLastError().
    if (!CreateSymbolicLinkW(alias.c_str(), target.c_str(), SYMBOLIC_LINK_FLAG_DIRECTORY)) {
        const auto error = GetLastError();
        if (error != ERROR_PRIVILEGE_NOT_HELD)
            throw std::runtime_error("Cannot create test directory link, Win32 error " + std::to_string(error));
        std::puts("Skipping symbolic link checks without Windows link privilege.");
        symlinks = false;
    }
#else
    fs::create_directory_symlink(target, alias);
#endif
    if (symlinks) {
        rejects(alias / "selected", work);
        const auto link = base / "link";
#ifdef _WIN32
        expect(CreateSymbolicLinkW(link.c_str(), dir.c_str(), SYMBOLIC_LINK_FLAG_DIRECTORY));
#else
        fs::create_directory_symlink(dir, link);
#endif
        rejects(link / "", work);
#ifdef _WIN32
        expect(RemoveDirectoryW(alias.c_str()) && RemoveDirectoryW(link.c_str()));
#endif
    }
    for (auto name : {"endpoint", "ca.pem", "pilot.key", "pilot.pem", "server.der"}) {
        auto file = dir / name;
        auto original = dir / "original";
        fs::rename(file, original);
        rejects(dir, work);
        fs::create_directory(file);
        rejects(dir, work);
        fs::remove(file);
#ifdef _WIN32
        expect(CreateHardLinkW(file.c_str(), original.c_str(), nullptr));
#else
        fs::create_hard_link(original, file);
#endif
        rejects(dir, work);
        fs::remove(file);
        if (symlinks) {
#ifdef _WIN32
            expect(CreateSymbolicLinkW(file.c_str(), original.c_str(), 0));
            rejects(dir, work);
            expect(DeleteFileW(file.c_str()));
#else
            fs::create_symlink(original, file);
            rejects(dir, work);
            fs::remove(file);
#endif
        }
#ifndef _WIN32
        expect(::mkfifo(file.c_str(), 0600) == 0);
        rejects(dir, work);
        fs::remove(file);
#endif
        put(file, "");
        rejects(dir, work);
        put(file, std::string(8193, 'x'));
        rejects(dir, work);
        fs::remove(file);
        fs::rename(original, file);
        expect(fs::is_empty(work));
    }
    std::printf("MP-PUB invitations PASS. %d checks.\n", checks);
    return 0;
} catch (const std::exception &e) {
    std::fprintf(stderr, "MP-PUB invitations FAIL. %s\n", e.what());
    return 1;
}
