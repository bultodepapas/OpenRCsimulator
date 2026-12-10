#!/usr/bin/env python3
"""CPU-only source experiment for the 10 December 2026 NVIDIA audit.

Supply Streamline 625db07d and NVIDIA Godot 135dff38 source roots.
Compile only digest-checked excerpts with local test doubles, offline.
A zero exit reproduces the observed source behavior, including the risks.
No SDK installation, Vulkan loader, GPU, game or Windows binary is used.
"""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import subprocess
import tempfile


def excerpt(path: Path, start: int, end: int, expected: str) -> str:
    lines = path.read_text(encoding="utf-8").splitlines()
    code = "\n".join(lines[start - 1:end]) + "\n"
    if hashlib.sha256(code.encode("utf-8")).hexdigest() != expected:
        raise ValueError(f"unexpected source at {path} lines {start}-{end}")
    return code


# The wrapper sees a native error. A synthetic after-hook returns success.
# No actual module is loaded. Keep a no-hook control for each call.
STUBS = r"""
#include <cstdint>
#include <cstdio>
#include <vector>
#include <utility>
#define VKAPI_CALL
using VkResult = int;
using VkDevice = int;
using VkQueue = int;
using VkSwapchainKHR = int;
struct VkSwapchainCreateInfoKHR {};
struct VkAllocationCallbacks {};
struct VkPresentInfoKHR {};
constexpr VkResult VK_SUCCESS = 0;
constexpr VkResult injected = -42;  // synthetic sentinel, no Vulkan semantics
struct Dispatch {
    VkResult CreateSwapchainKHR(VkDevice, const VkSwapchainCreateInfoKHR*,
        const VkAllocationCallbacks*, VkSwapchainKHR*) { return injected; }
    VkResult QueuePresentKHR(VkQueue, const VkPresentInfoKHR*) { return injected; }
} s_ddt;
namespace sl {
enum class FunctionHookID { eVulkan_CreateSwapchainKHR, eVulkan_Present };
using PFunVkCreateSwapchainKHRAfter = VkResult(VkDevice, const VkSwapchainCreateInfoKHR*,
    const VkAllocationCallbacks*, VkSwapchainKHR*);
using PFunVkCreateSwapchainKHRBefore = VkResult(VkDevice, const VkSwapchainCreateInfoKHR*,
    const VkAllocationCallbacks*, VkSwapchainKHR*, bool&);
using PFunVkQueuePresentKHRAfter = VkResult();
using PFunVkQueuePresentKHRBefore = VkResult(VkQueue, const VkPresentInfoKHR*, bool&);
namespace plugin_manager {
using Hook = void(*)();
using Hooks = std::vector<std::pair<Hook, int>>;
VkResult afterCreate(VkDevice, const VkSwapchainCreateInfoKHR*,
    const VkAllocationCallbacks*, VkSwapchainKHR*) { return VK_SUCCESS; }
VkResult afterPresent() { return VK_SUCCESS; }
struct Manager {
    bool active = false;
    Hooks getBeforeHooks(FunctionHookID) { return {}; }
    Hooks getAfterHooks(FunctionHookID id) {
        if (!active) return {};
        Hook fn = id == FunctionHookID::eVulkan_Present
            ? reinterpret_cast<Hook>(afterPresent) : reinterpret_cast<Hook>(afterCreate);
        return {{fn, 0}};
    }
};
Manager* getInterface() { static Manager manager; return &manager; }
}
}
"""

CHECKS = r"""
int main() {
    auto check = [](PCLMarker marker, bool mapped, bool knownGap) {
        const bool actual = PCLMarker2VkLatencyMarker(marker) != VK_LATENCY_MARKER_MAX_ENUM_NV;
        const bool gap = isKnownUnsupportedByLL2(marker);
        std::printf("marker %u mapped=%d known_gap=%d\n", unsigned(marker), actual, gap);
        return mapped == actual && knownGap == gap;
    };
#ifdef SL_REFLEX_LATE_WARP
    constexpr bool dropWarpPresent = true;
#else
    constexpr bool dropWarpPresent = false;
#endif
    if (!check(PCLMarker::eSimulationStart, true, false) ||
        !check(PCLMarker::eControllerInputSample, false, true) ||
        !check(PCLMarker::eLateWarpPresentStart, false, dropWarpPresent) ||
        !check(PCLMarker::eLateWarpPresentEnd, false, dropWarpPresent) ||
        !check(PCLMarker::eCameraConstructed, false, false) ||
        !check(PCLMarker::eLateWarpRenderSubmitStart, false, false) ||
        !check(PCLMarker::eLateWarpRenderSubmitEnd, false, false)) return 1;
    for (bool enabled : {false, true}) {
        sl::plugin_manager::getInterface()->active = enabled;
        VkSwapchainKHR handle{};
        VkResult create = vkCreateSwapchainKHR(0, nullptr, nullptr, &handle);
        VkResult present = vkQueuePresentKHR(0, nullptr);
        std::printf("after_hook=%d injected=%d create=%d present=%d\n",
                    enabled, injected, create, present);
        const auto expected = enabled ? VK_SUCCESS : injected;
        if (create != expected || present != expected) return 2;
    }
}
"""


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("streamline", type=Path)
    parser.add_argument("godot", type=Path)
    args = parser.parse_args()
    wrapper = args.streamline / "source/core/sl.interposer/vulkan/wrapper.cpp"
    code = "".join([
        STUBS,
        excerpt(args.streamline / "include/sl_pcl.h", 60, 87,
                "0107528e1f6e2a1f588db3f5c135bdd2445055e279970733c3d0c3471a0309a4"),
        excerpt(args.godot / "thirdparty/vulkan/include/vulkan/vulkan_core.h", 22255, 22269,
                "ab372ac760858f583c70529a864d0461347e27aeb8a84c38ead9e299c8972b95"),
        excerpt(args.streamline / "source/platforms/sl.chi/vknvll2.cpp", 39, 96,
                "d36558ced8495a9c88e33b92f9647cd2165fe3320873288a9e34553211bcd80f"),
        excerpt(wrapper, 2131, 2164,
                "405617e753af380525d0dc96982ecb5c825164682a41d90f31e442d298ed31c2"),
        excerpt(wrapper, 2230, 2267,
                "29df2a39f33e04b2158b4dc9564441069a836cb6b2602140bc82b9ffce3b0545"),
        CHECKS,
    ])
    with tempfile.TemporaryDirectory(prefix="openrc-streamline-") as temporary:
        root = Path(temporary)
        src = root / "probe.cpp"
        src.write_text(code, encoding="utf-8")
        for enabled in (False, True):
            print(f"SL_REFLEX_LATE_WARP defined={enabled}", flush=True)
            flags = ["-DSL_REFLEX_LATE_WARP=1"] if enabled else []
            binary = root / "probe"
            subprocess.run(["c++", "-std=c++17", "-Wall", "-Wextra", "-pedantic",
                            *flags, str(src), "-o", str(binary)], cwd=root, check=True, timeout=60)
            subprocess.run([str(binary)], cwd=root, check=True, timeout=10)


if __name__ == "__main__":
    main()
