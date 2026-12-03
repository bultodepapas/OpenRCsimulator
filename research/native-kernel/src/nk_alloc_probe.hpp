// NK-13: the diagnostic allocation counter. Compiled only with NK_ALLOC_PROBE (build_windows.py --define
// NK_ALLOC_PROBE), a diagnostic build that never installs. Without the define this header defines two empty macros
// and nothing else, so the default library is byte-for-byte unchanged.
//
// It counts the heap allocations made while a timed bound method (NK_TIMED) runs on the thread that reset the
// counter, per method, split by source:
// - cpp: the kernel's C++ `operator new` (every std:: container in the library). The replaceable operators are
//   defined below, in the kernel's single translation unit; with -static-libstdc++ they replace libstdc++'s own.
// - godot_cpp: godot-cpp's allocator (Memory::alloc_static / realloc_static, i.e. memnew, CharString, godot-cpp
//   templates) through the writable gdextension_interface::mem_alloc2 / mem_realloc2 pointers, swapped for counting
//   trampolines at the first reset.
// - engine: every malloc, calloc, realloc and _aligned_malloc of the engine executable (Array, Dictionary, String,
//   packed-array buffers, Variant boxing, GDScript), through the executable's msvcrt.dll import slots, patched at the
//   first reset. An engine allocation made for a godot-cpp allocation counts once, as godot_cpp.
// Each method row splits its own allocations (self) from those made inside its bracketed outside calls
// (nk::outside_begin / outside_end: GDScript callbacks and engine property reads). A timed method re-entered from an
// outside call gets its own row. integrate_tick's self allocations are also split by phase: decode (context and step
// plan), stage (stage evaluations), integrate (RK, event and resource steps) and finish (events, post-tick and result
// marshalling); the phase markers in nk_kernel.cpp expand to nothing without the define.
//
// Windows only. State is plain globals touched only on the owner thread (no thread_local: MinGW's emulated TLS
// allocates on first touch). A Linux build would need the same operator replacement and pointer swap, plus an
// LD_PRELOAD shim for the engine's malloc family (the official editor links glibc dynamically) whose counting
// entry points the kernel resolves with dlsym(RTLD_DEFAULT, ...), and gettid() for the owner check.
#pragma once

#ifndef NK_ALLOC_PROBE

#define NK_ALLOC_PHASE(phase)
#define NK_ALLOC_STAGE_SCOPE

#else

#if !defined(_WIN32)
#error "NK_ALLOC_PROBE counts engine allocations through the Windows import table only"
#endif

#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <malloc.h>
#include <new>

#include <godot_cpp/core/gdextension_interface_loader.hpp>

extern "C" __declspec(dllimport) unsigned long __stdcall GetCurrentThreadId(void);
extern "C" __declspec(dllimport) void *__stdcall GetModuleHandleW(const wchar_t *name);
extern "C" __declspec(dllimport) int __stdcall VirtualProtect(void *address, std::size_t size, unsigned long protect,
	unsigned long *old_protect);

