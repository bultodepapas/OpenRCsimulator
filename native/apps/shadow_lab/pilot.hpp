#pragma once
#include "session_clock.hpp"
#include <chrono>
#include <cstdint>
#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <string>
#include <string_view>

#ifdef _WIN32
#include "windows_pilot.hpp"
#else
#include "posix_pilot.hpp"
#endif

namespace shadows::lab {
// Only the focused lab window owns this channel. The separate clocked
// producer samples a complete key set at each tick, including after release.
class Pilot {
public:
    enum Key { Left, Right, Up, Down, A, D, S, W, Start, Pause, Reset, Quit, Standard, Wide, High, WideHigh, Save, Restore };
    Pilot() = default;
    Pilot(const Pilot&) = delete;
    Pilot& operator=(const Pilot&) = delete;
private:
    unsigned mask = 0;
    bool flying = false, paused = false, failed = false, readyForKeys = false;
    // Only articulated transfers retain propeller and wheel phase on
    // restore. The checkpoint itself belongs to the producer across resets.
    bool checkpoints = false, saved = false;
    std::uint64_t sequence = 0;

    using Clock = session::Clock;
    Clock::time_point frameLimit = Clock::time_point::max();
    PilotProcess process;
    Clock::time_point deadline = Clock::time_point::max(), heartbeat{};
    bool muted = false, tracing = false, rehearsal = false;
    std::chrono::seconds shutdownLimit{3};
    std::uint64_t expected = 0;
    std::uint64_t poseTime = 0;
    void stop() {
        process.stop();
        flying = false;
        mask = 0;
        deadline = Clock::now()+shutdownLimit;
    }
    // Suppress telemetry once a slow reader can no longer accept it.
    // Do not change status flags on an inherited descriptor.
    void checkLog() {
        if (!muted && !process.logReady()) {
            muted = true;
            std::cout.setstate(std::ios::failbit);
        }
    }
    static std::uint64_t monotonicNs() {
#ifdef _WIN32
        return std::chrono::duration_cast<std::chrono::nanoseconds>(Clock::now().time_since_epoch()).count();
#else
        timespec now{};
        if (clock_gettime(CLOCK_MONOTONIC,&now)!=0)
            throw std::runtime_error("missing pilot clock");
        return std::uint64_t(now.tv_sec)*1000000000+now.tv_nsec;
#endif
    }
    void send(const std::string& command) {
        if (!process.open()) return;
        const auto ns = monotonicNs();
        const auto line = std::to_string(ns)+" "+
            (command=="poll" ? "" : std::to_string(++sequence)+" ")+command+"\n";
        if (!process.write(line)) {
            process.abort();
            failed = true;
            stop();
            return;
        }
        heartbeat = Clock::now()+std::chrono::milliseconds(100);
        if (command=="poll") return;
        checkLog();
        std::cout << "pilot_input=" << sequence << " dispatch_ns=" << ns << " command=" << command << std::endl;
    }
public:
    void start(std::string_view option, std::string_view recording = {}) {
        const auto equal = option.find('=');
        auto mode = option.substr(0,equal);
        rehearsal = mode=="--pilot-rehearsal";
        if (rehearsal) {
            if (recording.empty()) throw std::runtime_error("pilot rehearsal requires a journal");
            mode="--pilot-east-articulated-trace";
        }
        const bool trace = mode.ends_with("-trace");
        if (trace) mode.remove_suffix(6);
        std::string transfer;
        if (mode.ends_with("-impact")) transfer = "--impact";
        else if (mode.ends_with("-breakup")) transfer = "--breakup";
        else if (mode.ends_with("-crossing")) transfer = "--crossing";
        else if (mode.ends_with("-articulated")) transfer = "--articulated";
        if (!transfer.empty()) mode.remove_suffix(transfer.size()-1);
        std::string profile = mode=="--pilot-east" ? "--final-east" : mode=="--pilot-west" ? "--final-west" :
                              mode=="--pilot-club" ? "--club" : mode=="--pilot" ? "--soft" : "";
        if (process.active() || profile.empty() || equal==option.npos)
            throw std::runtime_error("expected --pilot[-east|-west|-club][-impact|-breakup|-crossing|-articulated][-trace]=absolute-producer-path");
        std::string journal;
        if (!recording.empty()) {
            if (!recording.starts_with("--journal="))
                throw std::runtime_error("expected --journal=absolute-path");
            journal = recording.substr(10);
            const std::filesystem::path path(journal);
            if (!path.is_absolute() || !path.has_filename() || journal.find('"')!=journal.npos)
                throw std::runtime_error("expected absolute path to a new pilot journal");
        }
        process.start(std::string(option.substr(equal+1)),profile,trace,transfer,journal);
        tracing = trace;
        // Only the final drain carries the complete multi-minute trace.
        if (trace && profile=="--club") shutdownLimit=std::chrono::seconds(15);
        checkLog();
        if (profile=="--club" && (trace || !journal.empty()))
            std::cout << "Club recording: 65536 decisions including resets, under 273 active seconds. "
                         "Quit with Q to seal the session.\n";
        checkpoints = transfer=="--articulated";
        saved = false;
        deadline = Clock::now()+std::chrono::seconds(5);
        if (rehearsal) std::cout << "pilot_source=scripted" << std::endl;
        std::cout << "pilot=sport P=start/resume arrows=roll/pitch A/D=yaw S/W=throttle "
                     "Escape=pause 1/2/3/4=standard/wide/high/both while paused "
                  << (checkpoints ? "5=save 6=restore " : "") << "R=reset Q=quit" << std::endl;
    }
    const char* title() const {
        if (rehearsal) return "OpenRC Stik | Scripted recovery | Q quit";
        return checkpoints ? "OpenRC Stik | P start | Esc pause | 5 save | 6 restore | R reset | Q quit" :
                             "OpenRC Stik | P start | Esc pause | R reset | Q quit";
    }
    void pollWindow(bool started = true) {
        if (!process.active()) return;
        if (started && process.open()) deadline = Clock::time_point::max();
        if (failed || Clock::now()>deadline) throw std::runtime_error("pilot channel stalled");
        if (readyForKeys && Clock::now()>=frameLimit) {
            key(Pause,true);
            readyForKeys=false;
            std::cout << "pilot_hold=display_wait" << std::endl;
        }
        if (flying && Clock::now()>=heartbeat) send("poll");
        checkLog();
    }
    void finish() {
        if (!process.active()) return;
        const bool requested = !process.open();
        stop();
        if (!process.finish(requested) || failed || !requested)
            throw std::runtime_error("keyboard flight ended unexpectedly");
        if (muted) std::cerr << "incomplete pilot telemetry\n";
    }
    // Only platform keyboard callbacks enter here. Focus loss, stalls
    // and the rehearsal also call key(), but are not window key events.
    void windowKey(Key button, bool down) {
        const auto before=sequence;
        const auto arrived=tracing ? monotonicNs() : 0;
        key(button,down);
        if (tracing && before!=sequence && !failed) {
            checkLog();
            std::cout << "window_key=" << unsigned(button) << " down=" << down
                      << " event_ns=" << arrived << " first_input=" << before+1
                      << " last_input=" << sequence << std::endl;
        }
    }
    void key(Key key, bool down) {
        if (!process.open() || (!readyForKeys && key!=Quit)) return;
        if (key<=W) {
            const unsigned bit = 1u<<key;
            if (!flying || bool(mask & bit)==down) return;
            mask ^= bit;
            send("keys "+std::to_string(mask));
        } else if (down) {
            if (key==Quit) stop();
            if (key==Start && !flying) {
                paused = false;
                flying = true;
                send("resume");
                send("keys 0");
            }
            if (key==Reset || (key==Pause && flying)) {
                mask = 0;
                flying = false;
                paused = key==Pause;
                send(key==Reset ? "reset" : "pause");
            }
            if (key==Save && checkpoints && paused) {
                send("save");
                saved = true;
            }
            // Reset leaves the producer idle and the saved state intact.
            // A restore always enters pause with a fresh control set.
            if (key==Restore && saved && !flying) {
                send("restore");
                paused = true;
                mask = 0;
            }
            if (paused && key>=Standard && key<=WideHigh) {
                constexpr const char* commands[]{"redraw","redraw wide","redraw high","redraw wide-high"};
                send(commands[key-Standard]);
            }
        }
    }
    bool enabled() const { return process.active(); }
    // Mark the accepted pose after decoding and before recording any GPU
    // commands. Completion here is a viewer receipt, not display feedback.
    void poseReady() {
        if (tracing) poseTime=monotonicNs();
    }
    void reportFrame(std::ostream& out, unsigned stamp) {
        if (!tracing) return;
        const auto done=monotonicNs();
        if (!poseTime || done<poseTime) throw std::runtime_error("missing pilot pose time");
        checkLog();
        out << "pilot_frame=" << stamp << " ready_ns=" << poseTime << " receipt_ns=" << done << '\n';
        poseTime=0;
    }
    auto input() const { return process.input(); }
    // A responsive event pump alone cannot prove that the image is moving.
    // A retry belongs to the pending frame and cannot extend this limit.
    void beginFrame() { frameLimit=Clock::now()+std::chrono::milliseconds(350); }
    void arm() { frameLimit=Clock::time_point::max(); readyForKeys=true; }
    // Drive only this diagnostic channel. Never inject OS events or assume
    // that a queued command has reached a rendered frame. Old in-flight
    // poses can still arrive after pause, start or reset.
    void afterFrame(std::uint64_t request, unsigned wreckFrame) {
        arm();
        if (!rehearsal || !process.open()) return;
        if (sequence!=expected) throw std::runtime_error("pilot rehearsal interrupted");
        if (request!=expected && !(request==11 && expected==12)) return;
        auto press=[&](Key button){ key(button,true); };
        switch (request) {
        case 0: press(Start); press(Up); break;
        case 3:
            if (!wreckFrame) return;
            press(Pause); press(Save); press(Wide); break;
        case 6: case 9: case 18: press(Standard); break;
        case 7: case 11: case 19: case 23: press(Reset); break;
        case 8: case 20: press(Restore); break;
        case 10: case 13: case 21: press(Start); break;
        case 15: press(Pause); press(Save); press(Wide); break;
        case 24: press(Quit); break;
        default: throw std::runtime_error("unexpected pilot rehearsal response");
        }
        expected=sequence;
    }
};
} // namespace shadows::lab
