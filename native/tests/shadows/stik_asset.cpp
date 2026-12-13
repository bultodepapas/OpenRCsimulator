#include "stik_asset.hpp"
#include "stik_fixture.hpp"
#include <algorithm>
#include <bit>
#include <cmath>
#include <fstream>
#include <iostream>
#include <limits>
#include <numbers>
#include <stdexcept>

namespace {
using namespace shadows::stik;
void require(bool condition, const char* reason) {
    if (!condition) throw std::runtime_error(reason);
}

float difference(const std::vector<Vertex>& actual, const std::vector<Vertex>& expected) {
    require(actual.size() == expected.size(), "wrong vertex count");
    float worst = 0;
    for (size_t i = 0; i < actual.size(); ++i) {
        const auto a = actual[i], b = expected[i];
        require(a.role == b.role && std::isfinite(a.x+a.y+a.z), "invalid Stik vertex");
        worst = std::max({worst, std::abs(a.x-b.x), std::abs(a.y-b.y), std::abs(a.z-b.z)});
    }
    return worst;
}

void gear(const Asset& asset, const Fixture& stock) {
    require(std::ranges::equal(asset.indices(),stock.indices), "changed triangle order");
    constexpr float mm[][3] = {{0,0,0},{20,0,0},{0,20,0},{0,0,42},{0,0,43},{0,0,44},
        {0,0,60},{18,8,60},{18,8,60},{0,0,0}};
    std::vector<Vertex> vertices;
    float worst = 0;
    for (unsigned i = 0; i < std::size(mm); ++i) {
        Pose pose;
        for (unsigned j = 0; j < 3; ++j) pose.compression[j] = .001f*mm[i][j];
        if (i == 7 || i == 8) {
            constexpr float bank = 12*std::numbers::pi_v<float>/180;
            pose.up = {std::sin(bank), std::cos(bank), 0};
            pose.steering = -20*std::numbers::pi_v<float>/180;
        }
        asset.positions(pose, vertices);
        // The reference applies the bank to the model as well.
        for (auto& v : vertices) {
            const auto x = pose.up[1]*v.x - pose.up[0]*v.y;
            v.y = pose.up[0]*v.x + pose.up[1]*v.y;
            v.x = x;
        }
        const auto error = difference(vertices, stock.frames.at(i));
        std::cout << "gear " << i << " max " << error << " m\n";
        worst = std::max(worst, error);
    }
    require(worst < 2e-6f, "gear position mismatch");
}

void motion(const Asset& asset, const char* path, bool broken) {
    static_assert(std::endian::native == std::endian::little);
    std::ifstream file(path, std::ios::binary);
    std::vector<Vertex> actual;
    std::vector<float> xyz((broken ? 250072 : 251158)*3);
    float worst = 0;
    for (unsigned sample = 0; sample < (broken ? 4u : 72u); ++sample) {
        std::array<float,10> input{};
        file.read(reinterpret_cast<char*>(input.data()), sizeof(input));
        file.read(reinterpret_cast<char*>(xyz.data()), xyz.size()*sizeof(float));
        require(bool(file), "missing installed motion sample");
        Pose p{{input[0],input[1],input[2],input[3]},input[4],input[5],input[6],
               {input[7],input[8],input[9]}};
        p.broken = broken;
        asset.positions(p, actual);
        require(actual.size()*3 == xyz.size(), "wrong witness length");
        for (size_t j = 0; j < actual.size(); ++j) {
            const auto v = actual[j];
            const float dx = v.x-xyz[3*j], dy = v.y-xyz[3*j+1], dz = v.z-xyz[3*j+2];
            require(std::isfinite(dx+dy+dz), "nonfinite motion");
            worst = std::max(worst, std::sqrt(dx*dx+dy*dy+dz*dz));
        }
    }
    require(file.peek() == EOF, "trailing motion data");
    std::cout << "articulation max " << worst << " m\n";
    require(worst < 2e-5f, "articulation mismatch");
}
} // namespace

int main(int argc, char** argv) try {
    require(argc >= 2 && argc <= 5, "expected Stik asset and optional fixture and motion");
    Asset asset(argv[1]);
    std::vector<Vertex> vertices;
    asset.positions({}, vertices);
    require(vertices.size() == 251158 && asset.indices().size() == 529092, "incomplete Stik geometry");
    const auto neutral = vertices;
    Pose broken;
    broken.broken = true;
    asset.positions(broken, vertices);
    require(vertices.size() == 250072 && asset.indices(true).size() == 528006 &&
            asset.surfaces(true).size() == 136 && asset.surfaces().size() == 135 &&
            std::ranges::max(asset.indices(true)) < vertices.size(), "wrong broken geometry");
    asset.positions({}, vertices);
    require(neutral == vertices, "damage survived reset");
    for (unsigned i = 0; i < 5; ++i) {
        Pose invalid;
        if (i == 0) invalid.compression[1] = -.001f;
        if (i == 1) invalid.up = {0,0,0};
        if (i == 2) invalid.degrees[0] = 21;
        if (i == 3) invalid.throttle = 1.1f;
        if (i == 4) invalid.wheelAngle[2] = std::numeric_limits<float>::quiet_NaN();
        bool refused = false;
        try { asset.positions(invalid, vertices); }
        catch (const std::runtime_error&) { refused = true; }
        require(refused && vertices == neutral, "rejected pose changed the model");
    }
    if (argc >= 3) gear(asset, read(argv[2]));
    if (argc >= 4) motion(asset, argv[3], false);
    if (argc == 5) motion(asset, argv[4], true);
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
