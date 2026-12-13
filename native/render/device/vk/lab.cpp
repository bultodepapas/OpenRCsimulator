// One-slot conformance host for the analytic shelter and the offline Stik comparison.
// No engine, imported content, global device state or display timing claims.
#include "tape_io.hpp"
#include "stik_check.hpp"
#include <vulkan/vulkan.hpp>
#define GLFW_INCLUDE_NONE
#include <GLFW/glfw3.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <string_view>
#include <fstream>
#include <iostream>
#include <memory>
#include <stdexcept>

namespace {
using namespace vk;
using namespace shadows;
using namespace std::string_view_literals;
constexpr Extent2D screen{1920, 1080}, tile{1024, 1024}, actorTile{512, 512};
constexpr auto depth = Format::eD32Sfloat, linear = Format::eR32G32B32A32Sfloat, info = Format::eR32G32Sfloat;
constexpr auto colourAspect = ImageAspectFlagBits::eColor, depthAspect = ImageAspectFlagBits::eDepth;
constexpr auto stages = ShaderStageFlagBits::eVertex | ShaderStageFlagBits::eFragment;
constexpr uint64_t timeout = 20'000'000'000;
struct Unavailable : std::runtime_error {
    using std::runtime_error::runtime_error;
};
struct Draw {
    float vertices[3][4], light[4], eye[4];
    uint32_t flags[4];
    float inset[4];
};
static_assert(sizeof(stik::Vertex) == 4*sizeof(float));
static_assert(sizeof(Draw) == 112 && offsetof(Draw, inset) == 96);

UniqueImageView make_view(Device device, Image image, Format format) {
    ImageSubresourceRange range(format == depth ? depthAspect : colourAspect, 0, 1, 0, 1);
    return device.createImageViewUnique({{}, image, ImageViewType::e2D, format, {}, range});
}

UniqueDeviceMemory allocate(PhysicalDevice gpu, Device device, MemoryRequirements req, MemoryPropertyFlags flags) {
    auto props = gpu.getMemoryProperties();
    for (uint32_t i = 0; i < props.memoryTypeCount; ++i) {
        if ((req.memoryTypeBits & (1u << i)) && (props.memoryTypes[i].propertyFlags & flags) == flags)
            return device.allocateMemoryUnique({req.size, i});
    }
    throw Unavailable("no suitable memory type");
}

struct Target {
    UniqueDeviceMemory memory;
    UniqueImage image;
    UniqueImageView view;
    void create(PhysicalDevice gpu, Device device, Format fmt, Extent2D extent, ImageUsageFlags extra = {}) {
        auto usage = extra | (fmt == depth ? ImageUsageFlagBits::eDepthStencilAttachment
                                           : ImageUsageFlagBits::eColorAttachment);
        const auto limits = gpu.getImageFormatProperties(fmt, ImageType::e2D, ImageTiling::eOptimal, usage, {});
        if (limits.maxExtent.width < extent.width || limits.maxExtent.height < extent.height)
            throw Unavailable("insufficient attachment extent");
        image = device.createImageUnique({{},
                                          ImageType::e2D,
                                          fmt,
                                          {extent.width, extent.height, 1},
                                          1,
                                          1,
                                          SampleCountFlagBits::e1,
                                          ImageTiling::eOptimal,
                                          usage});
        memory =
            allocate(gpu, device, device.getImageMemoryRequirements(*image), MemoryPropertyFlagBits::eDeviceLocal);
        device.bindImageMemory(*image, *memory, 0);
        view = make_view(device, *image, fmt);
    }
};

UniqueShaderModule shader(Device device, const char *name) {
    std::ifstream file(std::filesystem::path(LAB_SHADERS) / (std::string(name) + ".spv"),
                       std::ios::binary | std::ios::ate);
    auto bytes = file.tellg();
    if (bytes <= 0 || bytes > 1024 * 1024 || bytes % 4)
        throw std::runtime_error("missing or invalid shader");
    std::vector<uint32_t> words(bytes / 4);
    if (!file.seekg(0).read(reinterpret_cast<char *>(words.data()), bytes))
        throw std::runtime_error("truncated shader");
    return device.createShaderModuleUnique({{}, words});
}

enum class Pass { Eye, World, Actor };

UniquePipeline pipeline(Device device, PipelineLayout layout, Format display, Pass pass,
                        const char *fragment = nullptr, bool indexed = false) {
    const bool lightPass = pass != Pass::Eye;
    const auto name = pass == Pass::Actor ? "actor" : lightPass ? "light" : "eye";
    auto vert = shader(device, indexed ? (lightPass ? "stik_depth" : "stik_eye") : name);
    UniqueShaderModule frag;
    std::vector<PipelineShaderStageCreateInfo> modules{{{}, ShaderStageFlagBits::eVertex, *vert, "main"}};
    if (!lightPass) {
        frag = shader(device, fragment);
        modules.emplace_back(PipelineShaderStageCreateFlags{}, ShaderStageFlagBits::eFragment, *frag, "main");
    }
    const auto extent = pass == Pass::Actor ? actorTile : lightPass ? tile : screen;
    Rect2D scissor({}, extent);
    Viewport viewport(0, 0, float(extent.width), float(extent.height), 0, 1);
    VertexInputBindingDescription binding(0, sizeof(stik::Vertex), VertexInputRate::eVertex);
    VertexInputAttributeDescription attribute(0, 0, Format::eR32G32B32A32Sfloat, 0);
    PipelineVertexInputStateCreateInfo vertex;
    if (indexed) vertex = PipelineVertexInputStateCreateInfo({}, 1, &binding, 1, &attribute);
    PipelineInputAssemblyStateCreateInfo assembly({}, PrimitiveTopology::eTriangleList);
    PipelineViewportStateCreateInfo view({}, 1, &viewport, 1, &scissor);
    PipelineRasterizationStateCreateInfo raster({}, false, false, PolygonMode::eFill, CullModeFlagBits::eNone,
                                                FrontFace::eCounterClockwise, false, 0, 0, 0, 1);
    PipelineMultisampleStateCreateInfo samples;
    PipelineDepthStencilStateCreateInfo test({}, true, true, CompareOp::eLess);
    std::array colours{display, linear, info};
    std::array<PipelineColorBlendAttachmentState, 3> writes{};
    for (auto &w : writes)
        w.colorWriteMask = ColorComponentFlagBits::eR | ColorComponentFlagBits::eG | ColorComponentFlagBits::eB |
                           ColorComponentFlagBits::eA;
    const uint32_t count = lightPass ? 0 : 3;
    PipelineColorBlendStateCreateInfo blend({}, false, LogicOp::eCopy, count, writes.data());
    PipelineRenderingCreateInfo formats(0, count, colours.data(), depth);
    GraphicsPipelineCreateInfo desc({}, uint32_t(modules.size()), modules.data(), &vertex, &assembly, nullptr,
                                    &view, &raster, &samples, &test, &blend, nullptr, layout);
    desc.pNext = &formats;
    return device.createGraphicsPipelineUnique({}, desc).value;
}

void transition(CommandBuffer cmd, Image image, ImageAspectFlags aspect, ImageLayout from, ImageLayout to,
                PipelineStageFlags before, AccessFlags release, PipelineStageFlags after, AccessFlags acquire) {
    ImageMemoryBarrier barrier(release, acquire, from, to, VK_QUEUE_FAMILY_IGNORED, VK_QUEUE_FAMILY_IGNORED, image,
                               {aspect, 0, 1, 0, 1});
    cmd.pipelineBarrier(before, after, {}, {}, {}, barrier);
}

void attachment(CommandBuffer cmd, Image image, bool isDepth) {
    transition(cmd, image, isDepth ? depthAspect : colourAspect, ImageLayout::eUndefined,
               isDepth ? ImageLayout::eDepthStencilAttachmentOptimal : ImageLayout::eColorAttachmentOptimal,
               PipelineStageFlagBits::eTopOfPipe, {},
               isDepth ? PipelineStageFlagBits::eEarlyFragmentTests | PipelineStageFlagBits::eLateFragmentTests
                       : PipelineStageFlagBits::eColorAttachmentOutput,
               isDepth ? AccessFlagBits::eDepthStencilAttachmentWrite : AccessFlagBits::eColorAttachmentWrite);
}

// One index buffer and one coherent position stream shared by both passes.
// The last six indices draw the ground in the eye pass only.
struct MeshBatch {
    UniqueDeviceMemory memory;
    UniqueBuffer buffer;
    DeviceSize offset{};
    uint32_t indices{}, shadowIndices{};
    const std::vector<stik::Vertex> *uploaded = nullptr;

