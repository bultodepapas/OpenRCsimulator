#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include "session_clock.hpp"
#include <algorithm>
#include <chrono>
#include <filesystem>
#include <stdexcept>
#include <string>
#include <vector>

namespace shadows::lab {
// One reader per byte pipe. Never wait for the rest of a line on the UI thread.
// A timeout returns -1, EOF returns zero. ReadFile only requests visible bytes.
inline int readPoses(HANDLE pipe, char *chunk, DWORD capacity, int timeout) {
    const auto until = session::Clock::now()+std::chrono::milliseconds(timeout);
    for (;;) {
        DWORD available = 0, count = 0;
        if (!PeekNamedPipe(pipe,nullptr,0,nullptr,&available,nullptr)) {
            if (GetLastError()==ERROR_BROKEN_PIPE) return 0;
            throw std::runtime_error("cannot poll flight pipe");
        }
        if (available) {
            if (!ReadFile(pipe,chunk,std::min(available,capacity),&count,nullptr) || !count)
                throw std::runtime_error("cannot read flight pipe");
            return int(count);
        }
        if (session::Clock::now()>=until) return -1;
        Sleep(1);
    }
}

class PilotProcess {
    struct Handle {
        HANDLE value = nullptr;
        Handle() = default;
        Handle(const Handle&) = delete;
        Handle& operator=(const Handle&) = delete;
        void close() {
            if (value) CloseHandle(value);
            value = nullptr;
        }
        ~Handle() { close(); }
    };
    Handle commands, frames, child;
public:
    bool active() const { return child.value!=nullptr; }
    bool open() const { return commands.value!=nullptr; }
    HANDLE input() const { return active() ? frames.value : GetStdHandle(STD_INPUT_HANDLE); }
    bool logReady() const {
        // Never block the UI on an inherited synchronous logging pipe.
        return GetFileType(GetStdHandle(STD_OUTPUT_HANDLE))!=FILE_TYPE_PIPE;
    }
    void stop() { commands.close(); }
    void abort() { if (active()) TerminateProcess(child.value,1); }
    bool finish(bool graceful) {
        frames.close();
        if (!active()) return false;
        if (!graceful || WaitForSingleObject(child.value,3000)!=WAIT_OBJECT_0) {
            abort();
            WaitForSingleObject(child.value,1000);
            child.close();
            return false;
        }
        DWORD status = 1;
        const bool ok = GetExitCodeProcess(child.value,&status) && status==0;
        child.close();
        return ok;
    }
    ~PilotProcess() { finish(false); }

    bool write(const std::string& line) {
        DWORD n = 0;
        return WriteFile(commands.value,line.data(),DWORD(line.size()),&n,nullptr) && n==line.size();
    }

    void start(const std::string& program, const std::string& profile, bool trace, const std::string& transfer,
               const std::string& journal) {
        const std::filesystem::path path(program);
        if (!path.is_absolute() || program.find('"')!=std::string::npos)
            throw std::runtime_error("expected absolute path to stik_stream.exe");
        SECURITY_ATTRIBUTES security{sizeof(security),nullptr,TRUE};
        Handle reader, writer, errors;
        DWORD mode = PIPE_NOWAIT;
        const auto self = GetCurrentProcess();
        if (!CreatePipe(&reader.value,&commands.value,&security,4096) ||
            !CreatePipe(&frames.value,&writer.value,&security,65536) ||
            !SetHandleInformation(commands.value,HANDLE_FLAG_INHERIT,0) ||
            !SetHandleInformation(frames.value,HANDLE_FLAG_INHERIT,0) ||
            !SetNamedPipeHandleState(commands.value,&mode,nullptr,nullptr) ||
            !DuplicateHandle(self,GetStdHandle(STD_ERROR_HANDLE),self,&errors.value,0,TRUE,DUPLICATE_SAME_ACCESS))
            throw std::runtime_error("cannot configure pilot pipes");

        // Restrict inheritance to the two child ends and its diagnostic sink.
        STARTUPINFOEXW startup{};
        startup.StartupInfo.cb = sizeof(startup);
        startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
        startup.StartupInfo.hStdInput = reader.value;
        startup.StartupInfo.hStdOutput = writer.value;
        startup.StartupInfo.hStdError = errors.value;
        HANDLE handles[]{reader.value,writer.value,errors.value};
        auto line = L"\""+path.wstring()+L"\" "+std::wstring(profile.begin(),profile.end())+L" --keyboard";
        if (!transfer.empty()) line += L" "+std::wstring(transfer.begin(),transfer.end());
        if (!journal.empty()) {
            line += trace ? L" --journal " : L" --journal-only ";
            line += L"\""+std::filesystem::path(journal).wstring()+L"\"";
        } else if (trace) line += L" --incidents";
        line += L" --pilot-view";
        SIZE_T size = 0;
        InitializeProcThreadAttributeList(nullptr,1,0,&size);
        std::vector<unsigned char> bytes(size);
        startup.lpAttributeList = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(bytes.data());
        if (!InitializeProcThreadAttributeList(startup.lpAttributeList,1,0,&size))
            throw std::runtime_error("pilot spawn init failed");
        PROCESS_INFORMATION process{};
        const bool ok = UpdateProcThreadAttribute(startup.lpAttributeList,0,PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
                            handles,sizeof(handles),nullptr,nullptr) &&
            CreateProcessW(path.c_str(),line.data(),nullptr,nullptr,TRUE,EXTENDED_STARTUPINFO_PRESENT,
                           nullptr,nullptr,&startup.StartupInfo,&process);
        DeleteProcThreadAttributeList(startup.lpAttributeList);
        if (!ok) throw std::runtime_error("cannot launch keyboard flight owner");
        child.value = process.hProcess;
        CloseHandle(process.hThread);
    }
};
} // namespace shadows::lab
