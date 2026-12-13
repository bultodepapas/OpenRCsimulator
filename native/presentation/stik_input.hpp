#pragma once
#include "tape_io.hpp"
#include <algorithm>
#include <bit>
#include <cmath>
#include <limits>
#include <stdexcept>

namespace shadows::stik::detail {
inline void check(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

struct V {
    float x, y, z;
    V operator+(V b) const { return {x+b.x, y+b.y, z+b.z}; }
    V operator*(float k) const { return {x*k, y*k, z*k}; }
    float norm() const { return std::max({std::abs(x), std::abs(y), std::abs(z)}); }
};

struct Input {
    View bytes;
    std::uint32_t word() {
        check(bytes.size() >= 4, "truncated Stik data");
        std::uint32_t n = 0;
        for (int i = 0; i < 4; ++i) n |= std::uint32_t(bytes[i]) << (8*i);
        bytes = bytes.subspan(4);
        return n;
    }
    double real() {
        static_assert(std::numeric_limits<double>::is_iec559);
        const std::uint64_t low = word();
        const auto value = std::bit_cast<double>(low | (std::uint64_t(word()) << 32));
        check(std::isfinite(value), "nonfinite Stik endpoint");
        return value;
    }
    float scalar(float limit = 10) {
        static_assert(std::numeric_limits<float>::is_iec559);
        float x = std::bit_cast<float>(word());
        check(std::isfinite(x) && std::abs(x) < limit, "invalid Stik scalar");
        return x;
    }
    V point() { return {scalar(), scalar(), scalar()}; }
};

} // namespace shadows::stik::detail