    void create(PhysicalDevice gpu, Device device, const stik::Fixture &model, bool omitWire) {
        auto ids = model.indices;
        indices = uint32_t(ids.size());
        shadowIndices = indices;
        if (omitWire) {
            // Only move complete triangles inside the straight wire segment to the
            // end of this fault draw. Leave the wheel, axle stub and collar intact.
            const auto &rest = model.frames.front();
            std::vector<uint32_t> wire;
            ids.clear();
            for (auto it = model.indices.begin(); it != model.indices.end(); it += 3) {
                const bool inside = std::all_of(it, it+3, [&](uint32_t index) {
                    auto p = rest[index];
                    return p.role == 5 && p.y > -.208f && p.y < -.146f;
                });
                auto &target = inside ? wire : ids;
                target.insert(target.end(), it, it+3);
            }
            if (wire.empty()) throw std::runtime_error("wire control has no faces");
            shadowIndices = uint32_t(ids.size());
            ids.insert(ids.end(), wire.begin(), wire.end());
        }
        const auto n = uint32_t(model.frames.front().size());
        ids.insert(ids.end(), {n, n+1, n+2, n, n+2, n+3});
        offset = sizeof(stik::Vertex) * (n + 4);
        const auto bytes = offset + sizeof(uint32_t) * ids.size();
        buffer = device.createBufferUnique({{}, bytes, BufferUsageFlagBits::eIndexBuffer | BufferUsageFlagBits::eVertexBuffer});
        memory = allocate(gpu, device, device.getBufferMemoryRequirements(*buffer),
                          MemoryPropertyFlagBits::eHostVisible | MemoryPropertyFlagBits::eHostCoherent);
        device.bindBufferMemory(*buffer, *memory, 0);
        std::array<stik::Vertex,4> ground{{{-10,0,-10,7}, {-10,0,10,7}, {10,0,10,7}, {10,0,-10,7}}};
        auto base = static_cast<uint8_t*>(device.mapMemory(*memory, 0, bytes));
        std::memcpy(base+offset-sizeof(ground), ground.data(), sizeof(ground));
        std::memcpy(base+offset, ids.data(), ids.size()*sizeof(uint32_t));
        device.unmapMemory(*memory);
    }

