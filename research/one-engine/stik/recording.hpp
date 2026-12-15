// ONE-4d. An optional reader of immutable decisions. The simulation never
// waits for a write. Only the owner may request the final drain after EOF.
#pragma once
#include "incidents.hpp"
#include <chrono>
#include <cstdio>
#include <thread>
#include <fcntl.h>
#ifdef _WIN32
#include <io.h>
#include <sys/stat.h>
#else
#include <unistd.h>
#endif

namespace stik {
class Recording {
	std::atomic<bool> stop{false};
	std::thread writer;
	bool ok = false;

	static bool sync(std::FILE *file) {
		if (std::fflush(file)) return false;
#ifdef _WIN32
		return _commit(_fileno(file))==0;
#else
		return fsync(fileno(file))==0;
#endif
	}

	bool drain(std::FILE *file, const Incidents &source) {
		size_t next = 0;
		for (;;) {
			const bool done = stop.load(std::memory_order_acquire);
			const auto end = source.available();
			if (next<end) {
				for (; next<end; ++next) {
					std::ostringstream row;
					source.write_decision(row,next);
					if (!row) return false;
					const auto bytes = row.str();
					if (std::fwrite(bytes.data(),1,bytes.size(),file)!=bytes.size()) return false;
				}
				// A torn batch has no seal. Even a visible seal can only
				// refer to data already synchronized by this writer.
				if (!sync(file) || std::fprintf(file,"STIKJ1_SYNC %zu\n",next)<0 ||
						std::fflush(file)) return false;
			}
			if (done) return sync(file);
			std::this_thread::sleep_for(std::chrono::milliseconds(50));
		}
	}

public:
	bool start(const char *path, const Incidents &source, std::string_view profile, bool keys) {
#ifdef _WIN32
		const int fd = _open(path,_O_WRONLY|_O_CREAT|_O_EXCL|_O_BINARY|_O_NOINHERIT,_S_IREAD|_S_IWRITE);
		if (fd<0) return false;
		auto *file = _fdopen(fd,"wb");
		if (!file) { _close(fd); return false; }
#else
		const int fd = open(path,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC,0600);
		if (fd<0) return false;
		auto *file = fdopen(fd,"wb");
		if (!file) { close(fd); return false; }
#endif
		if (std::fprintf(file,"STIKJ1 %.*s 1 %s\n",int(profile.size()),profile.data(),source.controls(keys))<0 ||
				!sync(file)) {
			std::fclose(file);
			return false;
		}
		try {
			writer = std::thread([this,file,&source] {
				try { ok = drain(file,source); }
				catch (...) { ok = false; }
				if (std::fclose(file)) ok = false;
			});
		} catch (...) {
			std::fclose(file);
			return false;
		}
		return true;
	}

	bool finish() {
		if (!writer.joinable()) return true;
		stop.store(true,std::memory_order_release);
		writer.join();
		return ok;
	}
	~Recording() { finish(); }
};
} // namespace stik
