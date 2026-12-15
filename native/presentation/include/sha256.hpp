#pragma once

#include <array>
#include <cstdint>
#include <span>
#include <string>

namespace shadows {
using Digest = std::array<std::uint8_t, 32>;
Digest digest(std::span<const std::uint8_t> bytes);
std::string sha256(std::span<const std::uint8_t> bytes);
} // namespace shadows
