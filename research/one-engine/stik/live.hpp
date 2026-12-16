// Clocked input adapter for the ONE binding. Output never paces the fixed-step clock.
#pragma once

#include "session_clock.hpp"
#include <algorithm>
#include <cerrno>
#include <charconv>
#include <chrono>
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <csignal>
#include <fcntl.h>
#include <poll.h>
#ifdef __linux__
#include <sys/ioctl.h>
#endif
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#endif
#include <iostream>
#include <string>
#include <thread>
#include <vector>

namespace stik {

// Keep the atomic pose wire unchanged. Write only after the clock stops.
struct Timeline {
	struct Entry {
		uint64_t id, run, branch, operation, tick, earliest, ns;
		bool input;
		unsigned visual;
	};
	size_t limit = 0;
	std::vector<Entry> rows;
	bool enabled = false, failed = false;
	uint64_t before_step = 0;

	void start(size_t decisions) {
		// Each decision contributes at most one input and one endpoint
		// (or a visual publication). Reserve before starting the clock.
		limit = 2 * decisions;
		rows.reserve(limit);
		enabled = true;
	}
	uint64_t now_ns() {
#ifdef _WIN32
		return shadows::session::Clock::now().time_since_epoch().count();
#else
		timespec now{};
		if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) failed = true;
		return uint64_t(now.tv_sec)*1000000000+now.tv_nsec;
#endif
	}
	void mark(uint64_t id, uint64_t run, uint64_t branch, uint64_t operation, uint64_t tick,
			bool input, bool step = false, unsigned visual = 0) {
		if (rows.size() == limit) {
			failed = true;
			return;
		}
		const auto ns = now_ns();
		rows.push_back({id,run,branch,operation,tick,step ? before_step : ns,ns,input,visual});
	}
	bool report(std::ostream &out) const {
		if (failed) {
			out << "incomplete Stik timing trace\n";
			return false;
		}
		for (auto &r : rows) {
			out << (r.visual ? "visual_ns " : r.input ? "input_ns " : "endpoint_ns ")
				<< r.id << ' ' << r.run << ' ' << r.branch << ' ' << r.operation << ' ' << r.tick;
			if (r.visual) out << ' ' << r.visual;
			out << ' ' << r.earliest << ' ' << r.ns << '\n';
		}
		return bool(out);
	}
};

// The clock owns a single command reader and a dedicated pose writer.
inline bool prepare_pipe(long limit) {
#ifdef _WIN32
	const auto input = GetStdHandle(STD_INPUT_HANDLE), output = GetStdHandle(STD_OUTPUT_HANDLE);
	DWORD mode = PIPE_NOWAIT, capacity = 0;
	return GetFileType(input)==FILE_TYPE_PIPE && GetFileType(output)==FILE_TYPE_PIPE &&
		GetNamedPipeInfo(output,nullptr,&capacity,nullptr,nullptr) && capacity>=static_cast<DWORD>(limit) &&
		SetNamedPipeHandleState(output,&mode,nullptr,nullptr);
#else
	struct stat info{};
	const int flags = fcntl(STDOUT_FILENO, F_GETFL);
	const long atomic_limit = fpathconf(STDOUT_FILENO, _PC_PIPE_BUF);
	if (fstat(STDOUT_FILENO, &info) != 0 || !S_ISFIFO(info.st_mode) || atomic_limit < limit ||
			flags < 0 || fcntl(STDOUT_FILENO, F_SETFL, flags | O_NONBLOCK) != 0) return false;
	std::signal(SIGPIPE, SIG_IGN);
	return true;
#endif
}

enum class Input { ready, closed, failed };
inline Input read_live(std::string &pending) {
	char chunk[256];
#ifdef _WIN32
	const auto input = GetStdHandle(STD_INPUT_HANDLE);
	DWORD bytes = 0, count = 0;
	if (!PeekNamedPipe(input,nullptr,0,nullptr,&bytes,nullptr))
		return GetLastError()==ERROR_BROKEN_PIPE ? Input::closed : Input::failed;
	if (!bytes) return Input::ready;
	if (!ReadFile(input,chunk,std::min<DWORD>(bytes,sizeof(chunk)),&count,nullptr) || !count)
		return Input::failed;
#else
	pollfd input{STDIN_FILENO, POLLIN, 0};
	const int ready = poll(&input, 1, 0);
	if (ready <= 0) return ready==0 || errno==EINTR ? Input::ready : Input::failed;
	const auto count = read(STDIN_FILENO, chunk, sizeof(chunk));
	if (count==0) return Input::closed;
	if (count<0) return errno==EINTR || errno==EAGAIN ? Input::ready : Input::failed;
#endif
	pending.append(chunk,static_cast<size_t>(count));
	return Input::ready;
}

// A byte pipe can accept a prefix. Once visible, the rest of that record
// must precede even a strike or reset. Only untouched records may be dropped.
inline bool finish_write(std::string &line, size_t count, bool view, std::string &tail) {
	if (count > line.size()) return false;
	if (!count) {
		if (!view && &line != &tail) line.clear();
		return true;
	}
	line.erase(0, count);
	if (!line.empty() && &line != &tail) tail.swap(line);
	return true;
}

inline bool write_live(std::string &line, bool view, long limit, std::string &tail) {
	if (line.size() > static_cast<size_t>(limit)) return false;
#ifdef _WIN32
	DWORD count = 0;
	if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),line.data(),static_cast<DWORD>(line.size()),&count,nullptr))
		return false;
	return finish_write(line, count, view, tail);
