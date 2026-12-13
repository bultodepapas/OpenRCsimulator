#include "fixture.hpp"
#include "stik_fixture.hpp"
#include "oracle.hpp"
#include "math_cases.hpp"
#include "tape_io.hpp"

#include <array>
#include <fstream>
#include <iostream>
#include <stdexcept>

namespace {
using namespace shadows;
void check(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

void test_hits(const Tape& tape) {
    using oracle::blockers;
    using IDs = std::vector<unsigned>;
    check(tape.frames.size() == 16, "missing frame");
    const Point roof{2,2,.125}, ground{0,0,.125}, target{0,0,4.125}, clear{-2,0,4.125};
    const auto& first = tape.frames.front();
    const auto& second = tape.frames[1];
    check(blockers(first, roof) == IDs{3} && blockers(second, roof).empty(), "roof crossover");
    check(blockers(first, ground) == IDs{2,3} && blockers(second, ground) == IDs{2}, "blocker order");
    check(blockers(first, target).empty() && blockers(second, target) == IDs{3}, "runway crossover");
    check(blockers(first, clear).empty() && blockers(second, clear).empty(), "lit control");

    // Exercise the last step on each side of the eave, including the reverse pass.
    constexpr std::array centres{0., 1.5, 2., 2.5, 4., 2.5, 2., 1.5, 0.};
    for (std::size_t i = 0; i < centres.size(); ++i) {
        const auto& frame = tape.frames.at(2+i);
        for (double z : {1.875, 2.125}) {
            const bool on_roof = z < 2;
            const Point p = on_roof ? Point{2,2,z} : Point{0,0,z};
            const bool under_wing = std::abs(z - centres[i]) < 1;
            check(blockers(frame, p) == (under_wing ? IDs{3} : IDs{}), "incorrect eave hit");
        }
    }
    for (unsigned i : {11u,12u,13u,14u}) {
        const auto& f = tape.frames[i];
        check(blockers(f, roof) == (i == 11 || i == 14 ? IDs{3} : IDs{}), "stale ownership");
    }
    const auto& low = tape.frames.back();
    check(blockers(low, {-41.72,0,4.125}) == IDs{3} && blockers(low, target).empty(), "5 degree footprint");
}

void test_failures(Tape tape) {
    for (auto& t : tape.frames[0].triangles) {
        if (t.id == 2) t.a.y = t.b.y = t.c.y = 0;
    }
    try {
        test_hits(tape);
    } catch (const std::runtime_error& e) {
        check(std::string(e.what()) == "blocker order", "unrelated failure on flattened roof");
        return;
    }
    throw std::runtime_error("missed flattened roof");
}

void write_fixture(const std::filesystem::path& path) {
    auto bytes = encode_tape(shelter());
    std::ofstream file(path, std::ios::binary);
    file.exceptions(std::ios::badbit | std::ios::failbit);
    file.write(reinterpret_cast<const char*>(bytes.data()), bytes.size());
    file.close();
    std::cout << sha256(bytes) << "  " << path.string() << '\n';
}
} // namespace

int main(int argc, char** argv) try {
    if (argc < 3) return 2;
    if (argv[1][0] == 'M') {
        std::vector<double> inputs;
        for (int i = 2; i < argc; ++i) inputs.push_back(std::stod(argv[i]));
        shadows::math_case(argv[1], inputs);
        return 0;
    }
    if (argc != 3) return 2;
    const std::string command = argv[1];
    if (command == "stik" || command == "landing") {
        const auto model = shadows::stik::read(argv[2], command == "landing");
        std::cout << "PASS Stik poses=" << model.frames.size() << " triangles=" << model.indices.size()/3
                  << " sha256=" << model.digest << '\n';
        return 0;
    }
    if (command == "write") {
        write_fixture(argv[2]);
        return 0;
    }
    const auto tape = shadows::load_tape(argv[2]);
    if (command == "round_trip") {
        auto bytes = shadows::encode_tape(tape);
        check(bytes == shadows::encode_tape(shadows::shelter()), "round trip drift");
        check(shadows::encode_tape(shadows::decode_tape(bytes)) == bytes, "unstable encoding");
    } else if (command == "hits") {
        test_hits(tape);
    } else if (command == "fault") {
        test_failures(tape);
    } else if (command != "read") {
        return 2;
    }
    return 0;
} catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
}
