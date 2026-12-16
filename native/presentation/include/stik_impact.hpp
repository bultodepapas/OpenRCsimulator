#pragma once

#include "sha256.hpp"
#include <array>
#include <bit>
#include <cmath>
#include <cstdint>
#include <span>
#include <string>
#include <string_view>
#include <type_traits>

// Both endpoints use big-endian words, with canonical padded Base64
// to keep the complete impact (including crosswind) in a single pipe write.
namespace shadows::impact {
constexpr std::string_view alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
constexpr size_t words(bool band) { return (band ? 25 : 23) + 7; }
constexpr size_t encodedBytes(size_t bytes) { return (bytes+2)/3*4; }
constexpr size_t length(size_t count) { return encodedBytes(count*8); }
// STIKX3, five uint64s, restore, hull_contact, point, masks/cursor, @data,
// strike tick and LF. Includes all separators and the widest decimal IDs.
static_assert(7+5*21+8+13+3+2+2+1+length(words(true))+1+20+1 <= 512);

// Classified contacts append north, east, mass and normal energy.
// D4/D5 allow full-width ticks. D6 includes the two wind samples, but
// Club weather limits tick to eight decimal digits and strike to seven hex.
constexpr std::uint64_t clubLastTick = 86400*240;
constexpr size_t classifiedWords(bool band) { return words(band)+4; }
// D7–D9 replace four servos, throttle, steering and three wheel
// angles with the displayed NED pose and crossing fraction.
constexpr size_t displayedWords(bool band) { return classifiedWords(band)-9+8; }
// DA–DC use the fixed installation CG from initialization. Its three
// words and three travel words make room for twelve render floats.
// This prefix ends on a Base64 block boundary, so no interior padding.
using Articulation = std::array<float,12>;
constexpr size_t articulationDigits = encodedBytes(sizeof(Articulation));
constexpr size_t articulatedWords(bool band) { return displayedWords(band)-6; }
static_assert(sizeof(Articulation)==48 && articulationDigits==length(6));
constexpr size_t tagDigits = 8;
static_assert(6+5*21+8+7+17+2+length(displayedWords(false))+1+tagDigits+1 <= 512);
static_assert(6+4*21+9+8+7+8+2+length(displayedWords(true))+1+tagDigits+1 <= 512);
static_assert(clubLastTick<100000000 && clubLastTick<0x10000000);
static_assert(6+5*21+8+7+17+2+length(classifiedWords(false))+1 <= 512);
static_assert(6+4*21+9+8+7+8+2+length(classifiedWords(true))+1 <= 512);

// The longest propagation delay is 350 ms. STIKV replaces step/restore
// with sN or rN and an optional two-byte view suffix, at most six
// characters. The seven-character restore bounds above still hold.
constexpr unsigned visualHz = 120;
constexpr unsigned lastReleaseFrame = 42;
constexpr unsigned lastMotionFrame = 8*visualHz;
static_assert(lastReleaseFrame*1000==350*visualHz && lastReleaseFrame<lastMotionFrame && lastMotionFrame<1000);

enum class Surface { Rough, Runway, Mown };
enum class Rule { Rigid, Energy, Depth };
inline Surface surface(double north, double east) {
    // Default Club field, in director.surface_at priority order.
    if (north>=9 && north<=21 && std::abs(east)<=50) return Surface::Runway;
    if (north>=3 && north<=9 && std::abs(east)<=3) return Surface::Mown;
    return Surface::Rough;
}

struct DisplayPose {
    std::array<double,3> position{};
    std::array<double,4> attitude{};
    double fraction = 1;
};

struct Contact {
    unsigned point{}, cursor{}, level{}, crossing{}; // Crossing is one-based, zero when unavailable.
    Surface ground{};
    Rule rule{};
    double north{}, east{}, massKg{}, normalJ{};
    bool gear() const { return point>=26; }
    unsigned code() const {
        return point | (cursor<<5) | (level<<7) | (crossing<<10) |
               (unsigned(ground)<<15) | (unsigned(rule)<<17);
    }
    bool decode(unsigned bits, bool soft) {
        point = bits&31;
        cursor = (bits>>5)&3;
        level = (bits>>7)&7;
        crossing = (bits>>10)&31;
        ground = Surface((bits>>15)&3);
        rule = Rule(bits>>17);
        return point<29 && cursor<3 && level<=4 && crossing<=26 && ground<=Surface::Mown &&
               rule<=Rule::Depth && (!gear() || !crossing) &&
               (soft && !gear() ? rule!=Rule::Rigid && level>=2 : rule==Rule::Rigid);
    }
};

// Short integrity check for accidental substitution, not authentication.
// A redraw or later age can change the input ID but never the physical key.
inline std::string displayTag(char profile, std::uint64_t run, std::uint64_t branch,
                              std::uint64_t operation, std::uint64_t tick, char action,
                              unsigned code, std::uint64_t strike, std::string_view payload) {
    const auto key = std::string(1,profile)+" "+std::to_string(run)+" "+std::to_string(branch)+" "+
                     std::to_string(operation)+" "+std::to_string(tick)+" "+action+" "+
                     std::to_string(code)+" "+std::to_string(strike)+" "+std::string(payload);
    return sha256({reinterpret_cast<const std::uint8_t*>(key.data()),key.size()}).substr(0,tagDigits);
}

template<class Scalar>
using Bits = std::conditional_t<sizeof(Scalar)==4,std::uint32_t,std::uint64_t>;

template<class Scalar>
std::string packValues(std::span<const Scalar> values) {
    std::string result;
    result.reserve(encodedBytes(values.size_bytes()));
    unsigned tail = 0, available = 0;
    for (Scalar value : values) {
        const auto word = std::bit_cast<Bits<Scalar>>(value);
        for (int shift=int(sizeof(Scalar)*8)-8; shift>=0; shift-=8) {
            tail = (tail << 8) | unsigned((word >> shift) & 255);
            available += 8;
            while (available >= 6) {
                available -= 6;
                result += alphabet[(tail >> available) & 63];
            }
        }
    }
    if (available) result += alphabet[(tail << (6-available)) & 63];
    result.resize(encodedBytes(values.size_bytes()),'=');
    return result;
}

inline std::string pack(std::span<const double> values) { return packValues(values); }

template<class Scalar>
bool unpackValues(std::string_view payload, std::span<Scalar> values) {
    const auto digits = (values.size_bytes()*8+5)/6;
    if (payload.size()!=encodedBytes(values.size_bytes()) || payload.find_first_not_of('=',digits)!=payload.npos)
        return false;
    unsigned tail = 0, available = 0;
    size_t index = 0;
    for (auto& value : values) {
        Bits<Scalar> word = 0;
        for (size_t i=0; i<sizeof(Scalar); ++i) {
            while (available < 8) {
                const auto digit = alphabet.find(payload[index++]);
                if (digit==alphabet.npos) return false;
                tail = (tail << 6) | unsigned(digit);
                available += 6;
            }
            available -= 8;
            word = (word << 8) | ((tail >> available) & 255);
        }
        value = std::bit_cast<Scalar>(word);
        if (!std::isfinite(value)) return false;
    }
    return index==digits && !(tail & ((1u << available)-1));
}
inline bool unpack(std::string_view payload, std::span<double> values) {
    return unpackValues(payload,values);
}
} // namespace shadows::impact
