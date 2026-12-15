#pragma once

#include "scene_v1.hpp"
#include "sha256.hpp"
#include <span>

namespace shadows {
using Bytes = std::vector<std::uint8_t>;
using View = std::span<const std::uint8_t>;
Bytes encode_tape(const Tape& tape);
Tape decode_tape(View bytes);
} // namespace shadows
