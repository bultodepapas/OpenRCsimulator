// ONE-4d. Identify the producer once, before opening a journal or starting the clock.
#pragma once

#include "sha256.hpp"
#include <cstdio>
#include <filesystem>
#include <memory>
#include <stdexcept>
#include <vector>
#ifdef __APPLE__
#include <libproc.h>
#include <mach-o/dyld.h>
#include <sys/stat.h>
#include <unistd.h>
#elif defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace stik {
inline std::filesystem::path executable_path() {
#ifdef __linux__
	return "/proc/self/exe";
#elif defined(__APPLE__)
	std::uint32_t size = 0;
	_NSGetExecutablePath(nullptr,&size);
	std::vector<char> path(size);
	if (size && _NSGetExecutablePath(path.data(),&size)==0) return path.data();
#elif defined(_WIN32)
	std::vector<wchar_t> path(32768);
	const DWORD size = GetModuleFileNameW(nullptr,path.data(),static_cast<DWORD>(path.size()));
	if (size && size<path.size()) return std::wstring(path.data(),size);
#endif
	throw std::runtime_error("cannot locate Stik producer");
}

inline std::string producer_digest() {
	const auto path = executable_path();
#ifdef _WIN32
	auto *file = _wfopen(path.c_str(),L"rb");
#else
	auto *file = std::fopen(path.c_str(),"rb");
#endif
	if (!file) throw std::runtime_error("cannot open Stik producer");
	const auto close_file = [](std::FILE *handle) { std::fclose(handle); };
	const std::unique_ptr<std::FILE,decltype(close_file)> owner(file,close_file);
#ifdef __APPLE__
	// The dyld path can be replaced after launch. Compare the open file
	// with the mapped main executable before reading any bytes from it.
	proc_regionwithpathinfo region{};
	struct stat opened{};
	const auto header = reinterpret_cast<std::uintptr_t>(_dyld_get_image_header(0));
	const auto &mapped = region.prp_vip.vip_vi.vi_stat;
	if (!header || proc_pidinfo(getpid(),PROC_PIDREGIONPATHINFO,header,&region,sizeof(region))!=sizeof(region) ||
			fstat(fileno(file),&opened)!=0 || mapped.vst_dev!=static_cast<std::uint32_t>(opened.st_dev) ||
			mapped.vst_ino!=opened.st_ino)
		throw std::runtime_error("Stik producer file differs from running image");
#endif
	if (std::fseek(file,0,SEEK_END)!=0) throw std::runtime_error("cannot seek Stik producer");
	const long size = std::ftell(file);
	if (size<=0 || size>256*1024*1024) throw std::runtime_error("invalid Stik producer size");
	std::vector<std::uint8_t> bytes(static_cast<size_t>(size));
	if (std::fseek(file,0,SEEK_SET)!=0 || std::fread(bytes.data(),1,bytes.size(),file)!=bytes.size() ||
			std::fgetc(file)!=EOF || std::ferror(file))
		throw std::runtime_error("cannot read Stik producer");
	return shadows::sha256(bytes);
}
} // namespace stik
