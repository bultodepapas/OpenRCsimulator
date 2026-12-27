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
    std::string path;
    explicit Temp(const std::string &base) : path(base + "/test-invite-XXXXXX") {
        expect(::mkdtemp(path.data()) != nullptr);
    }
    ~Temp() {
        std::error_code ignored;
        fs::remove_all(path, ignored);
    }
};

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
        Invitation bad(dir, work);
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
    auto dir = base / "selected";
    auto work = base / "work";
    fs::create_directory(dir);
    fs::create_directory(work);
    for (auto name : files) fs::copy_file(fs::path(argv[1]) / "pilot1" / name, dir / name);
    auto endpoint = dir / "endpoint";
    put(dir / "ignored.gd", "ignored");
    for (auto host : {"127.0.0.1", "127.0.0.2", "10.1.2.3", "172.16.0.1", "172.31.255.254", "192.168.2.3"}) {
        put(endpoint, std::string(host) + "\n65535\n");
        Invitation a(dir, work), b(dir, work);
        expect(a.address == host && a.port == 65535 && a.credentials != b.credentials);
        auto copy = fs::path(a.credentials);
        expect(copy.parent_path() == work && fs::status(copy).permissions() == fs::perms::owner_all);
        expect(std::distance(fs::directory_iterator(copy), fs::directory_iterator{}) == 4);
        for (auto name : files) {
            expect(fs::status(copy / name).permissions() == (fs::perms::owner_read | fs::perms::owner_write));
            expect(read_file(copy / name) == read_file(dir / name) && !fs::equivalent(copy / name, dir / name));
        }
        auto key = dir / "pilot.key";
        fs::rename(key, dir / "original");
        put(key, "replacement");
        expect(read_file(copy / "pilot.key") == read_file(dir / "original"));
        fs::rename(dir / "original", key);
    }
    expect(fs::is_empty(work));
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
    fs::create_directory_symlink(base, base / "alias");
    rejects(base / "alias" / "selected", work);
    fs::create_directory_symlink(dir, base / "link");
    rejects(base / "link" / "", work);
    for (auto name : {"endpoint", "ca.pem", "pilot.key", "pilot.pem", "server.der"}) {
        auto file = dir / name;
        auto original = dir / "original";
        fs::rename(file, original);
        rejects(dir, work);
        fs::create_directory(file);
        rejects(dir, work);
        fs::remove(file);
        fs::create_hard_link(original, file);
        rejects(dir, work);
        fs::remove(file);
        fs::create_symlink(original, file);
        rejects(dir, work);
        fs::remove(file);
        expect(::mkfifo(file.c_str(), 0600) == 0);
        rejects(dir, work);
        fs::remove(file);
        put(file, "");
        rejects(dir, work);
        put(file, std::string(8193, 'x'));
        rejects(dir, work);
        fs::rename(original, file);
        expect(fs::is_empty(work));
    }
    std::printf("MP-PUB invitations PASS. %d checks.\n", checks);
    return 0;
} catch (const std::exception &e) {
    std::fprintf(stderr, "MP-PUB invitations FAIL. %s\n", e.what());
    return 1;
}
