#include "tape_io.hpp"
#ifdef __APPLE__
#include <CommonCrypto/CommonDigest.h>
#elif defined(_WIN32)
#include <windows.h>
#include <bcrypt.h>
#else
#include <openssl/evp.h>
#endif

#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <fstream>
#include <limits>
#include <stdexcept>
#include <utility>

namespace shadows {
namespace {
// This lab profile is flat. No external resources, graph references or implicit padding.
constexpr std::size_t header = 184, frame_stride = 64, triangle_stride = 80;
constexpr std::size_t max_frames = 4096, max_triangles = 200000;
constexpr std::size_t max_bytes = header + max_frames * frame_stride + max_triangles * triangle_stride;
constexpr std::uint64_t magic = 0x315744485343524fULL; // ORCSHDW1
constexpr std::uint32_t version = 1, render_xyz = 1;
static_assert(std::numeric_limits<double>::is_iec559 && sizeof(double) == 8);

void require(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

using Digest = std::array<std::uint8_t, 32>;
Digest digest(View bytes) {
    Digest result;
#ifdef __APPLE__
    require(bytes.size() <= std::numeric_limits<CC_LONG>::max() &&
            CC_SHA256(bytes.data(), static_cast<CC_LONG>(bytes.size()), result.data()), "SHA-256 failed");
#elif defined(_WIN32)
    BCRYPT_ALG_HANDLE algorithm = nullptr;
    require(bytes.size() <= std::numeric_limits<ULONG>::max() &&
            BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, 0) == 0, "SHA-256 unavailable");
    // CNG declares the input buffer mutable even for its one-shot hash.
    const auto status = BCryptHash(algorithm, nullptr, 0, const_cast<PUCHAR>(bytes.data()),
                                   static_cast<ULONG>(bytes.size()), result.data(), static_cast<ULONG>(result.size()));
    const auto closed = BCryptCloseAlgorithmProvider(algorithm, 0);
    require(status == 0 && closed == 0, "SHA-256 failed");
#else
    unsigned length = 0;
    require(EVP_Digest(bytes.data(), bytes.size(), result.data(), &length,
                       EVP_sha256(), nullptr) == 1 && length == result.size(), "SHA-256 failed");
#endif
    return result;
}

struct Writer {
    Bytes data;
    void word(std::uint64_t value, unsigned width = 8) {
        for (unsigned i = 0; i < width; ++i)
            data.push_back(static_cast<std::uint8_t>(value >> (8 * i)));
    }
    void point(Point p) {
        for (double x : {p.x, p.y, p.z}) word(std::bit_cast<std::uint64_t>(x));
    }
    void append(View bytes) { data.insert(data.end(), bytes.begin(), bytes.end()); }
    void chunk(unsigned kind, unsigned stride, std::size_t start, View bytes) {
        word(kind, 4);
        word(stride, 4);
        word(start);
        word(bytes.size());
        word(bytes.size() / stride);
        append(digest(bytes));
    }
};

struct Reader {
    View rest;
    View take(std::size_t n) {
        require(n <= rest.size(), "truncated tape");
        auto out = rest.first(n);
        rest = rest.subspan(n);
        return out;
    }
    std::uint64_t word(unsigned width = 8) {
        auto bytes = take(width);
        std::uint64_t value = 0;
        for (unsigned i = 0; i < width; ++i) value |= std::uint64_t(bytes[i]) << (8 * i);
        return value;
    }
    double scalar() {
        double x = std::bit_cast<double>(word());
        require(std::isfinite(x) && std::abs(x) <= 1e6, "invalid coordinate");
        return x;
    }
    Point point() { return {scalar(), scalar(), scalar()}; }
    void verify(View data) {
        auto expected = digest(data);
        auto actual = take(expected.size());
        require(std::equal(actual.begin(), actual.end(), expected.begin()), "digest mismatch");
    }
    View chunk(View bytes, unsigned kind, unsigned stride, std::size_t offset, std::size_t limit) {
        require(word(4) == kind && word(4) == stride, "invalid chunk type or stride");
        require(word() == offset, "noncanonical chunk offset");
        const auto size = word(), count = word();
        require(count && count <= limit && count * stride == size && size <= bytes.size() - offset,
                "invalid chunk length");
        auto data = bytes.subspan(offset, size);
        verify(data);
        return data;
    }
};

bool valid_area(const Triangle& t) {
    const Point u{t.b.x-t.a.x, t.b.y-t.a.y, t.b.z-t.a.z};
    const Point v{t.c.x-t.a.x, t.c.y-t.a.y, t.c.z-t.a.z};
    return std::hypot(u.y*v.z-u.z*v.y, u.z*v.x-u.x*v.z, u.x*v.y-u.y*v.x) > 0;
}
} // namespace

std::string sha256(View bytes) {
    std::string hex;
    for (auto byte : digest(bytes)) {
        constexpr char digits[] = "0123456789abcdef";
        hex += digits[byte >> 4];
        hex += digits[byte & 15];
    }
    return hex;
}

Bytes encode_tape(const Tape& tape) {
    require(!tape.frames.empty() && tape.frames.size() <= max_frames, "frame budget");
    Writer frames, triangles;
    for (const auto& frame : tape.frames) {
        auto first = triangles.data.size() / triangle_stride;
        require(frame.triangles.size() <= max_triangles - first, "triangle budget");
        frames.word(frame.epoch);
        frames.word(frame.sequence);
        frames.word(frame.tick);
        frames.point(frame.light);
        frames.word(first);
        frames.word(frame.triangles.size());
        for (const auto& t : frame.triangles) {
            triangles.word(t.id, 4);
            triangles.word(t.casts, 4);
            triangles.point(t.a);
            triangles.point(t.b);
            triangles.point(t.c);
        }
    }
    Writer manifest, out;
    manifest.chunk(1, frame_stride, header, frames.data);
    manifest.chunk(2, triangle_stride, header + frames.data.size(), triangles.data);
    out.word(magic);
    out.word(version, 4);
    out.word(render_xyz, 4);
    out.word(header + frames.data.size() + triangles.data.size());
    out.append(digest(manifest.data));
    out.append(manifest.data);
    out.append(frames.data);
    out.append(triangles.data);
    // Never publish an invalid fixture even if the generator itself regresses.
    decode_tape(out.data);
    return out.data;
}

Tape decode_tape(View bytes) {
    require(bytes.size() >= header && bytes.size() <= max_bytes, "invalid tape length");
    Reader input{bytes};
    require(input.word() == magic && input.word(4) == version && input.word(4) == render_xyz,
            "unsupported tape");
    require(input.word() == bytes.size(), "file length mismatch");
    input.verify(bytes.subspan(56, header - 56));
    Reader frames{input.chunk(bytes, 1, frame_stride, header, max_frames)};
    const auto start = header + frames.rest.size();
    Reader triangles{input.chunk(bytes, 2, triangle_stride, start, max_triangles)};
    require(triangles.rest.size() == bytes.size() - start, "unclaimed bytes");

    Tape result;
    std::size_t next = 0;
    while (!frames.rest.empty()) {
        Frame f{frames.word(), frames.word(), frames.word(), frames.point(), {}};
        require(f.epoch && f.sequence, "zero generation");
        if (!result.frames.empty()) {
            const auto& prev = result.frames.back();
            require(f.epoch > prev.epoch || (f.epoch == prev.epoch &&
                    f.sequence > prev.sequence && f.tick >= prev.tick), "stale frame");
        }
        require(f.light.y > 0 && std::abs(std::hypot(f.light.x, f.light.y, f.light.z) - 1) < 1e-12,
                "invalid light");
        require(frames.word() == next, "aliased triangle range");
        const auto count = frames.word();
        require(count && count <= triangles.rest.size() / triangle_stride, "invalid draw range");
        f.triangles.reserve(count);
        for (std::size_t i = 0; i < count; ++i) {
            auto id = static_cast<std::uint32_t>(triangles.word(4));
            auto flags = triangles.word(4);
            require(id && flags <= 1, "invalid surface");
            Triangle t{id, flags == 1, triangles.point(), triangles.point(), triangles.point()};
            require(valid_area(t), "degenerate triangle");
            f.triangles.push_back(t);
        }
        next += count;
        result.frames.push_back(std::move(f));
    }
    require(triangles.rest.empty(), "unused triangles");
    return result;
}

Tape load_tape(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    require(file.is_open(), "missing tape");
    auto size = file.tellg();
    require(size >= std::streampos(header) && size <= std::streampos(max_bytes), "invalid tape length");
    Bytes data(static_cast<std::size_t>(size));
    file.seekg(0);
    require(file.read(reinterpret_cast<char*>(data.data()), size) && file.peek() == EOF, "tape read failed");
    return decode_tape(data);
}
} // namespace shadows
