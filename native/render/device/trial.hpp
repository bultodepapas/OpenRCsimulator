#pragma once
#include "scene_v1.hpp"
#include "../shadows/core/cascades.hpp"
#include "station.hpp"
#include "stik_check.hpp"
#include <string_view>
#include <algorithm>
#include <array>
#include <cmath>
#include <iostream>
#include <numbers>
#include <stdexcept>

namespace shadows::lab {
struct Draw {
    float vertices[3][4], light[4], eye[4];
    uint32_t flags[4];
    float inset[4];
    float cascade[4]; // near centre, overlap start and end (positive camera depth)
};
inline bool zoomFault(std::string_view fault) {
    return fault=="radial" || fault=="step" || fault=="unmixed" ||
           fault=="split-lag" || fault=="grid-lag" || fault=="border";
}
inline std::string_view tape_digest(std::string_view mode) {
    return mode=="section" || mode=="cascade" || mode=="cascade-zoom" ? "9d26348b68b6391f3079a8c60c0062cadfd8d2a0528778d0ac75110ff53682b6"
                           : "9ae46f9216665f7b1a4041b629812acc127973cad256aa01c9a6aae9bc808db4";
}
constexpr size_t maxProbes = 128;
using Readback = std::array<float, 8 * maxProbes>;

struct Probe {
    int x, y, id;
    bool blocked;
    bool edge = false;
    double height = 0;
};

struct Trial {
    Draw draw{};
    std::vector<Probe> probes;
    double roofWeight{};
    // Analytic camera and light intersections on four cuts. Sample well
    // inside each edge so footprint and hard-map comparisons are unambiguous.
    void section(unsigned index) {
        constexpr double centre[]{0,4,0,1.5,2,2.5,4,2.5,2,1.5,0,0,0,0,0};
        constexpr double lift[]{0,0,0,.02,.10,.50,.50,.50,.10,.02,0,0,0,0,0};
        if (index>=std::size(centre)) throw std::runtime_error("invalid section frame");
        const double wing = 4+lift[index];
        probes.clear();
        probes.reserve(maxProbes);
        for (const double z : {.125,1.875,2.125,4.125}) {
            const bool withinRoof = z < 2;
            const bool withinWing = index!=13 && std::abs(z-centre[index]) < 1;
            for (int i=0; i<32; ++i) {
                const double x = -2+.0625+.25*i;
                auto roofAt = [&](double a) { return withinRoof && a>1 && a<3; };
                auto wingAt = [&](double a) { return withinWing && a>3.5 && a<4.5; };
                const int id = wingAt(x) ? 3 : roofAt(x) ? 2 : 1;
                const double h = id==3 ? wing : id==2 ? 2. : 0.;
                const bool blocked = (h<2 && roofAt(x+2-h)) ||
                                     (h<wing && index!=12 && wingAt(x+wing-h));
                probes.push_back({int((.5+(x-draw.eye[0])*draw.eye[2])*outputWidth),
                                  int((.5+(z-draw.eye[1])*draw.eye[3])*outputHeight),id,blocked,false,h});
            }
        }
    }
    // The primary view is orthographic, looking down from y=16. Use a
    // common conservative Z range and different XY fits for the two maps.
    void fit_layers(const Frame& frame, unsigned index, unsigned view, std::string_view fault) {
        const double sign = view==1 ? -1 : 1;
        const double width=index==15 ? 16 : 8;
        const double height=width*outputHeight/outputWidth;
        // Move the overlap across the roof and pan in fixed increments.
        const double shift=index==15 ? 0 : (int(index%5)-2)*.075;
        if (index!=15) {
            draw.eye[0]=(int(index)-7)*.0625f;
            draw.eye[1]=0;
            draw.eye[2]=float(sign/(2*width));
            draw.eye[3]=float(sign/(2*height));
            section(index);
        }
        const core::Lens lens{-width,width,-height,height,11+shift,17+shift,true};
        const core::Camera camera{{draw.eye[0],16,draw.eye[1]},{sign,0,0},{0,0,sign},{0,-1,0}};
        std::array<Point,12> bounds{};
        size_t count=0;
        for (const auto& t : frame.triangles)
            if (t.casts) for (Point p : {t.a,t.b,t.c}) bounds.at(count++)=p;
        const auto casters=std::span(bounds).first(count);
        for (unsigned i=0; i<2; ++i) {
            const unsigned size=i ? 512 : 1024;
            const auto layers=core::fit(lens,camera,frame.light,{2,0,18,18,{size,2,0,.125}},casters);
            core::pack(layers,i,{},casters);
            const auto roof=core::select(layers,14.);
            roofWeight=roof.first==1 ? 1. : roof.weight;
            const auto& layer=layers.slices[i];
            if (layer.z0<-64 || layer.z1>64) throw std::runtime_error("depth outside fixed span");
            float* centre=i ? draw.inset : draw.cascade;
            centre[0]=float(layer.centreU);
            centre[1]=float(layer.centreV);
            (i ? draw.inset[2] : draw.light[2])=float(size*layer.pitch);
            draw.cascade[2]=float(layers.slices[1].expandedBegin);
            draw.cascade[3]=float(layers.slices[0].expandedEnd);
        }
        draw.flags[3]=fault=="layer" ? 6u : fault=="overlap" ? 7u : 5u;
    }
    Trial() = default;
    Trial(const Frame &frame, uint32_t index, uint32_t view) {
        const bool close = view == 2, low = index == 15;
        if (std::abs(frame.light.z) > 1e-9 || frame.light.y < 0.08)
            throw std::runtime_error("unsupported light in shelter tape");
        draw.light[0] = float(frame.light.x);
        draw.light[1] = float(frame.light.y);
        draw.light[2] = 32;
        draw.light[3] = 128;
        auto &eye = draw.eye;
        eye[0] = low ? float(4 - 4 * frame.light.x / frame.light.y) : 0;
        eye[1] = low || close ? 4 : 0;
        eye[2] = (view == 1 ? -1.f : 1.f) / (close ? 5 : 32);
        eye[3] = eye[2] * outputWidth / outputHeight;
        probes.reserve(7);
        auto probe = [this, &eye](double x, double z, int id, bool blocked) {
            probes.push_back({int((0.5 + (x - eye[0]) * eye[2]) * outputWidth),
                              int((0.5 + (z - eye[1]) * eye[3]) * outputHeight), id, blocked});
        };
        // Independent answers for the frozen shelter tape. All checks lie
        // inside a face, well clear of triangle or shadow-boundary ties.
        if (!low && !close) {
            probe(2, 0.125, 2, index == 0 || index == 2 || index == 10 || index == 11 || index == 14);
            probe(0, 0.125, 1, true);
            probe(-4.5, 4.5, 4, false);
            // Just inside the eave and on the newly exposed runway beyond it.
            const bool crossing = (index >= 3 && index <= 5) || (index >= 7 && index <= 9);
            probe(2, 1.875, 2, crossing);
            probe(0, 2.125, 1, crossing);
        }
        probe(eye[0], 4.125, 1, index == 1 || index == 6 || low);
        probe(eye[0] - 2, 4.125, 1, false);
        // In the 5 m view sample 1.5 pixels inside the s=4 wing.
        if (close)
            probes.push_back({outputWidth/2, outputHeight/2-outputWidth/5+1, 1, true, true});
        if (probes.size() > maxProbes)
            throw std::runtime_error("probe budget exceeded");
        for (const auto &tri : frame.triangles) {
            if (tri.id > 4 || tri.a.y != tri.b.y || tri.a.y != tri.c.y)
                throw std::runtime_error("unsupported fixture primitive");
            for (auto p : {tri.a, tri.b, tri.c}) {
                if (std::abs(p.x * frame.light.y - p.y * frame.light.x) > 15.9 || std::abs(p.z) > 15.9 ||
                    std::abs(p.x * frame.light.x + p.y * frame.light.y) > 63.9)
                    throw std::runtime_error("outside fixed shadow volume");
            }
        }
    }

