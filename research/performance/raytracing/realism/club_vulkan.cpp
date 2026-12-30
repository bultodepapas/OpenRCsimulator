// C.2 Windows diagnostic. One game process, instance and logical device.
// Count live application allocations on device-local heaps, including VMA blocks.
// Present timestamps describe submission. The desktop reader measures composition.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#define VK_NO_PROTOTYPES
#include <windows.h>
#include <fcntl.h>
#include <io.h>
#include <vulkan/vk_layer.h>
#include <algorithm>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <unordered_map>
#include <vector>

namespace {
struct Device {
    PFN_vkGetDeviceProcAddr get;
    PFN_vkAllocateMemory allocate;
    PFN_vkFreeMemory release;
    PFN_vkCreateSwapchainKHR create_chain;
    PFN_vkDestroySwapchainKHR destroy_chain;
    PFN_vkQueuePresentKHR present;
    PFN_vkDestroyDevice destroy;
    PFN_vkSetSwapchainPresentTimingQueueSizeEXT set_queue_size;
    PFN_vkGetSwapchainTimeDomainPropertiesEXT get_domains;
    PFN_vkGetPastPresentationTimingEXT get_history;
    VkDevice device;
    VkPhysicalDeviceMemoryProperties memory;
};
VkInstance instance;
PFN_vkGetInstanceProcAddr next_instance;
Device driver{};
FILE *events;
std::mutex guard;
std::unordered_map<VkDeviceMemory, VkDeviceSize> blocks;
VkDeviceSize current, peak;
uint32_t allocations, releases, chain_id;
VkSwapchainKHR chain;
bool invalid, output_timing;
uint64_t ordinal, domain, last_output;

void add_extension(std::vector<const char *> &extensions, const char *name) {
    for (auto entry : extensions) {
        if (!std::strcmp(name, entry)) return;
    }
    extensions.push_back(name);
}

// The optional 0023 diagnostic targets a driver advertising presentation ID 2,
// calibrated timestamps and FIRST_PIXEL_OUT on the active Win32 surface.
bool prepare_timing(VkDevice d) {
    if (!driver.set_queue_size || !driver.get_domains || !driver.get_history ||
            driver.set_queue_size(d, chain, 256) != VK_SUCCESS) return false;
    VkTimeDomainKHR types[16];
    uint64_t ids[16], version;
    VkSwapchainTimeDomainPropertiesEXT clocks{
        VK_STRUCTURE_TYPE_SWAPCHAIN_TIME_DOMAIN_PROPERTIES_EXT, nullptr, 16, types, ids};
    if (driver.get_domains(d, chain, &clocks, &version) != VK_SUCCESS || !clocks.timeDomainCount)
        return false;
    domain = ids[0];
    for (uint32_t i = 0; i < clocks.timeDomainCount; ++i) {
        if (types[i] == VK_TIME_DOMAIN_QUERY_PERFORMANCE_COUNTER_KHR) domain = ids[i];
    }
    return true;
}

long long counter() {
    LARGE_INTEGER value;
    QueryPerformanceCounter(&value);
    return value.QuadPart;
}

VkResult VKAPI_CALL allocate(VkDevice d, const VkMemoryAllocateInfo *info,
        const VkAllocationCallbacks *callbacks, VkDeviceMemory *out) {
    std::lock_guard<std::mutex> lock(guard);
    VkResult result = driver.allocate(d, info, callbacks, out);
    if (result != VK_SUCCESS) {
        invalid = true;
        return result;
    }
    const auto heap = driver.memory.memoryTypes[info->memoryTypeIndex].heapIndex;
    const auto local = driver.memory.memoryHeaps[heap].flags & VK_MEMORY_HEAP_DEVICE_LOCAL_BIT;
    const VkDeviceSize bytes = local ? info->allocationSize : 0;
    if (!blocks.emplace(*out, bytes).second) invalid = true;
    ++allocations;
    current += bytes;
    peak = std::max(current, peak);
    std::fprintf(events, "alloc,%lld,%llu,%llu\n", counter(),
            static_cast<unsigned long long>(bytes), static_cast<unsigned long long>(current));
    return result;
}

void VKAPI_CALL release(VkDevice d, VkDeviceMemory memory, const VkAllocationCallbacks *callbacks) {
    std::lock_guard<std::mutex> lock(guard);
    driver.release(d, memory, callbacks);
    if (memory == VK_NULL_HANDLE) return;
    auto entry = blocks.find(memory);
    if (entry == blocks.end()) {
        invalid = true;
        return;
    }
    ++releases;
    current -= entry->second;
    std::fprintf(events, "free,%lld,%llu,%llu\n", counter(),
            static_cast<unsigned long long>(entry->second), static_cast<unsigned long long>(current));
    blocks.erase(entry);
}

// Ask for completed reports only. Keep missing stage timestamps as unknown.
void read_output() {
    VkPastPresentationTimingInfoEXT query{
        VK_STRUCTURE_TYPE_PAST_PRESENTATION_TIMING_INFO_EXT, nullptr, 0, chain};
    VkPastPresentationTimingEXT rows[16]{};
    VkPresentStageTimeEXT stages[16][2]{};
    for (unsigned i = 0; i < 16; ++i) {
        rows[i].sType = VK_STRUCTURE_TYPE_PAST_PRESENTATION_TIMING_EXT;
        rows[i].presentStageCount = 2;
        rows[i].pPresentStages = stages[i];
    }
    VkPastPresentationTimingPropertiesEXT data{
        VK_STRUCTURE_TYPE_PAST_PRESENTATION_TIMING_PROPERTIES_EXT, nullptr, 0, 0, 16, rows};
    VkResult result = driver.get_history(driver.device, &query, &data);
    if (result != VK_SUCCESS && result != VK_INCOMPLETE) {
        invalid = true;
        return;
    }
    for (uint32_t i = 0; i < data.presentationTimingCount; ++i) {
        const auto &row = rows[i];
        last_output = row.presentId;
        uint64_t pixel = 0;
        for (uint32_t j = 0; j < row.presentStageCount; ++j) {
            if (stages[i][j].stage == VK_PRESENT_STAGE_IMAGE_FIRST_PIXEL_OUT_BIT_EXT)
                pixel = stages[i][j].time;
        }
        std::fprintf(events, "output,%lld,%u,%llu,%u,%llu,%llu,%u\n", counter(), chain_id,
                row.presentId, unsigned(row.timeDomain), row.timeDomainId, pixel, row.reportComplete);
    }
}

VkResult VKAPI_CALL create_chain(VkDevice d, const VkSwapchainCreateInfoKHR *info,
        const VkAllocationCallbacks *callbacks, VkSwapchainKHR *out) {
    VkSwapchainCreateInfoKHR request = *info;
    if (output_timing) request.flags |= VK_SWAPCHAIN_CREATE_PRESENT_ID_2_BIT_KHR |
            VK_SWAPCHAIN_CREATE_PRESENT_TIMING_BIT_EXT;
    VkResult result = driver.create_chain(d, &request, callbacks, out);
    std::lock_guard<std::mutex> lock(guard);
    if (result == VK_SUCCESS) {
        chain = *out;
        if (output_timing && !prepare_timing(d)) invalid = true;
        std::fprintf(events, "chain,%lld,%u,%u,%u,%u\n", counter(), ++chain_id,
                info->imageExtent.width, info->imageExtent.height, unsigned(info->presentMode));
    } else {
        invalid = true;
    }
    return result;
}

VkResult VKAPI_CALL present(VkQueue queue, const VkPresentInfoKHR *info) {
    std::lock_guard<std::mutex> lock(guard);
    const uint64_t id = ++ordinal;
    VkPresentInfoKHR request = *info;
    VkPresentTimingInfoEXT timing{};
    timing.sType = VK_STRUCTURE_TYPE_PRESENT_TIMING_INFO_EXT;
    timing.timeDomainId = domain;
    timing.presentStageQueries = VK_PRESENT_STAGE_QUEUE_OPERATIONS_END_BIT_EXT |
            VK_PRESENT_STAGE_IMAGE_FIRST_PIXEL_OUT_BIT_EXT;
    VkPresentTimingsInfoEXT times{VK_STRUCTURE_TYPE_PRESENT_TIMINGS_INFO_EXT, info->pNext, 1, &timing};
    VkPresentId2KHR ids{VK_STRUCTURE_TYPE_PRESENT_ID_2_KHR, &times, 1, &id};
    if (info->swapchainCount != 1 || info->pSwapchains[0] != chain) {
        invalid = true;
        return driver.present(queue, info);
    }
    if (output_timing && !invalid) request.pNext = &ids;
    const auto start = counter();
    VkResult result = driver.present(queue, &request);
    const auto end = counter();
    std::fprintf(events, "present,%lld,%lld,%u,%u,%d,%llu\n", start, end, chain_id,
            info->pImageIndices[0], int(result), id);
    if (output_timing && !invalid) read_output();
    return result;
}

void VKAPI_CALL destroy_chain(VkDevice d, VkSwapchainKHR swapchain, const VkAllocationCallbacks *callbacks) {
    // Drain asynchronous timing reports after the last submission, before losing the chain.
    if (output_timing && swapchain && swapchain == chain && !invalid) {
        for (int i = 0; i < 100 && last_output < ordinal; ++i) {
            read_output();
            if (last_output < ordinal) Sleep(5);
        }
    }
    driver.destroy_chain(d, swapchain, callbacks);
}

void VKAPI_CALL destroy(VkDevice d, const VkAllocationCallbacks *callbacks) {
    driver.destroy(d, callbacks);
    std::fprintf(events, "end,%lld,%llu,%u,%u,%u,%llu\n", counter(),
            static_cast<unsigned long long>(peak), allocations, releases, unsigned(invalid || !blocks.empty()), ordinal);
    std::fclose(events);
    events = nullptr;
}

template <typename T>
T *link_info(const void *next, VkStructureType type) {
    for (auto p = static_cast<const VkBaseInStructure *>(next); p; p = p->pNext) {
        if (p->sType != type) continue;
        auto *link = reinterpret_cast<T *>(const_cast<VkBaseInStructure *>(p));
        if (link->function == VK_LAYER_LINK_INFO) return link;
    }
    return nullptr;
}

VkResult VKAPI_CALL create_instance(const VkInstanceCreateInfo *info, const VkAllocationCallbacks *alloc,
        VkInstance *out) {
    auto *link = link_info<VkLayerInstanceCreateInfo>(info->pNext, VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO);
    if (!link || instance) return VK_ERROR_INITIALIZATION_FAILED;
    next_instance = link->u.pLayerInfo->pfnNextGetInstanceProcAddr;
    link->u.pLayerInfo = link->u.pLayerInfo->pNext;
    auto create = reinterpret_cast<PFN_vkCreateInstance>(next_instance(nullptr, "vkCreateInstance"));
    if (!create) return VK_ERROR_INITIALIZATION_FAILED;
    output_timing = GetEnvironmentVariableW(L"OPENRC_CLUB_PIXEL_OUT", nullptr, 0) != 0;
    VkInstanceCreateInfo request = *info;
    std::vector<const char *> extensions;
    if (output_timing) {
        for (uint32_t i = 0; i < info->enabledExtensionCount; ++i)
            extensions.push_back(info->ppEnabledExtensionNames[i]);
        add_extension(extensions, VK_KHR_GET_SURFACE_CAPABILITIES_2_EXTENSION_NAME);
        request.ppEnabledExtensionNames = extensions.data();
        request.enabledExtensionCount = uint32_t(extensions.size());
    }
    VkResult result = create(&request, alloc, out);
    if (result == VK_SUCCESS) instance = *out;
    return result;
}

VkResult VKAPI_CALL create_device(VkPhysicalDevice physical, const VkDeviceCreateInfo *info,
        const VkAllocationCallbacks *alloc, VkDevice *out) {
    auto *link = link_info<VkLayerDeviceCreateInfo>(info->pNext, VK_STRUCTURE_TYPE_LOADER_DEVICE_CREATE_INFO);
    if (!link || driver.get) {
        std::fprintf(stderr, "Club needs one logical device and a valid dispatch chain.\n");
        return VK_ERROR_INITIALIZATION_FAILED;
    }
    auto get = link->u.pLayerInfo->pfnNextGetInstanceProcAddr;
    auto get_device = link->u.pLayerInfo->pfnNextGetDeviceProcAddr;
    link->u.pLayerInfo = link->u.pLayerInfo->pNext;
    auto create = reinterpret_cast<PFN_vkCreateDevice>(get(instance, "vkCreateDevice"));
    auto heaps = reinterpret_cast<PFN_vkGetPhysicalDeviceMemoryProperties>(get(instance, "vkGetPhysicalDeviceMemoryProperties"));
    wchar_t path[32768];
    DWORD length = GetEnvironmentVariableW(L"OPENRC_CLUB_VK_LOG", path, 32768);
    if (!create || !heaps || !length || length >= 32768) {
        std::fprintf(stderr, "Club missing Vulkan entry point or log path.\n");
        return VK_ERROR_INITIALIZATION_FAILED;
    }
    HANDLE file = CreateFileW(path, GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_NEW,
            FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        std::fprintf(stderr, "Club trace file creation failed (%lu).\n", GetLastError());
        return VK_ERROR_INITIALIZATION_FAILED;
    }
    int fd = _open_osfhandle(reinterpret_cast<intptr_t>(file), _O_WRONLY | _O_BINARY);
    if (fd < 0 || !(events = _fdopen(fd, "wb"))) {
        if (fd < 0) CloseHandle(file);
        else _close(fd);
        return VK_ERROR_INITIALIZATION_FAILED;
    }
    heaps(physical, &driver.memory);
    VkDeviceCreateInfo request = *info;
    std::vector<const char *> extensions;
    VkPhysicalDevicePresentId2FeaturesKHR ids{
        VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PRESENT_ID_2_FEATURES_KHR, const_cast<void *>(info->pNext), VK_TRUE};
    VkPhysicalDevicePresentTimingFeaturesEXT timing{
        VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PRESENT_TIMING_FEATURES_EXT, &ids, VK_TRUE, VK_FALSE, VK_FALSE};
    if (output_timing) {
        for (uint32_t i = 0; i < info->enabledExtensionCount; ++i)
            extensions.push_back(info->ppEnabledExtensionNames[i]);
        add_extension(extensions, VK_KHR_PRESENT_ID_2_EXTENSION_NAME);
        add_extension(extensions, VK_KHR_CALIBRATED_TIMESTAMPS_EXTENSION_NAME);
        add_extension(extensions, VK_EXT_PRESENT_TIMING_EXTENSION_NAME);
        request.ppEnabledExtensionNames = extensions.data();
        request.enabledExtensionCount = uint32_t(extensions.size());
        request.pNext = &timing;
    }
    VkResult result = create(physical, &request, alloc, out);
    if (result != VK_SUCCESS) {
        std::fclose(events);
        events = nullptr;
        return result;
    }
    driver.get = get_device;
#define GET(name) reinterpret_cast<PFN_##name>(get_device(*out, #name))
    driver.allocate = GET(vkAllocateMemory);
    driver.release = GET(vkFreeMemory);
    driver.create_chain = GET(vkCreateSwapchainKHR);
    driver.destroy_chain = GET(vkDestroySwapchainKHR);
    driver.present = GET(vkQueuePresentKHR);
    driver.destroy = GET(vkDestroyDevice);
    driver.device = *out;
    if (output_timing) {
        driver.set_queue_size = GET(vkSetSwapchainPresentTimingQueueSizeEXT);
        driver.get_domains = GET(vkGetSwapchainTimeDomainPropertiesEXT);
        driver.get_history = GET(vkGetPastPresentationTimingEXT);
    }
#undef GET
    LARGE_INTEGER hz;
    QueryPerformanceFrequency(&hz);
    std::fprintf(events, "device,%lld,%lu,%lld\n", counter(), GetCurrentProcessId(), hz.QuadPart);
    return VK_SUCCESS;
}

PFN_vkVoidFunction VKAPI_CALL get_device_proc(VkDevice, const char *);
PFN_vkVoidFunction intercept(const char *name) {
#define HOOK(api, function) if (!std::strcmp(name, #api)) return reinterpret_cast<PFN_vkVoidFunction>(function)
    HOOK(vkGetDeviceProcAddr, get_device_proc);
    HOOK(vkAllocateMemory, allocate);
    HOOK(vkFreeMemory, release);
    HOOK(vkCreateSwapchainKHR, create_chain);
    HOOK(vkDestroySwapchainKHR, destroy_chain);
    HOOK(vkQueuePresentKHR, present);
    HOOK(vkDestroyDevice, destroy);
    return nullptr;
}

PFN_vkVoidFunction VKAPI_CALL get_device_proc(VkDevice d, const char *name) {
    if (auto fn = intercept(name)) return fn;
    return driver.get(d, name);
}

PFN_vkVoidFunction VKAPI_CALL get_instance_proc(VkInstance i, const char *name) {
    HOOK(vkGetInstanceProcAddr, get_instance_proc);
    HOOK(vkCreateInstance, create_instance);
    HOOK(vkCreateDevice, create_device);
#undef HOOK
    if (auto fn = intercept(name)) return fn;
    return i && next_instance ? next_instance(i, name) : nullptr;
}
}

extern "C" __declspec(dllexport) VKAPI_ATTR VkResult VKAPI_CALL
vkNegotiateLoaderLayerInterfaceVersion(VkNegotiateLayerInterface *info) {
    if (info->loaderLayerInterfaceVersion < 2) return VK_ERROR_INITIALIZATION_FAILED;
    info->loaderLayerInterfaceVersion = 2;
    info->pfnGetInstanceProcAddr = get_instance_proc;
    info->pfnGetDeviceProcAddr = get_device_proc;
    info->pfnGetPhysicalDeviceProcAddr = nullptr;
    return VK_SUCCESS;
}
