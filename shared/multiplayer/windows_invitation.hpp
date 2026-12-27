// Private Win32 file operations for Invitation. The endpoint parser and
// certificate names are shared with the POSIX clients.
#pragma once
#include <windows.h>
#include <bcrypt.h>
#include <sddl.h>
#include <filesystem>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

namespace openrc::mp::win {
namespace fs = std::filesystem;

struct Close {
    void operator()(HANDLE handle) const { CloseHandle(handle); }
};
using Handle = std::unique_ptr<void, Close>;

inline Handle open(const fs::path &path, DWORD access, DWORD share, DWORD creation, const char *message) {
    HANDLE h = CreateFileW(path.c_str(), access, share, nullptr, creation,
                           FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS, nullptr);
    if (h == INVALID_HANDLE_VALUE) throw std::runtime_error(message);
    return Handle(h);
}

inline BY_HANDLE_FILE_INFORMATION inspect(const Handle &file, bool directory, const char *message) {
    BY_HANDLE_FILE_INFORMATION info{};
    if (GetFileType(file.get()) != FILE_TYPE_DISK || !GetFileInformationByHandle(file.get(), &info) ||
        (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) ||
        bool(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != directory)
        throw std::runtime_error(message);
    return info;
}

// Keep every ancestor open without write or delete sharing until the last use.
// Reject network shares, drive-relative paths, alternate streams and junctions.
struct Folder {
    fs::path path;
    std::vector<Handle> handles;
    BY_HANDLE_FILE_INFORMATION info{};

    explicit Folder(const std::string &input, const char *message) {
        if (input.size() < 3 || input.size() >= MAX_PATH * 4 || input.find('\0') != std::string::npos ||
            input[1] != ':' || (input[2] != '/' && input[2] != '\\') || input.find(':', 2) != std::string::npos)
            throw std::runtime_error(message);
        fs::path absolute;
        try { absolute = fs::u8path(input).make_preferred(); }
        catch (const std::exception &) { throw std::runtime_error(message); }
        path = absolute.root_path();
        if (!absolute.is_absolute() || path.native().size() != 3 || GetDriveTypeW(path.c_str()) != DRIVE_FIXED)
            throw std::runtime_error(message);
        const auto pin = [&] {
            handles.push_back(open(path, FILE_READ_ATTRIBUTES, FILE_SHARE_READ, OPEN_EXISTING, message));
            info = inspect(handles.back(), true, message);
        };
        pin();
        for (const auto &part : absolute.relative_path()) {
            if (part.empty()) continue;
            if (part.native().back() == L'.' || part.native().back() == L' ') throw std::runtime_error(message);
            path /= part;
            pin();
        }
    }

    bool same(const Folder &other) const {
        return info.dwVolumeSerialNumber == other.info.dwVolumeSerialNumber &&
               info.nFileIndexHigh == other.info.nFileIndexHigh && info.nFileIndexLow == other.info.nFileIndexLow;
    }

    std::string read(const char *name, const char *message) const {
        // No write or delete sharing. Both metadata checks and the read
        // refer to one disk handle even if another pilot replaces a file.
        auto file = open(path / name, GENERIC_READ, FILE_SHARE_READ, OPEN_EXISTING, message);
        const auto before = inspect(file, false, message);
        if (before.nNumberOfLinks != 1 || before.nFileSizeHigh || !before.nFileSizeLow || before.nFileSizeLow > 8192)
            throw std::runtime_error(message);
        std::string bytes(before.nFileSizeLow, '\0');
        DWORD count{};
        if (!ReadFile(file.get(), bytes.data(), before.nFileSizeLow, &count, nullptr) || count != before.nFileSizeLow)
            throw std::runtime_error(message);
        const auto after = inspect(file, false, message);
        if (after.nNumberOfLinks != 1 || after.nFileSizeHigh || after.nFileSizeLow != count ||
            CompareFileTime(&before.ftLastWriteTime, &after.ftLastWriteTime))
            throw std::runtime_error(message);
        return bytes;
    }
};

inline std::string random_name(const char *message) {
    unsigned char bytes[16];
    if (BCryptGenRandom(nullptr, bytes, sizeof(bytes), BCRYPT_USE_SYSTEM_PREFERRED_RNG) != 0)
        throw std::runtime_error(message);
    std::string name = "club-";
    constexpr char digits[] = "0123456789abcdef";
    for (auto b : bytes) {
        name += digits[b >> 4];
        name += digits[b & 15];
    }
    return name;
}

struct Snapshot {
    Folder parent;
    fs::path path;
    Handle directory;
    std::vector<fs::path> files;

    Snapshot(const std::string &work, const char *message) : parent(work, message) {}
    void create(const char *message) {
        auto candidate = parent.path / random_name(message);
        DWORD flags{};
        if (!GetVolumeInformationW(candidate.root_path().c_str(), nullptr, 0, nullptr, nullptr, &flags, nullptr, 0) ||
            !(flags & FILE_PERSISTENT_ACLS)) throw std::runtime_error(message);
        // Protect the folder from inherited access. The owner-only rule
        // also applies to every credential created inside it.
        PSECURITY_DESCRIPTOR descriptor{};
        if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(
                L"D:P(A;OICI;FA;;;OW)", SDDL_REVISION_1, &descriptor, nullptr))
            throw std::runtime_error(message);
        SECURITY_ATTRIBUTES attributes{sizeof(SECURITY_ATTRIBUTES), descriptor, FALSE};
        const auto created = CreateDirectoryW(candidate.c_str(), &attributes);
        LocalFree(descriptor);
        if (!created) throw std::runtime_error(message);
        path.swap(candidate);
        directory = open(path, FILE_READ_ATTRIBUTES, FILE_SHARE_READ, OPEN_EXISTING, message);
        inspect(directory, true, message);
        files.reserve(4);
    }
    void write(const char *name, const std::string &bytes, const char *message) {
        auto destination = path / name;
        auto file = open(destination, GENERIC_WRITE, 0, CREATE_NEW, message);
        files.push_back(std::move(destination));
        DWORD count{};
        if (!WriteFile(file.get(), bytes.data(), DWORD(bytes.size()), &count, nullptr) || count != bytes.size())
            throw std::runtime_error(message);
    }
    ~Snapshot() {
        for (const auto &file : files) DeleteFileW(file.c_str());
        directory.reset();
        if (!path.empty()) RemoveDirectoryW(path.c_str());
    }
};
} // namespace openrc::mp::win
