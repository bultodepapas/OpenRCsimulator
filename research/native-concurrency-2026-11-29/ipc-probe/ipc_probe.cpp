#include <algorithm>
#include <array>
#include <cerrno>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <stdexcept>
#include <sys/resource.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <vector>

constexpr std::array<uint32_t,4> sizes{64,1024,16384,65536};
constexpr unsigned warmup = 25, count = 200, runs = 5;
volatile sig_atomic_t expired = 0;
void on_timeout(int) { expired = 1; }

long long now() {
    timespec t{};
    if (clock_gettime(CLOCK_MONOTONIC,&t)) throw std::runtime_error("clock");
    return static_cast<long long>(t.tv_sec)*1000000000 + t.tv_nsec;
}

void transfer(int fd, void* buffer, size_t len, bool writing) {
    auto* bytes = static_cast<unsigned char*>(buffer);
    while (len) {
        if (expired) throw std::runtime_error("deadline");
        ssize_t n = writing ? write(fd,bytes,len) : read(fd,bytes,len);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) throw std::runtime_error(n == 0 ? "short frame/EOF" : strerror(errno));
        bytes += n;
        len -= static_cast<size_t>(n);
    }
}
void send(int fd, void* p, size_t n) { transfer(fd,p,n,true); }
void receive(int fd, void* p, size_t n) { transfer(fd,p,n,false); }

void echo_child() {
    std::array<unsigned char,sizes.back()> payload{};
    uint8_t ready = 0x52;
    send(STDOUT_FILENO,&ready,1);
    while (true) {
        uint32_t n;
        receive(STDIN_FILENO,&n,sizeof n);
        if (!n) return;
        if (n > payload.size()) throw std::runtime_error("frame limit");
        receive(STDIN_FILENO,payload.data(),n);
        send(STDOUT_FILENO,&n,sizeof n);
        send(STDOUT_FILENO,payload.data(),n);
    }
}

struct Session {
    int in[2] = {-1,-1}, out[2] = {-1,-1};
    pid_t pid = -1;
    std::array<std::vector<long long>,4> samples;
    long long startup_ns{}, shutdown_ns{};
    int capacity{};
    rusage usage{};
    static void release(int& fd) { if (fd >= 0) { close(fd); fd = -1; } }
    ~Session() {
        for (int& fd: in) release(fd);
        for (int& fd: out) release(fd);
        if (pid > 0) {
            kill(pid,SIGKILL);
            while (waitpid(pid,nullptr,0) < 0 && errno == EINTR) {}
        }
        itimerval off{};
        setitimer(ITIMER_REAL,&off,nullptr);
    }
    void run(unsigned index) {
        expired = 0;
        itimerval deadline{};
        deadline.it_value.tv_sec = 15;
        deadline.it_interval.tv_sec = 1;
        if (setitimer(ITIMER_REAL,&deadline,nullptr)) throw std::runtime_error("setitimer");
        if (pipe2(in,O_CLOEXEC) || pipe2(out,O_CLOEXEC)) throw std::runtime_error("pipe2");
        capacity = fcntl(in[1],F_GETPIPE_SZ);
        auto start = now();
        pid = fork();
        if (pid < 0) throw std::runtime_error("fork");
        if (pid == 0) {
            if (dup2(in[0],STDIN_FILENO) < 0 || dup2(out[1],STDOUT_FILENO) < 0) _exit(126);
            execl("/proc/self/exe","ipc_probe","--echo",static_cast<char*>(nullptr));
            _exit(127);
        }
        release(in[0]); release(out[1]);
        uint8_t ready{};
        receive(out[0],&ready,1);
        startup_ns = now() - start;
        if (ready != 0x52) throw std::runtime_error("bad ready");
        std::array<unsigned char,sizes.back()> request{}, response{};
        for (unsigned i=0; i<request.size(); ++i) request[i] = static_cast<unsigned char>(i*131 + index*17);
        for (unsigned block=0; block<sizes.size(); ++block) {
            auto slot = (block + index) % sizes.size();
            uint32_t n = sizes[slot];
            samples[slot].reserve(count);
            for (unsigned i=0; i<warmup+count; ++i) {
                std::memcpy(request.data(),&i,sizeof i);
                uint32_t result_size = 0;
                auto begin = now();
                send(in[1],&n,sizeof n);
                send(in[1],request.data(),n);
                receive(out[0],&result_size,sizeof result_size);
                if (n != result_size) throw std::runtime_error("wrong echoed size");
                receive(out[0],response.data(),n);
                auto elapsed = now() - begin;
                if (std::memcmp(request.data(),response.data(),n)) throw std::runtime_error("echo mismatch");
                if (i >= warmup) samples[slot].push_back(elapsed);
            }
        }
        auto stop = now();
        uint32_t end = 0;
        send(in[1],&end,sizeof end);
        release(in[1]);
        int status{};
        pid_t reaped;
        do { reaped = wait4(pid,&status,0,&usage); } while (reaped < 0 && errno == EINTR && !expired);
        if (reaped != pid) throw std::runtime_error("wait4");
        pid = -1;
        shutdown_ns = now() - stop;
        if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) throw std::runtime_error("helper failed");
        release(out[0]);
    }
    void print(unsigned index) const {
        auto us = [](const timeval& t) { return static_cast<long long>(t.tv_sec)*1000000 + t.tv_usec; };
        std::printf("{\"run\":%u,\"first_block_index\":%u,\"fork_exec_ready_ns\":%lld,\"stop_reap_ns\":%lld,"
            "\"pipe_capacity_bytes\":%d,\"child_user_us\":%lld,\"child_system_us\":%lld,\"wait4_child_maxrss_kib\":%ld,"
            "\"samples_ns\":{",index,index%4,startup_ns,shutdown_ns,capacity,us(usage.ru_utime),us(usage.ru_stime),usage.ru_maxrss);
        for (unsigned j=0; j<sizes.size(); ++j) {
            std::printf("%s\"%u\":[",j ? "," : "",sizes[j]);
            for (size_t i=0; i<samples[j].size(); ++i) std::printf("%s%lld",i ? "," : "",samples[j][i]);
            std::printf("]");
        }
        std::printf("}}");
    }
};

int main(int argc, char** argv) try {
    signal(SIGPIPE,SIG_IGN);
    if (argc == 2 && std::strcmp(argv[1],"--echo") == 0) { echo_child(); return 0; }
    if (argc != 1) return 2;
    for (int fd: {STDIN_FILENO,STDOUT_FILENO,STDERR_FILENO})
        if (fcntl(fd,F_GETFD) < 0) throw std::runtime_error("standard descriptor must exist");
    struct sigaction action{};
    action.sa_handler = on_timeout;
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGALRM,&action,nullptr)) return 3;
    std::printf("{\"clock\":\"CLOCK_MONOTONIC\",\"warmup_per_block\":%u,\"samples_per_block\":%u,\"runs\":[",warmup,count);
    for (unsigned i=0; i<runs; ++i) {
        Session session;
        session.run(i);
        if (i) std::printf(",");
        session.print(i);
    }
    std::puts("]}");
    return 0;
} catch (const std::exception& e) {
    std::fprintf(stderr,"ipc_probe: %s\n",e.what());
    return 1;
}
