#pragma once
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <numbers>
#include <span>
#include <stdexcept>
#include <string_view>

namespace shadows {
inline void math_case(std::string_view id, std::span<const double> v) {
    const double rad = std::numbers::pi / 180;
    std::cout << std::setprecision(17);
    if (id == "M01" && v.size() == 5) {
        const double available = v[0] - 2*v[1] - 1;
        const double old = 2*v[2] / available;
        const double pitch = 2*v[2] / (available - 2*v[4]);
        const double error = v[3] - old * std::round(v[3] / old);
        const double index = std::floor(v[0]/2 + (v[2]+error)/old + v[1]);
        std::cout << old << ' ' << index << ' ' << pitch << ' '
                  << v[0]/2 + v[2]/pitch + 0.5 + v[1];
    } else if (id == "M06" && v.size() == 8) {
        const double pitch = v[0]/v[1];
        for (double angle : {v[3], v[4]})
            std::cout << std::max(0., 1 - v[2]*std::sin(angle*rad)/pitch) << ' ';
        for (double edge : {v[5], v[6]})
            std::cout << int(v[7] >= edge) << ' ';
    } else if (id == "M07" && v.size() == 8) {
        const double slope = v[2]-v[3];
        const double delta = slope * v[0]*v[4];
        std::cout << std::abs(slope)*v[0]/2 << ' ' << delta << ' ' << v[1]+delta << ' '
                  << std::max(v[5],v[6])/std::min(v[5],v[6]) << ' ' << v[7]/std::min(v[5],v[6])/2;
    } else if (id == "M08" && v.size() == 10) {
        const double step = v[0]/65535;
        const float z = static_cast<float>(v[5]);
        const double dz = std::nextafter(z, 1.f) - z;
        // Uniform binary16 spacing between 0.5 and 1.
        const double penultimate = std::round(2048 * (65534./65535)) / 2048;
        std::cout << step << ' ' << v[1] << ' ' << std::round(v[1] - v[2]/std::sin(v[3]*rad)/step)
                  << ' ' << dz*v[4] << ' ' << penultimate;
        for (int i : {6,8})
            std::cout << ' ' << (static_cast<float>(v[i]+v[i+1])-static_cast<float>(v[i]));
    } else {
        throw std::runtime_error("unknown math case or wrong input size");
    }
    std::cout << '\n';
}
} // namespace shadows
