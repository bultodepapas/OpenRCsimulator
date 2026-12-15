#include "fixture.hpp"
#include "../../render/device/trial.hpp"
#include "../../render/device/samples.hpp"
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

void test_sections(const Tape& tape) {
    using namespace shadows::lab;
    check(sha256(encode_tape(tape))==tape_digest("section"),"section tape drift");
    unsigned samples = 0;
    for (unsigned i=0; i<15; ++i) {
        const auto& frame = tape.frames.at(i);
        for (unsigned view=0; view<(i<2 ? 2u : 1u); ++view) {
            Trial trial(frame,i,view);
            trial.section(i);
            const auto& eye = trial.draw.eye;
            for (const auto& p : trial.probes) {
                check(p.x>=0 && p.y>=0 && p.x<outputWidth && p.y<outputHeight,"invalid section pixel");
                const double x = eye[0] + ((p.x+.5)/outputWidth-.5)/eye[2];
                const double z = eye[1] + ((p.y+.5)/outputHeight-.5)/eye[3];
                const auto primary = oracle::intersections(frame,{x,16,z},{0,-1,0},false);
                check(!primary.empty() && primary.front().second==unsigned(p.id),"section primary ID");
                const double y = 16-primary.front().first;
                check(std::abs(y-p.height)<1e-10,"section geometric height");
                check(oracle::blockers(frame,{x,y,z}).empty()!=p.blocked,"section visibility");
                ++samples;
            }
        }
    }
    check(samples==2176,"incomplete cuts");
    std::cout << "PASS " << samples << " section rays at " << outputWidth << "x" << outputHeight << '\n';
}

// Exercise the actual repeated-view guard even on CI hosts without a GPU.
void test_buffered(const Tape& tape) {
    using lab::Samples;
    const std::string suffix = ","+std::string(64,'a')+","+std::string(32,'b');
    const std::string option = "--buffered-samples-offscreen=1,1"+suffix;
    Samples capture(option,"hard");
    check(capture.timing() && capture.headless() && capture.repetitions()==2,"wrong buffered path");
    capture.identify("vk","test","test","shader","lit_present",tape,"bgra8-unorm");
    auto submit = [](Samples& samples, unsigned stamp, unsigned i, unsigned v, const Frame& frame,
                     bool move=false, bool missing=false) {
        lab::Trial trial(frame,i,v);
        if (move) trial.draw.eye[0] += 1;
        samples.begin();
        samples.completed();
        samples.record(stamp,i,v,frame,trial.draw.eye,0,missing ? 0 : i==12 || i==13 ? 2 : 4,
                       i==13 ? 6 : 8);
    };
    unsigned stamp = 0;
    auto cycle = [&] {
        for (unsigned i=0; i<16; ++i)
            for (unsigned v=0; v<(i==0 ? 2u : i==1 ? 3u : 1u); ++v)
                submit(capture,++stamp,i,v,tape.frames[i]);
    };
    cycle();
    auto rejects = [&](auto operation, std::string_view reason) {
        try { operation(capture); }
        catch (const std::runtime_error& error) {
            check(error.what()==reason,"wrong buffered rejection");
            return;
        }
        throw std::runtime_error("accepted a damaged repetition");
    };
    const auto& frame = tape.frames[0];
    rejects([&](Samples s) { submit(s,21,0,0,frame); },"out-of-order buffered completion");
    rejects([&](Samples s) { submit(s,20,0,0,tape.frames[1]); },"changed buffered view");
    rejects([&](Samples s) { submit(s,20,0,0,frame,true); },"changed buffered view");
    rejects([&](Samples s) { submit(s,20,0,0,frame,false,true); },"incomplete sample draws");
    rejects([](Samples s) { s.end(38); },"missing buffered completion");
    rejects([&](Samples) { Samples bad("--buffered-samples=1,100001"+suffix,"hard"); },
            "invalid shelter cycle count");
    cycle();
    capture.end(stamp);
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

void write_fixture(const std::filesystem::path& path, const Tape& tape) {
    auto bytes = encode_tape(tape);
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
    if (command == "write" || command == "sections") {
        write_fixture(argv[2],command == "write" ? shadows::shelter() : shadows::sections());
        return 0;
    }
    const auto tape = shadows::load_tape(argv[2]);
    if (command == "round_trip") {
        auto bytes = shadows::encode_tape(tape);
        check(bytes == shadows::encode_tape(shadows::shelter()), "round trip drift");
        check(shadows::encode_tape(shadows::decode_tape(bytes)) == bytes, "unstable encoding");
    } else if (command == "section_rays") {
        test_sections(tape);
    } else if (command == "hits") {
        test_hits(tape);
    } else if (command == "buffered") {
        test_buffered(tape);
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
