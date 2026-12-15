#pragma once
#include <chrono>
#include <cstdint>
#include <string>
#include <stdexcept>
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

namespace shadows::lab {
class PilotProcess {
    int output = -1, poses = STDIN_FILENO;
    pid_t child = -1;
    struct Pipe {
        int ends[2];
        Pipe() {
            if (pipe(ends)) throw std::runtime_error("cannot open pilot pipe");
        }
        ~Pipe() { for (int fd : ends) if (fd>=0) close(fd); }
        int take(unsigned index) { int fd=ends[index]; ends[index]=-1; return fd; }
    };

public:
    PilotProcess() = default;
    PilotProcess(const PilotProcess&) = delete;
    PilotProcess& operator=(const PilotProcess&) = delete;
    ~PilotProcess() {
        stop();
        finish(false);
    }
    bool active() const { return child>0; }
    bool open() const { return output>=0; }
    int input() const { return poses; }
    void stop() {
        if (open()) close(output);
        output = -1;
    }
    void abort() { if (active()) kill(child,SIGKILL); }
    bool logReady() const {
        pollfd fd{STDOUT_FILENO,POLLOUT,0};
        return poll(&fd,1,0)==1 && (fd.revents&POLLOUT);
    }
    bool write(const std::string& line) {
        ssize_t n;
        do n = ::write(output,line.data(),line.size()); while (n<0 && errno==EINTR);
        return n==ssize_t(line.size());
    }
    bool finish(bool graceful) {
        if (!active()) return false;
        close(poses);
        poses = STDIN_FILENO;
        const auto deadline = std::chrono::steady_clock::now()+std::chrono::seconds(3);
        int status{};
        for (;;) {
            const auto result = waitpid(child,&status,WNOHANG);
            if (result==child || (result<0 && errno!=EINTR)) {
                child = -1;
                return result>0 && WIFEXITED(status) && !WEXITSTATUS(status);
            }
            if (!graceful || std::chrono::steady_clock::now()>=deadline) break;
            std::this_thread::sleep_for(std::chrono::milliseconds(5));
        }
        kill(child,SIGKILL);
        while (waitpid(child,nullptr,0)<0 && errno==EINTR) {}
        child = -1;
        return false;
    }
    void start(std::string program, std::string profile, bool trace, bool impact, std::string journal) {
        if (!program.starts_with("/") ||
            fcntl(STDIN_FILENO,F_GETFD)<0 || fcntl(STDOUT_FILENO,F_GETFD)<0 || fcntl(STDERR_FILENO,F_GETFD)<0)
            throw std::runtime_error("expected an absolute path to stik_stream and open stdio");
        std::string keys("--keyboard"), live("--pilot-view");
        std::string audit("--incidents"), transfer("--impact"), record(trace ? "--journal" : "--journal-only");
        char* args[8]{program.data(),profile.data(),keys.data()};
        unsigned count = 3;
        if (impact) args[count++] = transfer.data();
        if (!journal.empty()) {
            args[count++] = record.data();
            args[count++] = journal.data();
        } else if (trace) args[count++] = audit.data();
        args[count] = live.data();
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
    }
};
} // namespace shadows::lab