    // The fixture moves one rigid wing. Bound every vertex in light space
    // before withdrawing any of its triangles from the world pass.
    void fit_actor(const Frame &frame, double span) {
        double left = 1e9, right = -1e9, bottom = 1e9, top = -1e9;
        for (const auto &t : frame.triangles) {
            if (t.id != 3 || !t.casts) continue;
            for (auto p : {t.a, t.b, t.c}) {
                const double u = p.x * frame.light.y - p.y * frame.light.x;
                left = std::min(left, u);
                right = std::max(right, u);
                bottom = std::min(bottom, p.z);
                top = std::max(top, p.z);
            }
        }
        if (left > right) return;
        if (std::max(right - left, top - bottom) > span * (1 - 4.0 / 512))
            return; // Leave every triangle in the world pass.
        draw.inset[0] = float((left + right) * 0.5);
        draw.inset[1] = float((bottom + top) * 0.5);
        draw.inset[2] = float(span);
    }

    // Trace through the centre of the world texel addressed by this camera pixel.
    // Only horizontal, axis-aligned rectangular pairs occur in the pinned shelter.
    double world_depth(const Frame& frame, Probe p, bool snap, bool farLayer=false) const {
        const double x = draw.eye[0] + ((p.x+.5)/outputWidth-.5)/draw.eye[2];
        const double z = draw.eye[1] + ((p.y+.5)/outputHeight-.5)/draw.eye[3];
        const double height = p.id == 2 ? 2. : p.id == 4 ? .01 : p.height;
        return tapDepth(frame,{x,height,z},snap,farLayer);
    }

