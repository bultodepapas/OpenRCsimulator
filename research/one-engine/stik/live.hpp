// POSIX terminal/pipe adapter for the ONE binding. Output never paces the fixed-step clock.
#pragma once

#include <cerrno>
#include <charconv>
#include <chrono>
#include <csignal>
#include <fcntl.h>
#include <iostream>
#include <poll.h>
#include <string>
#include <sys/stat.h>
#include <thread>
#include <time.h>
#include <unistd.h>
#include <vector>

namespace stik {

// Keep the atomic pose wire unchanged. Write only after the clock stops.
struct Timeline {
	struct Entry {
		uint64_t id, run, branch, operation, tick, earliest, ns;
		bool input;
	};
	static constexpr size_t limit = 8192;
	std::vector<Entry> rows;
	bool enabled = false, failed = false;
	uint64_t before_step = 0;

	void start() {
		rows.reserve(limit);
		enabled = true;
	}
	uint64_t now_ns() {
		timespec now{};
		if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) failed = true;
		return uint64_t(now.tv_sec)*1000000000+now.tv_nsec;
	}
	void mark(uint64_t id, uint64_t run, uint64_t branch, uint64_t operation, uint64_t tick,
			bool input, bool step = false) {
		if (rows.size() == limit) {
			failed = true;
			return;
		}
		const auto ns = now_ns();
		rows.push_back({id,run,branch,operation,tick,step ? before_step : ns,ns,input});
	}
	bool report(std::ostream &out) const {
		if (failed) {
			out << "incomplete Stik timing trace\n";
			return false;
		}
		for (auto &r : rows)
			out << (r.input ? "input_ns " : "endpoint_ns ") << r.id << ' ' << r.run << ' '
				<< r.branch << ' ' << r.operation << ' ' << r.tick << ' ' << r.earliest << ' ' << r.ns << '\n';
		return bool(out);
	}
};

// Live telemetry is droppable. A single write smaller than PIPE_BUF is all or nothing.
// Require a dedicated stdout pipe so its nonblocking flag never affects a shared terminal.
inline bool write_live(std::string &line, bool view, long limit) {
	if (line.size() > static_cast<size_t>(limit)) return false;
	ssize_t count;
	do {
		count = write(STDOUT_FILENO, line.data(), line.size());
	} while (count < 0 && errno == EINTR);
	if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
		if (!view) line.clear();
		return true;
	}
	const bool complete = count == static_cast<ssize_t>(line.size());
	line.clear();
	return complete;
}

template<class Session>
void flush_live(Session &session) {
	for (auto *record : {&session.pending_strike, &session.deferred}) {
		if (!session.telemetry_ok) break;
		if (record->empty()) continue;
		session.telemetry_ok = write_live(*record, session.view, session.line_limit());
		if (!record->empty()) break;
	}
}

template<class Session>
int live_loop(Session &session) {
	struct stat info{};
	const int flags = fcntl(STDOUT_FILENO, F_GETFL);
	const long atomic_limit = fpathconf(STDOUT_FILENO, _PC_PIPE_BUF);
	if (fstat(STDOUT_FILENO, &info) != 0 || !S_ISFIFO(info.st_mode) || atomic_limit < session.line_limit() ||
			flags < 0 || fcntl(STDOUT_FILENO, F_SETFL, flags | O_NONBLOCK) != 0) {
		std::cerr << "Live output requires a dedicated stdout pipe with sufficient atomic capacity\n";
		return 2;
	}
	std::signal(SIGPIPE, SIG_IGN);
	session.receipt(0, true, true);
	using Clock = std::chrono::steady_clock;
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
		flush_live(session);
		const auto before = session.operation;
		if (pending.find('\n') == std::string::npos) {
			pollfd input{STDIN_FILENO, POLLIN, 0};
			const int ready = poll(&input, 1, 0);
			if (ready < 0 && errno != EINTR) return 1;
			if (ready > 0) {
				char chunk[256];
				const auto count = read(STDIN_FILENO, chunk, sizeof(chunk));
				if (count == 0) {
					if (!pending.empty()) return 2;
					for (auto *record : {&session.pending_strike, &session.deferred}) {
						if (record->empty()) continue;
						pollfd output{STDOUT_FILENO, POLLOUT, 0};
						if (!session.telemetry_ok || poll(&output, 1, 5000) <= 0 ||
								!write_live(*record, session.view, session.line_limit()) || !record->empty()) return 1;
					}
					return session.telemetry_ok ? 0 : 1;
				}
				if (count < 0 && errno != EINTR && errno != EAGAIN) return 1;
				if (count > 0) pending.append(chunk, static_cast<size_t>(count));
			}
		}
		const auto end = pending.find('\n');
		if (end != std::string::npos) {
			if (end > 256) return 2;
			auto line = pending.substr(0, end);
			if (session.window_input) {
				// Window commands and liveness pulses share CLOCK_MONOTONIC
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
		} else if (pending.size() > 256) {
			return 2;
		}
		if (session.pilot_id && before == session.operation)
			session.fly(session.pilot_id, session.held, session.held_keys);
		// Never charge held or idle time to the next pilot.
		if (!session.pilot_id) {
			origin = Clock::now();
			slot = 0;
		}
	}
}

} // namespace stik
