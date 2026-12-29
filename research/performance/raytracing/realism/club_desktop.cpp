// C.2 Windows diagnostic. Read only the Club marker row from the foreground
// 1080p client. No image is saved. Desktop updates are not panel scan-out.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <dxgi1_2.h>
#include <wrl/client.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <initializer_list>
#include <stdexcept>

using Microsoft::WRL::ComPtr;

static void check(HRESULT hr, const char *where) {
    if (FAILED(hr)) {
        std::fprintf(stderr, "%s failed with HRESULT %08lx\n", where, static_cast<unsigned long>(hr));
        throw std::runtime_error("Desktop capture failed");
    }
}

static bool client(DWORD pid, POINT &origin) {
    HWND window = GetForegroundWindow();
    DWORD owner = 0;
    RECT rect{};
    GetWindowThreadProcessId(window, &owner);
    if (owner != pid || IsIconic(window) || !GetClientRect(window, &rect) ||
            rect.right != 1920 || rect.bottom != 1080) {
        return false;
    }
    origin = {0, 0};
    if (!ClientToScreen(window, &origin)) {
        return false;
    }
    for (POINT point : {POINT{32, 36}, POINT{319, 36}, POINT{960, 540}, POINT{1890, 1050}}) {
        point.x += origin.x;
        point.y += origin.y;
        if (WindowFromPoint(point) != window) {
            return false;
        }
    }
    return true;
}

static bool decode(const uint8_t *pixels, unsigned &tag, unsigned &number) {
    unsigned words[3]{};
    for (int i = 0; i < 72; ++i) {
        // Two centre pixels of each four-pixel cell must agree.
        const uint8_t *cell = pixels + i * 16 + 4;
        bool white = cell[0] > 127;
        for (int channel : {0, 1, 2, 4, 5, 6}) {
            if (white ? cell[channel] < 192 : cell[channel] > 63) {
                return false;
            }
        }
        int word = i < 8 ? 0 : (i < 40 ? 1 : 2);
        int shift = i - (word == 0 ? 0 : (word == 1 ? 8 : 40));
        words[word] |= unsigned(white) << shift;
    }
    tag = words[1];
    number = words[2] & 0xffff;
    return words[0] == 0xd3 && number != 0 && (number ^ (words[2] >> 16)) == 0xffff;
}

static int observe(DWORD pid, HANDLE process) {
    ComPtr<ID3D11Device> device;
    ComPtr<ID3D11DeviceContext> context;
    check(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, nullptr, 0,
            D3D11_SDK_VERSION, &device, nullptr, &context), "D3D11CreateDevice");
    ComPtr<IDXGIDevice> dxgi;
    ComPtr<IDXGIAdapter> adapter;
    ComPtr<IDXGIOutput> output;
    ComPtr<IDXGIOutput1> screen;
    check(device.As(&dxgi), "DXGI device");
    check(dxgi->GetAdapter(&adapter), "adapter");
    check(adapter->EnumOutputs(0, &output), "primary output");
    check(output.As(&screen), "DXGI output");
    DXGI_OUTPUT_DESC desc{};
    check(screen->GetDesc(&desc), "screen bounds");
    RECT bounds = desc.DesktopCoordinates;
    if (desc.Rotation != DXGI_MODE_ROTATION_IDENTITY || bounds.left || bounds.top) {
        throw std::runtime_error("Use an unrotated primary monitor");
    }
    D3D11_TEXTURE2D_DESC row{};
    row.Width = 288;
    row.Height = row.MipLevels = row.ArraySize = row.SampleDesc.Count = 1;
    row.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    row.Usage = D3D11_USAGE_STAGING;
    row.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    ComPtr<ID3D11Texture2D> stripe;
    check(device->CreateTexture2D(&row, nullptr, &stripe), "marker staging");
    LARGE_INTEGER frequency{};
    QueryPerformanceFrequency(&frequency);
    std::printf("pid,hz,qpc,updates,tag,draw\n");
    ComPtr<IDXGIOutputDuplication> desktop;
    bool started = false;
    unsigned images = 0;
    ULONGLONG deadline = GetTickCount64() + 150000;
    while (GetTickCount64() < deadline && WaitForSingleObject(process, 0) == WAIT_TIMEOUT) {
        POINT pos{};
        if (!client(pid, pos) || pos.x < 0 || pos.y < 0 || pos.x + 1920 > bounds.right || pos.y + 1080 > bounds.bottom) {
            if (started) break;
            Sleep(40);
            continue;
        }
        if (!desktop) check(screen->DuplicateOutput(device.Get(), &desktop), "DuplicateOutput");
        DXGI_OUTDUPL_FRAME_INFO info{};
        ComPtr<IDXGIResource> frame;
        HRESULT hr = desktop->AcquireNextFrame(100, &info, &frame);
        if (hr == DXGI_ERROR_WAIT_TIMEOUT) continue;
        check(hr, "AcquireNextFrame");
        if (!info.LastPresentTime.QuadPart) {
            check(desktop->ReleaseFrame(), "pointer release");
            continue;
        }
        ++images;
        POINT verified{};
        if (!client(pid, verified) || pos.x != verified.x || pos.y != verified.y) {
            desktop->ReleaseFrame();
            if (started) break;
            continue;
        }
        ComPtr<ID3D11Texture2D> texture;
        check(frame.As(&texture), "desktop texture");
        UINT x = pos.x + 32, y = pos.y + 36;
        D3D11_BOX box{x, y, 0, x + row.Width, y + 1, 1};
        context->CopySubresourceRegion(stripe.Get(), 0, 0, 0, 0, texture.Get(), 0, &box);
        D3D11_MAPPED_SUBRESOURCE mapped{};
        check(context->Map(stripe.Get(), 0, D3D11_MAP_READ, 0, &mapped), "marker map");
        unsigned tag, number;
        bool valid = decode(static_cast<const uint8_t *>(mapped.pData), tag, number);
        context->Unmap(stripe.Get(), 0);
        check(desktop->ReleaseFrame(), "ReleaseFrame");
        if (!valid) {
            if (started) break;
            continue;
        }
        started = true;
        std::printf("%lu,%lld,%lld,%u,%u,%u\n", pid, frequency.QuadPart, info.LastPresentTime.QuadPart,
                info.AccumulatedFrames, tag, number);
    }
    if (!started) {
        std::fprintf(stderr, "%s\n", !desktop ? "No unobstructed foreground 1080p client" :
                images == 0 ? "No DXGI desktop image updates" : "No readable Club marker");
        return 2;
    }
    return 0;
}

int main(int argc, char **argv) {
    if (argc != 2 || !SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) return 1;
    char *end = nullptr;
    DWORD pid = std::strtoul(argv[1], &end, 10);
    if (!pid || *end) return 1;
    HANDLE process = OpenProcess(SYNCHRONIZE, FALSE, pid);
    if (!process) return 1;
    int code = 1;
    try {
        code = observe(pid, process);
    } catch (const std::exception &error) {
        std::fprintf(stderr, "%s\n", error.what());
    }
    CloseHandle(process);
    return code;
}
