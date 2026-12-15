#pragma once
// VQ-04b-S11. One-slot shelter diagnostics. Intervals include the GPU wait
// and encoded copies. Validation, inspection of pixels and logging follow it.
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
    std::string_view plan, session, mode;
    Clock::time_point origin{}, start{}, finish{};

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
        if (!option.starts_with("--samples=")) return;
        if (mode!="off" && mode!="hard" && mode!="pcf")
            throw std::runtime_error("sampling requires shelter off, hard or pcf");
        option.remove_prefix(10);
        warmup = cycles(take(option));
        measured = cycles(take(option));
        plan = take(option);
        session = option;
        constexpr auto digits = "0123456789abcdef";
        if (plan.size()!=64 || session.size()!=32 || plan.find_first_not_of(digits)!=plan.npos ||
            session.find_first_not_of(digits)!=session.npos)
            throw std::runtime_error("invalid sample identity");
    }
    explicit operator bool() const { return measured!=0; }
    unsigned repetitions() const { return measured ? warmup+measured : 1; }

    void identify(std::string_view backend, std::string_view device, std::string_view driver,
                  std::string_view shaders, std::string_view fragment, const Tape& tape) {
        if (tape.frames.size()!=16) throw std::runtime_error("invalid shelter length");
        std::cout << "SHELTER1 " << plan << ' ' << session << ' ' << backend << ' '
                  << hex(device) << ' ' << hex(driver) << ' ' << outputWidth << ' ' << outputHeight
                  << ' ' << shaders << ' ' << sha256(encode_tape(tape)) << ' ' << mode
                  << ' ' << fragment << ' ' << warmup << ' ' << measured << '\n';
        origin = Clock::now();
    }
    void begin() { if (measured) start = Clock::now(); }
    void completed() { if (measured) finish = Clock::now(); }

    void checked(unsigned stamp, unsigned index, unsigned view, const Frame& frame,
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
                  << filter << ' ' << depthDraws << ' ' << eyeDraws << ' ' << ns(start) << ' ' << ns(finish) << '\n';
    }
    void end(unsigned stamp) const {
        if (!measured) return;
        if (stamp!=19*repetitions()) throw std::runtime_error("incomplete sample window");
        std::cout << "SHELTER1_END " << stamp << '\n';
    }
};
} // namespace shadows::lab