    void upload(Device device, const std::vector<stik::Vertex> &points) {
        if (uploaded == &points || (uploaded && *uploaded == points)) return;
        const auto bytes = points.size()*sizeof(stik::Vertex);
        if (bytes + 4*sizeof(stik::Vertex) != offset) throw std::runtime_error("changed Stik topology");
        auto base = device.mapMemory(*memory, 0, bytes);
        std::memcpy(base, points.data(), bytes);
        device.unmapMemory(*memory);
        uploaded = &points;
    }
};

uint32_t render(CommandBuffer cmd, Pipeline pipelineHandle, PipelineLayout layout, const Frame &frame, Draw draw,
            ImageView zBuffer, const std::vector<ImageView> &outputs, Pass pass = Pass::Eye, const MeshBatch *batch = nullptr) {
    const bool lightPass = pass != Pass::Eye;
    RenderingAttachmentInfo z(zBuffer, ImageLayout::eDepthStencilAttachmentOptimal, {}, {}, {},
                              AttachmentLoadOp::eClear, AttachmentStoreOp::eStore, ClearDepthStencilValue(1, 0));
    std::vector<RenderingAttachmentInfo> colours;
    for (auto output : outputs)
        colours.emplace_back(output, ImageLayout::eColorAttachmentOptimal, ResolveModeFlagBits::eNone, ImageView{},
                             ImageLayout::eUndefined, AttachmentLoadOp::eClear, AttachmentStoreOp::eStore);
    cmd.beginRendering({{}, {{}, pass == Pass::Actor ? actorTile : lightPass ? tile : screen}, 1, 0, uint32_t(colours.size()), colours.data(), &z});
    cmd.bindPipeline(PipelineBindPoint::eGraphics, pipelineHandle);
    if (batch) {
        cmd.bindVertexBuffers(0, *batch->buffer, DeviceSize(0));
        cmd.bindIndexBuffer(*batch->buffer, batch->offset, IndexType::eUint32);
        cmd.pushConstants(layout, stages, 0, sizeof(draw), &draw);
        cmd.drawIndexed(lightPass ? batch->shadowIndices : batch->indices + 6, 1, 0, 0, 0);
        cmd.endRendering();
        return 1;
    }
    uint32_t draws = 0;
    for (const auto &tri : frame.triangles) {
        if (lightPass && (!tri.casts || (draw.inset[2] > 0 && (tri.id == 3) != (pass == Pass::Actor))))
            continue;
        size_t i = 0;
        for (auto p : {tri.a, tri.b, tri.c}) {
            draw.vertices[i][0] = float(p.x);
            draw.vertices[i][1] = float(p.y);
            draw.vertices[i++][2] = float(p.z);
        }
        draw.flags[0] = tri.id;
        cmd.pushConstants(layout, stages, 0, sizeof(draw), &draw);
        cmd.draw(3, 1, 0, 0);
        ++draws;
    }
    cmd.endRendering();
    return draws;
}

constexpr size_t maxProbes = 7;
using Readback = std::array<float, 8 * maxProbes>;

struct Probe {
    int x, y, id;
    bool blocked;
    bool edge = false;
};

struct Trial {
    Draw draw{};
    std::vector<Probe> probes;
    Trial() = default;
    Trial(const Frame &frame, uint32_t index, uint32_t view) {
        const bool close = view == 2, low = index == 15;
        if (std::abs(frame.light.z) > 1e-9 || frame.light.y < 0.08)
            throw std::runtime_error("unsupported light in shelter tape");
        draw.light[0] = float(frame.light.x);
        draw.light[1] = float(frame.light.y);
        draw.light[2] = 32;
        draw.light[3] = 128;
        auto &eye = draw.eye;
        eye[0] = low ? float(4 - 4 * frame.light.x / frame.light.y) : 0;
        eye[1] = low || close ? 4 : 0;
        eye[2] = (view == 1 ? -1.f : 1.f) / (close ? 5 : 32);
        eye[3] = eye[2] * 16 / 9;
        probes.reserve(maxProbes);
        auto probe = [this, &eye](double x, double z, int id, bool blocked) {
            probes.push_back({int((0.5 + (x - eye[0]) * eye[2]) * screen.width),
                              int((0.5 + (z - eye[1]) * eye[3]) * screen.height), id, blocked});
        };
        // Independent answers for the frozen shelter tape. All checks lie
        // inside a face, well clear of triangle or shadow-boundary ties.
        if (!low && !close) {
            probe(2, 0.125, 2, index == 0 || index == 2 || index == 10 || index == 11 || index == 14);
            probe(0, 0.125, 1, true);
            probe(-4.5, 4.5, 4, false);
            // Just inside the eave and on the newly exposed runway beyond it.
            const bool crossing = (index >= 3 && index <= 5) || (index >= 7 && index <= 9);
            probe(2, 1.875, 2, crossing);
            probe(0, 2.125, 1, crossing);
        }
        probe(eye[0], 4.125, 1, index == 1 || index == 6 || low);
        probe(eye[0] - 2, 4.125, 1, false);
        // In the 5 m view the s=4 wing begins at row 156. Pixel 157.5
        // lies 1.5/384 m (1/8 shadow texel) inside it, so a bilinear
        // comparison must return 3/8. A hard sample there returns zero.
        if (close)
            probes.push_back({960, 157, 1, true, true});
        if (probes.size() > maxProbes)
            throw std::runtime_error("probe budget exceeded");
        for (const auto &tri : frame.triangles) {
            if (tri.id > 4 || tri.a.y != tri.b.y || tri.a.y != tri.c.y)
                throw std::runtime_error("unsupported fixture primitive");
            for (auto p : {tri.a, tri.b, tri.c}) {
                if (std::abs(p.x * frame.light.y - p.y * frame.light.x) > 15.9 || std::abs(p.z) > 15.9 ||
                    std::abs(p.x * frame.light.x + p.y * frame.light.y) > 63.9)
                    throw std::runtime_error("outside fixed shadow volume");
            }
        }
    }