    double tapDepth(const Frame& frame, Point point, bool snap, bool farLayer, bool* lit=nullptr) const {
        const auto [x,height,z]=point;
        const auto light=frame.light;
        if (lit) *lit=true;
        const double pitch = farLayer ? draw.inset[2]/512. : draw.light[2]/1024.;
        const auto* shift = farLayer ? draw.inset : draw.cascade;
        auto centre = [&](double u, double c) { return c+(std::floor((u-c)/pitch)+.5)*pitch; };
        const double u = centre(x*light.y-height*light.x,shift[0]), v = centre(z,shift[1]);
        const double halfSpan=farLayer ? draw.inset[2]*.5 : draw.light[2]*.5;
        if (!(std::abs(u-shift[0])<halfSpan && std::abs(v-shift[1])<halfSpan))
            throw std::runtime_error("probe outside depth layer");
        double nearest = 1;
        for (const auto& t : frame.triangles) {
            if (!t.casts || (draw.flags[3]<5 && draw.inset[2] > 0 && t.id == 3)) continue;
            const double y = t.a.y, left = std::min({t.a.x,t.b.x,t.c.x}), right = std::max({t.a.x,t.b.x,t.c.x});
            // A rasterizer may interpolate from endpoints snapped to 1/256 texel.
            // Keep vertex Z unchanged.
            auto projected = [&](double edge) {
                const double q = edge*light.y-y*light.x;
                return snap ? shift[0]+std::round((q-shift[0])*256/pitch)*pitch/256 : q;
            };
            const double a = projected(left), b = projected(right);
            if (u < a || u > b || v < std::min({t.a.z,t.b.z,t.c.z}) || v > std::max({t.a.z,t.b.z,t.c.z})) continue;
            const double hit = left+(right-left)*(u-a)/(b-a);
            nearest = std::min(nearest,.5-(hit*light.x+y*light.y)/draw.light[3]);
            if (lit && y>height) *lit=false;
        }
        return nearest;
    }

