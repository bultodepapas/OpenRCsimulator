#include "soil.hpp"

#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <limits>

using namespace soil;
constexpr double dt = 1.0 / 240;
constexpr int center = 24 * cols + 10;
constexpr double patch = length * width * area;

static void require(bool ok, const char *message) {
    if (!ok) {
        std::cerr << "FAILED: " << message << '\n';
        std::exit(1);
    }
}

static double solids(const Tray &tray) {
    double total = 0;
    for (const auto &c : tray) total += c.loose;
    return total * density * area;
}

static bool same(const Tray &a, const Tray &b) {
    for (size_t i = 0; i < a.size(); ++i)
        if (a[i].loose != b[i].loose || a[i].packed != b[i].packed) return false;
    return true;
}

static Result checked_step(Tray &tray, const Sample &s) {
    const double before = solids(tray);
    Result r;
    require(step(tray, s, r), "accepted step");
    require(std::abs(before - solids(tray)) <= 1e-12, "dry mass");
    require(r.compacted_work_j >= 0 && r.support_n >= 0, "unilateral pressure and compaction");
    const double work = (s.slip_n * r.force_north + s.slip_e * r.force_east) * s.dt;
    require(work <= 0 && std::abs(work + r.shear_work_j) < 1e-12, "passive shear");
    require(r.displaced_kg * cutting_j_m3 / density <= -work + 1e-12, "excavation budget");
    return r;
}

static void support() {
    for (double load_n : {6.77, 13.54, 20.31, 100.0}) {
        Tray tray{};
        const double pressure = load_n / patch;
        const double packing = layer * std::min(max_strain, pressure / yield_modulus);
        const double depth = load_n / 6500 + layer * pressure / elastic_modulus + packing;
        const Sample press{24, 10, depth, 0, 0, dt};
        const auto first = checked_step(tray, press);
        require(std::abs(first.support_n - load_n) < 1e-11, "known plate load");
        require(std::abs(tray[center].height() + packing) < 1e-14, "permanent settlement");
        require(first.compacted_work_j > 0 && first.displaced_kg == 0, "loading work");
        const Tray after = tray;
        require(checked_step(tray, {24, 10, -0.01, 4, -3, dt}).support_n == 0, "unloaded spin");
        require(checked_step(tray, press).compacted_work_j == 0 && same(after, tray), "shakedown");
        const auto partial = checked_step(tray, {24, 10, (depth + packing) * 0.5, 0, 0, dt});
        require(std::abs(partial.support_n - 0.5 * load_n) < 1e-11, "elastic unloading");
    }
    Tray bare{};
    for (auto &c : bare) c = {0, 0};
    require(std::abs(checked_step(bare, {24, 10, layer + 0.002, 0, 0, dt}).support_n - 13)
            < 1e-11, "tire alone supports on bed");
}

static void shear_and_restore() {
    Tray tray{};
    const Sample cut{24, 10, 0.008, 1.5, -2, dt};
    const Result first = checked_step(tray, cut);
    require(first.displaced_kg > 0 && tray[center + length * cols].height() > 0 &&
            tray[center - 1].height() > 0 && tray[center - cols].height() == 0, "directional lips");
    const Tray saved = tray;
    const Result second = checked_step(tray, cut);
    require(second.support_n < first.support_n, "second pass crosses a lower surface");
    const Tray twice = tray;
    tray = saved;
    require(checked_step(tray, cut).support_n == second.support_n && same(tray, twice),
            "identical second pass after restore");
    Result unused;
    unused.support_n = -1;
    for (auto bad : {Sample{24, 10, 0.005, NAN, 0, dt}, Sample{24, 10, INFINITY, 0, 0, dt},
                      Sample{24, 10, 0.005, 0, 0, 0}, Sample{0, 10, 0.005, 0, 0, dt},
                      Sample{24, std::numeric_limits<int>::max(), 0, 0, 0, dt}})
        require(!step(tray, bad, unused) && same(tray, twice) && unused.support_n == -1, "rollback");
    tray[0].packed = 1;
    require(!step(tray, cut, unused) && tray[0].packed == 1, "corrupt checkpoint refused");
    tray = {};
    for (int i = 0; i < 30; ++i) checked_step(tray, {24, 10, 0.05, -30, 0, dt});
    require(std::abs(tray[center - cols].height() - ridge) < 1e-14, "saturated berm");
    require(tray[center].loose == tray[center + cols].loose, "share a saturated lip equally");
    Tray mirrored{};
    checked_step(mirrored, {24, 10, 0.05, 30, 0, dt});
    require(std::abs(tray[center].loose - mirrored[center + cols].loose) < 1e-14,
            "reverse transport mirrors the forward cut");
    const double mass = solids(tray);
    require(checked_step(tray, {24, 10, 0.05, -30, 0, dt}).displaced_kg < 1e-14 &&
            std::abs(mass - solids(tray)) < 1e-12, "full receiver leaves solids at source");
    std::cout << "Same intrusion, support (N) " << first.support_n << " then " << second.support_n << '\n';
}

