#include "../flight_pipe.hpp"
#include "../camera_probe.hpp"
// VQ-04b-S01/S03/S04. Standalone Apple Silicon correctness host, one in-flight frame.
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <QuartzCore/CATransaction.h>
#include "../sector_check.hpp"
#include "../horizon_check.hpp"
#include "../zoom_check.hpp"
#include "../display.hpp"
#include "../samples.hpp"
#include "tape_io.hpp"
#include "shaders.hpp"

#include <cstring>
#include <future>
#include <memory>
#include <fstream>
#include <optional>

// Borderless Retina windows need an explicit opt-in to receive keys.
@interface StikPilotWindow : NSWindow
@end
@implementation StikPilotWindow
- (BOOL)canBecomeKeyWindow { return YES; }
@end

namespace {
using namespace shadows;
using namespace shadows::lab;
using namespace std::string_view_literals;
constexpr unsigned width = outputWidth, height = outputHeight, side = 1024;
constexpr auto colorFormat = MTLPixelFormatBGRA8Unorm_sRGB;
static_assert(sizeof(Draw) == 128 && offsetof(Draw,inset) == 96 && sizeof(stik::Vertex) == 16);

void require(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

id<MTLTexture> texture(id<MTLDevice> device, MTLPixelFormat format, unsigned w, unsigned h, bool sample=false) {
    auto spec = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
    spec.storageMode = MTLStorageModePrivate;
    spec.usage = sample ? MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead : MTLTextureUsageRenderTarget;
    auto result = [device newTextureWithDescriptor:spec];
    require(result != nil,"texture allocation refused");
    return result;
}

id<MTLRenderPipelineState> pipeline(id<MTLDevice> device, id<MTLLibrary> library,
                                    NSString* vertex, NSString* fragment, bool direct=false, bool depthOnly=false,
                                    MTLPixelFormat target=colorFormat, bool rays=false) {
    MTLRenderPipelineDescriptor* desc = [MTLRenderPipelineDescriptor new];
    desc.vertexFunction = [library newFunctionWithName:vertex];
    desc.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
    if (fragment) desc.fragmentFunction = [library newFunctionWithName:fragment];
    if (fragment && !depthOnly) {
        desc.colorAttachments[0].pixelFormat = target;
        if (rays) {
            desc.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA32Uint;
            desc.colorAttachments[2].pixelFormat = MTLPixelFormatRGBA32Uint;
            desc.colorAttachments[3].pixelFormat = MTLPixelFormatR32Uint;
        } else if (!direct) {
            desc.colorAttachments[1].pixelFormat = MTLPixelFormatRGBA32Float;
            desc.colorAttachments[2].pixelFormat = MTLPixelFormatRG32Float;
        }
    }
    NSError* error = nil;
    auto result = [device newRenderPipelineStateWithDescriptor:desc error:&error];
    if (!result) throw std::runtime_error(error.localizedDescription.UTF8String);
    return result;
}

struct Window {
    using Receipt=DisplayReceipt;
    using Clock=Receipt::Clock;
    using Arrival=Receipt::Arrival;
    struct Pending {
        unsigned stamp;
        NSUInteger drawable;
        Receipt receipt;
    };
    std::optional<Pending> previous;
    DisplayOrder display;
    CGDirectDisplayID output{};
    NSWindow* window = nil;
    CAMetalLayer* layer = nil;
    id<MTLTexture> offscreen = nil;

    Pilot* pilot;
    Window(id<MTLDevice> device, bool visible, Pilot* controls) : pilot(controls) {
        if (!visible) {
            offscreen = texture(device,colorFormat,width,height);
            return;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        NSScreen* screen = NSScreen.mainScreen;
        require(screen != nil,"display unavailable");
        output = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        require(output && CGDisplayIsOnline(output) && !CGDisplayIsAsleep(output),"inactive display");
        const CGFloat scale = screen.backingScaleFactor;
        auto rect = NSMakeRect(0,0,width/scale,height/scale);
        window = [(pilot ? [StikPilotWindow alloc] : [NSWindow alloc]) initWithContentRect:rect styleMask:(width == 2560 ? NSWindowStyleMaskBorderless : NSWindowStyleMaskTitled)
                    backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.title = @"OpenRC shadow lab";
        std::cout << "points=" << rect.size.width << "x" << rect.size.height << " scale=" << scale << '\n';
        layer = [CAMetalLayer layer];
        layer.device = device;
        layer.pixelFormat = colorFormat;
        layer.contentsScale = scale;
        layer.frame = window.contentView.bounds;
        window.contentView.layer = layer;
        window.contentView.wantsLayer = YES;
        layer.drawableSize = CGSizeMake(width,height);
        [window setFrameOrigin:NSMakePoint(NSMidX(screen.frame)-window.frame.size.width/2,
                                           NSMidY(screen.frame)-window.frame.size.height/2)];
        if (pilot) {
            window.title = [NSString stringWithUTF8String:pilot->title()];
            window.contentMinSize = rect.size;
            window.contentMaxSize = rect.size;
            window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                        NSWindowCollectionBehaviorFullScreenAuxiliary;
            [window makeKeyAndOrderFront:nil];
            [NSApp activate];
            [window orderFrontRegardless];
        } else [window orderFront:nil];
        // There is no NSApplication.run loop to commit the initial layer tree.
        [window displayIfNeeded];
        [CATransaction flush];
        require(window.contentView.layer==layer,"detached presentation layer");
        const auto size = [screen convertRectToBacking:screen.frame].size;
        std::cout << "screen_backing=" << size.width << 'x' << size.height
                  << " internal=" << width << 'x' << height << '\n';
    }
    ~Window() { [window close]; }

    void pollEvents() {
        if (!window) return;
        while (NSEvent* e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantPast
                             inMode:NSDefaultRunLoopMode dequeue:YES]) {
            if (pilot && e.window==window && window.isKeyWindow &&
                (e.type==NSEventTypeKeyDown || e.type==NSEventTypeKeyUp)) {
                const bool press = e.type==NSEventTypeKeyDown;
                const auto system = NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption;
                if (!press || !(e.modifierFlags & system)) {
                    // macOS virtual key positions, independent of the character layout.
                    constexpr unsigned codes[]{123,124,126,125,0,2,1,13,35,53,15,12,18,19,20,21,23,22};
                    static_assert(std::size(codes)==Pilot::Restore+1);
                    for (unsigned k=0; k<std::size(codes); ++k)
                        if (e.keyCode==codes[k] && !e.isARepeat) pilot->windowKey(Pilot::Key(k),press);
                    continue;
                }
            }
            // AppKit can take over the event loop while the title bar moves.
            if (pilot && e.window==window && e.type==NSEventTypeLeftMouseDown &&
                e.locationInWindow.y>=NSHeight(window.contentView.frame))
                pilot->key(Pilot::Pause,true);
            [NSApp sendEvent:e];
            if (pilot && (!window.isKeyWindow || !NSApp.isActive)) pilot->key(Pilot::Pause,true);
        }
        if (pilot && (!window.isKeyWindow || !NSApp.isActive)) pilot->key(Pilot::Pause,true);
        if (pilot) {
            // The manual event pump has no NSApplication.run to finish
            // activation, focus and backing-layer changes after input.
            [NSApp updateWindows];
            [CATransaction flush];
            require(window.contentView.layer==layer && layer.drawableSize.width==width &&
                    layer.drawableSize.height==height,"changed pilot layer");
            pilot->pollWindow();
        }
        require(window.visible && !window.miniaturized,"suspended window");
        require([window.screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]==output &&
                !CGDisplayIsAsleep(output),"changed or sleeping display");
        auto view = window.contentView;
        const auto content = [view convertRectToBacking:view.bounds].size;
        auto region=[window convertRectToScreen:view.frame];
        if (pilot && !NSContainsRect(window.screen.frame,region)) {
            pilot->key(Pilot::Pause,true);
            const auto displayRect=window.screen.frame;
            auto frame=window.frame;
            if (NSWidth(frame)<=NSWidth(displayRect) && NSHeight(frame)<=NSHeight(displayRect)) {
                frame.origin.x=std::clamp(NSMinX(frame),NSMinX(displayRect),NSMaxX(displayRect)-NSWidth(frame));
                frame.origin.y=std::clamp(NSMinY(frame),NSMinY(displayRect),NSMaxY(displayRect)-NSHeight(frame));
                [window setFrameOrigin:frame.origin];
                [CATransaction flush];
                region=[window convertRectToScreen:view.frame];
                std::cout << "pilot_hold=window_moved" << std::endl;
            }
        }
        if (content.width!=width || content.height!=height || !NSContainsRect(window.screen.frame,region)) {
            std::cerr << "backing=" << content.width << 'x' << content.height
                      << " view=" << NSStringFromRect(region).UTF8String
                      << " screen=" << NSStringFromRect(window.screen.frame).UTF8String << '\n';
            throw std::runtime_error("clipped or rescaled output");
        }
    }
    id<CAMetalDrawable> acquire() {
        if (!window) return nil;
        pollEvents();
        auto drawable = [layer nextDrawable];
        require(drawable && drawable.texture.width == width && drawable.texture.height == height,
                "missing drawable or changed extent");
        return drawable;
    }

    // Capture no window, command buffer or mutable frame in a late callback.
    Receipt observe(id<CAMetalDrawable> drawable) {
        auto result = std::make_shared<std::promise<Arrival>>();
        auto ready = result->get_future();
        [drawable addPresentedHandler:^(id<MTLDrawable> shown) {
            result->set_value(Arrival{{shown.drawableID, shown.presentedTime},Clock::now()});
        }];
        return {std::move(ready),Clock::now()+std::chrono::seconds(3)};
    }

    DisplaySample feedback(Receipt& receipt) {
        using namespace std::chrono;
        while (!receipt.available(Clock::now())) {
            if (pilot) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.002]];
            else receipt.ready.wait_for(milliseconds(2));
            pollEvents();
        }
        const auto sample=receipt.take();
        pollEvents();
        require((window.occlusionState & NSWindowOcclusionStateVisible) != 0, "occluded output");
        return sample;
    }
    // One mutable mesh. A GPU timeout terminates the host before reuse.
    void submit(id<MTLCommandBuffer> command) {
        auto done=std::make_shared<std::promise<void>>();
        auto completed=done->get_future();
        [command addCompletedHandler:^(id<MTLCommandBuffer>) { done->set_value(); }];
        const auto deadline=Clock::now()+std::chrono::seconds(3);
        [command commit];
        while (completed.wait_for(std::chrono::milliseconds(2))!=std::future_status::ready) {
            require(Clock::now()<deadline,"GPU completion timeout");
            pollEvents();
            finish(false);
        }
        require(command.status==MTLCommandBufferStatusCompleted,"Metal command failed");
    }
    void prepareSurface(id<MTLCommandQueue> queue) {
        // Establish presentation before assigning any flight frame to this layer.
        if (pilot) {
            // AppKit can report a fully occluded window during activation.
            // Allow the active Space and layer tree to settle before acquiring.
            const auto limit = Clock::now()+std::chrono::seconds(4);
            while (!(window.occlusionState & NSWindowOcclusionStateVisible)) {
                require(Clock::now()<limit,"pilot window did not become visible");
                [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.016]];
                pollEvents();
                [CATransaction flush];
            }
        }
        for (unsigned i=0; i<3; ++i) @autoreleasepool {
            auto drawable = acquire();
            auto pass = [MTLRenderPassDescriptor renderPassDescriptor];
            auto color = pass.colorAttachments[0];
            color.texture = drawable.texture;
            color.loadAction = MTLLoadActionClear;
            color.storeAction = MTLStoreActionStore;
            color.clearColor = MTLClearColorMake(.42,.46,.49,1);
            auto command = [queue commandBuffer];
            [[command renderCommandEncoderWithDescriptor:pass] endEncoding];
            auto expected = drawable.drawableID;
            const auto w = drawable.texture.width, h = drawable.texture.height;
            auto receipt = observe(drawable);
            [command presentDrawable:drawable];
            submit(command);
            const auto shown = feedback(receipt);
            require(command.status==MTLCommandBufferStatusCompleted && shown.drawable==expected,
                    "invalid startup drawable");
            const auto precision = std::cout.precision();
            std::cout << "startup=" << i << " drawable=" << shown.drawable
                      << " host_seconds=" << std::setprecision(17) << shown.hostSeconds
                      << " drawable_px=" << w << 'x' << h << '\n';
            std::cout.precision(precision);
            if (shown.hostSeconds==0) {
                // A discarded clear can return immediately while the layer
                // is still attaching. Give AppKit time before the next attempt.
                if (i<2) {
                    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
                    pollEvents();
                    [CATransaction flush];
                }
                continue;
            }
            display.start(expected,shown);
            return;
        }
        throw std::runtime_error("no visible startup frame");
    }
    void finish(bool wait=true) {
        if (!previous) return;
        if (!wait && !previous->receipt.available(Clock::now())) return;
        auto& [stamp,expected,receipt]=*previous;
        const auto shown = feedback(receipt);
        if (!(shown.hostSeconds>0))
            std::cerr << "unpresented=" << stamp << " drawable=" << shown.drawable
                      << " host_seconds=" << shown.hostSeconds << '\n';
        display.confirm(std::cout, stamp, expected, shown);
        previous.reset();
    }
    void confirm(unsigned stamp, NSUInteger expected, Receipt& receipt, bool overlap=false) {
        finish();
        previous.emplace(Pending{stamp,expected,std::move(receipt)});
        if (!overlap) finish();
    }
};