    void check(const Frame& frame, const float *pixels, bool off, bool dark) const {
        const bool sectionMode = draw.flags[3]>=2, layered = draw.flags[3]>=5;
        if (sectionMode) std::cout << " cut_samples=" << probes.size();
        if (layered) std::cout << " near_pitch=" << draw.light[2]/1024 << " far_pitch=" << draw.inset[2]/512
                               << " overlap=" << draw.cascade[2] << "," << draw.cascade[3]
                               << " roof_weight=" << roofWeight;
        for (const auto &p : probes) {
            const float visibility = off || !p.blocked ? 1.f : (p.edge && draw.flags[2] ? 0.5f-1.5f*5*32/outputWidth : 0.f);
            const float gray = .125f + (dark ? 0.f : 1.f - draw.inset[3] * (1.f - visibility));
            const std::array expected = p.id == 4 ? std::array{1.f, 0.f, 0.f} : std::array{gray, gray, gray};
            if (!sectionMode) std::cout << " p" << p.x << ',' << p.y << "=" << p.id << ',' << pixels[0] << ',' << pixels[4] << ','
                      << pixels[5];
            if (pixels[3] != float(16 * draw.flags[1] + p.id))
                throw std::runtime_error("wrong surface or stale stamp");
            if (layered) {
                const double farIdeal=world_depth(frame,p,false,true), farRaster=world_depth(frame,p,true,true);
                if (!(std::min(std::abs(pixels[1]-farIdeal),std::abs(pixels[1]-farRaster)) < 2e-6))
                    throw std::runtime_error("far cascade depth mismatch");
                const double weight=p.id==2 ? roofWeight : p.id==3 ? 0 : 1;
                if (!(std::abs(pixels[2]-weight)<1e-5))
                    throw std::runtime_error("cascade weight mismatch");
            } else if (sectionMode && !(std::abs(pixels[1]-p.height) < 1e-5))
                throw std::runtime_error("receiver height mismatch");
            for (int i = 0; i < 3; ++i)
                if ((!sectionMode || i!=1) && (!layered || i!=2) && !(std::abs(pixels[i] - expected[i]) < 1e-5f))
                    throw std::runtime_error("linear light mismatch");
            if (!(pixels[4] >= 0 && pixels[4] <= 1 && std::abs(pixels[5] - visibility) < 1e-5f))
                throw std::runtime_error("depth or visibility mismatch");
            const double ideal = off ? 1. : world_depth(frame,p,false);
            const double raster = off ? 1. : world_depth(frame,p,true);
            if (!(std::min(std::abs(pixels[4]-ideal),std::abs(pixels[4]-raster)) < 2e-6))
                throw std::runtime_error("world depth mismatch");
            pixels += 8;
        }
        std::cout << '\n';
    }
};

// Preserve the authored order. Merge only contiguous ranges with identical
// raster state. A legacy capture has no material metadata and keeps both faces.
inline std::vector<stik::Surface> batches(const stik::Fixture& model) {
    std::vector<stik::Surface> result;
    uint32_t end = 0;
    for (auto s : model.surfaces) {
        if (!s.count || s.count%3 || s.first!=end || s.count>model.indices.size()-end)
            throw std::runtime_error("bad Stik draw range");
        end += s.count;
        if (result.empty() || s.first==model.fieldStart || result.back().twoSided!=s.twoSided)
            result.push_back(s);
        else
            result.back().count += s.count;
    }
    if (!result.empty() && end!=model.indices.size())
        throw std::runtime_error("incomplete Stik ranges");
    return result;
}

inline bool lowSunFlight(std::string_view mode) {
    return mode=="flight-low" || mode=="flight-low-north" || mode=="flight-low-mesh-north";
}
inline bool groundPass(std::string_view mode) {
    return mode=="contact" || mode=="flight-contact" || mode=="flight-contact-north" ||
           mode=="flight-contact-2048-north" ||
           mode=="flight-contact-mesh" || mode=="flight-contact-side" ||
           mode=="flight-contact-side-north" || lowSunFlight(mode);
}
// A second eye raster shares the pose, light map, lens and output pixel
// boundaries. The negative strength field also carries the grid rate.
inline Draw stationTile(Draw& main,unsigned rate) {
    const float pitch=main.vertices[0][3]/outputWidth;
    main.inset[3]=-float(rate);
    Draw tile=main;
    tile.vertices[1][0]=tile.vertices[1][1]=1024;
    tile.vertices[0][3]=1024*pitch/rate;
    tile.eye[2]=tile.eye[3]=1/tile.vertices[0][3];
    return tile;
}
inline void reportStationTile(unsigned rate,unsigned stamp,unsigned draws) {
    // Encoding evidence only. The matching completion and any display
    // callback are recorded independently after the main camera draw.
    std::cout << "station_grid=" << rate << " stamp=" << stamp << " tile_draws=" << draws
              << " tile_bytes=" << 1024u*1024u*(8u+4u) << '\n';
}
inline bool unshadowedFlight(std::string_view mode) {
    return mode=="flight-off-station-aa-north" || mode=="flight-off-station-north" || mode=="flight-off" || mode=="flight-off-north" || mode=="flight-off-mesh";
}
// The grouped audit packs half the visible ground loss in the
// fractional part of the independent linear colour stamp. Below 512
// the binary32 step is at most 1/32768, exact for 64 x 256 hard taps.
inline void stationGearStamp(Draw& draw,stik::GearAudit& audit,unsigned stamp) {
    audit.resolved=true;
    if (stamp>31) throw std::runtime_error("station gear stamp exhausted");
    draw.flags[3]=17;
}
inline bool gearPass(std::string_view mode) {
    return (stationMode(mode) && !unshadowedFlight(mode)) ||
           (mode!="contact" && groundPass(mode));
}
inline bool flightMode(std::string_view mode) {
    return stationAA(mode) || gearPass(mode) || unshadowedFlight(mode) || mode=="flight-launch" ||
           mode=="flight-mesh" || mode=="flight" || mode=="flight-north";
}
// Gear captures use the same grouped audit as --audit-gear. They must
// never select the ordinary single-view path on an unsupported mode.
inline std::string_view gearDirectory(std::string_view mode, std::string_view option) {
    constexpr std::string_view prefix="--audit-gear=";
    if (!option.starts_with(prefix)) return {};
    option.remove_prefix(prefix.size());
    if (!gearPass(mode) || option.empty())
        throw std::runtime_error("expected runway flight and gear frames directory");
    return option;
}
inline bool pilotApron(std::string_view mode) {
    return mode=="apron-flight-pilot" || mode=="apron-flight-auto" || mode=="apron-flight-detail" ||
           mode=="apron-flight-resolve" || mode=="apron-flight-field";
}
inline bool flightProjected(std::string_view mode) {
    return mode=="apron-flight-d16" || mode=="apron-flight-d16-field";
}
inline bool fieldD16(std::string_view mode) {
    return mode=="apron-field-d16" || mode=="apron-flight-d16-field";
}
inline bool flightApron(std::string_view mode) {
    return flightProjected(mode) || mode=="apron-flight" || mode=="apron-flight-crop" || mode=="apron-flight-span" || pilotApron(mode);
}
inline bool projectedApron(std::string_view mode) {
    return flightProjected(mode) || mode=="apron-grid-d16" || fieldD16(mode);
}
inline bool fittedApron(std::string_view mode) {
    return projectedApron(mode) || mode=="apron-grid" || mode=="apron-mask" || mode=="apron-crop" || mode=="apron-pan" ||
           mode=="apron-zoom" || mode=="apron-zoom-crop" || flightApron(mode);
}
inline bool movingApron(std::string_view mode) {
    return mode=="apron-fade" || fittedApron(mode);
}
inline bool pairedApron(std::string_view mode) {
    return mode=="apron-split" || movingApron(mode);
}
inline unsigned apronViews(std::string_view mode) {
    return movingApron(mode) ? 44 : mode=="apron-split" ? 22 : 10;
}
inline bool apronPair(std::string_view mode, unsigned view) {
    return movingApron(mode) || (mode=="apron-split" && view>=10);
}
inline bool splitFault(std::string_view mode, std::string_view fault) {
    if (mode=="apron-flight-resolve") return fault=="centre-only";
    if (mode=="apron-flight-detail") return fault=="lost-footprint";
    if (mode=="apron-flight-pilot") return fault=="frozen-lens";
    if (mode=="apron-flight-span") return fault=="span-lag" || fault=="field-clip";
    if (mode=="apron-flight-crop") return fault=="cull";
    if (mode=="apron-flight" || mode=="apron-flight-d16") return fault=="depth-lag" || fault=="bad-backup";
    if (mode=="apron-zoom") return fault=="lens-lag" || fault=="lag" || fault=="bad-backup";
    if (mode=="apron-mask" || mode=="apron-crop" || mode=="apron-zoom-crop") return fault=="cull";
    if (mode=="apron-pan") return fault=="mask-lag" || fault=="eye-lag" || fault=="field-lag" || fault=="actor-lag";
    if (mode=="apron-grid-d16") return fault=="origin" || fault=="decode";
    if (mode=="apron-grid") return fault=="origin" || fault=="shared";
    if (mode=="apron-fade") return fault=="lag";
    return fault=="strut" || fault=="joint" || fault=="swap" || fault=="duplicate" || fault=="unfit" || fault=="clipped";
}

// Install only on the local depth-pass copy. The eye still needs both grids.
inline void actorProjection(Draw& draw) {
    draw.light[2]=draw.inset[2];
    if (draw.flags[3]!=13) {
        draw.cascade[0]=draw.inset[0];
        draw.cascade[1]=draw.inset[1];
    }
}

// The authored roof is the first quad of the apron batch. Omit its six
// indices in the eye pass only. Fault 12 also culls its light contribution.
inline void maskRoof(stik::Surface& range, const Draw& draw, bool eye) {
    if (!draw.flags[0] || range.first!=draw.flags[0]) return;
    if (draw.flags[3]!=12 && !(eye && draw.flags[3]==11)) return;
    if (range.count<=6) throw std::runtime_error("missing apron after roof");
    range.first+=6;
    range.count-=6;
}

// No actor draw may cross the field boundary, even with equal cull modes.
inline bool selected(const stik::Surface& range, const Draw& draw, bool actor) {
    if (!draw.flags[0]) return true;
    const auto first = draw.flags[0];
    if (range.first<first && range.first+range.count>first)
        throw std::runtime_error("Stik draw straddles map owners");
    if (actor && draw.flags[3]==15) return false; // Incorrectly use eye culling for the light.
    if (actor && draw.flags[3]==8) return true; // Duplicate the shelter into the actor pass.
    return (range.first<first)==actor;
}

inline std::vector<uint32_t> mesh_indices(const stik::Fixture& model, bool omitWire, uint32_t& shadowIndices) {
    auto ids = model.indices;
    shadowIndices = uint32_t(ids.size());
    if (omitWire) {
        // Only move complete triangles inside the straight wire segment to the
        // end of this fault draw. Leave the wheel, axle stub and collar intact.
        const auto &rest = model.frames.front();
        std::vector<uint32_t> wire;
        ids.clear();
        for (auto it = model.indices.begin(); it != model.indices.end(); it += 3) {
            const bool inside = std::all_of(it, it+3, [&](uint32_t index) {
                auto p = rest[index];
                return p.role == 5 && p.y > -.208f && p.y < -.146f;
            });
            auto &target = inside ? wire : ids;
            target.insert(target.end(), it, it+3);
        }
        if (wire.empty()) throw std::runtime_error("wire control has no faces");
        shadowIndices = uint32_t(ids.size());
        ids.insert(ids.end(), wire.begin(), wire.end());
    }
    const auto n = uint32_t(model.frames.front().size());
    ids.insert(ids.end(), {n, n+1, n+2, n, n+2, n+3});
    return ids;
}

inline bool prepare(Trial& trial, stik::View& projection, const Frame& frame,
                    const stik::Fixture* model, unsigned i, unsigned view, unsigned stamp,
                    std::string_view mode, std::string_view fault) {
    const bool split = mode == "split" || mode == "half" || mode == "undersized";
    if (model) {
        const unsigned orientation = mode=="tail" ? view/2 : movingApron(mode) ? view/22 :
                                     mode=="apron-split" && view>=10 ? (view-10)/6 : view;
        projection = mode.starts_with("phase-") ? stik::View{0,1,0,4,0,1,0} : stik::view(*model,i,orientation,flightApron(mode));
        if (mode=="tail") projection.omitRudder = view%2;
        auto &draw = trial.draw;
        if (movingApron(mode)) {
            // Sweep the end of world coverage across the stationary field.
            // Reverse the motion and the band together on the return pass.
            projection.sweep = true;
            projection.flightSweep = flightApron(mode);
            projection.hideRoof = mode=="apron-mask";
            projection.crop = mode=="apron-crop" || mode=="apron-zoom-crop" || mode=="apron-flight-crop";
            if (projection.crop) {
                // Only the synthetic sweep needs extra clearance. Retain
                // the actual aircraft height through the reciprocal passes.
                if (!projection.flightSweep) projection.lift += .12f;
                projection.width = 1.5f;
                projection.center = projection.flightSweep ? -1.625f : -1.67f;
            }
            const int step = int(view/2)%11 - 5;
            projection.perspective = projection.flightSweep || mode=="apron-zoom" || mode=="apron-zoom-crop";
            if (projection.perspective) {
                // Span in metres at the target. Keep the lens fixed within
                // each primary/backup pair, including on the reverse leg.
                projection.width = projection.crop ? 1.375f+step*projection.heading/64 :
                                                     (projection.flightSweep ? 4.25f : 3.5f)+step*projection.heading/32;
                projection.pilotLens = pilotApron(mode);
                if (projection.pilotLens) {
                    // Cut between 20, 50 and 100 m with the stock vertical
                    // lens and constant autozoom law. Aim at the ground.
                    constexpr int distances[]{20,50,100,100,50,20,20,50,100,100,50};
                    const auto station = view/2%11;
                    projection.detail = mode=="apron-flight-detail";
                    projection.fieldOnly = mode=="apron-flight-field";
                    projection.resolve = projection.fieldOnly || mode=="apron-flight-resolve";
                    const bool distant = projection.detail || projection.resolve;
                    const bool automatic = distant || mode=="apron-flight-auto";
                    const float range = distant ? 100 : distances[station];
                    // No Club cell offset in apron views. Signed sample rate
                    // selects the runway resolve or its field-only control.
                    if (projection.resolve && fault!="centre-only")
                        draw.cascade[3] = projection.fieldOnly ? -16.f : 16.f;
                    projection.distance = range;
                    projection.down = 1.7/range;
                    projection.forward = std::sqrt(1-projection.down*projection.down);
                    const double base = 2*range*std::tan(25*std::numbers::pi/180);
                    const double limit = 2*range*std::tan(3*std::numbers::pi/180);
                    const double height = automatic ? std::clamp(1.524*1080/30,limit,base) : base;
                    projection.width = float(height*outputWidth/outputHeight);
                    if (projection.detail) projection.width /= 16;
                    draw.vertices[2][0] = float(projection.down);
                    draw.vertices[2][1] = float(projection.forward);
                }
                draw.vertices[1][3] = float(projection.distance);
            }
            if (mode=="apron-pan" || (projection.perspective && !projection.crop)) {
                // Pan across the moving fade. Hide the roof around the
                // midpoint, keeping its contribution to field depth.
                projection.pan = true;
                projection.center = step*projection.heading/32;
                // Move ten texels across and one along. Keep every field
                // caster inside even when the aircraft crosses the border.
                projection.varyingField = mode=="apron-flight-span";
                if (projection.varyingField)
                    projection.field.span = fault=="field-clip" ? 1.5f : 2.03125f-std::abs(step)/32.f;
                const float unit = projection.center*projection.field.span/32;
                projection.field.u = 10*unit;
                projection.field.v = -unit-(projection.varyingField ? 96*projection.field.span/1024 : 0.f);
                draw.cascade[0] = projection.field.u;
                draw.cascade[1] = projection.field.v;
                if (fault=="field-lag" && view==2) draw.cascade[0] = -50.f/512;
                projection.hideRoof = std::abs(step)<=2;
            }
            projection.travel = projection.flightSweep ? 0.f : -step*projection.heading/64;
            const int offset = fault=="lag" && step>-5 ? step-1 : step;
            // Reverse the span trial's band so it crosses the part of the
            // aircraft outside the field. Keep fully faded and opaque ends.
            const float stride = projection.varyingField ? (std::abs(step)==5 ? .3f : .1875f) : -.3f;
            const float centre = float(projection.distance) + stride*offset*projection.heading;
            draw.vertices[2][2] = centre-.25f;
            draw.vertices[2][3] = centre+.25f;
        }
        draw.light[0] = projection.light_x;
        draw.light[1] = projection.light_y;
        draw.light[2] = fault=="span-lag" && view==2 ? 1.875f : projection.field.span;
        draw.light[3] = 4;
        draw.vertices[0][0] = projection.heading;
        draw.vertices[0][1] = projection.lift;
        draw.vertices[0][2] = fault == "stale" ? 0 : projection.travel;
        draw.vertices[0][3] = projection.width;
        draw.vertices[1][0] = outputWidth;
        draw.vertices[1][1] = outputHeight;
        draw.vertices[1][2] = projection.altitude;
        if (projection.altitude > 0) {
            // Project the horizontal receiver
            // relative to the CG to keep sub-texel detail over the 45 m separation.
            const float c = 1/std::hypot(1.f,projection.slope);
            draw.vertices[2][0] = c;
            draw.vertices[2][1] = projection.slope*c;
            draw.vertices[2][2] = projection.light_y/c;
            draw.vertices[2][3] = projection.light_x!=projection.light_y ?
                (projection.light_x-projection.slope*projection.light_y)*projection.altitude :
                (1-projection.slope)*projection.altitude*projection.light_y;
            // Club flight has neither an inset nor cascade overlap. Pass
            // the accepted ground origin and the horizontal camera basis.
            if (model->club.x != stik::Fixture::Club::None) {
                // Keep fractional metres local even at the 10 km boundary.
                // The 20 m cells contain whole periods of each turf octave.
                const double n = std::round(model->club.north/20), e = std::round(model->club.east/20);
                draw.inset[0] = float(model->club.north-n*20);
                draw.inset[1] = float(model->club.east-e*20);
                draw.vertices[1][3] = float(e); // Camera only. Metal depth uses its own copy.
                draw.cascade[3] = float(-n);
                draw.cascade[2] = model->club.x == stik::Fixture::Club::North ? model->club.metres : -model->club.metres;
            }
        }
        draw.eye[0] = projection.center;
        draw.eye[2] = 1 / projection.width;
        draw.eye[3] = draw.eye[2] * outputWidth / outputHeight;
    } else {
        trial = Trial(frame, i, view);
        if (split) trial.fit_actor(frame, mode == "undersized" ? 1.0 : 3.0);
    }
    const bool actorPass = trial.draw.inset[2] > 0;
    const bool wing = i != 12 && i != 13;
    if (actorPass != (split && mode != "undersized" && wing))
        throw std::runtime_error("wrong actor pass on eligibility change");
    trial.draw.inset[3] = mode == "half" ? 0.5f : 1.f;
    projection.mapSide=int(lightSide(mode));
    if (projection.station) {
        // Negative strength marks the independent pilot view in a
        // single-map flight. No inset or cascade is active here.
        trial.draw.inset[3] = -1;
        trial.draw.eye[0] = float(projection.axisX);
        trial.draw.eye[1] = float(projection.axisZ);
        trial.draw.vertices[2][0] = float(projection.down);
        trial.draw.vertices[2][1] = float(projection.forward);
        trial.draw.vertices[2][2] = float(projection.distance);
        trial.draw.vertices[2][3] = 1.7f/model->club.metres;
    }
    trial.draw.flags[1] = stamp;
    trial.draw.flags[2] = model && model->receive ? (fault=="no-self" ? 4u : 3u) :
        fault == "backlight" ? 2u : mode == "pcf" || fault == "color";
    trial.draw.flags[3] = fault == "reverse-depth" ? 4u : fault == "reverse" ? 3u :
        fault == "strut" && i == 1 ? 2u : unsigned(fault == "flip" || fault == "wheel");
    if (groundPass(mode)) {
        projection.ground=true;
        projection.gearArea=mode.starts_with("flight-contact-side") && projection.slope<0;
        trial.draw.flags[3] = fault=="old-map" ? 0u : 9u;
        return true;
    }
    if (fault=="shift") trial.draw.vertices[0][2] += 1.f/2048;
    if (mode=="apron") trial.draw.flags[3] = fault=="roof" ? 5u : fault=="flat" ? 6u : 0u;
    if (pairedApron(mode)) {
        trial.draw.flags[0] = model->fieldStart;
        trial.draw.flags[3] = fault=="strut" ? 2u : fault=="joint" ? 7u : fault=="duplicate" ? 8u : 0u;
        if (!projection.sweep)
            projection.fade = trial.draw.inset[3] = .5f*(view>=10 ? ((view-10)/2)%3 : (stamp-1)%3);
        const bool small = apronPair(mode,view) && view%2;
        if (projection.hideRoof) trial.draw.flags[3] = fault=="cull" ? 12u : 11u;
        if (projectedApron(mode)) {
            projection.path=fieldD16(mode) ? stik::ApronPath::FieldOnly : stik::ApronPath::Projected;
            if (projection.cueOff()) return false;
        }
        projection.actor = stik::fitApron(*model,i,projection,fittedApron(mode),small,fault=="unfit");
        trial.draw.inset[0] = projection.actor.u;
        trial.draw.inset[1] = projection.actor.v;
        trial.draw.inset[2] = projection.actor.span;
        // The first snapped aircraft origin is 232 texels above centre.
        // On the next pair the camera and field move, but this upload lags.
        if (fault=="actor-lag" && view==2) trial.draw.inset[1] = 232*projection.actor.span/1024;
        if (fault=="mask-lag" && view==6) trial.draw.flags[3] = 0;
        if (fault=="frozen-lens" && view==2) {
            trial.draw.eye[2] *= 2.5f;
            trial.draw.eye[3] *= 2.5f;
            trial.draw.vertices[0][3] *= .4f;
        }
        if (fault=="lens-lag" && view==2) {
            trial.draw.eye[2] = 1/3.34375f;
            trial.draw.eye[3] = trial.draw.eye[2] * outputWidth / outputHeight;
            trial.draw.vertices[0][3] = 3.34375f;
        }
        if (fault=="eye-lag" && view==2) trial.draw.eye[0] = -5.f/32;
        if (projection.crop && fault=="cull") trial.draw.flags[3] = 15u;
        if (fault=="lost-footprint" && view==0) trial.draw.flags[3] = 16u;
        if (fault=="origin") trial.draw.flags[3] = 13u;
        if (fault=="shared") trial.draw.flags[3] = 14u;
        if (fault=="clipped" || (fault=="bad-backup" && small)) trial.draw.inset[2] = 1;
        return true;
    }
    if (mode=="section") {
        if (fault=="flip") throw std::runtime_error("flip requires a standard shelter view");
        // The low-sun and 5 m views retain their runway probes.
        if (i!=15 && view!=2) trial.section(i);
        trial.draw.flags[3] = fault=="flat" ? 3u : fault=="frozen" ? 4u : 2u;
    }
    if (mode=="cascade") {
        trial.fit_layers(frame,i,view,fault);
        return true;
    }
    return actorPass;
}
} // namespace shadows::lab
