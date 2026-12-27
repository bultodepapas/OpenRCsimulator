// Internal helpers for the two v1 message codecs. Call only on checked buffers.
#pragma once
#include "pose.hpp"

namespace openrc::mp::wire {
using Byte = std::uint8_t;

// All reads follow the exact packet-length check. Explicit sign extension
// avoids host-endian, alignment and implementation-defined signed casts.
inline void put(Byte *out, std::uint64_t value, unsigned width) {
    while (width) {
        out[--width] = static_cast<Byte>(value);
        value >>= 8;
    }
}

inline std::uint64_t get(const Byte *in, unsigned width) {
    std::uint64_t value = 0;
    while (width--) value = (value << 8) | *in++;
    return value;
}

bool write_record(Byte *out, Pose pose, Direction direction);
bool read_record(const Byte *in, Pose &pose, Direction direction);

} // namespace openrc::mp::wire