struct Mesh {
    id<MTLBuffer> vertices = nil, indices = nil;
    unsigned count = 0, shadowCount = 0;
    std::vector<stik::Surface> ranges;
    bool withdrawn = false;
    const std::vector<stik::Vertex>* last = nullptr;

    void install(id<MTLDevice> device, const stik::Fixture& model, bool omitWire) {
        ranges = batches(model);
        const unsigned n = unsigned(model.frames.front().size());
        auto ids = mesh_indices(model,omitWire,shadowCount);
        count = unsigned(ids.size());
        indices = [device newBufferWithBytes:ids.data() length:ids.size()*sizeof(uint32_t) options:MTLResourceStorageModeShared];
        vertices = [device newBufferWithLength:(n+4)*sizeof(stik::Vertex) options:MTLResourceStorageModeShared];
        require(indices && vertices,"mesh allocation refused");
        const stik::Vertex ground[] = {{-10,0,-10,7},{-10,0,10,7},{10,0,10,7},{10,0,-10,7}};
        std::memcpy(static_cast<stik::Vertex*>(vertices.contents)+n,ground,sizeof(ground));
    }
    void upload(const std::vector<stik::Vertex>& points) {
        if (last == &points || (last && *last == points)) return;
        require((points.size()+4)*sizeof(stik::Vertex) == vertices.length,"changed Stik topology");
        std::memcpy(vertices.contents,points.data(),points.size()*sizeof(stik::Vertex));
        last = &points;
    }
};