static void refine() {
    double previous = 0, error = INFINITY;
    for (int hz : {240, 480, 960, 1920}) {
        Tray tray{};
        for (int i = 0; i < hz / 60; ++i)
            checked_step(tray, {24, 10, 0.008, 1.5, 0, 1.0 / hz});
        const double z = tray[center].height();
        require(z < 0 && std::abs(z - previous) < error, "refined rut depth");
        std::cout << hz << " Hz, rut (mm) " << -1000 * z << '\n';
        error = std::abs(z - previous);
        previous = z;
    }
}

// Advance 20 mm per tick. After 16 ticks the rear axle crosses the first
// front prints. Lateral scrub pushes soil away from the centerline.
using Axles = std::array<Sample, 4>;
static Axles pass(int tick) {
    Axles wheels;
    for (int i = 0; i < 4; ++i)
        wheels[i] = {tick + (i < 2 ? 24 : 8), i % 2 ? 20 : 6, 0.006, 0, i % 2 ? 1.5 : -1.5, dt};
    return wheels;
}

static void axle_checks() {
    Tray tray{};
    std::array<Result, 4> forces{};
    double fresh = 0;
    for (int tick = 0; tick < 20; ++tick) {
        auto samples = pass(tick);
        const Tray before = tray;
        require(step_patches(tray, samples, forces), "whole axle pair accepted");
        require(std::abs(solids(before) - solids(tray)) < 1e-12, "four wheels conserve solids");
        auto reversed = samples;
        std::reverse(reversed.begin(), reversed.end());
        Tray mirror = before;
        std::array<Result, 4> other{};
        require(step_patches(mirror, reversed, other) && same(tray, mirror), "wheel order independent");
        for (int i = 0; i < 4; ++i)
            require(forces[i].support_n == other[3 - i].support_n &&
                    forces[i].force_east == other[3 - i].force_east, "per-station force identity");
        if (tick == 0) fresh = forces[2].support_n;
        if (tick == 16) {
            require(forces[2].support_n < forces[0].support_n && forces[3].support_n < forces[1].support_n,
                    "both rear contacts experience the earlier front ruts");
            std::cout << "Rear left support (N) fresh " << fresh << ", at re-entry " << forces[2].support_n
                      << ", front on new path " << forces[0].support_n << '\n';
        }
    }
    const Tray checkpoint = tray;
    for (int fault = 0; fault < 3; ++fault) {
        auto bad = pass(20);
        if (fault == 0) bad[3].slip_e = NAN;
        if (fault == 1) bad[3].dt *= 0.5;
        if (fault == 2) bad[3].east = bad[2].east + width + 1; // shared lip only
        for (auto &r : forces) r.support_n = -1;
        require(!step_patches(tray, bad, forces) && same(tray, checkpoint), "no partial rut");
        for (const auto &r : forces) require(r.support_n == -1, "no partial forces");
    }
}

// Local binary exchange for the checked reference comparison. Refuse to
// overwrite existing files. Both readers run on the same little-endian host.
static void replay_fixture(const char *path) {
    require(!std::ifstream(path).good(), "use a fresh path for the fixture");
    std::ofstream stream(path, std::ios::binary);
    auto write = [&](double v) { stream.write(reinterpret_cast<const char *>(&v), sizeof(v)); };
    Tray tray{};
    for (int i = 0; i < 48; ++i) {
        Sample s{10 + i % 12, 8 + i % 3, i % 9 == 0 ? -0.02 : 0.008,
                 i < 24 ? 1.5 : -3.0, i % 2 == 0 ? 1.0 : -1.0, dt};
        if (i == 0) s = {24, 10, 0.05, -30, 0, dt};
        if (i == 1) s = {24, 10, 0.05, -0.001, 0.002, dt};
        if (i == 2) s = {24, 10, 0.05, 0, 0, dt};
        const auto r = checked_step(tray, s);
        write(s.north); write(s.east); write(s.intrusion); write(s.slip_n); write(s.slip_e); write(s.dt);
        write(r.support_n); write(r.force_north); write(r.force_east); write(r.shear_work_j);
        write(r.compacted_work_j); write(r.displaced_kg);
    }
    for (const auto &c : tray) { write(c.loose); write(c.packed); }
    tray = {};
    for (int tick = 0; tick < 20; ++tick) {
        std::array<Result, 4> forces{};
        require(step_patches(tray, pass(tick), forces), "axle pair trace");
        for (const auto &r : forces) {
            write(r.support_n); write(r.force_north); write(r.force_east); write(r.shear_work_j);
            write(r.compacted_work_j); write(r.displaced_kg);
        }
    }
    for (const auto &c : tray) { write(c.loose); write(c.packed); }
    stream.close();
    require(stream.good(), "writing reference trace");
}

int main(int argc, char **argv) {
    std::cout << std::setprecision(10);
    support();
    shear_and_restore();
    refine();
    axle_checks();
    if (argc == 2) replay_fixture(argv[1]);
    std::cout << "RCV_SOIL_NATIVE pass\n";
}