namespace nk {
namespace alloc_probe {

enum Source : int { kCpp, kGodotCpp, kEngine, kSourceCount };
enum class Phase : int { kDecode, kStage, kIntegrate, kFinish, kCount };
constexpr int kPhaseCount = static_cast<int>(Phase::kCount);
constexpr const char *kSourceNames[kSourceCount] = {"cpp", "godot_cpp", "engine"};
constexpr const char *kPhaseNames[kPhaseCount] = {"decode", "stage", "integrate", "finish"};
constexpr int kMaxRows = 128; // >= kTimedCount (checked where the rows are bound)
constexpr int kMaxDepth = 16;

struct Row {
	std::uint64_t calls = 0;
	std::uint64_t self[kSourceCount] = {};
	std::uint64_t outside[kSourceCount] = {};
};

struct Frame {
	int id = -1;
	int outside = 0;
};

struct State {
	bool enabled = false;
	unsigned long owner = 0;
	int depth = 0;
	int overflow = 0;   // frames beyond kMaxDepth (not counted)
	int unbalanced = 0; // outside_leave without a matching enter
	int in_godot_cpp = 0;
	int integrate_id = -1;
	Phase phase = Phase::kDecode;
	Frame frames[kMaxDepth];
	Row rows[kMaxRows];
	std::uint64_t phases[kPhaseCount][kSourceCount] = {};
	int engine_slots = 0;     // patched import slots of the executable
	bool godot_cpp_hooked = false;
	void **patched[8] = {};   // the patched slots and their original entries, restored by reset(false)
	void *original[8] = {};
};

inline State g_state;

inline bool on_owner() {
	return g_state.enabled && GetCurrentThreadId() == g_state.owner;
}

inline void count(Source source) {
	State &s = g_state;
	if (!s.enabled || s.depth <= 0 || s.depth > kMaxDepth || GetCurrentThreadId() != s.owner) return;
	if (source == kEngine && s.in_godot_cpp > 0) return;
	const Frame &frame = s.frames[s.depth - 1];
	Row &row = s.rows[frame.id];
	if (frame.outside > 0) {
		++row.outside[source];
		return;
	}
	++row.self[source];
	if (frame.id == s.integrate_id) ++s.phases[static_cast<int>(s.phase)][source];
}

// One timed bound method call (opened in nk_timed / nk_timed_const).
class Scope {
public:
	explicit Scope(int id) {
		State &s = g_state;
		if (!s.enabled || GetCurrentThreadId() != s.owner) return;
		if (s.depth >= kMaxDepth) {
			++s.overflow;
			++s.depth;
			open_ = true;
			return;
		}
		Frame &frame = s.frames[s.depth++];
		frame.id = id;
		frame.outside = 0;
		++s.rows[id].calls;
		if (id == s.integrate_id) {
			saved_ = s.phase;
			s.phase = Phase::kDecode;
			restore_ = true;
		}
		open_ = true;
	}
	~Scope() {
		if (!open_) return;
		State &s = g_state;
		if (restore_) s.phase = saved_;
		if (s.depth > 0) --s.depth;
	}
	Scope(const Scope &) = delete;
	Scope &operator=(const Scope &) = delete;

private:
	bool open_ = false;
	bool restore_ = false;
	Phase saved_ = Phase::kDecode;
};

inline void outside_enter() {
	State &s = g_state;
	if (!s.enabled || s.depth <= 0 || s.depth > kMaxDepth || GetCurrentThreadId() != s.owner) return;
	++s.frames[s.depth - 1].outside;
}

inline void outside_leave() {
	State &s = g_state;
	if (!s.enabled || s.depth <= 0 || s.depth > kMaxDepth || GetCurrentThreadId() != s.owner) return;
	Frame &frame = s.frames[s.depth - 1];
	if (frame.outside > 0) --frame.outside;
	else ++s.unbalanced;
}

inline void set_phase(Phase phase) {
	if (on_owner()) g_state.phase = phase;
}

class PhaseScope {
public:
	explicit PhaseScope(Phase phase) {
		if (!on_owner()) return;
		saved_ = g_state.phase;
		g_state.phase = phase;
		open_ = true;
	}
	~PhaseScope() {
		if (open_) g_state.phase = saved_;
	}
	PhaseScope(const PhaseScope &) = delete;
	PhaseScope &operator=(const PhaseScope &) = delete;

private:
	bool open_ = false;
	Phase saved_ = Phase::kDecode;
};

// --- godot-cpp allocator trampolines.
inline GDExtensionInterfaceMemAlloc2 g_mem_alloc2 = nullptr;
inline GDExtensionInterfaceMemRealloc2 g_mem_realloc2 = nullptr;

inline void *counting_mem_alloc2(std::size_t bytes, GDExtensionBool pad) {
	const bool mine = on_owner();
	if (mine) {
		count(kGodotCpp);
		++g_state.in_godot_cpp;
	}
	void *p = g_mem_alloc2(bytes, pad);
	if (mine) --g_state.in_godot_cpp;
	return p;
}

inline void *counting_mem_realloc2(void *ptr, std::size_t bytes, GDExtensionBool pad) {
	const bool mine = on_owner();
	if (mine) {
		count(kGodotCpp);
		++g_state.in_godot_cpp;
	}
	void *p = g_mem_realloc2(ptr, bytes, pad);
	if (mine) --g_state.in_godot_cpp;
	return p;
}

// --- engine executable import-slot trampolines (msvcrt.dll).
using MallocFn = void *(__cdecl *)(std::size_t);
using CallocFn = void *(__cdecl *)(std::size_t, std::size_t);
using ReallocFn = void *(__cdecl *)(void *, std::size_t);
using AlignedMallocFn = void *(__cdecl *)(std::size_t, std::size_t);
inline MallocFn g_engine_malloc = nullptr;
inline CallocFn g_engine_calloc = nullptr;
inline ReallocFn g_engine_realloc = nullptr;
inline AlignedMallocFn g_engine_aligned_malloc = nullptr;

inline void *__cdecl engine_malloc(std::size_t n) {
	count(kEngine);
	return g_engine_malloc(n);
}
inline void *__cdecl engine_calloc(std::size_t n, std::size_t size) {
	count(kEngine);
	return g_engine_calloc(n, size);
}
inline void *__cdecl engine_realloc(void *p, std::size_t n) {
	count(kEngine);
	return g_engine_realloc(p, n);
}
inline void *__cdecl engine_aligned_malloc(std::size_t n, std::size_t alignment) {
	count(kEngine);
	return g_engine_aligned_malloc(n, alignment);
}

template <typename T>
inline T read_at(const unsigned char *base, std::size_t offset) {
	T value;
	std::memcpy(&value, base + offset, sizeof(T));
	return value;
}

inline bool patch_slot(void **slot, void *replacement) {
	unsigned long old = 0;
	if (!VirtualProtect(slot, sizeof(void *), 0x04 /* PAGE_READWRITE */, &old)) return false;
	*slot = replacement;
	unsigned long ignored = 0;
	VirtualProtect(slot, sizeof(void *), old, &ignored);
	return true;
}

// Patches the executable's msvcrt.dll malloc, calloc, realloc and _aligned_malloc slots; returns the slot count.
inline int patch_engine_imports() {
	const auto *base = static_cast<const unsigned char *>(GetModuleHandleW(nullptr));
	if (base == nullptr || read_at<std::uint16_t>(base, 0) != 0x5a4d) return 0;
	const std::uint32_t nt = read_at<std::uint32_t>(base, 0x3c);
	if (read_at<std::uint32_t>(base, nt) != 0x00004550 || read_at<std::uint16_t>(base, nt + 24) != 0x20b) return 0;
	const std::uint32_t imports = read_at<std::uint32_t>(base, nt + 24 + 112 + 8); // DataDirectory[IMPORT]
	if (imports == 0) return 0;
	int patched = 0;
	for (std::size_t d = imports;; d += 20) {
		const std::uint32_t names_rva = read_at<std::uint32_t>(base, d);
		const std::uint32_t dll_rva = read_at<std::uint32_t>(base, d + 12);
		const std::uint32_t slots_rva = read_at<std::uint32_t>(base, d + 16);
		if (dll_rva == 0) break;
		if (_stricmp(reinterpret_cast<const char *>(base + dll_rva), "msvcrt.dll") != 0) continue;
		const std::uint32_t lookup = names_rva != 0 ? names_rva : slots_rva;
		auto **slots = reinterpret_cast<void **>(const_cast<unsigned char *>(base) + slots_rva);
		for (std::size_t i = 0;; ++i) {
			const std::uint64_t entry = read_at<std::uint64_t>(base, lookup + i * 8);
			if (entry == 0) break;
			if ((entry >> 63) != 0) continue; // by ordinal
			const char *name = reinterpret_cast<const char *>(base + static_cast<std::uint32_t>(entry) + 2);
			void *replacement = nullptr;
			if (std::strcmp(name, "malloc") == 0) {
				if (g_engine_malloc == nullptr) g_engine_malloc = reinterpret_cast<MallocFn>(slots[i]);
				replacement = reinterpret_cast<void *>(&engine_malloc);
			} else if (std::strcmp(name, "calloc") == 0) {
				if (g_engine_calloc == nullptr) g_engine_calloc = reinterpret_cast<CallocFn>(slots[i]);
				replacement = reinterpret_cast<void *>(&engine_calloc);
			} else if (std::strcmp(name, "realloc") == 0) {
				if (g_engine_realloc == nullptr) g_engine_realloc = reinterpret_cast<ReallocFn>(slots[i]);
				replacement = reinterpret_cast<void *>(&engine_realloc);
			} else if (std::strcmp(name, "_aligned_malloc") == 0) {
				if (g_engine_aligned_malloc == nullptr) g_engine_aligned_malloc = reinterpret_cast<AlignedMallocFn>(slots[i]);
				replacement = reinterpret_cast<void *>(&engine_aligned_malloc);
			}
			if (replacement == nullptr || slots[i] == replacement || patched >= 8) continue;
			void *original = slots[i];
			if (patch_slot(&slots[i], replacement)) {
				g_state.patched[patched] = &slots[i];
				g_state.original[patched] = original;
				++patched;
			}
		}
	}
	return patched;
}

// Clears every count. true installs the hooks (once) and counts the timed methods this thread calls from now on;
// false stops counting and removes the hooks, which a harness must do before the library can unload.
inline void reset(bool enabled, int integrate_id) {
	State &s = g_state;
	s.enabled = false;
	if (enabled && !s.godot_cpp_hooked && godot::gdextension_interface::mem_alloc2 != nullptr &&
			godot::gdextension_interface::mem_realloc2 != nullptr) {
		g_mem_alloc2 = godot::gdextension_interface::mem_alloc2;
		g_mem_realloc2 = godot::gdextension_interface::mem_realloc2;
		godot::gdextension_interface::mem_alloc2 = &counting_mem_alloc2;
		godot::gdextension_interface::mem_realloc2 = &counting_mem_realloc2;
		s.godot_cpp_hooked = true;
	} else if (!enabled && s.godot_cpp_hooked) {
		godot::gdextension_interface::mem_alloc2 = g_mem_alloc2;
		godot::gdextension_interface::mem_realloc2 = g_mem_realloc2;
		s.godot_cpp_hooked = false;
	}
	if (enabled && s.engine_slots == 0) {
		s.engine_slots = patch_engine_imports();
	} else if (!enabled && s.engine_slots > 0) {
		for (int i = 0; i < s.engine_slots; ++i) patch_slot(s.patched[i], s.original[i]);
		s.engine_slots = 0;
	}
	for (Row &row : s.rows) row = Row();
	for (auto &phase : s.phases) {
		for (std::uint64_t &value : phase) value = 0;
	}
	s.overflow = 0;
	s.unbalanced = 0;
	s.integrate_id = integrate_id;
	s.owner = GetCurrentThreadId();
	s.enabled = enabled;
}

} // namespace alloc_probe
} // namespace nk