// API validation wraps the device class. Resolve the sole loaded Apple
// GPU driver bundle instead of reporting the MetalTools wrapper version.
std::string appleDriver(id<MTLDevice> device) {
    require([device supportsFamily:MTLGPUFamilyApple1] && device.registryID,
            "shelter sampling requires an Apple GPU with registry identity");
    std::string identity;
    for (NSBundle *bundle in [NSBundle allBundles]) {
        if (![bundle.bundleIdentifier hasPrefix:@"com.apple.AGXMetal"]) continue;
        NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleVersion"];
        require(identity.empty() && version.length,"ambiguous Metal driver");
        identity = std::string(bundle.bundleIdentifier.UTF8String)+"/"+version.UTF8String;
    }
    require(!identity.empty(),"missing Apple GPU driver");
    return identity;
}

struct Host {
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    id<MTLCommandQueue> queue = [device newCommandQueue];
    id<MTLDepthStencilState> test;
    NSString *fragment;
    id<MTLRenderPipelineState> eye, shadow = nil, precise = nil, fineEye = nil;
    id<MTLTexture> fine = nil, fineDepth = nil;
    id<MTLTexture> camera, record, diagnostic, map = nil, inset = nil;
    id<MTLTexture> masks[3]{};
    id<MTLBuffer> rayBuffer=nil;
    id<MTLBuffer> readback;
    Mesh mesh;
    static constexpr size_t pixels = width*height;
    const unsigned mapSide;
    const size_t mapPixels = mapSide*mapSide;
    const size_t diagnosticOffset = mapPixels*sizeof(float);
    const size_t recordOffset = diagnosticOffset+pixels*2*sizeof(float);
    const size_t actorOffset = recordOffset+pixels*4*sizeof(float);

