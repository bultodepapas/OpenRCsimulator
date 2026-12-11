// Offline stock cloud tile. The runtime shader remains the rendering oracle.
// Compile without fast-math or floating-point contraction; see README.md.
#include <array>
#include <cfenv>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <limits>
#include <string>
#include <vector>

namespace {
constexpr int kSize = 2048;
constexpr int kPeriod = 64;
constexpr std::uint32_t kSeed = 1253;
constexpr int kOctaves = 5;

// Match cloud_field_hash2: unsigned wrap, then convert the top 24 bits.
float hash(int x, int y, std::uint32_t seed) {
    const std::uint32_t qx = static_cast<std::uint32_t>(x) * 1597334677u;
    const std::uint32_t qy = static_cast<std::uint32_t>(y) * 3812015801u;
    const std::uint32_t n = (qx ^ qy ^ (seed * 2654435761u)) * 1597334677u;
    return static_cast<float>(n >> 8u) * (1.0f / 16777216.0f);
}

float fade(float f) {
    return f * f * f * (f * (f * 6.0f - 15.0f) + 10.0f);
}

float mix(float a, float b, float weight) {
    return a + (b - a) * weight;
}

// IEEE 754 binary32 to binary16, round-to-nearest, ties-to-even.
std::uint16_t half(float value) {
    std::uint32_t bits;
    std::memcpy(&bits, &value, sizeof(bits));
    const std::uint32_t sign = (bits >> 16) & 0x8000u;
    const std::uint32_t exponent = (bits >> 23) & 0xffu;
    std::uint32_t mantissa = bits & 0x7fffffu;
    if (exponent == 0xffu) {
        return static_cast<std::uint16_t>(sign | (mantissa ? 0x7e00u : 0x7c00u));
    }
    int e = static_cast<int>(exponent) - 127 + 15;
    if (e <= 0) {
        if (e < -10) return static_cast<std::uint16_t>(sign);
        mantissa |= 0x800000u;
        const unsigned shift = static_cast<unsigned>(14 - e);
        std::uint32_t rounded = mantissa >> shift;
        const std::uint32_t remainder = mantissa & ((1u << shift) - 1u);
        const std::uint32_t midpoint = 1u << (shift - 1u);
        if (remainder > midpoint || (remainder == midpoint && (rounded & 1u))) ++rounded;
        return static_cast<std::uint16_t>(sign | rounded);
    }
    if (e >= 31) return static_cast<std::uint16_t>(sign | 0x7c00u);
    mantissa += 0xfffu + ((mantissa >> 13) & 1u);
    if (mantissa & 0x800000u) {
        mantissa = 0;
        if (++e >= 31) return static_cast<std::uint16_t>(sign | 0x7c00u);
    }
    return static_cast<std::uint16_t>(sign | (static_cast<unsigned>(e) << 10) | (mantissa >> 13));
}

struct Axis {
    int c0;
    int c1;
    float weight;
};

struct Octave {
    int period;
    std::array<Axis, kSize> axis;
    std::vector<float> lattice;
};

std::array<Octave, kOctaves> prepare() {
    std::array<Octave, kOctaves> result;
    for (int octave = 0; octave < kOctaves; ++octave) {
        Octave &out = result[octave];
        out.period = kPeriod << octave;
        for (int i = 0; i < kSize; ++i) {
            // ((i + 0.5) * 64 / 2048) * 2^octave, exactly in binary32.
            const int numerator = (2 * i + 1) << octave;
            const int c0 = numerator / 64;
            const float f = static_cast<float>(numerator % 64) / 64.0f;
            out.axis[i] = {c0, (c0 + 1) % out.period, fade(f)};
        }
        out.lattice.resize(static_cast<std::size_t>(out.period) * out.period);
        for (int y = 0; y < out.period; ++y) {
            for (int x = 0; x < out.period; ++x) {
                out.lattice[static_cast<std::size_t>(y) * out.period + x] =
                    hash(x, y, kSeed + static_cast<std::uint32_t>(octave) * 7919u);
            }
        }
    }
    return result;
}

float sample(const Octave &octave, int x, int y) {
    const Axis &ax = octave.axis[x];
    const Axis &ay = octave.axis[y];
    const auto row0 = static_cast<std::size_t>(ay.c0) * octave.period;
    const auto row1 = static_cast<std::size_t>(ay.c1) * octave.period;
    const float top = mix(octave.lattice[row0 + ax.c0], octave.lattice[row0 + ax.c1], ax.weight);
    const float bottom = mix(octave.lattice[row1 + ax.c0], octave.lattice[row1 + ax.c1], ax.weight);
    return mix(top, bottom, ay.weight);
}

int cook(const std::string &path) {
    const auto octaves = prepare();
    std::ofstream out(path, std::ios::binary | std::ios::trunc);
    if (!out) {
        std::cerr << "Cannot open output: " << path << '\n';
        return 1;
    }
    std::vector<char> row(static_cast<std::size_t>(kSize) * 4);
    for (int y = 0; y < kSize; ++y) {
        for (int x = 0; x < kSize; ++x) {
            float sum = 0.0f;
            float low = 0.0f;
            float amplitude = 0.5f;
            for (int octave = 0; octave < kOctaves; ++octave) {
                sum += amplitude * sample(octaves[octave], x, y);
                if (octave == 2) low = sum;
                amplitude *= 0.5f;
            }
            const std::uint16_t r = half(sum / 0.96875f);
            const std::uint16_t g = half(low);
            const std::size_t offset = static_cast<std::size_t>(x) * 4;
            row[offset] = static_cast<char>(r & 0xffu);
            row[offset + 1] = static_cast<char>(r >> 8);
            row[offset + 2] = static_cast<char>(g & 0xffu);
            row[offset + 3] = static_cast<char>(g >> 8);
        }
        out.write(row.data(), static_cast<std::streamsize>(row.size()));
        if (!out) {
            std::cerr << "Failed to write output: " << path << '\n';
            return 1;
        }
    }
    out.close();
    if (!out) {
        std::cerr << "Failed to close output: " << path << '\n';
        return 1;
    }
    std::cout << "Cooked cloud seed " << kSeed << ": " << kSize << "x" << kSize
              << " RG16F " << path << '\n';
    return 0;
}
}  // namespace

int main(int argc, char **argv) {
    if (argc != 2 || std::string(argv[1]).empty()) {
        std::cerr << "Usage: cloud_cook OUTPUT.rgh\n";
        return 2;
    }
    static_assert(sizeof(float) == 4 && std::numeric_limits<float>::is_iec559,
                  "This recipe requires IEEE-754 binary32");
    if (std::fesetround(FE_TONEAREST) != 0) {
        std::cerr << "Cannot select round-to-nearest\n";
        return 1;
    }
    return cook(argv[1]);
}
