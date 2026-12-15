// Exercise byte-pipe short writes deterministically, independent of host capacity.
#include "live.hpp"
#include <stdexcept>

static void require(bool condition) {
	if (!condition) throw std::runtime_error("incorrect partial pipe write");
}

int main() {
	for (bool view : {false, true}) {
		std::string line = "pose\n", tail;
		require(stik::finish_write(line, 2, view, tail));
		require(line.empty() && tail == "se\n");
		require(stik::finish_write(tail, 0, view, tail) && tail == "se\n");
		require(stik::finish_write(tail, 1, view, tail) && tail == "e\n");
		require(stik::finish_write(tail, 2, view, tail) && tail.empty());
		line = "next\n";
		require(stik::finish_write(line, 0, view, tail));
		require(line == (view ? "next\n" : ""));
		require(!stik::finish_write(line, 6, view, tail));
	}
}
