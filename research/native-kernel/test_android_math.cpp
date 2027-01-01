// AND-02. Standalone NDK smoke check. The matching Godot oracle still owns parity.
#include "src/nk_math.hpp"

#include <cinttypes>
#include <cstdio>

#if !defined(__ANDROID__) || !defined(__aarch64__) || !defined(NK_MATH_ARM64) || defined(__FAST_MATH__)
#error "Build this check with the strict Android ARM64 toolchain."
#endif

static std::uint64_t fpcr() {
	std::uint64_t value;
	__asm__ __volatile__("mrs %0, fpcr" : "=r"(value) : : "memory");
	return value;
}

static nk::R from_bits(std::uint64_t bits) {
	double number;
	std::memcpy(&number, &bits, sizeof(number));
	return number;
}

int main() {
	const auto before = fpcr();
	std::printf("Android API %d, FPCR 0x%016" PRIx64 "\n", __ANDROID_API__, before);
	int checks = 0;
	int failed = 0;
	auto check = [&](const char *name, nk::R value, nk::R expected) {
		++checks;
		if (nk::bits(value.v) != nk::bits(expected.v)) {
			std::fprintf(stderr, "%s: got %016" PRIx64 ", expected %016" PRIx64 "\n",
				name, nk::bits(value.v), nk::bits(expected.v));
			++failed;
		}
	};
	const auto a = from_bits(0x7ff80000000000a1ULL);
	const auto b = from_bits(0xfff80000000000b2ULL);
	check("add NaN priority", a + b, a);
	check("subtract NaN priority", b - a, b);
	check("multiply NaN priority", b * a, b);
	check("divide NaN priority", a / b, a);
	check("multiply signed zero", nk::R(-0.0) * 3.0, -0.0);
	check("absolute zero", nk::absf(-0.0), 0.0);
	check("subnormal", from_bits(1) * 2.0, from_bits(2));
	check("separate product and sum", nk::R(1.0 + 0x1p-27) * (1.0 - 0x1p-27) - 1.0, 0.0);
	check("lerp", nk::lerpf(-1.0, 1.0, 0.75), 0.5);
	check("wrap", nk::wrapf(2.0, -2.0, 2.0), -2.0);
	check("square root", nk::sqrt_(-0.0), -0.0);
	check("pow", nk::pow_(4.0, 2.0), 16.0);
	if (before != fpcr()) {
		std::fprintf(stderr, "FPCR changed\n");
		return 1;
	}
	std::printf("Android ARM64 math: %d checks, %d failed\n", checks, failed);
	return failed != 0;
}
