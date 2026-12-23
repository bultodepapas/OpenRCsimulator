// NK-10: opt-in per-method timing for the cost ledger (reset_method_stats / method_stats). Standard library only,
// plus QueryPerformanceCounter on Windows.
//
// Each timed bound method is bound through a thin wrapper (nk_kernel.cpp NK_TIMED): timing off, the wrapper tests
// `enabled` and calls the unchanged method; timing on, a separate cold path opens one MethodScope around the call.
// Each call that leaves kernel code is bracketed by outside_begin / outside_end. Per method row: calls, total and
// maximum time, the time spent in callbacks into GDScript (callback), in bracketed engine property reads (engine)
// and in timed kernel methods re-entered from those outside calls (nested, already part of callback or engine).
// Kernel self time is total - callback - engine. A method re-entered from its own callback counts twice in its row's
// total. Rows hold clock ticks; MethodTimer::ns converts them.
//
// Only calls through a binding are timed: a timed method that another one calls directly in C++
// (stage_contact_clear -> contact_reach, stage_endpoint_facts -> stage_compressions, ...) stays in its caller's self
// time. A scope also opens only when no method is active or the active method is inside an outside call, i.e. the
// call re-entered the kernel from GDScript or the engine.
//
// Results are unchanged by timing: a scope reads the clock and adds to counters, nothing else. Off, a timed binding
// costs one predictable branch and an outside bracket one branch on each side; the bracket and scope work lives in
// non-inlined functions so the simulation code around it compiles as before. No heap allocation. Scopes beyond
// kMethodDepth nested methods are not timed and counted in `overflow`.
//
// Limits: only bracketed calls count as outside time. Engine work inside kernel helpers (the guards' live property
// reads and container comparisons, the audio cores' and shadow parts' engine method binds, Variant and packed-array
// marshalling) counts as kernel self time, as do a bracketed call's own argument construction.
//
// Clock: QueryPerformanceCounter on Windows (100 ns ticks on the qualification host; MinGW's steady_clock steps in
// whole microseconds there), steady_clock elsewhere.
//
// Thread contract: one timer per kernel instance, touched only by the thread that calls that instance's timed methods
// (the main thread). Each app owner that creates its own kernel instance keeps its own rows. The glow voice's methods
// (glow_voice_bind, glow_voice_block, glow_voice_render) run on the audio worker and are never timed; the counters are
// not thread-safe.

#pragma once

#include <array>
#include <chrono>
#include <cstddef>
#include <cstdint>

#include "nk_alloc_probe.hpp"

#if defined(_WIN32)
// The <windows.h> declarations, without including it (LARGE_INTEGER is union _LARGE_INTEGER, BOOL is int).
union _LARGE_INTEGER;
extern "C" __declspec(dllimport) int __stdcall QueryPerformanceCounter(union _LARGE_INTEGER *count);
extern "C" __declspec(dllimport) int __stdcall QueryPerformanceFrequency(union _LARGE_INTEGER *frequency);
#endif