    Host(const stik::Fixture* model, bool off, bool split, bool ground, bool sectors, bool horizon,
         std::string_view fault, bool direct, bool flight, std::string_view mode, bool rays) : mapSide(lightSide(mode)) {
        const bool aa=stationAA(mode);
        require(device && queue && device.hasUnifiedMemory,"expected unified memory Metal device");
        NSError* error = nil;
        auto source = [NSString stringWithUTF8String:metalSource];
        require(source != nil,"invalid embedded Metal source");
        auto options = [MTLCompileOptions new];
        options.mathMode = MTLMathModeSafe;
        auto library = [device newLibraryWithSource:source options:options error:&error];
        if (!library) throw std::runtime_error(error.localizedDescription.UTF8String);
        if (fault == "pipeline") throw std::runtime_error("injected missing pipeline");
        fragment = !model && direct ? (off ? @"noShadowPresent" : @"shelterPresent") :
                       model && off ? (direct ? @"stikOffPresent" : @"stikOff") :
                       direct ? @"stikPresent" : model ? @"stikLight" : horizon ? @"horizonLight" :
                       off ? @"noShadow" : @"shelterLight";
        if (aa) {
            fragment=off ? (direct ? @"stationAAOffPresent" : @"stationAAOff") :
                           (direct ? @"stationAAPresent" : @"stationAA");
            fineEye=pipeline(device,library,@"stikEye",rays ? @"stationFineRays" : off ? @"stationFineOff" : @"stationFine",
                             true,false,MTLPixelFormatRGBA16Float,rays);
            if (rays) {
                for (int k=0;k<3;++k)
                    masks[k]=texture(device,k==2 ? MTLPixelFormatR32Uint : MTLPixelFormatRGBA32Uint,side,side);
                rayBuffer=[device newBufferWithLength:stik::GearAudit::rayBytes options:MTLResourceStorageModeShared];
                require(rayBuffer!=nil,"missing station ray buffer");
            }
            fine=texture(device,MTLPixelFormatRGBA16Float,side,side,true);
            fineDepth=texture(device,MTLPixelFormatDepth32Float,side,side);
        }
        eye = pipeline(device,library,model ? @"stikEye" : @"shelterEye",fragment,direct);
        auto depth = [MTLDepthStencilDescriptor new];
        depth.depthCompareFunction = MTLCompareFunctionLess;
        depth.depthWriteEnabled = YES;
        test = [device newDepthStencilStateWithDescriptor:depth];
        require(test != nil,"missing depth state");
        camera = texture(device,MTLPixelFormatDepth32Float,width,height);
        if (!direct) {
            record = texture(device,MTLPixelFormatRGBA32Float,width,height);
            diagnostic = texture(device,MTLPixelFormatRG32Float,width,height);
            const size_t bytes = model || sectors ? actorOffset-(off ? diagnosticOffset : 0)+(model && split && !ground ? mapPixels*sizeof(float) : 0) : maxProbes*512;
            readback = [device newBufferWithLength:bytes+(flight ? CameraProbe::bytes : 0) options:MTLResourceStorageModeShared];
            require(readback != nil,"missing readback buffer");
        }
        if (!off) {
            if (fault == "allocation") throw std::runtime_error("injected depth allocation refusal");
            if (flight) precise=pipeline(device,library,@"lightPlane",@"planeDepth",false,true);
            if (!flight || split) shadow=pipeline(device,library,model ? @"stikDepth" : @"shelterDepth",nil);
            map = texture(device,MTLPixelFormatDepth32Float,mapSide,mapSide,true);
            if (split) inset = texture(device,MTLPixelFormatDepth32Float,ground ? width : model ? side : 512,
                                       ground ? height : model ? side : 512,true);
        }
        if (model) mesh.install(device,*model,fault == "wire");
    }

