// Exercise byte-pipe short writes deterministically, independent of host capacity.
#include "live.hpp"
#include <cassert>

int main() {
	for (bool view : {false, true}) {
		std::string line = "pose\n", tail;
		assert(stik::finish_write(line, 2, view, tail));
		assert(line.empty() && tail == "se\n");
		assert(stik::finish_write(tail, 0, view, tail) && tail == "se\n");
		assert(stik::finish_write(tail, 1, view, tail) && tail == "e\n");
		assert(stik::finish_write(tail, 2, view, tail) && tail.empty());
		line = "next\n";
		assert(stik::finish_write(line, 0, view, tail));
		assert(line == (view ? "next\n" : ""));
		assert(!stik::finish_write(line, 6, view, tail));
	}
}
