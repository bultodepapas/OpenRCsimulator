#pragma once

#include <bit>
#include <cmath>
#include <cstdint>
#include <span>
#include <string>
#include <string_view>

// Both endpoints use big-endian binary64 words, with canonical padded Base64
// to keep the complete impact (including crosswind) in a single pipe write.
namespace shadows::impact {
constexpr std::string_view alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
constexpr size_t words(bool band) { return (band ? 25 : 23) + 7; }
constexpr size_t length(size_t count) { return (count*8+2)/3*4; }
// STIKX3, five uint64s, restore, hull_contact, point, masks/cursor, @data,
// strike tick and LF. Includes all separators and the widest decimal IDs.
static_assert(7+5*21+8+13+3+2+2+1+length(words(true))+1+20+1 <= 512);

inline std::string pack(std::span<const double> values) {
    std::string result;
    result.reserve(length(values.size()));
    unsigned tail = 0, available = 0;
    for (double value : values) {
        const auto word = std::bit_cast<std::uint64_t>(value);
        for (int shift=56; shift>=0; shift-=8) {
            tail = (tail << 8) | unsigned((word >> shift) & 255);
            available += 8;
            while (available >= 6) {
                available -= 6;
                result += alphabet[(tail >> available) & 63];
            }
        }
    }
    if (available) result += alphabet[(tail << (6-available)) & 63];
    result.resize(length(values.size()),'=');
    return result;
}

inline bool unpack(std::string_view payload, std::span<double> values) {
    const auto digits = (values.size()*64+5)/6;
    if (payload.size()!=length(values.size()) || payload.find_first_not_of('=',digits)!=payload.npos)
        return false;
    unsigned tail = 0, available = 0;
    size_t index = 0;
    for (auto& value : values) {
        std::uint64_t word = 0;
        for (int i=0; i<8; ++i) {
            while (available < 8) {
                const auto digit = alphabet.find(payload[index++]);
                if (digit==alphabet.npos) return false;
                tail = (tail << 6) | unsigned(digit);
                available += 6;
            }
            available -= 8;
            word = (word << 8) | ((tail >> available) & 255);
        }
        value = std::bit_cast<double>(word);
        if (!std::isfinite(value)) return false;
    }
    return index==digits && !(tail & ((1u << available)-1));
}
} // namespace shadows::impact