#else
	ssize_t count;
	do {
		count = write(STDOUT_FILENO, line.data(), line.size());
	} while (count < 0 && errno == EINTR);
	if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) count = 0;
	return count >= 0 && finish_write(line, static_cast<size_t>(count), view, tail);
#endif
}

inline bool drain_live(std::string &line, long limit) {
#ifdef _WIN32
	const auto end = shadows::session::Clock::now()+std::chrono::seconds(5);
	do {
		if (!write_live(line,true,limit,line)) return false;
		if (line.empty()) return true;
		std::this_thread::sleep_for(std::chrono::milliseconds(1));
	} while (shadows::session::Clock::now()<end);
	return false;
#else
	pollfd output{STDOUT_FILENO, POLLOUT, 0};
	return poll(&output,1,5000)>0 && write_live(line,true,limit,line) && line.empty();
#endif
}

template<class Session>
void flush_live(Session &session) {
	for (auto *record : {&session.partial, &session.pending_strike, &session.deferred}) {
		if (!session.telemetry_ok) break;
		if (record->empty()) continue;
#ifdef __linux__
		// Each Club control sample can have a new request ID. The viewer
		// cannot merge those requests like ticks on a held key. Keep the
		// newest untouched pose here instead of filling a large Linux FIFO
		// with stale ones. Never defer a partial packet or pending strike.
		if (session.club && session.view && record==&session.deferred && session.deferredSample) {
			int unread = 0;
			// Unread bytes can survive the last reader. In that case let
			// write report the broken pipe rather than waiting indefinitely.
			pollfd reader{STDOUT_FILENO, 0, 0};
			if (ioctl(STDOUT_FILENO, FIONREAD, &unread)==0 && unread>0 &&
					poll(&reader,1,0)==0) break;
		}
#endif
		session.telemetry_ok = write_live(*record, session.view, session.line_limit(), session.partial);
		if (!record->empty() || !session.partial.empty()) break;
	}
}

template<class Session>
int live_loop(Session &session) {
	if (!prepare_pipe(session.line_limit())) {
		std::cerr << "Live input requires a supported command source and dedicated nonblocking output pipe\n";
		return 2;
	}
	session.receipt(0, true, true);
	using Clock = shadows::session::Clock;
	using Tick = std::chrono::duration<int64_t, std::ratio<1, 240>>;
	auto origin = Clock::now();
	int64_t slot = 0;
	std::string pending;
	uint64_t last_poll = 0;
	constexpr uint64_t expiry_ns = 750000000;
	for (;;) {
		// Use absolute rational deadlines rather than adding a rounded period. Sample
		// at most one complete command per slot. Partial input must never block a tick.
		const auto due = origin + std::chrono::ceil<Clock::duration>(Tick(++slot));
		std::this_thread::sleep_until(due);
		if (session.window_input && session.pilot_id && session.timing.now_ns()-last_poll > expiry_ns) {
			std::cerr << "pilot window stopped polling\n";
			return 1;
		}
		if (session.club && session.incidents && !session.incidents->room_for_slot()) {
			std::cerr << "Club recording capacity reached or history failed, prefix only\n";
			return 1;
		}
		flush_live(session);
		if (session.club && session.view && !session.telemetry_ok) return 1;
		const auto before = session.operation;
		// Charge the interval that just elapsed before sampling a pause or
		// save. Two single-slot resumes must make one visual frame.
		session.visual_slot();
		if (pending.find('\n') == std::string::npos) {
			const auto input = read_live(pending);
			if (input==Input::failed) return 1;
			if (input==Input::closed) {
				if (!pending.empty()) return 2;
				for (auto *record : {&session.partial, &session.pending_strike, &session.deferred}) {
					if (record->empty()) continue;
					if (!session.telemetry_ok || !drain_live(*record,session.line_limit())) return 1;
				}
				return session.telemetry_ok ? 0 : 1;
			}
		}
		const auto end = pending.find('\n');
		if (end != std::string::npos) {
			auto line = pending.substr(0, end);
			// ReadFile bypasses the CRT's CRLF translation on Windows.
			if (!line.empty() && line.back()=='\r') line.pop_back();
			if (line.size()>256) return 2;
			if (session.window_input) {
				// Window commands and liveness pulses share a monotonic clock
				// on this host. A backlog must not renew an expired input.
				const auto space = line.find(' ');
				if (space == std::string::npos) return 2;
				uint64_t stamp{};
				const auto parsed = std::from_chars(line.data(), line.data()+space, stamp);
				const auto now = session.timing.now_ns();
				if (parsed.ec != std::errc{} || parsed.ptr != line.data()+space || !stamp ||
						stamp < last_poll || stamp > now || now-stamp > expiry_ns) return 2;
				last_poll = stamp;
				line.erase(0, space+1);
			}
			if (!session.window_input || line != "poll") session.consume(line);
			pending.erase(0, end + 1);
		} else if (pending.size()>256 && !(pending.size()==257 && pending.back()=='\r')) {
			return 2;
		}
		if (session.pilot_id && before == session.operation)
			session.fly(session.pilot_id, session.held, session.held_keys);
		// Never charge held or idle time to the next pilot.
		if (!session.pilot_id && !session.advancing()) {
			origin = Clock::now();
			slot = 0;
		}
	}
}

} // namespace stik
