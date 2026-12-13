#pragma once
#include <algorithm>
#include <stdexcept>
#include <vector>

namespace shadows::reference {
inline double percentile(std::vector<double> series, unsigned percent) {
    if (series.empty() || percent < 1 || percent > 100) throw std::runtime_error("invalid series");
    const auto rank = (percent*series.size()+99)/100-1;
    std::nth_element(series.begin(),series.begin()+rank,series.end());
    return series[rank];
}
} // namespace shadows::reference
