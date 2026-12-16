// One-slot conformance host for the analytic shelter and the offline Stik comparison.
// No engine, imported content, global device state or display timing claims.
#include "tape_io.hpp"
#include "../stik_check.hpp"
#include "../camera_probe.hpp"
#include "../flight_pipe.hpp"
#include "../samples.hpp"
#include "../sector_check.hpp"
#include "../horizon_check.hpp"
#include "../zoom_check.hpp"
#include <vulkan/vulkan.hpp>
#define GLFW_INCLUDE_NONE
#include <GLFW/glfw3.h>

#include <algorithm>
#include <atomic>
#include <cstdio>
#include <array>
#include <cmath>
#include <cstring>
#include <string_view>
#include "shaders.hpp"
#include <iostream>
#include <memory>
#include <optional>
#include <stdexcept>
#include <vector>

namespace {
using namespace vk;
using namespace shadows;
using namespace std::string_view_literals;
constexpr Extent2D screen{1920, 1080}, tile{1024, 1024}, actorTile{512, 512};
constexpr auto depth = Format::eD32Sfloat, linear = Format::eR32G32B32A32Sfloat, info = Format::eR32G32Sfloat;
constexpr auto d16 = Format::eD16Unorm;
constexpr auto colourAspect = ImageAspectFlagBits::eColor, depthAspect = ImageAspectFlagBits::eDepth;
constexpr auto stages = ShaderStageFlagBits::eVertex | ShaderStageFlagBits::eFragment;
constexpr uint64_t timeout = 20'000'000'000;
struct Unavailable : std::runtime_error {
    using std::runtime_error::runtime_error;
};
std::atomic_bool validationFailed = false;
// Require the layer's own startup report. A requested setting alone can
// silently lose to a loader filter or a machine-wide layer configuration.
VKAPI_ATTR VkBool32 VKAPI_CALL validationStatus(VkDebugUtilsMessageSeverityFlagBitsEXT severity,
        VkDebugUtilsMessageTypeFlagsEXT, const VkDebugUtilsMessengerCallbackDataEXT *data, void *user) {
    if (severity & VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT) {
        validationFailed = true;
        std::fprintf(stderr,"Validation Error: %s\n",data->pMessage);
        return VK_FALSE;
    }
    const std::string_view message(data->pMessage);
    if (message.find("Khronos Validation Layer Active") != message.npos &&
        message.find("Current Disables: None") != message.npos &&
        message.find("VK_VALIDATION_FEATURE_ENABLE_SYNCHRONIZATION_VALIDATION_EXT") != message.npos)
        *static_cast<bool *>(user) = true;
    return VK_FALSE;
}

// The messenger in the instance creation chain only observes creation and
// destruction. Keep an error sink active for all device work in between.
struct ValidationMonitor {
    VkInstance instance;
    VkDebugUtilsMessengerEXT messenger{};
    PFN_vkDestroyDebugUtilsMessengerEXT destroy;
    ValidationMonitor(VkInstance handle, VkDebugUtilsMessengerCreateInfoEXT config) : instance(handle) {
        auto create = reinterpret_cast<PFN_vkCreateDebugUtilsMessengerEXT>(
            vkGetInstanceProcAddr(instance,"vkCreateDebugUtilsMessengerEXT"));
        destroy = reinterpret_cast<PFN_vkDestroyDebugUtilsMessengerEXT>(
            vkGetInstanceProcAddr(instance,"vkDestroyDebugUtilsMessengerEXT"));
        config.messageSeverity = VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT;
        if (!create || !destroy || create(instance,&config,nullptr,&messenger)!=VK_SUCCESS)
            throw Unavailable("missing Vulkan validation messenger");
    }
    ~ValidationMonitor() { destroy(instance,messenger,nullptr); }
    ValidationMonitor(const ValidationMonitor&) = delete;
    ValidationMonitor& operator=(const ValidationMonitor&) = delete;
};
using namespace shadows::lab;
static_assert(sizeof(stik::Vertex) == 4*sizeof(float));
static_assert(sizeof(Draw) == 128 && offsetof(Draw, inset) == 96);

UniqueImageView make_view(Device device, Image image, Format format) {
    ImageSubresourceRange range((format==depth || format==d16) ? depthAspect : colourAspect, 0, 1, 0, 1);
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
        auto usage = extra | ((fmt==depth || fmt==d16) ? ImageUsageFlagBits::eDepthStencilAttachment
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
    auto words = module(name);
    if (words.empty()) throw std::runtime_error("missing shader");
    return device.createShaderModuleUnique({{}, words.size_bytes(), words.data()});
}

enum class Pass { Eye, Fine, World, LightPlane, Actor, Ground };

Extent2D passExtent(Pass pass,bool indexed,Extent2D light) {
    if (pass==Pass::Ground || pass==Pass::Eye) return screen;
    if (pass==Pass::Fine) return tile;
    if (pass==Pass::Actor && !indexed) return actorTile;
    return light;
}

UniquePipeline pipeline(Device device, PipelineLayout layout, Format display, Pass pass,
                        const char *fragment = nullptr, bool indexed = false, bool direct = false,
                        Extent2D light = tile, Format zFormat = depth, bool rays = false) {
    const bool lightPass = pass != Pass::Eye && pass != Pass::Fine;
    const auto name = pass == Pass::Actor ? "actor" : lightPass ? "light" : "eye";
    const bool plane = pass == Pass::LightPlane;
    auto vert = shader(device, plane ? "stik_plane" : indexed ? (lightPass ? "stik_depth" : "stik_eye") : name);
    UniqueShaderModule frag;
    std::vector<PipelineShaderStageCreateInfo> modules{{{}, ShaderStageFlagBits::eVertex, *vert, "main"}};
    if (!lightPass || plane) {
        frag = shader(device, plane ? "plane_depth" : fragment);
        modules.emplace_back(PipelineShaderStageCreateFlags{}, ShaderStageFlagBits::eFragment, *frag, "main");
    }
    const auto extent = passExtent(pass,indexed,light);
    Rect2D scissor({}, extent);
    Viewport viewport(0, 0, float(extent.width), float(extent.height), 0, 1);
    VertexInputBindingDescription binding(0, sizeof(stik::Vertex), VertexInputRate::eVertex);
    VertexInputAttributeDescription attribute(0, 0, Format::eR32G32B32A32Sfloat, 0);
    PipelineVertexInputStateCreateInfo vertex;
    if (indexed) vertex = PipelineVertexInputStateCreateInfo({}, 1, &binding, 1, &attribute);
    PipelineInputAssemblyStateCreateInfo assembly({}, PrimitiveTopology::eTriangleList);
    PipelineViewportStateCreateInfo view({}, 1, &viewport, 1, &scissor);
    PipelineRasterizationStateCreateInfo raster({}, false, false, PolygonMode::eFill, CullModeFlagBits::eNone,
                                                FrontFace::eClockwise, false, 0, 0, 0, 1);
    const DynamicState cull = DynamicState::eCullMode;
    const PipelineDynamicStateCreateInfo dynamic({}, 1, &cull);
    PipelineMultisampleStateCreateInfo samples;
    PipelineDepthStencilStateCreateInfo test({}, true, true, CompareOp::eLess);
    constexpr auto mask=Format::eR32G32B32A32Uint;
    std::array colours{display,rays ? mask : linear,rays ? mask : info,Format::eR32Uint};
    std::array<PipelineColorBlendAttachmentState, 4> writes{};
    for (auto &w : writes)
        w.colorWriteMask = ColorComponentFlagBits::eR | ColorComponentFlagBits::eG | ColorComponentFlagBits::eB |
                           ColorComponentFlagBits::eA;
    const uint32_t count = lightPass ? 0 : rays ? 4 : direct ? 1 : 3;
    PipelineColorBlendStateCreateInfo blend({}, false, LogicOp::eCopy, count, writes.data());
    PipelineRenderingCreateInfo formats(0, count, colours.data(), zFormat);
    GraphicsPipelineCreateInfo desc({}, uint32_t(modules.size()), modules.data(), &vertex, &assembly, nullptr,
                                    &view, &raster, &samples, &test, &blend, nullptr, layout);
    desc.pNext = &formats;
    if (indexed) desc.pDynamicState = &dynamic;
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
    std::vector<stik::Surface> ranges;
    bool withdrawn = false;
    const std::vector<stik::Vertex> *uploaded = nullptr;

    void create(PhysicalDevice gpu, Device device, const stik::Fixture &model, bool omitWire) {
        ranges = batches(model);
        auto ids = mesh_indices(model, omitWire, shadowIndices);
        indices = uint32_t(model.indices.size());
        const auto n = uint32_t(model.frames.front().size());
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
            ImageView zBuffer, const std::vector<ImageView> &outputs, Pass pass = Pass::Eye, const MeshBatch *batch = nullptr,
            const std::vector<stik::Surface>* casterRanges = nullptr, Extent2D light = tile) {
    const bool lightPass = pass != Pass::Eye && pass != Pass::Fine;
    RenderingAttachmentInfo z(zBuffer, ImageLayout::eDepthStencilAttachmentOptimal, {}, {}, {},
                              AttachmentLoadOp::eClear, AttachmentStoreOp::eStore, ClearDepthStencilValue(1, 0));
    std::vector<RenderingAttachmentInfo> colours;
    for (auto output : outputs)
        colours.emplace_back(output, ImageLayout::eColorAttachmentOptimal, ResolveModeFlagBits::eNone, ImageView{},
                             ImageLayout::eUndefined, AttachmentLoadOp::eClear, AttachmentStoreOp::eStore);
    cmd.beginRendering({{}, {{}, passExtent(pass,batch!=nullptr,light)}, 1, 0, uint32_t(colours.size()), colours.data(), &z});
    cmd.bindPipeline(PipelineBindPoint::eGraphics, pipelineHandle);
    if (batch) {
        if (pass==Pass::LightPlane) draw.vertices[1][3]=float(light.width);
        if (pass==Pass::Ground) draw.flags[3]=10;
        if (pass==Pass::Actor) actorProjection(draw);
        cmd.bindVertexBuffers(0, *batch->buffer, DeviceSize(0));
        cmd.bindIndexBuffer(*batch->buffer, batch->offset, IndexType::eUint32);
        cmd.pushConstants(layout, stages, 0, sizeof(draw), &draw);
        unsigned issued = 0;
        for (auto range : casterRanges ? *casterRanges : batch->ranges) {
            if (batch->withdrawn) break;
            if (lightPass && !selected(range,draw,pass==Pass::Actor)) continue;
            maskRoof(range,draw,!lightPass);
            ++issued;
            cmd.setCullMode(range.twoSided ? CullModeFlagBits::eNone :
                draw.flags[3]==(lightPass ? 4u : 3u) ? CullModeFlagBits::eFront : CullModeFlagBits::eBack);
            cmd.drawIndexed(range.count,1,range.first,0,0);
        }
        if (batch->ranges.empty() || !lightPass) {
            const uint32_t first = batch->ranges.empty() ? 0 : batch->indices;
            cmd.setCullMode(CullModeFlagBits::eNone);
            cmd.drawIndexed((lightPass ? batch->shadowIndices : batch->indices + 6)-first,1,first,0,0);
        }
        cmd.endRendering();
        return batch->ranges.empty() ? 1 : issued+!lightPass;
    }
    uint32_t draws = 0;
    for (const auto &tri : frame.triangles) {
        if (lightPass && (!tri.casts || (draw.flags[3]<5 && draw.inset[2] > 0 && (tri.id == 3) != (pass == Pass::Actor))))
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

void read_full(CommandBuffer cmd, Image map, Image actor, Image diagnostics, Image record, Buffer buffer, Extent2D light, Extent2D aid) {
    const size_t count=light.width*light.height;
    for (Image source : {map, actor}) if (source)
        transition(cmd, source, depthAspect, ImageLayout::eDepthStencilReadOnlyOptimal, ImageLayout::eTransferSrcOptimal,
               PipelineStageFlagBits::eFragmentShader, AccessFlagBits::eShaderRead,
               PipelineStageFlagBits::eTransfer, AccessFlagBits::eTransferRead);
    for (Image source : {diagnostics, record})
        transition(cmd, source, colourAspect, ImageLayout::eColorAttachmentOptimal, ImageLayout::eTransferSrcOptimal,
                   PipelineStageFlagBits::eColorAttachmentOutput, AccessFlagBits::eColorAttachmentWrite,
                   PipelineStageFlagBits::eTransfer, AccessFlagBits::eTransferRead);
    BufferImageCopy depthRegion(0, 0, 0, {depthAspect, 0, 0, 1}, {}, {light.width, light.height, 1});
    BufferImageCopy eyeRegion(map ? count*sizeof(float) : 0, 0, 0, {colourAspect, 0, 0, 1}, {}, {screen.width, screen.height, 1});
    if (map) cmd.copyImageToBuffer(map, ImageLayout::eTransferSrcOptimal, buffer, depthRegion);
    if (actor) {
        depthRegion.imageExtent=Extent3D{aid.width,aid.height,1};
        depthRegion.bufferOffset = (count+3*diagnosticCount)*sizeof(float);
        cmd.copyImageToBuffer(actor, ImageLayout::eTransferSrcOptimal, buffer, depthRegion);
    }
    cmd.copyImageToBuffer(diagnostics, ImageLayout::eTransferSrcOptimal, buffer, eyeRegion);
    eyeRegion.bufferOffset += diagnosticCount*sizeof(float);
    cmd.copyImageToBuffer(record, ImageLayout::eTransferSrcOptimal, buffer, eyeRegion);
}

// One colour target in both direct paths. Offscreen runs have no surface,
// presentation queue or swapchain semaphores. The fence protects reuse.
struct Output {
    Target local;
    UniqueSwapchainKHR chain;
    std::vector<Image> images;
    std::vector<UniqueImageView> views;
    std::vector<UniqueSemaphore> presented;
    UniqueSemaphore acquired;
    Format format = Format::eB8G8R8A8Unorm;

    Output(PhysicalDevice gpu, Device device, SurfaceKHR surface, const Samples& capture, bool flightAudit) {
        ImageUsageFlags usage = ImageUsageFlagBits::eColorAttachment;
        if (capture.audit() || flightAudit) usage |= ImageUsageFlagBits::eTransferSrc;
        if (!surface) {
            local.create(gpu,device,format,screen,usage);
            images.push_back(*local.image);
            views.push_back(std::move(local.view));
            return;
        }
        auto caps = gpu.getSurfaceCapabilitiesKHR(surface);
        if (caps.currentExtent!=screen || !(caps.supportedCompositeAlpha & CompositeAlphaFlagBitsKHR::eOpaque))
            throw Unavailable("requires fixed 1920x1080 opaque surface");
        if ((caps.supportedUsageFlags & usage)!=usage)
            throw Unavailable("unsupported presentation image usage");
        const auto formats = gpu.getSurfaceFormatsKHR(surface);
        auto selected = formats.begin();
        if (capture.direct() || capture.audit()) {
            selected = std::find_if(formats.begin(),formats.end(),[](auto f) {
                return (f.format==Format::eB8G8R8A8Srgb || f.format==Format::eB8G8R8A8Unorm) &&
                       f.colorSpace==ColorSpaceKHR::eSrgbNonlinear;
            });
        }
        if (selected==formats.end()) throw Unavailable("no compatible presentation format");
        format = selected->format;
        chain = device.createSwapchainKHRUnique({{},surface,caps.minImageCount,format,selected->colorSpace,
                screen,1,usage,SharingMode::eExclusive,0,nullptr,caps.currentTransform,
                CompositeAlphaFlagBitsKHR::eOpaque,PresentModeKHR::eFifo,true});
        images = device.getSwapchainImagesKHR(*chain);
        acquired = device.createSemaphoreUnique({});
        for (auto image : images) {
            views.push_back(make_view(device,image,format));
            presented.push_back(device.createSemaphoreUnique({}));
        }
    }
};

struct Drain {
    Device device;
    ~Drain() { (void)vkDeviceWaitIdle(device); }
};

enum class FlightOutput { checked, present, colorOnly, audit, auditDirect, gear, rays, tail };

bool directFlight(FlightOutput output) {
    return output==FlightOutput::present || output==FlightOutput::colorOnly || output==FlightOutput::auditDirect;
}

void run(const Tape &tape, std::string_view mode, std::string_view fault, stik::Fixture *model = nullptr,
         const std::filesystem::path &directory = {}, stik::FlightPipe *feed = nullptr, FlightOutput flight = {},
         stik::PhaseAtlas *atlas = nullptr, stik::WreckTrial *wreck = nullptr, Samples capture = {}) {
    if (!model && tape.frames.size() != 16)
        throw std::runtime_error("expected 16-frame shelter tape");
    const bool horizon = mode == "horizon";
    const bool dark = mode == "dark", off = horizon || mode == "off" || dark || unshadowedFlight(mode);
    const bool sectors = mode == "sectors";
    const bool zoom = mode == "cascade-zoom";
    const bool cascade = zoom || mode == "cascade";
    const bool cueOff=fieldD16(mode);
    const bool paired = pairedApron(mode) && !cueOff;
    const bool ground = groundPass(mode);
    const bool split = ground || paired || cascade || mode == "split" || mode == "half" || mode == "undersized";
    const bool direct = capture.direct() || directFlight(flight);
    const bool rays=flight==FlightOutput::rays;
    const bool gear = rays || flight==FlightOutput::gear;
    const bool tailFlight = flight==FlightOutput::tail;
    const bool flightAudit = gear || tailFlight || flight==FlightOutput::audit || flight==FlightOutput::auditDirect ||
                             ((stationAA(mode) || detailMode(mode)) && !directory.empty());
    const bool audit = capture.audit() || flightAudit;
    const bool headless = capture.headless() || flightAudit || flight==FlightOutput::colorOnly;
    if (capture.buffered() && !headless)
        throw std::runtime_error("buffered timing requires --buffered-samples-offscreen");
    struct End {
        bool active;
        ~End() { if (active) glfwTerminate(); }
    } end{!headless};
    std::unique_ptr<GLFWwindow, decltype(&glfwDestroyWindow)> window(nullptr,glfwDestroyWindow);
    if (!headless) {
        if (!glfwInit()) throw Unavailable("no display");
        glfwWindowHint(GLFW_CLIENT_API, GLFW_NO_API);
        glfwWindowHint(GLFW_RESIZABLE, GLFW_FALSE);
        window.reset(glfwCreateWindow(screen.width,screen.height,"OpenRC shadow lab",nullptr,nullptr));
        if (!window) throw Unavailable("no window");
    }
    uint32_t count = 0;
    if (feed && feed->controller().enabled()) {
        using lab::Pilot;
        glfwSetWindowTitle(window.get(),feed->controller().title());
        glfwSetWindowUserPointer(window.get(),&feed->controller());
        glfwSetWindowFocusCallback(window.get(),[](GLFWwindow* w,int focused) {
            if (!focused) static_cast<Pilot*>(glfwGetWindowUserPointer(w))->key(Pilot::Pause,true);
        });
        glfwSetKeyCallback(window.get(),[](GLFWwindow* w,int key,int,int action,int mods) {
            if (action==GLFW_REPEAT || (action==GLFW_PRESS && (mods & (GLFW_MOD_CONTROL|GLFW_MOD_ALT|GLFW_MOD_SUPER)))) return;
            constexpr int codes[]{GLFW_KEY_LEFT,GLFW_KEY_RIGHT,GLFW_KEY_UP,GLFW_KEY_DOWN,
                GLFW_KEY_A,GLFW_KEY_D,GLFW_KEY_S,GLFW_KEY_W,GLFW_KEY_P,GLFW_KEY_ESCAPE,GLFW_KEY_R,GLFW_KEY_Q,
                GLFW_KEY_1,GLFW_KEY_2,GLFW_KEY_3,GLFW_KEY_4,GLFW_KEY_5,GLFW_KEY_6};
            static_assert(std::size(codes)==Pilot::Restore+1);
            for (unsigned k=0; k<std::size(codes); ++k)
                if (key==codes[k]) static_cast<Pilot*>(glfwGetWindowUserPointer(w))->windowKey(Pilot::Key(k),action==GLFW_PRESS);
        });
    }
    const char **extensions = headless ? nullptr : glfwGetRequiredInstanceExtensions(&count);
    if ((!headless && !extensions) || enumerateInstanceVersion() < VK_API_VERSION_1_3)
        throw Unavailable("requires Vulkan 1.3 and WSI for windowed output");
    ApplicationInfo app("OpenRC shadow lab", 1, nullptr, 0, VK_API_VERSION_1_3);
    InstanceCreateInfo instanceInfo({}, &app, 0, nullptr, count, extensions);
#ifdef SHADOW_VK_VALIDATION
    if (capture.timing()) throw std::runtime_error("timing requires SHADOW_VK_TESTS=OFF");
    constexpr bool validate = true;
#else
    // Validate both preflight processes using the same binary as timing.
    const bool validate = audit;
#endif
    bool validated = false;
    VkDebugUtilsMessengerCreateInfoEXT startup{};
    startup.sType = VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT;
    startup.messageSeverity = VK_DEBUG_UTILS_MESSAGE_SEVERITY_INFO_BIT_EXT | VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT;
    startup.messageType = VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT | VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT |
                          VK_DEBUG_UTILS_MESSAGE_TYPE_PERFORMANCE_BIT_EXT;
    startup.pfnUserCallback = validationStatus;
    startup.pUserData = &validated;
    constexpr auto synchronization = ValidationFeatureEnableEXT::eSynchronizationValidation;
    ValidationFeaturesEXT featuresValidation(1, &synchronization, 0, nullptr, &startup);
    const char *layer = "VK_LAYER_KHRONOS_validation";
    std::vector<const char *> requested;
    if (count) requested.assign(extensions,extensions+count);
    requested.push_back(VK_EXT_VALIDATION_FEATURES_EXTENSION_NAME);
    requested.push_back(VK_EXT_DEBUG_UTILS_EXTENSION_NAME);
    if (validate) instanceInfo.setPEnabledLayerNames(layer).setPEnabledExtensionNames(requested).setPNext(&featuresValidation);
    auto instance = createInstanceUnique(instanceInfo);
    std::optional<ValidationMonitor> monitor;
    if (validate) {
        if (!validated) throw Unavailable("missing Vulkan API and synchronization validation report");
        monitor.emplace(*instance,startup);
        std::cerr << "Khronos validation active with synchronization\n";
    }
    VkSurfaceKHR raw{};
    if (!headless && glfwCreateWindowSurface(*instance, window.get(), nullptr, &raw) != VK_SUCCESS)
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
                (headless || candidate.getSurfaceSupportKHR(i, *surface))) {
                gpu = candidate;
                family = i;
                break;
            }
        }
        if (gpu)
            break;
    }
    if (!gpu)
        throw Unavailable("requires a Vulkan 1.3 graphics queue supporting the requested output and dynamic rendering");
    auto props = gpu.getProperties();
    if (zoom && props.limits.subPixelPrecisionBits<8)
        throw Unavailable("cascade zoom requires 8 subpixel bits");
    if (model && model->receive && props.limits.subPixelPrecisionBits<8)
        throw std::runtime_error("Stik self-shadow requires 8 subpixel bits");
    const Extent2D light{lightSide(mode),lightSide(mode)};
    const bool compact=projectedApron(mode);
    const auto mapFormat=compact ? d16 : depth;
    const auto aid=compact ? Extent2D{256,256} : tile;
    if (compact) {
        const auto needed=FormatFeatureFlagBits::eDepthStencilAttachment | FormatFeatureFlagBits::eSampledImage |
                          FormatFeatureFlagBits::eTransferSrc;
        if ((gpu.getFormatProperties(d16).optimalTilingFeatures & needed)!=needed)
            throw Unavailable("sampled D16 unavailable");
    }
    std::cout << "device=" << props.deviceName.data() << " driver=" << props.driverVersion << " mode=" << mode
              << " screen=1920x1080 " << (compact ? "depth=D16 camera_depth=D32F " : "depth=D32F ") << (off ? "camera only" : mode=="apron-flight-span" ? "span=variable range=4m" :
                 model ? "span=2m range=4m" : sectors ? "span=32m range=1024m" : zoom ? "two_layers fitted_range" : cascade ? "two_layers range=128m" : "span=32m range=128m") << " tile=" << (off ? 0 : light.width) << '\n';
    const float priority = 1;
    DeviceQueueCreateInfo queueInfo({}, family, 1, &priority);
    PhysicalDeviceVulkan13Features features;
    features.dynamicRendering = true;
    const char *swapExtension = VK_KHR_SWAPCHAIN_EXTENSION_NAME;
    auto device = gpu.createDeviceUnique({{}, 1, &queueInfo, 0, nullptr, headless ? 0u : 1u, &swapExtension, nullptr, &features});
    auto queue = device->getQueue(family, 0);
    Output output(gpu,*device,*surface,capture,flightAudit);
    if (headless && feed) std::cout << "target=1920x1080 window=0 format=bgra8-unorm\n";
    const bool aa=stationAA(mode);
    Target camera, record, diagnostics, map, actor, fine, fineDepth;
    std::array<Target,3> masks;
    if (rays) {
        for (unsigned i=0;i<3;++i)
            masks[i].create(gpu,*device,i==2 ? Format::eR32Uint : Format::eR32G32B32A32Uint,
                            tile,ImageUsageFlagBits::eTransferSrc);
    }
    constexpr auto fineFormat=Format::eR16G16B16A16Sfloat;
    if (aa) {
        fine.create(gpu,*device,fineFormat,tile,ImageUsageFlagBits::eSampled);
        fineDepth.create(gpu,*device,depth,tile);
    }
    camera.create(gpu, *device, depth, screen);
    if (!direct) {
        record.create(gpu, *device, linear, screen, ImageUsageFlagBits::eTransferSrc);
        diagnostics.create(gpu, *device, info, screen, ImageUsageFlagBits::eTransferSrc);
    }
    UniqueSampler sampler;
    UniqueDescriptorSetLayout setLayout;
    UniqueDescriptorPool descriptors;
    DescriptorSet set;
    if (!off) {
        if (fault == "allocation")
            throw std::runtime_error("injected depth allocation refusal");
        ImageUsageFlags usage = ImageUsageFlagBits::eSampled;
        if (!direct && (model || sectors)) usage |= ImageUsageFlagBits::eTransferSrc;
        map.create(gpu, *device, mapFormat, light, usage);
        if (split)
            actor.create(gpu, *device, mapFormat, ground ? screen : paired ? aid : actorTile, usage);
        if (compact) {
            if (bool(actor.image)==cueOff) throw std::runtime_error("wrong cue allocation");
            const auto actorBytes=cueOff ? 0 : device->getImageMemoryRequirements(*actor.image).size;
            std::cout << "actor_side=" << (cueOff ? 0 : aid.width)
                      << " logical_bytes=" << 2*(tilePixels+(cueOff ? 0 : aid.width*aid.height))
                      << " allocated_bytes=" << device->getImageMemoryRequirements(*map.image).size+actorBytes
                      << " cue_bytes=" << actorBytes << '\n';
        }
    }
    if (!off || aa) {
        sampler = device->createSamplerUnique({});
        const uint32_t n = off ? 1 : split || aa ? 2 : 1;
        constexpr auto type = DescriptorType::eCombinedImageSampler;
        std::vector<DescriptorSetLayoutBinding> bindings;
        for (uint32_t i = 0; i < n; ++i)
            bindings.emplace_back(off ? 1u : i, type, 1, ShaderStageFlagBits::eFragment);
        setLayout = device->createDescriptorSetLayoutUnique({{}, n, bindings.data()});
        DescriptorPoolSize size(type, n);
        descriptors = device->createDescriptorPoolUnique({{}, 1, 1, &size});
        set = device->allocateDescriptorSets({*descriptors, 1, &*setLayout}).front();
        for (uint32_t i = 0; i < n; ++i) {
            const auto binding=bindings[i].binding;
            const bool color=aa && binding==1;
            DescriptorImageInfo sampled(*sampler,color ? *fine.view : binding ? *actor.view : *map.view,
                color ? ImageLayout::eShaderReadOnlyOptimal : ImageLayout::eDepthStencilReadOnlyOptimal);
            device->updateDescriptorSets(WriteDescriptorSet(set,binding,0,1,type,&sampled),{});
        }
    }
    PushConstantRange range(stages, 0, sizeof(Draw));
    auto layout = device->createPipelineLayoutUnique({{}, setLayout ? 1u : 0u, setLayout ? &*setLayout : nullptr, 1, &range});
    if (fault == "pipeline")
        throw std::runtime_error("injected missing pipeline");
    UniquePipeline fineEye;
    if (aa) fineEye=pipeline(*device,*layout,fineFormat,Pass::Fine,
                        rays ? "stik_tile_rays" : off ? "stik_tile_off" : "stik_tile",true,true,tile,depth,rays);
    const char* fragment =
                        aa && off ? (direct ? "stik_aa_off_present" : "stik_aa_off") :
                        aa ? (direct ? "stik_aa_present" : "stik_aa") :
                        capture.direct() ? (off ? "off_present" : "lit_present") :
                        model && off ? (direct ? "stik_off_present" : "stik_off") :
                        ground ? (direct ? "stik_ground_present" : "stik_ground") :
                        direct ? "stik_present" : cueOff ? "stik_field" : compact ? "stik_compact" : paired ? "stik_split" : model ? "stik_color" : horizon ? "horizon" : dark ? "dark" :
                        off ? "off" : split ? "split" : "lit";
    auto eye = pipeline(*device, *layout, output.format, Pass::Eye, fragment, model != nullptr, direct);
    if (capture || feed) {
        PhysicalDeviceIDProperties id;
        PhysicalDeviceDriverProperties driver;
        id.pNext = &driver;
        PhysicalDeviceProperties2 info;
        info.pNext = &id;
        gpu.getProperties2(&info);
        const auto type = props.deviceType;
        std::string adapter = type==PhysicalDeviceType::eDiscreteGpu ? "discrete/" :
                              type==PhysicalDeviceType::eIntegratedGpu ? "integrated/" :
                              type==PhysicalDeviceType::eVirtualGpu ? "virtual/" :
                              type==PhysicalDeviceType::eCpu ? "cpu/" : "other/";
        adapter += props.deviceName.data();
        adapter += "/";
        adapter.append(reinterpret_cast<const char*>(id.deviceUUID.data()),VK_UUID_SIZE);
        if (feed) {
            std::cout << "flight_adapter=" << sha256({id.deviceUUID.data(),VK_UUID_SIZE})
                      << " driver=" << props.driverVersion << '\n';
        } else capture.identify("vk",adapter,std::to_string(props.driverVersion)+"/"+driver.driverName.data()+
                         "/"+driver.driverInfo.data(),shaderBundleSha256,fragment,tape,
                         output.format==Format::eB8G8R8A8Srgb ? "bgra8-srgb" : "bgra8-unorm",headless ? 0u : unsigned(output.images.size()));
    }
    UniquePipeline shadow, inset, worldOnly;
    const auto worldPass = flightMode(mode) ? Pass::LightPlane : Pass::World;
    if (!off)
        shadow = pipeline(*device, *layout, output.format, worldPass, nullptr, model != nullptr, false, light, mapFormat);
    if (split) {
        inset = pipeline(*device, *layout, output.format, ground ? Pass::Ground : Pass::Actor, nullptr, paired || ground, false, aid, mapFormat);
        if (!paired && !ground) worldOnly = pipeline(*device, *layout, output.format, Pass::Eye, "lit");
    }
    UniqueDeviceMemory memory;
    MeshBatch mesh, controlLight;
    stik::TailPair tail;
    if (tailFlight && fault=="stale-hinge") tail.initial=model->frames.at(0);
    stik::GearAudit gearAudit;
    if (mode=="tail" || tailFlight || fault=="depth-lag") controlLight.create(gpu,*device,*model,false);
    if (model) mesh.create(gpu, *device, *model, fault == "wire");
    const size_t mapPixels = off ? 0 : light.width*light.height;
    const auto resultBytes = model || sectors ? (mapPixels+3*diagnosticCount+(paired ? aid.width*aid.height : 0))*sizeof(float) : sizeof(Readback);
    std::optional<CameraProbe> probe;
    MeshBatch ramps;
    auto eyePlane = stik::EyePlane::Snapped;
    if (feed && !direct && CameraProbe::distinguishable(props.limits.subPixelPrecisionBits)) {
        probe.emplace(props.limits.subPixelPrecisionBits);
        ramps.create(gpu,*device,probe->geometry,false);
        ramps.upload(*device,probe->geometry.frames.front());
    } else if (feed && !direct) {
        std::cout << "camera_plane=snapped-unprobed subpixel_bits=" << props.limits.subPixelPrecisionBits << '\n';
    }
    const auto rayOffset = resultBytes+(probe ? CameraProbe::bytes : 0);
    const auto readBytes = rayOffset+(rays ? stik::GearAudit::rayBytes : 0);
    if (rays) gearAudit.rays.resize(stik::GearAudit::rayBytes/4);
    if ((model || capture) && off) {
        if (map.image || actor.image || shadow || inset || (!aa && (sampler || descriptors || setLayout)))
            throw std::runtime_error("unexpected shadow resources");
        std::cout << "shadow_maps=0 shadow_bytes=0 camera_depth=D32F\n";
    }
    UniqueBuffer buffer;
    constexpr DeviceSize colorBytes = screen.width*screen.height*4;
    UniqueDeviceMemory colorMemory;
    UniqueBuffer pixels;
    if (audit) {
        pixels = device->createBufferUnique({{},colorBytes,BufferUsageFlagBits::eTransferDst});
        colorMemory = allocate(gpu,*device,device->getBufferMemoryRequirements(*pixels),
                               MemoryPropertyFlagBits::eHostVisible | MemoryPropertyFlagBits::eHostCoherent);
        device->bindBufferMemory(*pixels,*colorMemory,0);
    }
    if (!direct) {
        buffer = device->createBufferUnique({{}, readBytes, BufferUsageFlagBits::eTransferDst});
        memory = allocate(gpu, *device, device->getBufferMemoryRequirements(*buffer),
                          MemoryPropertyFlagBits::eHostVisible | MemoryPropertyFlagBits::eHostCoherent);
        device->bindBufferMemory(*buffer, *memory, 0);
    }
    auto pool = device->createCommandPoolUnique({CommandPoolCreateFlagBits::eResetCommandBuffer, family});
    auto commands = device->allocateCommandBuffers({*pool, CommandBufferLevel::ePrimary, 1});
    auto cmd = commands.front();
    auto done = device->createFenceUnique({});
    Drain drain{*device};
    std::vector<float> samples(!direct && (model || sectors) ? rayOffset/sizeof(float) : 0);
    SectorCheck sector;
    HorizonCheck lighting;
    ZoomSweep sweep;
    stik::FadePair fallback;
    uint32_t stamp = 0;
    const auto frames = wreck ? std::size(wreck->age) : atlas ? stik::PhaseAtlas::cases : movingApron(mode) ? 1 : model ? model->frames.size() : tape.frames.size();
    const Frame empty{};
    const bool keyboard = feed && feed->controller().enabled();
    auto pump = [&] {
        if (headless) return;
        glfwPollEvents();
        if (glfwWindowShouldClose(window.get())) throw std::runtime_error("window closed");
        if (keyboard) feed->controller().pollWindow();
    };
    // Service releases and focus changes even while waiting for a slot.
    auto awaitGpu = [&](auto wait) {
        if (!keyboard) return wait(timeout);
        const auto end = std::chrono::steady_clock::now()+std::chrono::nanoseconds(timeout);
        Result status;
        while ((status=wait(4'000'000))==Result::eTimeout && std::chrono::steady_clock::now()<end)
            pump();
        return status;
    };
    for (uint32_t pass = 0; feed || pass < frames*capture.repetitions(); ++pass) {
        const uint32_t i = feed || atlas || wreck ? 0 : capture ? pass%16 : pass;
        if (wreck && pass) {
            if (wreck->sample(*model,pass)) {
                MeshBatch fresh;
                fresh.create(gpu,*device,*model,false);
                std::swap(mesh,fresh);
            }
            if (!(fault=="frozen" && pass+1==frames)) mesh.uploaded = nullptr;
        }
        if (atlas) {
            atlas->pack(*model,pass,fault=="collapse");
            mesh.uploaded = nullptr;
        }
        if (feed && pass) {
            if (!feed->next(*model,pump)) break;
            if (tailFlight && (feed->rebuildMesh() || model->withdrawn || controlLight.indices!=model->indices.size()))
                throw std::runtime_error("changed tail flight roster");
            if (!feed->reusesPose()) mesh.uploaded = nullptr; // Completed fence protects the reused frame slot.
            mesh.withdrawn = model->withdrawn;
            if (!mesh.withdrawn && (feed->rebuildMesh() || mesh.indices != model->indices.size())) {
                // A wreck can reuse a triangle count with new indices. Replace vertex
                // and index storage together after the prior submission retires.
                MeshBatch fresh;
                fresh.create(gpu,*device,*model,false);
                std::swap(mesh,fresh);
            }
        }
        if (sectors) sector.arrange(tape,i);
        const auto &frame = horizon ? lighting.face : sectors ? sector.eye : model ? empty : tape.frames[i];
        const uint32_t viewsPerPose = gear ? stik::GearAudit::views : tailFlight ? 2 : mode=="tail" ? 4 : atlas || wreck ? 1 : horizon ? (i<8 ? 4 : 2) : (zoom || sectors) ? 2 : model ? (i == 0 && model->landing.empty() && !feed ? apronViews(mode) : 1) : (i == 0 ? 2 : i == 1 ? 3 : 1);
        for (uint32_t view = 0; view < viewsPerPose; ++view) {
            const unsigned pose = flightApron(mode) ? view/2 : i;
            const bool staleDepth = fault=="depth-lag" && pose==1;
            if (model && !mesh.withdrawn) mesh.upload(*device, model->frames[pose]);
            capture.begin();
            if (keyboard) feed->controller().beginFrame();
            Trial trial;
            stik::View projection{};
            ++stamp;
            if (zoom) sweep.setup(frame,i,view,stamp,fault,trial);
            if (horizon) lighting.setup(tape.frames[i],i,view,stamp,fault,trial);
            const auto& casters = sectors ? sector.plan(trial.draw,view,stamp,fault) : frame;
            const bool actorPass = zoom || (!horizon && !sectors && prepare(trial, projection, frame, model, pose, (gear || tailFlight) ? 0 : view, stamp, mode, fault));
            if (gear) {
                gearAudit.prepare(*model,mesh.ranges,view);
                projection.gear=&gearAudit;
                if (stationAA(mode)) stationGearStamp(trial.draw,gearAudit,stamp);
            }
            if (tailFlight) projection.omitRudder = view==1;
            const auto* controls = gear && view && ground ? &gearAudit.ranges : nullptr;
            const auto* stationCut = gear && view && projection.station ? &gearAudit.ranges : nullptr;
            const bool staleHinge = fault=="stale-hinge" && pass==1 && !projection.omitRudder;
            if (projection.omitRudder || staleHinge) {
                tail.prepare(*model,i,staleHinge);
                controlLight.uploaded = nullptr;
                controlLight.upload(*device,tail.control);
            }
            if (staleDepth) controlLight.upload(*device,model->frames[pose-1]);
            const bool wing = i != 12 && i != 13;
            uint32_t id = 0;
            if (!headless) {
                pump();
                capture.acquiring();
                const auto status = awaitGpu([&](uint64_t limit) {
                    return device->acquireNextImageKHR(*output.chain,limit,*output.acquired,{},&id);
                });
                capture.acquired();
                if (status!=Result::eSuccess) throw std::runtime_error("acquire failed");
            }
            const Image color = output.images[id];
            cmd.reset();
            cmd.begin({CommandBufferUsageFlagBits::eOneTimeSubmit});
            uint32_t worldDraws = 0, actorDraws = 0;
            if (!off) {
                auto writeDepth = [&](Target &target, Pipeline pipe, Pass pass) {
                    attachment(cmd, *target.image, true);
                    const bool control = ((projection.omitRudder || staleHinge) && pass!=Pass::Ground) ||
                                         (staleDepth && pass==Pass::Actor);
                    const auto* lightMesh = control ? &controlLight : model ? &mesh : nullptr;
                    const auto count = render(cmd, pipe, *layout, casters, trial.draw, *target.view, {}, pass, lightMesh,
                                              pass==Pass::Ground ? controls : stationCut,pass==Pass::Actor ? aid : light);
                    transition(cmd, *target.image, depthAspect, ImageLayout::eDepthStencilAttachmentOptimal,
                               ImageLayout::eDepthStencilReadOnlyOptimal,
                               PipelineStageFlagBits::eEarlyFragmentTests | PipelineStageFlagBits::eLateFragmentTests,
                               AccessFlagBits::eDepthStencilAttachmentWrite, PipelineStageFlagBits::eFragmentShader,
                               AccessFlagBits::eShaderRead);
                    return count;
                };
                if (!feed || !feed->retainsDepth()) {
                    worldDraws = writeDepth(fault=="swap" ? actor : map, *shadow, worldPass);
                    if (actorPass) {
                        actorDraws = writeDepth(fault=="swap" ? map : actor, *inset, ground ? Pass::Ground : Pass::Actor);
                        if (fault == "omit") trial.draw.inset[2] = 0;
                    }
                }
            }
            if (setLayout) cmd.bindDescriptorSets(PipelineBindPoint::eGraphics,*layout,0,set,{});
            if (aa) {
                attachment(cmd,*fine.image,false);
                attachment(cmd,*fineDepth.image,true);
                const auto params=stationTile(trial.draw,model->camera.grid);
                std::vector<ImageView> outputs{*fine.view};
                if (rays) for (auto& mask:masks) {
                    attachment(cmd,*mask.image,false);
                    outputs.push_back(*mask.view);
                }
                const auto draws=render(cmd,*fineEye,*layout,frame,params,*fineDepth.view,outputs,Pass::Fine,&mesh);
                if (rays) for (unsigned k=0;k<masks.size();++k) {
                    auto source=*masks[k].image;
                    transition(cmd,source,colourAspect,ImageLayout::eColorAttachmentOptimal,ImageLayout::eTransferSrcOptimal,
                               PipelineStageFlagBits::eColorAttachmentOutput,AccessFlagBits::eColorAttachmentWrite,
                               PipelineStageFlagBits::eTransfer,AccessFlagBits::eTransferRead);
                    BufferImageCopy region(rayOffset+k*tilePixels*16,0,0,{colourAspect,0,0,1},{},{tile.width,tile.height,1});
                    cmd.copyImageToBuffer(source,ImageLayout::eTransferSrcOptimal,*buffer,region);
                }
                if (draws!=(mesh.withdrawn ? 1u : mesh.ranges.size()+1))
                    throw std::runtime_error("incomplete station tile");
                if (audit || direct) reportStationTile(model->camera.grid,stamp,draws);
                transition(cmd,*fine.image,colourAspect,ImageLayout::eColorAttachmentOptimal,
                           ImageLayout::eShaderReadOnlyOptimal,PipelineStageFlagBits::eColorAttachmentOutput,
                           AccessFlagBits::eColorAttachmentWrite,PipelineStageFlagBits::eFragmentShader,
                           AccessFlagBits::eShaderRead);
            }
            attachment(cmd, *camera.image, true);
            if (!direct) {
                attachment(cmd, *record.image, false);
                attachment(cmd, *diagnostics.image, false);
            }
            attachment(cmd, color, false);
            const unsigned required=mesh.withdrawn ? 0u : sectors ? sector.required : model ? std::max(1u,uint32_t(mesh.ranges.size())) : off ? 0u : wing ? 4u : 2u;
            if (!direct && !(model && off) && (actorDraws != (controls ? controls->size() : paired ? required-1 : (cascade || ground) ? required : actorPass ? 2u : 0u) ||
                worldDraws + actorDraws != (cueOff ? 1u : stationCut ? stationCut->size() : controls ? required+controls->size() : (cascade || ground) ? 2*required : required)))
                throw std::runtime_error("missing or duplicate caster draw");
            std::vector<ImageView> targets{*output.views[id]};
            if (!direct) targets.insert(targets.end(),{*record.view,*diagnostics.view});
            if (probe && stamp==1) {
                render(cmd,*eye,*layout,empty,probe->draw,*camera.view,targets,Pass::Eye,&ramps);
                transition(cmd,*diagnostics.image,colourAspect,ImageLayout::eColorAttachmentOptimal,
                           ImageLayout::eTransferSrcOptimal,PipelineStageFlagBits::eColorAttachmentOutput,
                           AccessFlagBits::eColorAttachmentWrite,PipelineStageFlagBits::eTransfer,AccessFlagBits::eTransferRead);
                BufferImageCopy row(resultBytes,0,0,{colourAspect,0,0,1},
                                    {CameraProbe::x,CameraProbe::y,0},{CameraProbe::pixels,1,1});
                cmd.copyImageToBuffer(*diagnostics.image,ImageLayout::eTransferSrcOptimal,*buffer,row);
                transition(cmd,*diagnostics.image,colourAspect,ImageLayout::eTransferSrcOptimal,
                           ImageLayout::eColorAttachmentOptimal,PipelineStageFlagBits::eTransfer,
                           AccessFlagBits::eTransferRead,PipelineStageFlagBits::eColorAttachmentOutput,
                           AccessFlagBits::eColorAttachmentWrite);
                // The ordinary camera pass clears every shared attachment.
                MemoryBarrier reuse(AccessFlagBits::eColorAttachmentWrite | AccessFlagBits::eDepthStencilAttachmentWrite,
                                    AccessFlagBits::eColorAttachmentWrite | AccessFlagBits::eDepthStencilAttachmentWrite);
                cmd.pipelineBarrier(PipelineStageFlagBits::eAllGraphics,PipelineStageFlagBits::eAllGraphics,{},reuse,{},{});
            }
            const auto eyeDraws = render(cmd, split && !actorPass ? *worldOnly : *eye, *layout,
                frame, trial.draw, *camera.view, targets, Pass::Eye, model ? &mesh : nullptr);
            if (model && off && (worldDraws || actorDraws || eyeDraws!=required+1))
                throw std::runtime_error("wrong unshadowed Stik draw");
            if (!direct) {
                if (model || sectors) {
                    read_full(cmd, *map.image, paired ? *actor.image : Image{}, *diagnostics.image, *record.image, *buffer,light,aid);
                } else {
                    copy(cmd, *record.image, *buffer, trial, 0);
                    copy(cmd, *diagnostics.image, *buffer, trial, 16);
                }
            }
            if (pixels) {
                transition(cmd,color,colourAspect,ImageLayout::eColorAttachmentOptimal,
                           ImageLayout::eTransferSrcOptimal,PipelineStageFlagBits::eColorAttachmentOutput,
                           AccessFlagBits::eColorAttachmentWrite,PipelineStageFlagBits::eTransfer,AccessFlagBits::eTransferRead);
                BufferImageCopy full(0,0,0,{colourAspect,0,0,1},{},{screen.width,screen.height,1});
                cmd.copyImageToBuffer(color,ImageLayout::eTransferSrcOptimal,*pixels,full);
            }
            if (!direct || pixels) {
                MemoryBarrier host(AccessFlagBits::eTransferWrite, AccessFlagBits::eHostRead);
                cmd.pipelineBarrier(PipelineStageFlagBits::eTransfer, PipelineStageFlagBits::eHost, {}, host, {}, {});
            }
            if (!headless) transition(cmd, color, colourAspect,
                       pixels ? ImageLayout::eTransferSrcOptimal : ImageLayout::eColorAttachmentOptimal,
                       ImageLayout::ePresentSrcKHR,
                       pixels ? PipelineStageFlagBits::eTransfer : PipelineStageFlagBits::eColorAttachmentOutput,
                       pixels ? AccessFlagBits::eTransferRead : AccessFlagBits::eColorAttachmentWrite,
                       PipelineStageFlagBits::eBottomOfPipe, {});
            cmd.end();
            device->resetFences(*done);
            if (headless) {
                queue.submit(SubmitInfo(0,nullptr,nullptr,1,&cmd),*done);
            } else {
                // Order the swap image's discard transition after the acquire, too.
                PipelineStageFlags stage = PipelineStageFlagBits::eAllCommands;
                queue.submit(SubmitInfo(1,&*output.acquired,&stage,1,&cmd,1,&*output.presented[id]),*done);
                capture.presenting();
                if (queue.presentKHR({1,&*output.presented[id],1,&*output.chain,&id})!=Result::eSuccess)
                    throw std::runtime_error("present failed");
                capture.presented();
            }
            if (awaitGpu([&](uint64_t limit) { return device->waitForFences(*done,true,limit); }) != Result::eSuccess)
                throw std::runtime_error("submission timeout");
            capture.completed();
            if (pixels) {
                auto data = static_cast<const uint8_t*>(device->mapMemory(*colorMemory,0,colorBytes));
                std::cout << "audit=" << stamp << " bytes=" << colorBytes << " bgra_sha256="
                          << sha256({data,colorBytes}) << '\n';
                if (aa && !directory.empty()) stik::saveDisplay(directory,stamp,{data,colorBytes},false);
                device->unmapMemory(*colorMemory);
            }
            if (direct) {
                if (targets.size()!=1 || !samples.empty() || buffer || memory || record.image || diagnostics.image)
                    throw std::runtime_error("unexpected direct readback");
                if (capture.direct()) {
                    capture.record(stamp,i,view,frame,trial.draw.eye,trial.draw.flags[2],worldDraws,eyeDraws);
                    continue;
                }
                if (!feed->rendered(std::cout,stamp,required,worldDraws,eyeDraws,ground,actorDraws,audit ? colorBytes : 0))
                    throw std::runtime_error("unexpected flight completion stamp");
                if (keyboard) {
                    // Drain startup focus changes before arming the first
                    // command, even if the first fence completed immediately.
                    if (stamp==1) pump();
                    else feed->controller().pollWindow();
                    feed->armPilot();
                }
                continue;
            }
            if (model || sectors) {
                auto mapped = device->mapMemory(*memory, 0, readBytes);
                std::memcpy(samples.data(), mapped, rayOffset);
                if (rays) std::memcpy(gearAudit.rays.data(),static_cast<const char*>(mapped)+rayOffset,stik::GearAudit::rayBytes);
                if (compact) {
                    auto decode=[&](size_t offset,size_t count) {
                        auto bytes=static_cast<const unsigned char*>(mapped)+sizeof(float)*offset;
                        for (size_t k=0;k<count;++k) {
                            uint16_t word;
                            std::memcpy(&word,bytes+2*k,sizeof(word));
                            if (fault=="decode" && word<65533) word+=2;
                            samples[offset+k]=float(word)/65535.f;
                        }
                    };
                    decode(0,mapPixels);
                    if (!cueOff) decode(mapPixels+3*diagnosticCount,aid.width*aid.height);
                }
                device->unmapMemory(*memory);
                std::span<const float> values(samples.data(),resultBytes/sizeof(float));
                if (probe && stamp==1) {
                    eyePlane = probe->classify({samples.data()+values.size(),2*CameraProbe::pixels});
                    std::cout << "camera_plane=" << (eyePlane==stik::EyePlane::Snapped ? "snapped" : "projected")
                              << " subpixel_bits=" << props.limits.subPixelPrecisionBits << '\n';
                }
                std::cout << "submitted=" << stamp << " image=" << id << " view=" << view << " world_draws=" << worldDraws;
                if (sectors) {
                    sector.compare(view,stamp,values.data()+tilePixels,values.data()+tilePixels+diagnosticCount);
                    continue;
                }
                if (atlas) {
                    atlas->check(*model,projection,props.limits.subPixelPrecisionBits,
                                 stik::PhaseSnap::FloatEven,values.first(tilePixels));
                    continue;
                }
                if (apronPair(mode,view)) fallback.check(view%2,values.subspan(tilePixels+diagnosticCount,2*diagnosticCount));
                stik::compare(*model, pose, projection, stamp, props.limits.subPixelPrecisionBits,
                              values.first(mapPixels), values.subspan(mapPixels, diagnosticCount),
                              values.subspan(mapPixels + diagnosticCount, 2*diagnosticCount), directory,
                              values.subspan(mapPixels + 3*diagnosticCount),eyePlane,(mode=="tail" || tailFlight) ? &tail : nullptr);
                if (feed && view+1==viewsPerPose) feed->report(std::cout,stamp,viewsPerPose);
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
            if (fault == "depth") data[4] = .5f;
            if (zoom) sweep.compare(trial,data.data(),i,view);
            else if (horizon) lighting.compare(data.data(),stamp);
            else trial.check(frame, data.data(), off, dark);
            capture.record(stamp,i,view,frame,trial.draw.eye,trial.draw.flags[2],worldDraws,eyeDraws);
        }
    }
    capture.end(stamp);
    if (feed) feed->controller().finish();
    std::cout << ((gear || tailFlight) ? "MEASURED " : "PASS ") << stamp << (headless ? " submissions, offscreen, display unmeasured\n" :
                                   " submissions, presentation queued, display unmeasured\n");
}
} // namespace

static int execute(int argc, char **argv) try {
    std::string_view mode = argc > 2 ? argv[2] : "hard";
    std::string_view option = argc > 3 ? argv[3] : "";
    shadows::lab::Samples capture(option,mode);
    auto fault = option.starts_with("--fault=") ? option.substr(8) : ""sv;
    const auto gearFrames = gearDirectory(mode,option);
    const auto output = option.starts_with("--frames=") ? option.substr(9) : gearFrames;
    if (mode=="wreck") {
        if (argc!=3 && !(argc==4 && fault=="frozen")) return 2;
        shadows::stik::Fixture model;
        shadows::stik::WreckTrial wreck(argv[1],model);
        run({},mode,fault,&model,{},nullptr,{},nullptr,&wreck);
        return 0;
    }
    if (mode.starts_with("phase-")) {
        if (argc!=3 && !(argc==4 && (fault=="shift" || fault=="collapse"))) return 2;
        shadows::stik::Fixture model;
        shadows::stik::PhaseAtlas grid(argv[1],mode,model);
        run({}, mode, fault, &model, {}, nullptr, {}, &grid);
        return 0;
    }
    const bool landing = mode == "landing";
    const bool pilot = option.starts_with("--pilot");
    const auto flight = option=="--present" || pilot ? FlightOutput::present :
                        option=="--color-only" ? FlightOutput::colorOnly :
                        option=="--audit-rays" ? FlightOutput::rays :
                        (option=="--audit-gear" || !gearFrames.empty()) ? FlightOutput::gear :
                        (option=="--audit-tail" || option=="--audit-tail-stale") ? FlightOutput::tail :
                        option=="--audit-direct" ? FlightOutput::auditDirect :
                        option=="--audit" ? FlightOutput::audit : FlightOutput::checked;
    if (flightMode(mode) && (argc == 3 || (argc == 4 && (!output.empty() || flight!=FlightOutput::checked)) ||
                             (argc == 5 && pilot && *argv[4]))) {
        if (flight==FlightOutput::gear && !gearPass(mode)) return 2;
        if (flight==FlightOutput::rays && (!stationAA(mode) || !gearPass(mode))) return 2;
        if (flight==FlightOutput::tail && !groundPass(mode)) return 2;
        const bool coalesce = flight==FlightOutput::present || flight==FlightOutput::colorOnly;
        stik::FlightPipe feed(argv[1],mode.ends_with("-north"),coalesce,!unshadowedFlight(mode),
                              mode!="flight-launch",stik::flightSupport(mode),mode);
        shadows::stik::Fixture model;
        if (pilot) feed.controller().start(option,argc==5 ? argv[4] : "");
        feed.next(model);
        model.receive = model.shadows;
        std::filesystem::path directory(output);
        if (!directory.empty() && (!directory.is_absolute() || !std::filesystem::create_directory(directory)))
            throw std::runtime_error("expected fresh absolute frames directory");
        run({}, mode, option=="--audit-tail-stale" ? "stale-hinge" : "", &model, directory, &feed, flight);
        return 0;
    }
    const bool paired = pairedApron(mode);
    const bool apron = paired || mode == "apron";
    const bool modelFault = mode=="tail" ? fault=="stale-hinge" : mode=="contact" ? fault=="old-map" : paired ? (splitFault(mode,fault)) : apron ? (fault=="roof" || fault=="flat") : mode == "self" ? fault=="no-self" : mode == "sided" ? (fault == "reverse" || fault == "reverse-depth") : landing ? fault == "strut" :
        (fault == "wire" || fault == "backlight" || fault == "wheel" || fault == "color" || fault == "stale");
    const bool authored = mode=="tail" || mode=="contact" || apron || mode == "asset" || mode == "sided" || mode == "self";
    if ((mode == "stik" || authored || landing) && (argc == 3 || (argc == 4 && (!output.empty() || modelFault)))) {
        auto model = flightApron(mode) ? shadows::stik::apronFlight(argv[1],std::cin) :
                     mode=="tail" ? shadows::stik::tailFixture(argv[1]) : authored ? shadows::stik::articulate(argv[1],mode!="asset",apron) : shadows::stik::read(argv[1], landing);
        model.receive = mode=="tail" || mode=="contact" || apron || mode=="self";
        std::cout << "stik_sha256=" << model.digest << '\n';
        std::filesystem::path directory(output);
        if (!directory.empty() && (!directory.is_absolute() || !std::filesystem::create_directory(directory)))
            throw std::runtime_error("expected fresh absolute frames directory");
        run({}, mode, fault, &model, directory);
        return 0;
    }
    if (mode == "horizon") {
        if (argc > 4 || (argc == 4 && fault != "shading" && fault != "centre" && fault != "tangent")) return 2;
    } else if (mode == "sectors") {
        if (argc > 4 || (argc == 4 && fault != "tap" && fault != "behind")) return 2;
    } else if (argc < 2 || argc > 4 || ((mode=="cascade" || mode=="cascade-zoom") && fault=="flip") || (mode != "cascade-zoom" && mode != "cascade" && mode != "section" && mode != "off" && mode != "hard" && mode != "pcf" &&
                                   mode != "split" && mode != "half" && mode != "undersized" && mode != "dark") ||
        (argc > 3 && !capture && fault != "readback" && fault != "pipeline" &&
         !(mode == "split" && fault == "omit") && !(mode=="cascade-zoom" && zoomFault(fault)) && !(mode=="cascade" && (fault=="layer" || fault=="overlap")) &&
         !(mode == "section" && (fault == "flat" || fault == "frozen")) &&
         (mode == "off" || mode == "dark" || (fault != "allocation" && fault != "flip" && fault != "depth")))) {
        std::cerr << "usage: shadow_lab TAPE horizon [--fault=shading|centre|tangent]\n";
        std::cerr << "usage: shadow_lab STIK_FILE flight|flight-north|flight-off|flight-off-north|flight-mesh|flight-contact-mesh|flight-off-mesh|flight-low-mesh-north [--present|--frames=DIR|--color-only|--audit|--audit-direct]\n";
        std::cerr << "usage: shadow_lab STIK_FILE flight-contact-north --audit-tail|--audit-tail-stale\n";
        std::cerr << "usage: shadow_lab STIK_FILE flight-contact-side|flight-contact-side-north|flight-station-north|flight-station-detail-north --audit-gear[=DIR]\n";
        std::cerr << "usage: shadow_lab STIK_FILE tail [--fault=stale-hinge or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab STIK_FILE self [--fault=no-self or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab STIK_FILE sided [--fault=reverse|reverse-depth or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab TAPE sectors [--fault=tap|behind]\n";
        std::cerr << "usage: shadow_lab LANDING_FILE landing [--fault=strut or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab STIK_FILE stik|asset [--fault=wire|wheel|color|backlight|stale or --frames=DIR]\n";
        std::cerr << "usage: shadow_lab TAPE [off|hard|pcf|split|half|undersized|dark|section|cascade|cascade-zoom] [--fault=allocation|pipeline|readback|depth|flip|omit|flat|frozen|layer|overlap|radial|step|unmixed|split-lag|grid-lag|border]\n";
        return 2;
    }
    const auto tape = shadows::load_tape(argv[1]);
    const auto digest = shadows::sha256(shadows::encode_tape(tape));
    std::cout << "tape_sha256=" << digest << '\n';
    if (digest != tape_digest(mode))
        throw std::runtime_error("unexpected shelter fixture");
    run(tape, mode, fault, nullptr, {}, nullptr, {}, nullptr, nullptr, capture);
    return 0;
} catch (const Unavailable &e) {
    std::cerr << "UNAVAILABLE " << e.what() << '\n';
    return 77;
} catch (const std::exception &e) {
    std::cerr << "\nFAIL " << e.what() << '\n';
    return 1;
}

int main(int argc, char **argv) {
    const int status = execute(argc,argv);
    if (validationFailed) return 3; // Distinct from an expected injected failure.
    return status;
}