    // The fixture moves one rigid wing. Bound every vertex in light space
    // before withdrawing any of its triangles from the world pass.
    void fit_actor(const Frame &frame, double span) {
        double left = 1e9, right = -1e9, bottom = 1e9, top = -1e9;
        for (const auto &t : frame.triangles) {
            if (t.id != 3 || !t.casts) continue;
            for (auto p : {t.a, t.b, t.c}) {
                const double u = p.x * frame.light.y - p.y * frame.light.x;
                left = std::min(left, u);
                right = std::max(right, u);
                bottom = std::min(bottom, p.z);
                top = std::max(top, p.z);
            }
        }
        if (left > right) return;
        if (std::max(right - left, top - bottom) > span * (1 - 4.0 / actorTile.width))
            return; // Leave every triangle in the world pass.
        draw.inset[0] = float((left + right) * 0.5);
        draw.inset[1] = float((bottom + top) * 0.5);
        draw.inset[2] = float(span);
    }

    void check(const float *pixels, bool off, bool dark) const {
        for (const auto &p : probes) {
            const float visibility = off || !p.blocked ? 1.f : (p.edge && draw.flags[2] ? 0.375f : 0.f);
            const float gray = .125f + (dark ? 0.f : 1.f - draw.inset[3] * (1.f - visibility));
            const std::array expected = p.id == 4 ? std::array{1.f, 0.f, 0.f} : std::array{gray, gray, gray};
            std::cout << " p" << p.x << ',' << p.y << "=" << p.id << ',' << pixels[0] << ',' << pixels[4] << ','
                      << pixels[5];
            if (pixels[3] != float(16 * draw.flags[1] + p.id))
                throw std::runtime_error("wrong surface or stale stamp");
            for (int i = 0; i < 3; ++i)
                if (!(std::abs(pixels[i] - expected[i]) < 1e-5f))
                    throw std::runtime_error("linear light mismatch");
            if (!(pixels[4] >= 0 && pixels[4] <= 1 && std::abs(pixels[5] - visibility) < 1e-5f))
                throw std::runtime_error("depth or visibility mismatch");
            pixels += 8;
        }
        std::cout << '\n';
    }
};

void copy(CommandBuffer cmd, Image image, Buffer buffer, const Trial &trial, DeviceSize offset) {
    transition(cmd, image, colourAspect, ImageLayout::eColorAttachmentOptimal, ImageLayout::eTransferSrcOptimal,
               PipelineStageFlagBits::eColorAttachmentOutput, AccessFlagBits::eColorAttachmentWrite,
               PipelineStageFlagBits::eTransfer, AccessFlagBits::eTransferRead);
    for (const auto &p : trial.probes) {
        BufferImageCopy region(offset, 0, 0, {colourAspect, 0, 0, 1}, {p.x, p.y, 0}, {1, 1, 1});
        cmd.copyImageToBuffer(image, ImageLayout::eTransferSrcOptimal, buffer, region);
        offset += 32;
    }
}

constexpr size_t tilePixels = tile.width * tile.height;
constexpr size_t diagnosticCount = 2 * screen.width * screen.height;
constexpr size_t sampleCount = tilePixels + 3 * diagnosticCount;

void read_stik(CommandBuffer cmd, Image map, Image diagnostics, Image record, Buffer buffer) {
    transition(cmd, map, depthAspect, ImageLayout::eDepthStencilReadOnlyOptimal, ImageLayout::eTransferSrcOptimal,
               PipelineStageFlagBits::eFragmentShader, AccessFlagBits::eShaderRead,
               PipelineStageFlagBits::eTransfer, AccessFlagBits::eTransferRead);
    for (Image source : {diagnostics, record})
        transition(cmd, source, colourAspect, ImageLayout::eColorAttachmentOptimal, ImageLayout::eTransferSrcOptimal,
                   PipelineStageFlagBits::eColorAttachmentOutput, AccessFlagBits::eColorAttachmentWrite,
                   PipelineStageFlagBits::eTransfer, AccessFlagBits::eTransferRead);
    BufferImageCopy depthRegion(0, 0, 0, {depthAspect, 0, 0, 1}, {}, {tile.width, tile.height, 1});
    BufferImageCopy eyeRegion(tilePixels*sizeof(float), 0, 0, {colourAspect, 0, 0, 1}, {}, {screen.width, screen.height, 1});
    cmd.copyImageToBuffer(map, ImageLayout::eTransferSrcOptimal, buffer, depthRegion);
    cmd.copyImageToBuffer(diagnostics, ImageLayout::eTransferSrcOptimal, buffer, eyeRegion);
    eyeRegion.bufferOffset += diagnosticCount*sizeof(float);
    cmd.copyImageToBuffer(record, ImageLayout::eTransferSrcOptimal, buffer, eyeRegion);
}

struct Drain {
    Device device;
    ~Drain() { (void)vkDeviceWaitIdle(device); }
};

void run(const Tape &tape, std::string_view mode, std::string_view fault, const stik::Fixture *model = nullptr,
         const std::filesystem::path &directory = {}) {
    if (!model && tape.frames.size() != 16)
        throw std::runtime_error("expected 16-frame shelter tape");
    const bool dark = mode == "dark", off = mode == "off" || dark;
    const bool split = mode == "split" || mode == "half" || mode == "undersized";
    if (!glfwInit())
        throw Unavailable("no display");
    struct End {
        ~End() { glfwTerminate(); }
    } end;
    glfwWindowHint(GLFW_CLIENT_API, GLFW_NO_API);
    glfwWindowHint(GLFW_RESIZABLE, GLFW_FALSE);
    std::unique_ptr<GLFWwindow, decltype(&glfwDestroyWindow)> window(
        glfwCreateWindow(screen.width, screen.height, "OpenRC shadow lab", nullptr, nullptr), glfwDestroyWindow);
    if (!window)
        throw Unavailable("no window");
    uint32_t count = 0;
    const char **extensions = glfwGetRequiredInstanceExtensions(&count);
    if (!extensions || enumerateInstanceVersion() < VK_API_VERSION_1_3)
        throw Unavailable("requires Vulkan 1.3 WSI");
    ApplicationInfo app("OpenRC shadow lab", 1, nullptr, 0, VK_API_VERSION_1_3);
    auto instance = createInstanceUnique({{}, &app, 0, nullptr, count, extensions});
    VkSurfaceKHR raw{};
    if (glfwCreateWindowSurface(*instance, window.get(), nullptr, &raw) != VK_SUCCESS)
        throw Unavailable("no surface");
    UniqueSurfaceKHR surface(raw, *instance);
    PhysicalDevice gpu;
    uint32_t family = 0;
    for (auto candidate : instance->enumeratePhysicalDevices()) {
        if (candidate.getProperties().apiVersion < VK_API_VERSION_1_3 ||
            !candidate.getFeatures2<PhysicalDeviceFeatures2, PhysicalDeviceVulkan13Features>()
                 .get<PhysicalDeviceVulkan13Features>()
                 .dynamicRendering)
            continue;
        auto families = candidate.getQueueFamilyProperties();
        for (uint32_t i = 0; i < families.size(); ++i) {
            if ((families[i].queueFlags & QueueFlagBits::eGraphics) &&
                candidate.getSurfaceSupportKHR(i, *surface)) {
                gpu = candidate;
                family = i;
                break;
            }
        }
        if (gpu)
            break;
    }
    if (!gpu)
        throw Unavailable("requires a Vulkan 1.3 graphics and present queue with dynamic rendering");
    auto props = gpu.getProperties();
    std::cout << "device=" << props.deviceName.data() << " driver=" << props.driverVersion << " mode=" << mode
              << " screen=1920x1080 depth=D32F " << (model ? "span=2m range=4m" : "span=32m range=128m") << " tile=" << (off ? 0 : tile.width) << '\n';
    const float priority = 1;
    DeviceQueueCreateInfo queueInfo({}, family, 1, &priority);
    PhysicalDeviceVulkan13Features features;
    features.dynamicRendering = true;
    const char *swapExtension = VK_KHR_SWAPCHAIN_EXTENSION_NAME;
    auto device = gpu.createDeviceUnique({{}, 1, &queueInfo, 0, nullptr, 1, &swapExtension, nullptr, &features});
    auto queue = device->getQueue(family, 0);
    auto caps = gpu.getSurfaceCapabilitiesKHR(*surface);
    if (caps.currentExtent != screen || !(caps.supportedCompositeAlpha & CompositeAlphaFlagBitsKHR::eOpaque))
        throw Unavailable("requires fixed 1920x1080 opaque surface");
    auto format = gpu.getSurfaceFormatsKHR(*surface).at(0);
    auto chain = device->createSwapchainKHRUnique({{},
                                                   *surface,
                                                   caps.minImageCount,
                                                   format.format,
                                                   format.colorSpace,
                                                   screen,
                                                   1,
                                                   ImageUsageFlagBits::eColorAttachment,
                                                   SharingMode::eExclusive,
                                                   0,
                                                   nullptr,
                                                   caps.currentTransform,
                                                   CompositeAlphaFlagBitsKHR::eOpaque,
                                                   PresentModeKHR::eFifo,
                                                   true});
    auto images = device->getSwapchainImagesKHR(*chain);
    std::vector<UniqueImageView> views;
    std::vector<UniqueSemaphore> presented;
    for (auto image : images) {
        views.push_back(make_view(*device, image, format.format));
        presented.push_back(device->createSemaphoreUnique({}));
    }
    Target camera, record, diagnostics, map, actor;
    camera.create(gpu, *device, depth, screen);
    record.create(gpu, *device, linear, screen, ImageUsageFlagBits::eTransferSrc);
    diagnostics.create(gpu, *device, info, screen, ImageUsageFlagBits::eTransferSrc);
    UniqueSampler sampler;
    UniqueDescriptorSetLayout setLayout;
    UniqueDescriptorPool descriptors;
    DescriptorSet set;
    if (!off) {
        if (fault == "allocation")
            throw std::runtime_error("injected depth allocation refusal");
        ImageUsageFlags usage = ImageUsageFlagBits::eSampled;
        if (model) usage |= ImageUsageFlagBits::eTransferSrc;
        map.create(gpu, *device, depth, tile, usage);
        sampler = device->createSamplerUnique({});
        if (split)
            actor.create(gpu, *device, depth, actorTile, ImageUsageFlagBits::eSampled);
        const uint32_t n = split ? 2 : 1;
        constexpr auto type = DescriptorType::eCombinedImageSampler;
        std::vector<DescriptorSetLayoutBinding> bindings;
        for (uint32_t i = 0; i < n; ++i)
            bindings.emplace_back(i, type, 1, ShaderStageFlagBits::eFragment);
        setLayout = device->createDescriptorSetLayoutUnique({{}, n, bindings.data()});
        DescriptorPoolSize size(type, n);
        descriptors = device->createDescriptorPoolUnique({{}, 1, 1, &size});
        set = device->allocateDescriptorSets({*descriptors, 1, &*setLayout}).front();
        for (uint32_t i = 0; i < n; ++i) {
            DescriptorImageInfo sampled(*sampler, i ? *actor.view : *map.view, ImageLayout::eDepthStencilReadOnlyOptimal);
            device->updateDescriptorSets(WriteDescriptorSet(set, i, 0, 1, type, &sampled), {});
        }
    }
    PushConstantRange range(stages, 0, sizeof(Draw));
    auto layout = device->createPipelineLayoutUnique({{}, off ? 0u : 1u, off ? nullptr : &*setLayout, 1, &range});
    if (fault == "pipeline")
        throw std::runtime_error("injected missing pipeline");
    auto eye = pipeline(*device, *layout, format.format, Pass::Eye,
                        model ? "stik_color" : dark ? "dark" : off ? "off" : split ? "split" : "lit", model != nullptr);
    UniquePipeline shadow, inset, worldOnly;
    if (!off)
        shadow = pipeline(*device, *layout, format.format, Pass::World, nullptr, model != nullptr);
    if (split) {
        inset = pipeline(*device, *layout, format.format, Pass::Actor);
        worldOnly = pipeline(*device, *layout, format.format, Pass::Eye, "lit");
    }
    UniqueDeviceMemory memory;
    MeshBatch mesh;
    if (model) mesh.create(gpu, *device, *model, fault == "wire");
    const auto readBytes = model ? sampleCount*sizeof(float) : sizeof(Readback);
    auto buffer = device->createBufferUnique({{}, readBytes, BufferUsageFlagBits::eTransferDst});
    memory = allocate(gpu, *device, device->getBufferMemoryRequirements(*buffer),
                      MemoryPropertyFlagBits::eHostVisible | MemoryPropertyFlagBits::eHostCoherent);
    device->bindBufferMemory(*buffer, *memory, 0);
    auto pool = device->createCommandPoolUnique({CommandPoolCreateFlagBits::eResetCommandBuffer, family});
    auto commands = device->allocateCommandBuffers({*pool, CommandBufferLevel::ePrimary, 1});
    auto cmd = commands.front();
    auto acquired = device->createSemaphoreUnique({});
    auto done = device->createFenceUnique({});
    Drain drain{*device};
    std::vector<float> samples(model ? sampleCount : 0);
    uint32_t stamp = 0;
    const auto frames = model ? model->frames.size() : tape.frames.size();
    const Frame empty{};
    for (uint32_t i = 0; i < frames; ++i) {
        const auto &frame = model ? empty : tape.frames[i];
        const uint32_t viewsPerPose = model ? (i == 0 && model->landing.empty() ? 10 : 1) : (i == 0 ? 2 : i == 1 ? 3 : 1);
        for (uint32_t view = 0; view < viewsPerPose; ++view) {
            Trial trial;
            stik::View projection{};
            if (model) {
                mesh.upload(*device, model->frames[i]);
                projection = stik::view(*model, i, view);
                auto &draw = trial.draw;
                draw.light[0] = projection.light_x;
                draw.light[1] = projection.light_y;
                draw.light[2] = 2;
                draw.light[3] = 4;
                draw.vertices[0][0] = projection.heading;
                draw.vertices[0][1] = projection.lift;
                draw.vertices[0][2] = fault == "stale" ? 0 : projection.travel;
                draw.vertices[0][3] = projection.width;
                draw.vertices[1][0] = screen.width;
                draw.vertices[1][1] = screen.height;
                draw.eye[0] = projection.center;
                draw.eye[2] = 1 / projection.width;
                draw.eye[3] = draw.eye[2] * 16 / 9;
            } else {
                trial = Trial(frame, i, view);
                if (split) trial.fit_actor(frame, mode == "undersized" ? 1.0 : 3.0);
            }
            const bool actorPass = trial.draw.inset[2] > 0;
            const bool wing = i != 12 && i != 13;
            if (actorPass != (split && mode != "undersized" && wing))
                throw std::runtime_error("wrong actor pass on eligibility change");
            trial.draw.inset[3] = mode == "half" ? 0.5f : 1.f;
            trial.draw.flags[1] = ++stamp;
            trial.draw.flags[2] = mode == "pcf" || fault == "color";
            trial.draw.flags[3] = fault == "strut" && i == 1 ? 2u : unsigned(fault == "flip" || fault == "wheel");
            glfwPollEvents();
            if (glfwWindowShouldClose(window.get()))
                throw std::runtime_error("window closed");
            auto [status, id] = device->acquireNextImageKHR(*chain, timeout, *acquired, {});
            if (status != Result::eSuccess)
                throw std::runtime_error("acquire failed");
            cmd.reset();
            cmd.begin({CommandBufferUsageFlagBits::eOneTimeSubmit});
            uint32_t worldDraws = 0, actorDraws = 0;
            if (!off) {
                auto writeDepth = [&](Target &target, Pipeline pipe, Pass pass) {
                    attachment(cmd, *target.image, true);
                    const auto count = render(cmd, pipe, *layout, frame, trial.draw, *target.view, {}, pass, model ? &mesh : nullptr);
                    transition(cmd, *target.image, depthAspect, ImageLayout::eDepthStencilAttachmentOptimal,
                               ImageLayout::eDepthStencilReadOnlyOptimal,
                               PipelineStageFlagBits::eEarlyFragmentTests | PipelineStageFlagBits::eLateFragmentTests,
                               AccessFlagBits::eDepthStencilAttachmentWrite, PipelineStageFlagBits::eFragmentShader,
                               AccessFlagBits::eShaderRead);
                    return count;
                };
                worldDraws = writeDepth(map, *shadow, Pass::World);
                if (actorPass) {
                    actorDraws = writeDepth(actor, *inset, Pass::Actor);
                    if (fault == "omit") trial.draw.inset[2] = 0;
                }
                cmd.bindDescriptorSets(PipelineBindPoint::eGraphics, *layout, 0, set, {});
            }
            attachment(cmd, *camera.image, true);
            attachment(cmd, *record.image, false);
            attachment(cmd, *diagnostics.image, false);
            attachment(cmd, images[id], false);
            if (actorDraws != (actorPass ? 2u : 0u) ||
                worldDraws + actorDraws != (model ? 1u : off ? 0u : wing ? 4u : 2u))
                throw std::runtime_error("missing or duplicate caster draw");
            render(cmd, split && !actorPass ? *worldOnly : *eye, *layout, frame, trial.draw, *camera.view,
                   {*views[id], *record.view, *diagnostics.view}, Pass::Eye, model ? &mesh : nullptr);
            if (model) {
                read_stik(cmd, *map.image, *diagnostics.image, *record.image, *buffer);
            } else {
                copy(cmd, *record.image, *buffer, trial, 0);
                copy(cmd, *diagnostics.image, *buffer, trial, 16);
            }
            MemoryBarrier host(AccessFlagBits::eTransferWrite, AccessFlagBits::eHostRead);
            cmd.pipelineBarrier(PipelineStageFlagBits::eTransfer, PipelineStageFlagBits::eHost, {}, host, {}, {});
            transition(cmd, images[id], colourAspect, ImageLayout::eColorAttachmentOptimal,
                       ImageLayout::ePresentSrcKHR, PipelineStageFlagBits::eColorAttachmentOutput,
                       AccessFlagBits::eColorAttachmentWrite, PipelineStageFlagBits::eBottomOfPipe, {});
            cmd.end();
            // Order the swap image's discard transition after the acquire, too.
            PipelineStageFlags stage = PipelineStageFlagBits::eAllCommands;
            device->resetFences(*done);
            queue.submit(SubmitInfo(1, &*acquired, &stage, 1, &cmd, 1, &*presented[id]), *done);
            if (queue.presentKHR({1, &*presented[id], 1, &*chain, &id}) != Result::eSuccess)
                throw std::runtime_error("present failed");
            if (device->waitForFences(*done, true, timeout) != Result::eSuccess)
                throw std::runtime_error("submission timeout");
            if (model) {
                auto mapped = device->mapMemory(*memory, 0, readBytes);
                std::memcpy(samples.data(), mapped, readBytes);
                device->unmapMemory(*memory);
                std::span<const float> values(samples);
                std::cout << "submitted=" << stamp << " image=" << id << " view=" << view;
                stik::compare(*model, i, projection, stamp, props.limits.subPixelPrecisionBits,
                              values.first(tilePixels), values.subspan(tilePixels, diagnosticCount),
                              values.subspan(tilePixels + diagnosticCount), directory);
                continue;
            }
            auto mapped = device->mapMemory(*memory, 0, sizeof(Readback));
            Readback data;
            std::memcpy(data.data(), mapped, sizeof(data));
            device->unmapMemory(*memory);
            std::cout << "epoch=" << frame.epoch << " sequence=" << frame.sequence << " tick=" << frame.tick
                      << " view=" << view << " submitted=" << stamp << " image=" << id << " depth_pass=" << !off
                      << " world_draws=" << worldDraws << " actor_draws=" << actorDraws
                      << " actor_pass=" << actorPass << " actor_span=" << trial.draw.inset[2];
            if (fault == "readback")
                trial.draw.flags[1]--;
            trial.check(data.data(), off, dark);
        }
    }
    std::cout << "PASS " << stamp << " submissions, presentation queued, display unmeasured\n";
}
} // namespace

