// VQ-04b-S11. One admitted pair per row, in A then B order regardless of launch order.
// The reader owns identity, sample windows and completion checks. No renderer dependency.
#include "percentile.hpp"

#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <numeric>

namespace {
using Series = std::vector<double>;
double median(Series v) {
    std::sort(v.begin(),v.end());
    return std::midpoint(v[(v.size()-1)/2], v[v.size()/2]);
}
std::array<double,5> read_arm(unsigned n) {
    Series values(n);
    for (double& value : values)
        if (!(std::cin >> value) || !std::isfinite(value) || value < 0)
            throw std::runtime_error("invalid timing sample");
    using shadows::reference::percentile;
    return {median(values), percentile(values,50), percentile(values,95), percentile(values,99),
            *std::max_element(values.begin(),values.end())};
}
}

int main() try {
    std::ios::sync_with_stdio(false);
    std::cin.tie(nullptr);
    unsigned pairs = 0, samples = 0;
    // read_arm retains only one arm at a time, even in multi-minute captures.
    if (!(std::cin >> pairs >> samples) || !pairs || !samples || pairs > 1000 ||
        samples > 1900000 || samples > 12000000/pairs)
        throw std::runtime_error("invalid pair dimensions");
    std::array<Series,5> deltas;
    std::cout << std::setprecision(17);
    for (unsigned i=0; i<pairs; ++i) {
        const auto a = read_arm(samples), b = read_arm(samples);
        for (unsigned q=0; q<a.size(); ++q) {
            deltas[q].push_back(b[q]-a[q]);
            std::cout << a[q] << ' ' << b[q] << ' ' << b[q]-a[q] << ' ';
        }
        std::cout << '\n';
    }
    if (!(std::cin >> std::ws).eof()) throw std::runtime_error("trailing pair data");
    for (const auto& changes : deltas) std::cout << median(changes) << ' ';
    std::cout << '\n';
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