    unsigned draw(id<MTLCommandBuffer> commands, const Frame& frame, Draw params,
                  id<MTLTexture> target, id<MTLTexture> display, bool actor=false, const Mesh* control=nullptr,
                  const std::vector<stik::Surface>* casterRanges=nullptr) {
        auto pass = [MTLRenderPassDescriptor renderPassDescriptor];
        pass.depthAttachment.texture = target;
        pass.depthAttachment.loadAction = MTLLoadActionClear;
        pass.depthAttachment.storeAction = display ? MTLStoreActionDontCare : MTLStoreActionStore;
        pass.depthAttachment.clearDepth = 1;
        const bool tile=display && display==fine;
        if (display) {
            for (int i=0; i<(tile && rayBuffer ? 4 : record && !tile ? 3 : 1); ++i) {
                auto attachment = pass.colorAttachments[i];
                attachment.texture = i == 0 ? display : tile ? masks[i-1] : i == 1 ? record : diagnostic;
                attachment.loadAction = MTLLoadActionClear;
                // A discarded back face must leave the diagnostic stamp empty.
                if (i) attachment.clearColor = MTLClearColorMake(0,0,0,0);
                attachment.storeAction = MTLStoreActionStore;
            }
        }
        auto encoder = [commands renderCommandEncoderWithDescriptor:pass];
        require(encoder != nil,"missing render encoder");
        [encoder setRenderPipelineState:tile ? fineEye : display ? eye : precise && !actor ? precise : shadow];
        if (display && fine && !tile) [encoder setFragmentTexture:fine atIndex:2];
        [encoder setDepthStencilState:test];
        [encoder setCullMode:MTLCullModeNone];
        if (display && map) {
            [encoder setFragmentTexture:map atIndex:0];
            [encoder setFragmentTexture:actor ? inset : map atIndex:1];
        }
        unsigned draws = 0;
        const auto& batch = control ? *control : mesh;
        if (batch.vertices) {
            if (precise && !display && !actor) params.vertices[1][3]=mapSide;
            if (!display && actor) {
                if (params.flags[0]) actorProjection(params);
                else params.flags[3]=10;
            }
            [encoder setVertexBuffer:batch.vertices offset:0 atIndex:1];
            [encoder setVertexBytes:&params length:sizeof(params) atIndex:0];
            if (display) [encoder setFragmentBytes:&params length:sizeof(params) atIndex:0];
            [encoder setFrontFacingWinding:MTLWindingClockwise];
            for (auto range : casterRanges ? *casterRanges : batch.ranges) {
                if (batch.withdrawn) break;
                if (!display && !selected(range,params,actor)) continue;
                maskRoof(range,params,display);
                [encoder setCullMode:range.twoSided ? MTLCullModeNone :
                    params.flags[3]==(display ? 3u : 4u) ? MTLCullModeFront : MTLCullModeBack];
                [encoder drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:range.count
                         indexType:MTLIndexTypeUInt32 indexBuffer:batch.indices indexBufferOffset:range.first*4];
                ++draws;
            }
            if (batch.ranges.empty() || display) {
                const unsigned first = batch.ranges.empty() ? 0 : batch.count-6;
                [encoder setCullMode:MTLCullModeNone];
                [encoder drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:(display ? batch.count : batch.shadowCount)-first
                         indexType:MTLIndexTypeUInt32 indexBuffer:batch.indices indexBufferOffset:first*4];
                ++draws;
            }
        } else {
            unsigned local = actor;
            if (!display) [encoder setVertexBytes:&local length:sizeof(local) atIndex:2];
            for (const auto& tri : frame.triangles) {
                if (!display && (!tri.casts || (params.flags[3]<5 && params.inset[2] > 0 && (tri.id == 3) != actor))) continue;
                int i = 0;
                for (auto p : {tri.a,tri.b,tri.c}) {
                    params.vertices[i][0] = float(p.x);
                    params.vertices[i][1] = float(p.y);
                    params.vertices[i++][2] = float(p.z);
                }
                params.flags[0] = tri.id;
                [encoder setVertexBytes:&params length:sizeof(params) atIndex:0];
                if (display) [encoder setFragmentBytes:&params length:sizeof(params) atIndex:0];
                [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
                ++draws;
            }
        }
        [encoder endEncoding];
        return draws;
    }

    void copy(id<MTLCommandBuffer> commands, const Trial& trial, bool sectors) {
        auto blit = [commands blitCommandEncoder];
        require(blit != nil,"missing blit encoder");
        auto region = [&](id<MTLTexture> src, int x, int y, unsigned w, unsigned h, size_t offset, size_t pitch) {
            [blit copyFromTexture:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(x,y,0)
                  sourceSize:MTLSizeMake(w,h,1) toBuffer:readback destinationOffset:offset
                  destinationBytesPerRow:pitch destinationBytesPerImage:pitch*h];
        };
        if (mesh.vertices || sectors) {
            if (map) region(map,0,0,mapSide,mapSide,0,mapSide*4);
            if (mesh.vertices && inset && trial.draw.flags[0]) region(inset,0,0,side,side,actorOffset,side*4);
            region(diagnostic,0,0,width,height,map ? diagnosticOffset : 0,width*8);
            region(record,0,0,width,height,map ? recordOffset : recordOffset-diagnosticOffset,width*16);
        } else {
            size_t offset = 0;
            for (auto probe : trial.probes) {
                region(record,probe.x,probe.y,1,1,offset,256);
                region(diagnostic,probe.x,probe.y,1,1,offset+256,256);
                offset += 512;
            }
        }
        [blit endEncoding];
    }
};

void run(const char* path, std::string_view mode, std::string_view fault, bool visible,
         const std::filesystem::path& directory, bool direct, bool overlap, bool audit, std::string_view pilot,
         bool recover, std::string_view recording, Samples capture, bool gear, bool tailFlight, bool rays) {
    const bool airborne = flightMode(mode);
    require(!rays || (gear && stationAA(mode)),"expected station ray audit");
    require(!gear || gearPass(mode),"expected gear flight");
    require(!tailFlight || (airborne && groundPass(mode)),"tail audit requires runway projection");
    require(!audit || ((airborne || capture.audit()) && !visible),"color audit requires offscreen output");
    require(!direct || airborne || capture.direct(),"direct output requires flight or shelter sampling");
    const bool horizon = mode == "horizon";
    const bool dark = mode == "dark", off = horizon || mode == "off" || dark || unshadowedFlight(mode);
    const bool sectors = mode == "sectors";
    const bool zoom = mode == "cascade-zoom";
    const bool cascade = zoom || mode == "cascade";
    require(!projectedApron(mode),"D16 trial requires Vulkan");
    const bool paired = pairedApron(mode);
    const bool ground = groundPass(mode);
    const bool split = ground || paired || cascade || mode == "split" || mode == "half" || mode == "undersized";
    const bool apron = paired || mode == "apron";
    const bool landing = mode == "landing";
    Tape tape;
    std::optional<stik::Fixture> model;
    std::optional<stik::FlightPipe> feed;
    std::optional<stik::PhaseAtlas> atlas;
    std::optional<stik::WreckTrial> wreck;
    if (mode=="wreck") {
        require(directory.empty() && (fault.empty() || fault=="frozen"),"invalid wreck options");
        wreck.emplace(path,model.emplace());
    } else if (mode.starts_with("phase-")) {
        require(directory.empty() && (fault.empty() || fault=="shift" || fault=="collapse"),"invalid phase options");
        atlas.emplace(path,mode,model.emplace());
    } else if (airborne) {
        require(fault.empty() || (tailFlight && fault=="stale-hinge"),"unknown flight fault");
        feed.emplace(path,mode.ends_with("-north"),direct && !audit,!off,
                     mode!="flight-launch",stik::flightSupport(mode),mode);
        if (!pilot.empty()) feed->controller().start(pilot,recording);
        feed->next(model.emplace());
        model->receive = model->shadows;
        require(directory.empty() || (directory.is_absolute() && std::filesystem::create_directory(directory)),
                "expected fresh absolute frames directory");
    } else if (mode=="tail" || ground || apron || mode == "stik" || mode == "asset" || mode=="sided" || mode=="self" || landing) {
        require(fault.empty() || (mode=="tail" ? fault=="stale-hinge" : ground ? fault=="old-map" : paired ? (splitFault(mode,fault)) : apron ? (fault=="roof" || fault=="flat") : mode=="self" ? fault=="no-self" : mode=="sided" ? (fault=="reverse" || fault=="reverse-depth") : landing ? fault == "strut" :
                fault == "wire" || fault == "backlight" || fault == "wheel" || fault == "color" || fault == "stale"),"unknown model fault");
        model = flightApron(mode) ? stik::apronFlight(path,std::cin) :
                mode=="tail" ? stik::tailFixture(path) : !landing && mode!="stik" ? stik::articulate(path,mode!="asset",apron) : stik::read(path,landing);
        require(directory.empty() || (directory.is_absolute() && std::filesystem::create_directory(directory)),
                "expected fresh absolute frames directory");
        model->receive = mode=="tail" || ground || apron || mode=="self";
        std::cout << "stik_sha256=" << model->digest << '\n';
    } else {
        require(directory.empty(),"frames require Stik input");
        require(off || split || sectors || mode == "section" || mode == "hard" || mode == "pcf","unknown mode");
        if (horizon)
            require(fault.empty() || fault=="shading" || fault=="centre" || fault=="tangent","unknown horizon fault");
        else if (sectors)
            require(fault.empty() || fault=="tap" || fault=="behind","unknown sector fault");
        else
            require(fault.empty() || (zoom && zoomFault(fault)) || (mode=="cascade" && (fault=="layer" || fault=="overlap")) ||
                    fault == "pipeline" || fault == "readback" || (mode == "split" && fault == "omit") ||
                    (mode == "section" && (fault == "flat" || fault == "frozen")) ||
                    (!off && (fault == "allocation" || (!cascade && fault == "flip") || fault == "depth")),"unknown fault");
        tape = load_tape(path);
        require(sha256(encode_tape(tape)) == tape_digest(mode),
                "unexpected shelter fixture");
    }
    Host host(model ? &*model : nullptr,off,split,ground,sectors,horizon,fault,direct,airborne,mode,rays);
    auto eyePlane = stik::EyePlane::Snapped;
    std::optional<CameraProbe> probe;
    Mesh ramps, controlLight;
    stik::TailPair tail;
    if (tailFlight && fault=="stale-hinge") tail.initial=model->frames.at(0);
    stik::GearAudit gearAudit;
    if (rays) gearAudit.rays.resize(stik::GearAudit::rayBytes/4);
    if (mode=="tail" || tailFlight || fault=="depth-lag") controlLight.install(host.device,*model,false);
    if (airborne && !direct) {
        probe.emplace(8);
        ramps.install(host.device,probe->geometry,false);
        ramps.upload(probe->geometry.frames.front());
    }
    SectorCheck sector;
    HorizonCheck lighting;
    Window window(host.device,visible,pilot.empty() ? nullptr : &feed->controller());
    // Test-only copy of the same BGRA output on both sides of the comparison.
    if ((model || capture) && off) {
        require(!host.map && !host.inset && !host.shadow && !host.precise,"unexpected shadow resources");
        std::cout << "shadow_maps=0 shadow_bytes=0 camera_depth=D32F\n";
    }
    constexpr size_t colorBytes = width*height*4;
    id<MTLBuffer> pixels = nil;
    if (audit) {
        pixels = [host.device newBufferWithLength:colorBytes options:MTLResourceStorageModeShared];
        require(pixels != nil,"missing color audit buffer");
    }
    if (visible) window.prepareSurface(host.queue);
    if (feed) {
        const uint64_t registry = host.device.registryID;
        std::cout << "flight_adapter=" << sha256({reinterpret_cast<const uint8_t*>(&registry),sizeof(registry)}) << '\n';
    }
    std::cout << "device=" << host.device.name.UTF8String << " mode=" << mode
              << " target=" << width << "x" << height << " window=" << visible << " depth=D32F\n";
    if (capture)
        capture.identify("metal",std::string(host.device.name.UTF8String)+"/"+std::to_string(host.device.registryID),
                         appleDriver(host.device),shaderBundleSha256,host.fragment.UTF8String,tape,"bgra8-srgb");
    ZoomSweep sweep;
    stik::FadePair fallback;
    unsigned stamp = 0;
    const Frame empty{};
    const auto frames = wreck ? std::size(wreck->age) : atlas ? stik::PhaseAtlas::cases :
                        movingApron(mode) ? 1 : model ? model->frames.size() : tape.frames.size();
    for (unsigned pass=0; feed || pass<frames*capture.repetitions(); ++pass) {
        const unsigned i = feed || atlas || wreck ? 0 : capture ? pass%16 : pass;
        if (wreck && pass) {
            if (wreck->sample(*model,pass)) host.mesh.install(host.device,*model,false);
            if (!(fault=="frozen" && pass+1==std::size(wreck->age))) host.mesh.last = nullptr;
        }
        if (atlas) {
            atlas->pack(*model,pass,fault=="collapse");
            host.mesh.last = nullptr;
        }
        if (feed && pass) {
            if (!feed->next(*model, [&] { @autoreleasepool { window.pollEvents(); window.finish(false); } })) break;
            if (tailFlight && (feed->rebuildMesh() || model->withdrawn || controlLight.shadowCount!=model->indices.size()))
                throw std::runtime_error("changed tail flight roster");
            if (!feed->reusesPose()) host.mesh.last = nullptr; // Prior command buffer has completed.
            host.mesh.withdrawn = model->withdrawn;
            if (!host.mesh.withdrawn && (feed->rebuildMesh() || host.mesh.shadowCount != model->indices.size()))
                host.mesh.install(host.device,*model,false);
        }
        if (sectors) sector.arrange(tape,i);
        const auto& frame = horizon ? lighting.face : sectors ? sector.eye : model ? empty : tape.frames[i];
        const unsigned views = gear ? stik::GearAudit::views : tailFlight ? 2 : mode=="tail" ? 4 : atlas || wreck ? 1 : horizon ? (i<8 ? 4 : 2) : (zoom || sectors) ? 2 : model ? (i == 0 && !landing && !feed ? apronViews(mode) : 1) : (i == 0 ? 2 : i == 1 ? 3 : 1);
        for (unsigned view=0; view<views; ++view) @autoreleasepool {
            const unsigned pose = flightApron(mode) ? view/2 : i;
            const bool staleDepth = fault=="depth-lag" && pose==1;
            if (model && !host.mesh.withdrawn) host.mesh.upload(model->frames[pose]);
            capture.begin();
            Trial trial;
            stik::View projection{};
            ++stamp;
            if (zoom) sweep.setup(frame,i,view,stamp,fault,trial);
            if (horizon) lighting.setup(tape.frames[i],i,view,stamp,fault,trial);
            const auto& casters = sectors ? sector.plan(trial.draw,view,stamp,fault) : frame;
            const bool actor = zoom || (!horizon && !sectors && prepare(trial,projection,frame,model ? &*model : nullptr,pose,(gear || tailFlight) ? 0 : view,stamp,mode,fault));
            if (gear) {
                gearAudit.prepare(*model,host.mesh.ranges,view);
                projection.gear=&gearAudit;
                if (stationAA(mode)) stationGearStamp(trial.draw,gearAudit,stamp);
            }
            if (tailFlight) projection.omitRudder = view==1;
            const auto* controls = gear && view && ground ? &gearAudit.ranges : nullptr;
            const auto* stationCut = gear && view && projection.station ? &gearAudit.ranges : nullptr;
            const bool staleHinge = fault=="stale-hinge" && pass==1 && !projection.omitRudder;
            if (projection.omitRudder || staleHinge) {
                tail.prepare(*model,i,staleHinge);
                controlLight.last = nullptr;
                controlLight.upload(tail.control);
            }
            if (staleDepth) controlLight.upload(model->frames[pose-1]);
            if (window.pilot) window.pilot->beginFrame();
            Window::Receipt receipt;
            NSUInteger drawableID = 0;
            unsigned worldDraws = 0, actorDraws = 0, eyeDraws = 0, required = 0;
            // Drop all acquired drawable and command references before
            // waiting. Otherwise an idle layer can withhold a discard callback.
            @autoreleasepool {
                auto drawable = window.acquire();
                auto commands = [host.queue commandBuffer];
                require(commands != nil,"missing command buffer");
                if (!off && (!feed || !feed->retainsDepth())) {
                    worldDraws = host.draw(commands,casters,trial.draw,fault=="swap" ? host.inset : host.map,nil,false,
                                           projection.omitRudder || staleHinge ? &controlLight : nullptr,stationCut);
                    if (actor) actorDraws = host.draw(commands,frame,trial.draw,fault=="swap" ? host.map : host.inset,nil,true,
                                                      staleDepth ? &controlLight : nullptr,controls);
                    if (fault == "omit") trial.draw.inset[2] = 0;
                }
                required=host.mesh.withdrawn ? 0u : sectors ? sector.required : model ? std::max(1u,unsigned(host.mesh.ranges.size())) : off ? 0u : i==12 || i==13 ? 2u : 4u;
                require(direct || (model && off) || (actorDraws == (controls ? controls->size() : paired ? required-1 : (cascade || ground) ? required : actor ? 2u : 0u) &&
                        worldDraws+actorDraws == (stationCut ? stationCut->size() : controls ? required+controls->size() : (cascade || ground) ? 2*required : required)),
                        "missing or duplicate caster draw");
                if (dark) trial.draw.flags[2] = 1;
                if (host.fine) {
                    const auto params=stationTile(trial.draw,model->camera.grid);
                    const auto draws=host.draw(commands,frame,params,host.fineDepth,host.fine);
                    require(draws==required+1,"incomplete station tile");
                    if (rays) {
                        auto blit=[commands blitCommandEncoder];
                        require(blit!=nil,"missing station ray encoder");
                        for (int k=0;k<3;++k) {
                            const unsigned stride=side*(k==2 ? 4 : 16);
                            [blit copyFromTexture:host.masks[k] sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
                                sourceSize:MTLSizeMake(side,side,1) toBuffer:host.rayBuffer destinationOffset:k*side*side*16
                                destinationBytesPerRow:stride destinationBytesPerImage:side*stride];
                        }
                        [blit endEncoding];
                    }
                    if (audit || direct) reportStationTile(model->camera.grid,stamp,draws);
                }
                if (probe && stamp==1) {
                    host.draw(commands,empty,probe->draw,host.camera,
                              visible ? drawable.texture : window.offscreen,actor,&ramps);
                    auto blit = [commands blitCommandEncoder];
                    require(blit != nil,"missing camera probe encoder");
                    [blit copyFromTexture:host.diagnostic sourceSlice:0 sourceLevel:0
                          sourceOrigin:MTLOriginMake(CameraProbe::x,CameraProbe::y,0)
                          sourceSize:MTLSizeMake(CameraProbe::pixels,1,1) toBuffer:host.readback
                          destinationOffset:host.readback.length-CameraProbe::bytes
                          destinationBytesPerRow:CameraProbe::bytes destinationBytesPerImage:CameraProbe::bytes];
                    [blit endEncoding];
                }
                eyeDraws = host.draw(commands,frame,trial.draw,host.camera,
                                               visible ? drawable.texture : window.offscreen,actor);
                if (model && off) require(!worldDraws && !actorDraws && eyeDraws==required+1,"wrong unshadowed Stik draw");
                if (!direct) host.copy(commands,trial,sectors);
                if (audit) {
                    auto blit = [commands blitCommandEncoder];
                    require(blit != nil,"missing color audit encoder");
                    [blit copyFromTexture:window.offscreen sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
                          sourceSize:MTLSizeMake(width,height,1) toBuffer:pixels destinationOffset:0
                          destinationBytesPerRow:width*4 destinationBytesPerImage:colorBytes];
                    [blit endEncoding];
                }
                drawableID = visible ? drawable.drawableID : 0;
                if (visible) {
                    window.finish(false);
                    receipt = window.observe(drawable);
                    [commands presentDrawable:drawable];
                }
                if (visible) window.submit(commands);
                else {
                    [commands commit];
                    [commands waitUntilCompleted];
                    capture.completed();
                    if (commands.status != MTLCommandBufferStatusCompleted)
                        throw std::runtime_error(commands.error.localizedDescription.UTF8String);
                }
            }
            if (host.fine && !directory.empty())
                stik::saveDisplay(directory,stamp,{static_cast<const uint8_t*>(pixels.contents),colorBytes},true);
            if (audit)
                std::cout << "audit=" << stamp << " bytes=" << colorBytes << " bgra_sha256="
                          << sha256({static_cast<const uint8_t*>(pixels.contents),colorBytes}) << '\n';
            if (direct) {
                require(!host.record && !host.diagnostic && !host.readback,"unexpected direct readback");
                if (capture.direct()) {
                    capture.record(stamp,i,view,frame,trial.draw.eye,trial.draw.flags[2],worldDraws,eyeDraws);
                    continue;
                }
                if (!feed->rendered(std::cout,stamp,required,worldDraws,eyeDraws,ground,actorDraws,audit ? colorBytes : 0))
                    throw std::runtime_error("unexpected flight completion stamp");
                if (visible && recover) {
                    for (unsigned retry=0; ; ++retry) {
                        const auto shown=window.feedback(receipt);
                        if (shown.hostSeconds!=0) {
                            window.display.confirm(std::cout,stamp,drawableID,shown);
                            if (window.pilot) feed->armPilot();
                            break;
                        }
                        window.display.discard(std::cout,stamp,drawableID,shown);
                        require(retry<6,"pilot surface did not resume");
                        // Repeat only the eye pass. Keep the accepted operation,
                        // transforms, camera, maps and stamp until confirmation.
                        @autoreleasepool {
                            auto target=window.acquire();
                            auto command=[host.queue commandBuffer];
                            require(command!=nil,"missing retry command buffer");
                            require(host.draw(command,frame,trial.draw,host.camera,target.texture,actor)==eyeDraws,
                                    "changed retry geometry");
                            drawableID=target.drawableID;
                            receipt=window.observe(target);
                            [command presentDrawable:target];
                            window.submit(command);
                        }
                    }
                } else if (visible) window.confirm(stamp,drawableID,receipt,overlap);
                continue;
            }
            if (rays) std::memcpy(gearAudit.rays.data(),host.rayBuffer.contents,stik::GearAudit::rayBytes);
            const float* bytes = static_cast<const float*>(host.readback.contents);
            if (probe && stamp==1) {
                const auto offset = (host.readback.length-CameraProbe::bytes)/sizeof(float);
                eyePlane = probe->classify({bytes+offset,2*CameraProbe::pixels});
                std::cout << "camera_plane=" << (eyePlane==stik::EyePlane::Snapped ? "snapped" : "projected")
                          << " subpixel_bits=8\n";
            }
            std::cout << "submitted=" << stamp << " view=" << view << " world_draws=" << worldDraws
                      << " actor_draws=" << actorDraws;
            if (sectors) {
                sector.compare(view,stamp,bytes+host.diagnosticOffset/4,bytes+host.recordOffset/4);
            } else if (atlas) {
                atlas->check(*model,projection,8,stik::PhaseSnap::FloatUp,{bytes,host.mapPixels});
            } else if (model) {
                // Compare the ideal projection separately from the 1/256 pixel grid hypothesis.
                if (apronPair(mode,view)) fallback.check(view%2,{bytes+host.recordOffset/4,Host::pixels*4});
                const size_t mapPixels = off ? 0 : host.mapPixels;
                stik::compare(*model,pose,projection,stamp,8,{bytes,mapPixels},
                    {bytes+mapPixels,Host::pixels*2},
                    {bytes+mapPixels+Host::pixels*2,Host::pixels*4},directory,
                    paired ? std::span<const float>{bytes+host.actorOffset/4,host.mapPixels} : std::span<const float>{},eyePlane,(mode=="tail" || tailFlight) ? &tail : nullptr);
                if (feed && view+1==views) feed->report(std::cout,stamp,views);
            } else {
                Readback data{};
                for (size_t j=0; j<trial.probes.size(); ++j) {
                    std::copy_n(bytes+128*j,4,data.begin()+8*j);
                    std::copy_n(bytes+128*j+64,2,data.begin()+8*j+4);
                }
                if (fault == "readback") --trial.draw.flags[1];
                if (fault == "depth") data[4] = .5f;
                if (zoom) sweep.compare(trial,data.data(),i,view);
                else if (horizon) lighting.compare(data.data(),stamp);
                else trial.check(frame,data.data(),off,dark);
                capture.record(stamp,i,view,frame,trial.draw.eye,trial.draw.flags[2],worldDraws,eyeDraws);
            }
            if (visible) window.confirm(stamp,drawableID,receipt);
        }
    }
    capture.end(stamp);
    window.finish();
    if (feed) feed->controller().finish();
    std::cout << ((gear || tailFlight) ? "MEASURED " : "PASS ") << stamp << " submissions, "
              << (visible ? "Metal presentation callbacks verified" : "offscreen, display unmeasured") << '\n';
}
} // namespace