namespace nk {

// One entry per timed bound method, grouped as tick, published endpoint, frame audio, frame render and statistics.
enum class Timed : std::uint8_t {
	// Tick: Simulation.step, the guarded pre-step, the tick context and the contact and guard proofs.
	kIntegrateTick,
	kStage,
	kBodyLoads,
	kBodyRotor,
	kStateValid,
	kSceneryStateValid,
	kArraysFinite,
	kInertiaCached,
	kWeatherGuardMatches,
	kConfigurationGuardMatches,
	kGuardsMatch,
	kGuardsMatchLeafRefs,
	kMacosDomainGuardMatches,
	kMacosDomainGuardMatchesHeld,
	kMacosStartGuardMatches,
	kPreStep,
	kPreStepRngState,
	kSetTickContext,
	kSetPowerContext,
	kSetGlowContext,
	kSetPreviewContext,
	kSetHeliTickContext,
	kSetFlightTick,
	kStageWingWake,
	kContactReach,
	kStageRcTrackHit,
	kStageContactClear,
	kStageGuardCollapsed,
	kStageHullGuard,
	kStagePropStrikeClear,
	kStageGlowFiring,
	kStageGlowMassCheck,
	kStageLiquidStoreValid,
	kStageLiquidTerminalQuiet,
	kStageGlowTerminalQuiet,
	// Published endpoint: the stepped observers and per-frame consumers of the accepted endpoint.
	kStageCompressions,
	kStageEndpointFacts,
	kStageEndpointAir,
	kStageEndpointTorques,
	kStageEndpointWash,
	kStageHullScrapeRows,
	kStageWheelRows,
	kStageWheelAudioRows,
	kStageWheelApproachSpeeds,
	kStageGlowAudioKeys,
	kStageGlowBladeTorques,
	// Frame audio.
	kSoundCoreFrame,
	kSoundCoreHeard,
	kSoundCoreEvents,
	kRetardedEmission,
	kGroundCoreObserve,
	kGroundCoreTouchdownPossible,
	kGroundCoreTouchdownPossibleAt,
	kGroundCoreNoteSkippedTick,
	kGroundCorePendingSlots,
	kGroundCoreFrame,
	kMechanicalCoreObserve,
	kMechanicalCorePrepare,
	kMechanicalCoreFailed,
	kMechanicalCoreFinish,
	kAudioSourceKinematics,
	kAudioUnloadedRows,
	kGlowVibration,
	// Frame render (wreck_cluster_labels runs on the crash frame only).
	kStageTerrainSample,
	kShadowPartPoses,
	kWreckClusterLabels,
	// Statistics observers.
	kStatsSpeedCollect,
	kStatsSpeedClear,
	kStatsSampleBuild,
	kCount
};

constexpr std::size_t kTimedCount = static_cast<std::size_t>(Timed::kCount);

// The bound method names, in Timed order.
constexpr const char *kTimedNames[] = {
	"integrate_tick",
	"stage",
	"body_loads",
	"body_rotor",
	"state_valid",
	"scenery_state_valid",
	"arrays_finite",
	"inertia_cached",
	"weather_guard_matches",
	"configuration_guard_matches",
	"guards_match",
	"guards_match_leaf_refs",
	"macos_domain_guard_matches",
	"macos_domain_guard_matches_held",
	"macos_start_guard_matches",
	"pre_step",
	"pre_step_rng_state",
	"set_tick_context",
	"set_power_context",
	"set_glow_context",
	"set_preview_context",
	"set_heli_tick_context",
	"set_flight_tick",
	"stage_wing_wake",
	"contact_reach",
	"stage_rc_track_hit",
	"stage_contact_clear",
	"stage_guard_collapsed",
	"stage_hull_guard",
	"stage_prop_strike_clear",
	"stage_glow_firing",
	"stage_glow_mass_check",
	"stage_liquid_store_valid",
	"stage_liquid_terminal_quiet",
	"stage_glow_terminal_quiet",
	"stage_compressions",
	"stage_endpoint_facts",
	"stage_endpoint_air",
	"stage_endpoint_torques",
	"stage_endpoint_wash",
	"stage_hull_scrape_rows",
	"stage_wheel_rows",
	"stage_wheel_audio_rows",
	"stage_wheel_approach_speeds",
	"stage_glow_audio_keys",
	"stage_glow_blade_torques",
	"sound_core_frame",
	"sound_core_heard",
	"sound_core_events",
	"retarded_emission",
	"ground_core_observe",
	"ground_core_touchdown_possible",
	"ground_core_touchdown_possible_at",
	"ground_core_note_skipped_tick",
	"ground_core_pending_slots",
	"ground_core_frame",
	"mechanical_core_observe",
	"mechanical_core_prepare",
	"mechanical_core_failed",
	"mechanical_core_finish",
	"audio_source_kinematics",
	"audio_unloaded_rows",
	"glow_vibration",
	"stage_terrain_sample",
	"shadow_part_poses",
	"wreck_cluster_labels",
	"stats_speed_collect",
	"stats_speed_clear",
	"stats_sample_build",
};
static_assert(sizeof(kTimedNames) / sizeof(kTimedNames[0]) == kTimedCount, "one name per timed method");

// Monotonic clock ticks and their rate.
inline std::int64_t clock_ticks() {
#if defined(_WIN32)
	std::int64_t value = 0;
	QueryPerformanceCounter(reinterpret_cast<union _LARGE_INTEGER *>(&value));
	return value;
#else
	return std::chrono::duration_cast<std::chrono::nanoseconds>(
		std::chrono::steady_clock::now().time_since_epoch()).count();
#endif
}

inline std::int64_t clock_frequency() {
#if defined(_WIN32)
	std::int64_t value = 0;
	QueryPerformanceFrequency(reinterpret_cast<union _LARGE_INTEGER *>(&value));
	return value;
#else
	return 1000000000;
#endif
}

// Clock ticks.
struct MethodRow {
	std::uint64_t calls = 0;
	std::uint64_t total = 0;
	std::uint64_t max = 0;
	std::uint64_t callback = 0;
	std::uint64_t engine = 0;
	std::uint64_t nested = 0;
};

enum class Outside : std::uint8_t { kCallback, kEngine };

// An open outside bracket; frame < 0 when nothing is measured. Trivially destructible.
struct OutsideMark {
	int frame = -1;
	std::int64_t start = 0;
};

constexpr int kMethodDepth = 8;

class MethodTimer {
public:
	bool enabled = false;
	std::array<MethodRow, kTimedCount> rows{};
	std::uint64_t overflow = 0;
	std::int64_t frequency = 0; // clock ticks per second, read at reset