#define NK_ALLOC_PHASE(phase) ::nk::alloc_probe::set_phase(::nk::alloc_probe::Phase::phase)
#define NK_ALLOC_STAGE_SCOPE const ::nk::alloc_probe::PhaseScope nk_alloc_stage_scope(::nk::alloc_probe::Phase::kStage)

// The replaceable global allocation functions for the whole library: count, then the CRT as libstdc++ does on MinGW
// (malloc/free; _aligned_malloc/_aligned_free for over-aligned types). Not inline, as the standard requires.
void *operator new(std::size_t size) {
	::nk::alloc_probe::count(::nk::alloc_probe::kCpp);
	if (size == 0) size = 1;
	void *p = std::malloc(size);
	if (p == nullptr) std::abort();
	return p;
}
void *operator new[](std::size_t size) { return ::operator new(size); }
void *operator new(std::size_t size, const std::nothrow_t &) noexcept {
	::nk::alloc_probe::count(::nk::alloc_probe::kCpp);
	return std::malloc(size == 0 ? 1 : size);
}
void *operator new[](std::size_t size, const std::nothrow_t &tag) noexcept { return ::operator new(size, tag); }
void *operator new(std::size_t size, std::align_val_t alignment) {
	::nk::alloc_probe::count(::nk::alloc_probe::kCpp);
	void *p = _aligned_malloc(size == 0 ? 1 : size, static_cast<std::size_t>(alignment));
	if (p == nullptr) std::abort();
	return p;
}
void *operator new[](std::size_t size, std::align_val_t alignment) { return ::operator new(size, alignment); }
void *operator new(std::size_t size, std::align_val_t alignment, const std::nothrow_t &) noexcept {
	::nk::alloc_probe::count(::nk::alloc_probe::kCpp);
	return _aligned_malloc(size == 0 ? 1 : size, static_cast<std::size_t>(alignment));
}
void *operator new[](std::size_t size, std::align_val_t alignment, const std::nothrow_t &tag) noexcept {
	return ::operator new(size, alignment, tag);
}
void operator delete(void *p) noexcept { std::free(p); }
void operator delete[](void *p) noexcept { std::free(p); }
void operator delete(void *p, std::size_t) noexcept { std::free(p); }
void operator delete[](void *p, std::size_t) noexcept { std::free(p); }
void operator delete(void *p, const std::nothrow_t &) noexcept { std::free(p); }
void operator delete[](void *p, const std::nothrow_t &) noexcept { std::free(p); }
void operator delete(void *p, std::align_val_t) noexcept { _aligned_free(p); }
void operator delete[](void *p, std::align_val_t) noexcept { _aligned_free(p); }
void operator delete(void *p, std::size_t, std::align_val_t) noexcept { _aligned_free(p); }
void operator delete[](void *p, std::size_t, std::align_val_t) noexcept { _aligned_free(p); }
void operator delete(void *p, std::align_val_t, const std::nothrow_t &) noexcept { _aligned_free(p); }
void operator delete[](void *p, std::align_val_t, const std::nothrow_t &) noexcept { _aligned_free(p); }

#endif // NK_ALLOC_PROBE
