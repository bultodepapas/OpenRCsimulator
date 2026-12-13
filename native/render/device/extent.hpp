#pragma once
// Separate lab builds keep the probe grid and readback size fixed for the entire run.
namespace shadows::lab {
#ifdef SHADOW_RETINA
inline constexpr int outputWidth = 2560, outputHeight = 1600;
#else
inline constexpr int outputWidth = 1920, outputHeight = 1080;
#endif
} // namespace shadows::lab