int main(int argc, char **argv) try {
    std::string_view mode = argc > 2 ? argv[2] : "hard";
    std::string_view option = argc > 3 ? argv[3] : "";
    auto fault = option.starts_with("--fault=") ? option.substr(8) : ""sv;
    const auto output = option.starts_with("--frames=") ? option.substr(9) : ""sv;
    const bool landing = mode == "landing";
    const bool modelFault = landing ? fault == "strut" :
        (fault == "wire" || fault == "wheel" || fault == "color" || fault == "stale");
    if ((mode == "stik" || landing) && (argc == 3 || (argc == 4 && (!output.empty() || modelFault)))) {
        auto model = shadows::stik::read(argv[1], landing);
        std::cout << "stik_sha256=" << model.digest << '\n';
        std::filesystem::path directory(output);
        if (!directory.empty() && (!directory.is_absolute() || !std::filesystem::create_directory(directory)))
            throw std::runtime_error("expected fresh absolute frames directory");
        run({}, mode, fault, &model, directory);
        return 0;
    }
    if (argc < 2 || argc > 4 || (mode != "off" && mode != "hard" && mode != "pcf" &&
                                   mode != "split" && mode != "half" && mode != "undersized" && mode != "dark") ||
        (argc > 3 && fault != "readback" && fault != "pipeline" &&
         !(mode == "split" && fault == "omit") &&
         (mode == "off" || mode == "dark" || (fault != "allocation" && fault != "flip")))) {
        std::cerr << "usage: shadow_lab LANDING_FILE landing [--fault=strut or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab STIK_FILE stik [--fault=wire|wheel|color|stale or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab TAPE [off|hard|pcf|split|half|undersized|dark] [--fault=allocation|pipeline|readback|flip|omit]\n";
        return 2;
    }
    const auto tape = shadows::load_tape(argv[1]);
    const auto digest = shadows::sha256(shadows::encode_tape(tape));
    std::cout << "tape_sha256=" << digest << '\n';
    if (digest != "9ae46f9216665f7b1a4041b629812acc127973cad256aa01c9a6aae9bc808db4")
        throw std::runtime_error("unexpected shelter fixture");
    run(tape, mode, fault);
    return 0;
} catch (const Unavailable &e) {
    std::cerr << "UNAVAILABLE " << e.what() << '\n';
    return 77;
} catch (const std::exception &e) {
    std::cerr << "\nFAIL " << e.what() << '\n';
    return 1;
}
