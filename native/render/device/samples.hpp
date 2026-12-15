#pragma once
// VQ-04b-S11. One-slot shelter diagnostics. Intervals include the GPU wait.
// Only separate audit processes copy the final display image.
#include "extent.hpp"
#include "tape_io.hpp"
#include <algorithm>
#include <charconv>
#include <chrono>
#include <iostream>
#include <stdexcept>
#include <string_view>

namespace shadows::lab {
class Samples {
    using Clock = std::chrono::steady_clock;
    unsigned warmup = 0, measured = 0;
    std::string_view plan, session, mode, route;
    bool offscreen = false;
    Clock::time_point origin{}, start{}, finish{};
    Clock::time_point acquireStart{}, acquireEnd{}, presentStart{}, presentEnd{};

    static unsigned cycles(std::string_view text) {
        unsigned value = 0;
        auto end = text.data()+text.size();
        const auto result = std::from_chars(text.data(),end,value);
        if (result.ec!=std::errc{} || result.ptr!=end || !value || value>4096)
            throw std::runtime_error("expected 1 to 4096 complete shelter cycles");
        return value;
    }
    static std::string_view take(std::string_view& args) {
        const auto comma = args.find(',');
        if (comma==args.npos) throw std::runtime_error("incomplete sample request");
        auto field = args.substr(0,comma);
        args.remove_prefix(comma+1);
        return field;
    }
    static std::string hex(std::string_view text) {
        if (text.empty()) throw std::runtime_error("missing device identity");
        std::string result;
        for (unsigned char c : text) {
            constexpr char digits[] = "0123456789abcdef";
            result += digits[c>>4];
            result += digits[c&15];
        }
        return result;
    }

public:
    Samples() = default;
    Samples(std::string_view option, std::string_view selected) : mode(selected) {
        const auto equals = option.find('=');
        if (equals==option.npos) return;
        auto flag = option.substr(0,equals);
        if (flag.ends_with("-offscreen")) {
            flag.remove_suffix(10);
            offscreen = true;
        }
        if (flag=="--direct-samples") route = "direct";
        else if (flag=="--timing-samples") route = "timing";
        else if (flag=="--audit-direct") route = "audit-direct";
        else if (flag=="--audit-checked") route = "audit-checked";
        else if (offscreen) throw std::runtime_error("offscreen requires direct sampling or audit");
        else if (flag!="--samples") return;
        if (mode!="off" && mode!="hard" && mode!="pcf")
            throw std::runtime_error("sampling requires shelter off, hard or pcf");
        option.remove_prefix(equals+1);
        if (audit()) measured = 1;
        else {
            warmup = cycles(take(option));
            measured = cycles(take(option));
        }
        plan = take(option);
        session = option;
        constexpr auto digits = "0123456789abcdef";
        if (plan.size()!=64 || session.size()!=32 || plan.find_first_not_of(digits)!=plan.npos ||
            session.find_first_not_of(digits)!=session.npos)
            throw std::runtime_error("invalid sample identity");
    }
    explicit operator bool() const { return measured!=0; }
    bool audit() const { return route.starts_with("audit-"); }
    bool timing() const { return route=="timing"; }
    bool headless() const { return offscreen; }
    bool direct() const { return route=="direct" || route=="audit-direct" || timing(); }
    unsigned repetitions() const { return measured ? warmup+measured : 1; }

    void identify(std::string_view backend, std::string_view device, std::string_view driver,
                  std::string_view shaders, std::string_view fragment, const Tape& tape,
                  std::string_view format, unsigned images=0) {
        if (tape.frames.size()!=16) throw std::runtime_error("invalid shelter length");
        std::cout << "SHELTER1 " << plan << ' ' << session << ' ' << backend << ' '
                  << hex(device) << ' ' << hex(driver) << ' ' << outputWidth << ' ' << outputHeight
                  << ' ' << shaders << ' ' << sha256(encode_tape(tape)) << ' ' << mode
                  << ' ' << fragment << ' ' << warmup << ' ' << measured;
        if (!route.empty()) std::cout << ' ' << route << ' ' << format << ' ' << images;
        std::cout << '\n';
        origin = Clock::now();
    }
    void begin() { if (measured) start = Clock::now(); }
    // Host calls can block on FIFO presentation independently of GPU work.
    void acquiring() { if (direct() && !audit()) acquireStart = Clock::now(); }
    void acquired() { if (direct() && !audit()) acquireEnd = Clock::now(); }
    void presenting() { if (direct() && !audit()) presentStart = Clock::now(); }
    void presented() { if (direct() && !audit()) presentEnd = Clock::now(); }
    void completed() { if (measured) finish = Clock::now(); }

    void record(unsigned stamp, unsigned index, unsigned view, const Frame& frame,
                 const float (&eye)[4], unsigned filter, unsigned depthDraws, unsigned eyeDraws) const {
        if (!measured) return;
        const auto casts = std::count_if(frame.triangles.begin(),frame.triangles.end(),
                                        [](const Triangle& t) { return t.casts; });
        if (filter!=(mode=="pcf") || depthDraws!=(mode=="off" ? 0 : casts) || eyeDraws!=frame.triangles.size() || !eyeDraws)
            throw std::runtime_error("incomplete sample draws");
        auto ns = [&](auto t) { return std::chrono::duration_cast<std::chrono::nanoseconds>(t-origin).count(); };
        std::cout << "SHELTER1_ROW " << (stamp<=19*warmup ? "W " : "M ") << stamp << ' ' << index << ' ' << view << ' '
                  << sha256(encode_tape(Tape{{frame}})) << ' '
                  << sha256({reinterpret_cast<const std::uint8_t*>(eye),sizeof(eye)}) << ' '
                  << filter << ' ' << depthDraws << ' ' << eyeDraws << ' ' << ns(start) << ' ' << ns(finish);
        if (acquireStart!=Clock::time_point{})
            std::cout << ' ' << ns(acquireStart) << ' ' << ns(acquireEnd) << ' ' << ns(presentStart) << ' ' << ns(presentEnd);
        std::cout << '\n';
    }
    void end(unsigned stamp) const {
        if (!measured) return;
        if (stamp!=19*repetitions()) throw std::runtime_error("incomplete sample window");
        std::cout << "SHELTER1_END " << stamp << '\n';
    }
};
} // namespace shadows::lab
