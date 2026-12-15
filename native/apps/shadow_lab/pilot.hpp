#pragma once
#include <chrono>
#include <cstdint>
#include <iostream>
#include <stdexcept>
#include <string>
#include <string_view>

#if defined(__unix__) || defined(__APPLE__)
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <poll.h>
#include <spawn.h>
#include <sys/wait.h>
#include <thread>
#include <time.h>
#include <unistd.h>
extern char **environ;
#endif

namespace shadows::lab {
// Only the focused lab window owns this channel. The separate clocked
// producer samples a complete key set at each tick, including after release.
class Pilot {
public:
    enum Key { Left, Right, Up, Down, A, D, S, W, Start, Pause, Reset, Quit };
    Pilot() = default;
    Pilot(const Pilot&) = delete;
    Pilot& operator=(const Pilot&) = delete;
private:
    unsigned mask = 0;
    bool flying = false, failed = false, readyForKeys = false;
    std::uint64_t sequence = 0;
    int output = -1, poses = 0;
    using Clock = std::chrono::steady_clock;
    Clock::time_point frameLimit = Clock::time_point::max();
#if defined(__unix__) || defined(__APPLE__)
    pid_t child = -1;
    Clock::time_point deadline = Clock::time_point::max(), heartbeat{};
    bool muted = false;
    struct Pipe {
        int ends[2];
        Pipe() {
            if (pipe(ends)) throw std::runtime_error("cannot open pilot pipe");
        }
        ~Pipe() { for (int fd : ends) if (fd>=0) close(fd); }
        int take(unsigned index) { int fd=ends[index]; ends[index]=-1; return fd; }
    };
    void stop() {
        if (output>=0) close(output);
        output = -1;
        flying = false;
        mask = 0;
        deadline = Clock::now()+std::chrono::seconds(3);
    }
    // Suppress telemetry once a slow reader can no longer accept it.
    // Do not change status flags on an inherited descriptor.
    void checkLog() {
        pollfd fd{STDOUT_FILENO,POLLOUT,0};
        if (!muted && (poll(&fd,1,0)!=1 || !(fd.revents&POLLOUT))) {
            muted = true;
            std::cout.setstate(std::ios::failbit);
        }
    }
    void send(const std::string& command) {
        if (output<0) return;
        timespec now{};
        const bool stamped = clock_gettime(CLOCK_MONOTONIC,&now)==0;
        const auto ns = std::uint64_t(now.tv_sec)*1000000000+now.tv_nsec;
        const auto line = std::to_string(ns)+" "+
            (command=="poll" ? "" : std::to_string(++sequence)+" ")+command+"\n";
        ssize_t n;
        do n = stamped ? write(output,line.data(),line.size()) : -1; while (stamped && n<0 && errno==EINTR);
        if (n!=ssize_t(line.size())) {
            failed = true;
            kill(child,SIGKILL); // Cancel queued presses as well as the held keys.
            stop();
            return;
        }
        heartbeat = Clock::now()+std::chrono::milliseconds(100);
        if (command=="poll") return;
        checkLog();
        std::cout << "pilot_input=" << sequence << " dispatch_ns=" << ns << " command=" << command << std::endl;
    }
    int reap(bool graceful) {
        int status{};
        for (;;) {
            const auto result = waitpid(child,&status,WNOHANG);
            if (result==child || (result<0 && errno!=EINTR)) {
                child = -1;
                return result<0 ? -1 : status;
            }
            if (!graceful || Clock::now()>=deadline) break;
            std::this_thread::sleep_for(std::chrono::milliseconds(5));
        }
        kill(child,SIGKILL);
        while (waitpid(child,nullptr,0)<0 && errno==EINTR) {}
        child = -1;
        return -1;
    }
public:
    ~Pilot() {
        stop();
        if (child>0) {
            close(poses);
            // Initialization or presentation failed before the normal EOF.
            reap(false);
        }
    }
    void start(std::string_view option) {
        const auto equal = option.find('=');
        auto mode = option.substr(0,equal);
        const bool trace = mode.ends_with("-trace");
        if (trace) mode.remove_suffix(6);
        std::string profile = mode=="--pilot-east" ? "--final-east" : mode=="--pilot-west" ? "--final-west" :
                              mode=="--pilot" ? "--soft" : "";
        if (profile.empty() || equal==option.npos || !option.substr(equal+1).starts_with("/") ||
            fcntl(STDIN_FILENO,F_GETFD)<0 || fcntl(STDOUT_FILENO,F_GETFD)<0 || fcntl(STDERR_FILENO,F_GETFD)<0)
            throw std::runtime_error("expected --pilot[-east|-west][-trace]=/absolute/path/to/stik_stream and open stdio");
        std::string program(option.substr(equal+1)), keys("--keyboard"), live("--pilot-view");
        std::string audit("--incidents");
        char* args[]{program.data(),profile.data(),keys.data(),trace ? audit.data() : live.data(),
                     trace ? live.data() : nullptr,nullptr};
        Pipe commands, frames;
        posix_spawn_file_actions_t actions;
        if (posix_spawn_file_actions_init(&actions)) throw std::runtime_error("pilot spawn init failed");
        const bool ready = !posix_spawn_file_actions_adddup2(&actions,commands.ends[0],STDIN_FILENO) &&
            !posix_spawn_file_actions_adddup2(&actions,frames.ends[1],STDOUT_FILENO) &&
            !posix_spawn_file_actions_addclose(&actions,commands.ends[0]) &&
            !posix_spawn_file_actions_addclose(&actions,commands.ends[1]) &&
            !posix_spawn_file_actions_addclose(&actions,frames.ends[0]) &&
            !posix_spawn_file_actions_addclose(&actions,frames.ends[1]);
        pid_t pid = -1;
        const bool ok = ready && !posix_spawn(&pid,args[0],&actions,nullptr,args,environ);
        posix_spawn_file_actions_destroy(&actions);
        if (!ok) throw std::runtime_error("cannot launch keyboard flight owner");
        child = pid;
        output = commands.take(1);
        poses = frames.take(0);
        if (std::signal(SIGPIPE,SIG_IGN)==SIG_ERR || fcntl(output,F_SETFL,O_NONBLOCK)<0)
            throw std::runtime_error("cannot configure pilot pipe");
        deadline = Clock::now()+std::chrono::seconds(5);
        checkLog();
        std::cout << "pilot=sport P=start/resume arrows=roll/pitch A/D=yaw S/W=throttle "
                     "Escape=pause R=reset Q=quit" << std::endl;
    }
    void pollWindow(bool started = true) {
        if (child<0) return;
        if (started && output>=0) deadline = Clock::time_point::max();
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
        if (child<0) return;
        const bool requested = output<0;
        stop();
        close(poses);
        const int status = reap(requested);
        if (failed || !requested || status<0 || !WIFEXITED(status) || WEXITSTATUS(status))
            throw std::runtime_error("keyboard flight ended unexpectedly");
        if (muted) std::cerr << "incomplete pilot telemetry\n";
    }
    void key(Key key, bool down) {
        if (output<0 || (!readyForKeys && key!=Quit)) return;
        if (key<=W) {
            const unsigned bit = 1u<<key;
            if (!flying || bool(mask & bit)==down) return;
            mask ^= bit;
            send("keys "+std::to_string(mask));
        } else if (down) {
            if (key==Quit) stop();
            if (key==Start && !flying) {
                flying = true;
                send("resume");
                send("keys 0");
            }
            if (key==Reset || (key==Pause && flying)) {
                mask = 0;
                flying = false;
                send(key==Reset ? "reset" : "pause");
            }
        }
    }
#else
public:
    void start(std::string_view) { throw std::runtime_error("keyboard flight requires POSIX"); }
    void pollWindow(bool = true) {}
    void finish() {}
    void key(Key, bool) {}
#endif
    bool enabled() const { return poses!=0; }
    // A responsive event pump alone cannot prove that the image is moving.
    // A retry belongs to the pending frame and cannot extend this limit.
    void beginFrame() { frameLimit=Clock::now()+std::chrono::milliseconds(350); }
    void arm() { frameLimit=Clock::time_point::max(); readyForKeys=true; }
    int input() const { return poses; }
};
} // namespace shadows::lab