	// Clears every row and sets `enabled`. Active scopes stay balanced: each pops what it pushed and adds to the rows
	// only while timing is enabled.
	void reset(bool on) {
		rows.fill(MethodRow());
		overflow = 0;
		frequency = clock_frequency();
		enabled = on;
	}

	std::uint64_t ns(std::uint64_t ticks) const {
		if (frequency <= 0) return 0;
		const auto f = static_cast<std::uint64_t>(frequency);
		return ticks / f * 1000000000u + ticks % f * 1000000000u / f;
	}

	// Timing on: the innermost method's open bracket, unless one is already open for it.
	[[gnu::noinline]] OutsideMark outside_enter() {
		OutsideMark mark;
		if (depth_ <= 0) return mark;
		Frame &frame = frames_[static_cast<std::size_t>(depth_ - 1)];
		if (frame.outside) return mark;
		frame.outside = true;
		mark.frame = depth_ - 1;
		mark.start = clock_ticks();
		return mark;
	}

	[[gnu::noinline]] void outside_leave(const OutsideMark &mark, Outside kind) {
		const std::int64_t end = clock_ticks();
		Frame &frame = frames_[static_cast<std::size_t>(mark.frame)];
		frame.outside = false;
		if (!enabled) return;
		const std::uint64_t elapsed = end > mark.start ? static_cast<std::uint64_t>(end - mark.start) : 0;
		MethodRow &row = rows[static_cast<std::size_t>(frame.id)];
		if (kind == Outside::kCallback) {
			row.callback += elapsed;
		} else {
			row.engine += elapsed;
		}
	}

private:
	friend class MethodScope;

	struct Frame {
		Timed id = Timed::kCount;
		std::int64_t start = 0;
		bool outside = false; // a bracket of this method is open; inner ones are not counted again
	};

	std::array<Frame, kMethodDepth> frames_{};
	int depth_ = 0;
};

// Brackets one call that leaves kernel code; off, one branch on each side.
inline OutsideMark outside_begin(MethodTimer &timer) {
#ifdef NK_ALLOC_PROBE
	alloc_probe::outside_enter();
#endif
	return timer.enabled ? timer.outside_enter() : OutsideMark();
}

inline void outside_end(MethodTimer &timer, const OutsideMark &mark, Outside kind) {
#ifdef NK_ALLOC_PROBE
	alloc_probe::outside_leave();
#endif
	if (mark.frame >= 0) timer.outside_leave(mark, kind);
}

// One timed call of a bound method, opened only on the bindings' cold timing-on path.
class MethodScope {
public:
	MethodScope(MethodTimer &timer, Timed id) {
		if (timer.enabled) enter(timer, id);
	}

	~MethodScope() {
		if (timer_ != nullptr) leave();
	}

	MethodScope(const MethodScope &) = delete;
	MethodScope &operator=(const MethodScope &) = delete;

private:
	[[gnu::noinline]] void enter(MethodTimer &timer, Timed id) {
		// Called directly from an active method's kernel code: part of that method, not a row of its own.
		if (timer.depth_ > 0 && !timer.frames_[static_cast<std::size_t>(timer.depth_ - 1)].outside) return;
		if (timer.depth_ >= kMethodDepth) {
			++timer.overflow;
			return;
		}
		MethodTimer::Frame &frame = timer.frames_[static_cast<std::size_t>(timer.depth_++)];
		frame.id = id;
		frame.outside = false;
		timer_ = &timer;
		frame.start = clock_ticks();
	}

	[[gnu::noinline]] void leave() {
		const std::int64_t end = clock_ticks();
		MethodTimer &timer = *timer_;
		const MethodTimer::Frame &frame = timer.frames_[static_cast<std::size_t>(--timer.depth_)];
		if (!timer.enabled) return;
		const std::uint64_t elapsed = end > frame.start ? static_cast<std::uint64_t>(end - frame.start) : 0;
		MethodRow &row = timer.rows[static_cast<std::size_t>(frame.id)];
		++row.calls;
		row.total += elapsed;
		if (elapsed > row.max) row.max = elapsed;
		if (timer.depth_ > 0) {
			// Re-entered from the parent's outside call (integrate_tick -> post-tick filter -> stage_contact_clear).
			const MethodTimer::Frame &parent = timer.frames_[static_cast<std::size_t>(timer.depth_ - 1)];
			timer.rows[static_cast<std::size_t>(parent.id)].nested += elapsed;
		}
	}

	MethodTimer *timer_ = nullptr;
};

} // namespace nk