int main(int argc, char** argv) {
    @autoreleasepool {
        try {
            if (argc < 3 || argc > 5) return 2;
            std::string_view option = argc >= 4 ? argv[3] : "";
            Samples capture(option,argv[2]);
            require(!capture.headless(),"explicit offscreen switch is Vulkan only");
            const auto fault = option.starts_with("--fault=") ? option.substr(8) : ""sv;
            const auto gearFrames = gearDirectory(argv[2],option);
            const auto output = option.starts_with("--frames=") ? option.substr(9) : gearFrames;
            const auto pilot = option.starts_with("--pilot") ? option : ""sv;
            if (argc==5 && (pilot.empty() || !*argv[4])) return 2;
            const bool overlap = option=="--overlap";
            const bool recover = !pilot.empty() || option=="--resume-window";
            const bool rays = option=="--audit-rays";
            const bool gear = rays || option=="--audit-gear" || !gearFrames.empty();
            const bool tailFlight = (option=="--audit-tail" || option=="--audit-tail-stale");
            const bool audit = gear || tailFlight || capture.audit() || option=="--audit" || option=="--audit-direct" ||
                               ((stationAA(argv[2]) || detailMode(argv[2])) && !output.empty());
            const bool direct = capture.direct() || recover || overlap || option=="--present" || option=="--color-only" || option=="--audit-direct";
            if (argc == 4 && !capture && !direct && !audit && option != "--window" && fault.empty() && output.empty()) return 2;
            run(argv[1],argv[2],option=="--audit-tail-stale" ? "stale-hinge"sv : fault,recover || overlap || option=="--window" || option=="--present",
                output,direct,overlap,audit,pilot,recover,argc==5 ? argv[4] : "",capture,gear,tailFlight,rays);
            return 0;
        } catch (const std::exception& e) {
            std::cerr << "\nFAIL " << e.what() << '\n';
            return 1;
        }
    }
}
