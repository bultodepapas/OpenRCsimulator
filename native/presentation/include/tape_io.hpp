#pragma once

#include "scene_v1.hpp"
#include <span>
#include <string>

namespace shadows {
using Bytes = std::vector<std::uint8_t>;
using View = std::span<const std::uint8_t>;
Bytes encode_tape(const Tape& tape);
Tape decode_tape(View bytes);
std::string sha256(View bytes);
} // namespace shadows
