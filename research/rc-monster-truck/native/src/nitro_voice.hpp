// SPDX-License-Identifier: MIT
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

// Presentation only. NitroVoice owns the telemetry, envelopes and continuation state.
class OpenRCNitroVoice : public godot::RefCounted {
	GDCLASS(OpenRCNitroVoice, godot::RefCounted)

	static double next_noise(uint32_t &seed) {
		seed = (seed * 1103515245u + 12345u) & 0x7fffffffu;
		return static_cast<double>(seed) / 1073741823.5 - 1.0;
	}

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("render_block", "frames", "harmonics", "inputs", "state"),
				&OpenRCNitroVoice::render_block);
	}

public:
	godot::Array render_block(int64_t frames, const godot::PackedFloat64Array &harmonics,
			const godot::PackedFloat64Array &inputs, const godot::PackedFloat64Array &state) const {
		constexpr double rate = 22050.0;
		constexpr double tau = 6.283185307179586476925286766559;
		constexpr double nyquist = rate * 0.5;
		if (frames < 1 || frames > 4096 || harmonics.size() != 9 || inputs.size() != 10 || state.size() != 7)
			return {};
		const double seed = state[6];
		if (!(seed >= 0.0 && seed <= UINT32_MAX && std::trunc(seed) == seed)) return {};
		uint32_t noise = static_cast<uint32_t>(seed);
		const auto *weights = harmonics.ptr();
		const double target_rpm = inputs[0], target_throttle = inputs[1], target_gate = inputs[2];
		const double flow = inputs[3], clutch = inputs[4], skid = inputs[5], fade_step = inputs[6];
		const double rpm_alpha = inputs[7], throttle_alpha = inputs[8], decay = inputs[9];
		double phase = state[0], rpm = state[1], throttle = state[2], gate = state[3];
		double transient = state[4], skid_noise = state[5];
		double clutch_peak = 0.0, skid_peak = 0.0, transient_peak = 0.0;
		godot::PackedVector2Array pcm;
		if (pcm.resize(frames) != godot::OK) return {};
		auto *samples = pcm.ptrw();
		for (int64_t i = 0; i < frames; ++i) {
			const double delta = target_gate - gate;
			gate = std::abs(delta) <= fade_step ? target_gate : gate + std::copysign(fade_step, delta);
			rpm += (target_rpm - rpm) * rpm_alpha;
			throttle += (target_throttle - throttle) * throttle_alpha;
			const double load = std::clamp(std::max(throttle * 0.72, flow * 0.58), 0.0, 1.0);
			const double hz = rpm / 60.0;
			double engine = 0.0, rattle = 0.0, clutch_sample = 0.0, skid_sample = 0.0;
			double seventh = 0.0;
			if (rpm > 0.0) {
				// The crank rattle and transient use partials already calculated for the exhaust.
				std::array<double, 9> waves;
				double sum = 0.0, weight_sum = 0.0;
				for (size_t j = 0; j < waves.size(); ++j) {
					const double order = static_cast<double>(j + 1);
					waves[j] = std::sin(tau * order * phase);
					if (hz * order < nyquist) {
						sum += weights[j] * waves[j];
						weight_sum += weights[j];
					}
				}
				const double gain = (0.17 + 0.11 * load + 0.025 * flow)
						* (0.72 + 0.28 * std::sqrt(std::clamp(rpm / 45000.0, 0.0, 1.0)));
				if (weight_sum > 0.0) engine = sum / weight_sum * (1.0 + 0.12 * load) * gain;
				rattle = (waves[1] + 0.28 * waves[4]) * (0.035 + 0.025 * load);
				seventh = waves[6];
				if (clutch > 0.0) {
					if (hz * 11.0 < nyquist) clutch_sample += clutch * std::sin(tau * 11.0 * phase);
					if (hz * 17.0 < nyquist) clutch_sample += clutch * 0.32 * std::sin(tau * 17.0 * phase);
				}
			}
			if (skid > 0.0) {
				skid_noise += 0.55 * (next_noise(noise) - skid_noise);
				skid_sample = skid * 0.065 * skid_noise;
			}
			double transient_sample = 0.0;
			if (transient > 0.0001 && rpm > 0.0)
				transient_sample = transient * (0.055 * seventh + 0.045 * next_noise(noise));
			const double sample = std::clamp((engine + rattle + clutch_sample + skid_sample + transient_sample) * gate,
					-0.82, 0.82);
			samples[i] = godot::Vector2(sample, sample);
			clutch_peak = std::max(clutch_peak, std::abs(clutch_sample * gate));
			skid_peak = std::max(skid_peak, std::abs(skid_sample * gate));
			transient_peak = std::max(transient_peak, std::abs(transient_sample * gate));
			if (rpm > 0.0 && gate > 0.0) {
				phase = std::fmod(phase + rpm / (60.0 * rate), 1.0);
				if (phase < 0.0) phase += 1.0;
			}
			transient *= decay;
		}
		return godot::Array::make(pcm, godot::PackedFloat64Array({phase, rpm, throttle, gate, transient,
				skid_noise, static_cast<double>(noise), clutch_peak, skid_peak, transient_peak}));
	}
};
