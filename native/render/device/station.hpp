#pragma once
#include "extent.hpp"
#include "stik_fixture.hpp"
#include <stdexcept>
#include <string_view>

namespace shadows::lab {
// These two diagnostic modes change only the light grid. The 1024²
// fine camera target and the geometric light bounds stay fixed.
inline bool largeStationMap(std::string_view mode) {
    return mode=="flight-station-aa-2048-5-east" || mode=="flight-station-detail-2048-5-east";
}
inline unsigned lightSide(std::string_view mode) {
    return (largeStationMap(mode) || mode=="flight-contact-2048-north") ? 2048u : 1024u;
}
// Fixed Q03 elevations share the ordinary flight light and camera path.
// Preserve an exact overhead direction at noon.
inline int stationSun(std::string_view mode) {
    if (mode=="flight-station-aa-2-north") return 2;
    if (mode=="flight-station-aa-5-north" || mode=="flight-station-aa-5-east" ||
        mode=="flight-station-detail-5-east" || largeStationMap(mode)) return 5;
    if (mode=="flight-station-aa-12-north" || mode=="flight-station-aa-12-east") return 12;
    if (mode=="flight-station-aa-30-north") return 30;
    if (mode=="flight-station-aa-90-north") return 90;
    return 0;
}
inline bool detailMode(std::string_view mode) {
    return mode=="flight-station-detail-north" || mode=="flight-station-detail-5-east" ||
           mode=="flight-station-detail-2048-5-east";
}
inline bool stationAA(std::string_view mode) {
    return (stationSun(mode) && !detailMode(mode)) || mode=="flight-station-aa-north" || mode=="flight-off-station-aa-north";
}
inline unsigned stationRate(const stik::Fixture::Camera& lens,const stik::Box& bounds) {
    // The extrema of each perspective coordinate over a box in front
    // of the eye occur at corners. Keep a full output pixel of guard.
    if (bounds.empty()) return 1;
    double reach=1.25;
    for (unsigned i=0;i<8;++i) {
        const auto p=bounds.corner(i);
        const double along=double(p[0])*lens.north+double(p[2])*lens.east;
        const double across=double(p[0])*lens.east-double(p[2])*lens.north;
        const double distance=lens.distance-lens.horizontal*along-double(lens.down)*p[1];
        if (!(distance>0)) throw std::runtime_error("station bounds behind eye");
        const double vertical=lens.down*along-double(lens.horizontal)*p[1];
        reach=std::max(reach,std::max(std::abs(across),std::abs(vertical))*lens.distance/distance);
    }
    for (unsigned rate:{8u,4u,2u})
        if ((reach*outputWidth/lens.width+1)*rate<=512) return rate;
    return 1;
}
inline bool stationMode(std::string_view mode) {
    return stationAA(mode) || mode=="flight-station-north" ||
           detailMode(mode) || mode=="flight-off-station-north";
}
} // namespace shadows::lab
