#include "stik_check.hpp"
#include "extent.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <iostream>
#include <fstream>
#include <stdexcept>

namespace shadows::stik {
namespace {
constexpr int side = 1024, width = lab::outputWidth, height = lab::outputHeight;

struct Point { double x, y, z; };
struct Hit { double depth = 1; unsigned role = 7; int witness = -1; };

// Use deformed edges independently of fragment derivatives after sidedness rejection.
Point normal(View view, Vertex a, Vertex b, Vertex c) {
    if (a.role>7) view.heading = 1;
    auto edge = [&](Vertex v) {
        return Point{(double(v.x)-a.x)*view.heading,double(v.y)-a.y,(double(v.z)-a.z)*view.heading};
    };
    const auto u = edge(b), v = edge(c);
    const Point n{u.y*v.z-u.z*v.y,u.z*v.x-u.x*v.z,u.x*v.y-u.y*v.x};
    const auto facing = view.altitude>0 ? view.slope*n.x+n.y : .6*n.y+.8*n.z;
    const auto length = std::hypot(n.x,n.y,n.z);
    if (!(length>0)) throw std::runtime_error("degenerate Stik lighting witness");
    const double scale = std::copysign(1.,facing)/length;
    return {n.x*scale,n.y*scale,n.z*scale};
}

// Intersect a ray through the actual map texel with the deformed triangle
// plane. Recover the receiver from the independent camera raster and invert
// each projection explicitly. Coordinates are relative to the same model CG.
double receiverPlane(View view, int x, int y, const Hit& face, Vertex a, Point n, size_t& texel) {
    const double scale = double(view.width)/width;
    const double u = view.center+(x+.5-width/2)*scale, v = (y+.5-height/2)*scale;
    const double t = (.5-face.depth)*(view.altitude>0 ? 4 : 32);
    Point p{u,.6*t-.8*v,.6*v+.8*t};
    if (view.altitude>0) {
        const double c = 1/std::hypot(1.,view.slope);
        p = {c*(u+view.slope*t), c*(t-view.slope*u),v};
    }
    const double lx = view.light_x, ly = view.light_y;
    const int i = int(std::floor((1+p.x*ly-p.y*lx)*side/2));
    const int j = int(std::floor((1+p.z)*side/2));
    if (i<0 || j<0 || i>=side || j>=side) throw std::runtime_error("Stik receiver outside map");
    const double at = a.role>7 ? double(a.x)*n.x+double(a.y)*n.y+double(a.z)*n.z :
                      (double(a.x)*n.x+double(a.z)*n.z)*view.heading + n.y*(double(a.y)+view.lift) +
                      n.z*view.travel;
    const double along = (at-(n.x*ly-n.y*lx)*((2*i+1.)/side-1)-n.z*((2*j+1.)/side-1))/(n.x*lx+n.y*ly);
    const double z = .5-along/4;
    texel=j*side+i;
    return z;
}

// Independent binary64 orthographic projection and barycentric depth at texel centres.
// Compare actual triangle coverage, including holes and thin components.
std::vector<Hit> raster(const Fixture& fixture, unsigned pose, View view, bool eye, double snap = 0) {
    const int w = eye ? width : side, h = eye ? height : side;
    std::vector<Point> projected;
    projected.reserve(fixture.frames[pose].size());
    for (auto p : fixture.frames[pose]) {
        const double x = p.role>7 ? p.x : double(p.x)*view.heading;
        const double zWorld = p.role>7 ? p.z : double(p.z)*view.heading + view.travel;
        const double y = p.role>7 ? p.y : double(p.y) + view.lift;
        double u = x*double(view.light_y) - y*view.light_x;
        double z = .5 - (x*double(view.light_x) + y*view.light_y)/4;
        if (std::abs(u) > .99 || std::abs(zWorld) > .99 || z <= 0 || z >= 1 ||
            (fixture.landing.empty() && !view.altitude ? y <= 0 :
             !fixture.soft && y + view.altitude < -.01))
            throw std::runtime_error("incomplete Stik coverage");
        Point q{(1+u)*side/2, (1+zWorld)*side/2, z};
        if (eye) {
            const double scale = width/double(view.width);
            q = {width/2 + (x-view.center)*scale, height/2 + (.6*zWorld-.8*y)*scale,
                 .5 - (.6*y+.8*zWorld)/32};
            if (view.altitude > 0) {
                const double c = 1/std::hypot(1.,view.slope);
                q = {width/2 + (c*(x-view.slope*y)-view.center)*scale, height/2 + zWorld*scale,
                     .5-c*(view.slope*x+y)/4};
            }
        }
        if (snap > 0) {
            q.x = std::round(q.x*snap)/snap;
            q.y = std::round(q.y*snap)/snap;
        }
        if (!(q.x >= 0 && q.x < w && q.y >= 0 && q.y < h))
            throw std::runtime_error("clipped Stik projection");
        projected.push_back(q);
    }
    std::vector<Hit> result(w*h);
    if (eye && view.altitude > 0) {
        // Ray intersection with the runway in CG-relative camera space.
        for (int x = 0; x < w; ++x) {
            const double screen = view.center + (x+.5-w/2)*double(view.width)/w;
            const double depth = .5+(view.altitude*std::hypot(1.,view.slope)-view.slope*screen)/4;
            result[x].depth = std::min(1., depth);
        }
        for (int y = 1; y < h; ++y) std::copy_n(result.begin(),w,result.begin()+y*w);
    } else if (eye && !fixture.landing.empty()) {
        // Clip the camera's first hit at the runway, including partially buried tyres.
        for (int y = 0; y < h; ++y) {
            const double groundZ = (y+.5-h/2)*double(view.width)/(.6*w);
            std::fill_n(result.begin()+y*w, w, Hit{.5-.8*groundZ/32, 7});
        }
    }
    const auto& idx = fixture.indices;
    auto range = fixture.surfaces.begin();
    for (size_t i = 0; i < idx.size(); i += 3) {
        auto a = projected[idx[i]], b = projected[idx[i+1]], c = projected[idx[i+2]];
        const double bx = b.x-a.x, by = b.y-a.y, cx = c.x-a.x, cy = c.y-a.y;
        const double det = bx*cy - by*cx;
        if (!fixture.surfaces.empty()) {
            while (range!=fixture.surfaces.end() && range->first+range->count<=i) ++range;
            if (range==fixture.surfaces.end() || range->first>i) throw std::runtime_error("missing Stik surface");
            // Both projections have +Y down in framebuffer coordinates.
            if (!range->twoSided && det<=0) continue;
        }
        if (std::abs(det) < 1e-12) continue;
        const auto& vertices = fixture.frames[pose];
        const int witness = eye && !snap && std::abs(det)>=64 ? int(i) : -1;
        // After snapping, pixel centres can land exactly on long horizontal or
        // vertical edges. Apply the upper/left ownership rule only to that control.
        auto inclusive = [det](Point p, Point q) {
            if (det < 0) std::swap(p,q);
            return p.y > q.y || (p.y == q.y && p.x < q.x);
        };
        const int x0 = int(std::min({a.x,b.x,c.x})), x1 = int(std::max({a.x,b.x,c.x}));
        const int y0 = int(std::min({a.y,b.y,c.y})), y1 = int(std::max({a.y,b.y,c.y}));
        for (int y = y0; y <= y1; ++y) {
            for (int x = x0; x <= x1; ++x) {
                const double dx = x+.5-a.x, dy = y+.5-a.y;
                const double e0 = dx*cy-dy*cx, e1 = bx*dy-by*dx, e2 = det-e0-e1;
                if (e0*det < 0 || e1*det < 0 || e2*det < 0) continue;
                if (snap > 0 && ((e0 == 0 && !inclusive(c,a)) || (e1 == 0 && !inclusive(a,b)) ||
                                 (e2 == 0 && !inclusive(b,c)))) continue;
                const double s = e0/det, t = e1/det;
                const double z = a.z+s*(b.z-a.z)+t*(c.z-a.z);
                auto& hit = result[y*w+x];
                if (z < hit.depth) hit = {z, unsigned(vertices[idx[i]].role),
                    std::min({s,t,1-s-t})>.05 ? witness : -1};
            }
        }
    }
    return result;
}
// Diagnostic sRGB preview of the checked linear attachment, before display composition.
void save(const std::filesystem::path& path, std::span<const float> color) {
    std::ofstream file(path, std::ios::binary);
    file.exceptions(std::ios::badbit | std::ios::failbit);
    file << "P6\n" << width << " " << height << "\n255\n";
    std::array<unsigned char, width*3> row;
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            for (int k = 0; k < 3; ++k) {
                float v = std::clamp(color[4*(y*width+x)+k], 0.f, 1.f);
                float srgb = v <= .0031308f ? 12.92f*v : 1.055f*std::pow(v, 1.f/2.4f)-.055f;
                row[3*x+k] = static_cast<unsigned char>(std::lround(srgb*255));
            }
        }
        file.write(reinterpret_cast<const char*>(row.data()), row.size());
    }
    file.close();
}
} // namespace

// Deliberate diagnostic sweep. Use the authored installation alone, with no capture or flight.
Fixture articulate(const std::filesystem::path& path, bool sided, bool apron) {
    Asset asset(path);
    Fixture model;
    model.digest = Asset::digest;
    if (sided) model.surfaces.assign(asset.surfaces().begin(),asset.surfaces().end());
    model.indices.assign(asset.indices().begin(), asset.indices().end());
    for (unsigned i = 0; i < 10; ++i) {
        const float t = float(i)/9;
        Pose p;
        p.degrees = {20*t,-20*t,-12*t,22*t};
        p.throttle = .5f+.5f*t;
        p.propeller = 13*t;
        p.steering = -.32f*t;
        p.wheelAngle = {7*t,8*t,9*t};
        p.compression = {.018f*t,.008f*t,.06f*t};
        asset.positions(p, model.frames.emplace_back());
    }
    if (apron) {
        model.fieldStart = uint32_t(model.indices.size());
        auto quad = [&](Vertex a, Vertex b, Vertex c, Vertex d) {
            const auto n = uint32_t(model.frames.front().size());
            for (auto& frame : model.frames) frame.insert(frame.end(),{a,b,c,d});
            model.surfaces.push_back({uint32_t(model.indices.size()),6,true});
            model.indices.insert(model.indices.end(),{n,n+1,n+2,n,n+2,n+3});
        };
        // Stationary shelter roof, sloped apron and angled side panel.
        quad({.88f,.89f,-.26f,8},{1.26f,.89f,-.26f,8},{1.26f,.89f,.26f,8},{.88f,.89f,.26f,8});
        quad({-1.18f,.03f,-.37f,9},{-.83f,.20f,-.37f,9},{-.83f,.20f,.37f,9},{-1.18f,.03f,.37f,9});
        quad({1.02f,.16f,-.22f,10},{1.14f,.16f,.22f,10},{1.14f,.89f,.22f,10},{1.02f,.89f,-.22f,10});
    }
    return model;
}

View view(const Fixture& fixture, unsigned pose, unsigned orientation) {
    if (fixture.altitude > 0) {
        constexpr float light = .70710678f;
        if (!fitsFlightMap(fixture.current,fixture.frames.at(pose),light,light))
            throw std::runtime_error("incomplete Stik flight map");
        // Ease away from the beam during final approach so the aircraft
        // does not hide its own shadow. Keep both centred during a bounce.
        const float t = std::clamp((fixture.altitude-.35f)/1.75f,0.f,1.f);
        const float slope = std::lerp(-.65f,.96f,t*t*(3-2*t));
        const float center = -.5f*(1-slope)*fixture.altitude/std::hypot(1.f,slope);
        return {light,light,center,4.8f,0,1,0,fixture.altitude,slope};
    }
    if (!fixture.landing.empty()) return {pose % 12 < 6 ? .70710678f : -.70710678f, .70710678f, 0.f, 3.6f, 0.f, 1.f, 0.f};
    float minY = 1;
    float front = 1, back = -1;
    for (auto p : fixture.frames.at(pose)) if (p.role<7) {
        minY = std::min(minY,p.y);
        front = std::min(front,p.z);
        back = std::max(back,p.z);
    }
    if (fixture.fieldStart && orientation<4) {
        const bool low = orientation>=2;
        return {low ? .9961947f : .70710678f, low ? .08715574f : .70710678f,
                low ? -1.95f : 0.f, low ? 7.f : 3.6f, .002f+.02f*pose-minY, orientation%2 ? -1.f : 1.f, 0.f};
    }
    if (orientation >= 4) {
        // Three ordered samples each way at constant clearance. No physical clock.
        const float heading = orientation < 7 ? 1.f : -1.f;
        // The fuselage datum sits forward of the bounds centre. Centre the
        // whole sweep, including the tail, before offsetting either heading.
        const float center = .5f*(front + back);
        const float travel = (.18f * (1 - int((orientation-4)%3)) - center) * heading;
        return {.70710678f, .70710678f, 0.f, 3.6f, .12f-minY, heading, travel};
    }
    const bool low = orientation >= 2;
    const float sign = orientation % 2 == 0 ? 1.f : -1.f;
    return {sign * (low ? .9961947f : .70710678f), low ? .08715574f : .70710678f,
            low ? -2.4f*sign : 0.f, low ? 7.f : 3.f, .002f-minY, 1.f, 0.f};
}

void compare(const Fixture& fixture, unsigned pose, View view, unsigned stamp, unsigned subpixelBits,
             std::span<const float> depth, std::span<const float> diagnostics,
             std::span<const float> color, const std::filesystem::path& directory) {
    if (depth.size() != side*side || diagnostics.size() != 2*width*height || color.size() != 4*width*height)
        throw std::runtime_error("wrong Stik readback size");
    auto reference = raster(fixture, pose, view, false);
    const double grid = std::ldexp(1., int(std::min(24u, subpixelBits)));
    const auto camera = raster(fixture, pose, view, true);
    const auto snappedEye = raster(fixture, pose, view, true, grid);
    const auto snapped = raster(fixture, pose, view, false, grid);
    int snappedDiff = 0, eyeErrors = 0, snappedEyeErrors = 0, snappedGround = 0;
    int missed = 0, extra = 0, wrongDepth = 0, visible = 0, blocked = 0, wrongGround = 0;
    unsigned extraSelf=0, missingSelf=0, gridErrors=0, deviceErrors=0;
    unsigned lighting=0, wrongLighting=0, self=0, grazing=0, tested=0;
    unsigned roof=0, wall=0, ramp=0, aircraft=0;
    std::array<unsigned,11> hits{}, lost{}, checked{}, errors{};
    for (size_t i = 0; i < reference.size(); ++i) {
        if (!(depth[i] >= 0 && depth[i] <= 1)) throw std::runtime_error("invalid Stik depth");
        snappedDiff += (depth[i] < 1) != (snapped[i].depth < 1);
        const auto hit = reference[i];
        if (hit.role == 7) {
            extra += depth[i] < 1;
            continue;
        }
        ++hits[hit.role];
        missed += depth[i] == 1;
        if (std::abs(depth[i]-hit.depth) > .00025) {
            ++wrongDepth;
            ++lost[hit.role];
        }
    }
    // The camera widths are specified in whole millimetres. Use exact
    // rational arithmetic for the runway row, including ties at 3.6 m.
    const int spanMM = int(std::lround(view.width*1000));
    for (int y = 0; y < height; ++y) {
        const int64_t numer = int64_t(2*y+1-height)*spanMM*side*5;
        const int64_t denom = 4LL*1000*3*width;
        const int v = int(std::floor(side/2 + double(numer)/denom*(view.altitude > 0 ? .6 : 1.)));
        for (int x = 0; x < width; ++x) {
            const auto sample = diagnostics.subspan(2*(y*width+x), 2);
            const bool shaded = fixture.receive && sample[0]<0;
            const float role = (shaded ? -sample[0] : sample[0])-16*stamp;
            if (!(role >= 0 && role <= (fixture.fieldStart ? 10 : 7) && role == std::floor(role)))
                throw std::runtime_error("wrong Stik surface or stale stamp");
            const auto rgb = color.subspan(4*(y*width+x), 4);
            if (rgb[3] != 16*stamp+role || !std::isfinite(rgb[0]+rgb[1]+rgb[2]))
                throw std::runtime_error("invalid Stik color");
            auto mismatch = [&](Hit expected) {
                return role != expected.role || (role != 7 && !(std::abs(sample[1]-expected.depth) < .00004));
            };
            eyeErrors += mismatch(camera[y*width+x]);
            snappedEyeErrors += mismatch(snappedEye[y*width+x]);
            if (role != 7) {
                const auto& face = camera[y*width+x];
                if (face.witness>=0 && !mismatch(face) && !mismatch(snappedEye[y*width+x])) {
                    ++lighting;
                    const auto& vertices = fixture.frames[pose];
                    auto point = [&](int j) { return vertices[fixture.indices[face.witness+j]]; };
                    const Point n = normal(view,point(0),point(1),point(2));
                    const double cosine = std::max(0.,view.light_x*n.x+view.light_y*n.y);
                    if (fixture.receive && cosine>0) {
                        grazing += cosine<.02;
                        ++checked[face.role];
                        ++tested;
                        size_t tap;
                        const double plane = receiverPlane(view,x,y,face,point(0),n,tap);
                        const double slope = (std::abs(n.x*view.light_y-n.y*view.light_x)+std::abs(n.z))/cosine;
                        const double ref = plane-(8e-6+4e-6*slope)/4;
                        auto occludes = [ref](double z) { return z<1 && z<ref; };
                        const bool expectedShadow = occludes(reference[tap].depth);
                        extraSelf += !expectedShadow && shaded;
                        missingSelf += expectedShadow && !shaded;
                        gridErrors += occludes(snapped[tap].depth)!=shaded;
                        deviceErrors += occludes(depth[tap])!=shaded;
                        errors[face.role] += expectedShadow!=shaded;
                        self += expectedShadow;
                        if (fixture.fieldStart && expectedShadow && shaded && reference[tap].role==snapped[tap].role &&
                            occludes(depth[tap]) && std::abs(depth[tap]-reference[tap].depth)<.00025) {
                            const auto caster = reference[tap].role;
                            roof += caster==8 && face.role<7;
                            wall += caster==10 && face.role<7;
                            ramp += caster<7 && face.role==9;
                            aircraft += caster<7 && face.role<7;
                        }
                    }
                    const float expected = .25f+.75f*(shaded ? 0.f : float(cosine));
                    const auto base = face.role>7 ? std::array{.25f,.46f,.54f} :
                        face.role==0 ? std::array{.86f,.15f,.035f} :
                        face.role<=3 ? std::array{.055f,.055f,.055f} : std::array{.85f,.72f,.34f};
                    wrongLighting += std::abs(rgb[0]-base[0]*expected)>.003f ||
                        std::abs(rgb[1]-base[1]*expected)>.003f || std::abs(rgb[2]-base[2]*expected)>.003f;
                }
                ++visible;
                continue;
            }
            if (shaded || (sample[1] != 0 && sample[1] != 1)) throw std::runtime_error("invalid visibility");
            constexpr std::array albedo{.42f, .46f, .49f};
            for (size_t k = 0; k < 3; ++k)
                if (std::abs(rgb[k]-albedo[k]*(sample[1] == 0 ? .22f : 1.f)) > 1e-5f)
                    throw std::runtime_error("wrong Stik ground color");
            const double worldX = view.center + (x+.5-width/2)*view.width/width;
            const double receiverX = view.altitude > 0 ? worldX*std::hypot(1.,view.slope)-double(view.slope)*view.altitude : worldX;
            const int u = int(std::floor((1+receiverX*view.light_y+double(view.altitude)*view.light_x)*side/2));
            const bool inside = u >= 0 && u < side && v >= 0 && v < side;
            const double tapX = ((2*u+1.)/side-1.)/view.light_y;
            const double plane = std::min(1., .5-(tapX*view.light_x-view.altitude/view.light_y)/4);
            const bool shadow = inside && reference[v*side+u].depth < plane;
            const bool snappedShadow = inside && snapped[v*side+u].depth < plane;
            snappedGround += sample[1] != (snappedShadow ? 0.f : 1.f);
            blocked += sample[1] == 0;
            wrongGround += sample[1] != (shadow ? 0.f : 1.f);
        }
    }
    if (!fixture.landing.empty()) {
        const auto& sample = fixture.landing.at(pose);
        std::cout << " run=" << pose/6+1 << " tick=" << sample.tick << " east_m=" << sample.east << " height_m=" << -sample.down;
    }
    if (fixture.fieldStart)
        std::cout << " roof_actor=" << roof << " panel_actor=" << wall << " actor_ramp=" << ramp
                  << " actor_actor=" << aircraft;
    std::cout << " pose=" << pose << " sun_x=" << view.light_x << " eye_px=" << visible
              << " shadow_px=" << blocked << " missed=" << missed << " extra=" << extra
              << " snapped_diff=" << snappedDiff << " eye_errors=" << eyeErrors << " snapped_eye=" << snappedEyeErrors
              << " depth_errors=" << wrongDepth << " ground_errors=" << wrongGround
              << " snapped_ground=" << snappedGround << " lighting_errors=" << wrongLighting << "/" << lighting
              << " extra_self=" << extraSelf << " miss_self=" << missingSelf << " snap_mismatch=" << gridErrors
              << " gpu_mismatch=" << deviceErrors << " self=" << self << " self_errors=" << extraSelf+missingSelf
              << "/" << tested << " grazing=" << grazing << " self_roles=";
    const size_t roles = fixture.fieldStart ? 11 : 7;
    for (size_t r=0; r<roles; ++r) std::cout << errors[r] << "/" << checked[r] << ",";
    std::cout
              << " strut_errors=" << lost[5] << "/" << hits[5] << " roles=";
    for (size_t r = 0; r < roles; ++r) std::cout << lost[r] << "/" << hits[r] << ",";
    std::cout << '\n';
    // Account for subpixel snapping and ties independently of total silhouette area.
    if (!hits[5]) throw std::runtime_error("no observable nose strut");
    if (snappedEyeErrors > 150) throw std::runtime_error("Stik camera mismatch");
    if (fixture.receive && (tested<100 || extraSelf+missingSelf>5+tested/1000))
        throw std::runtime_error("Stik self-shadow mismatch");
    if (fixture.fieldStart) {
        const bool low = view.light_y<.1f;
        const bool centered = view.travel==0;
        if (aircraft<500 || (low ? wall<1000 : ramp<1000 || (centered && roof<1000)))
            throw std::runtime_error("missing Stik apron shadow");
    }
    for (size_t r=1; r<roles; ++r)
        if (errors[r]>2+checked[r]/100) throw std::runtime_error("Stik part self-shadow mismatch");
    if (lighting<250 || wrongLighting*100>lighting) throw std::runtime_error("Stik lighting mismatch");
    if (lost[5] > 4 + hits[5]/20) throw std::runtime_error("missing nose strut depth");
    for (size_t r = 1; r < roles; ++r)
        if (lost[r] > 4 + hits[r]/20) throw std::runtime_error("lost Stik part depth");
    if (snappedDiff > 8 || snappedGround > 80)
        throw std::runtime_error("Stik raster mismatch");
    if (visible < 1000 || blocked < 1000 || missed+extra > 100 || wrongDepth > 200 || wrongGround > 500)
        throw std::runtime_error("Stik coverage mismatch");
    if (!directory.empty()) save(directory/("view-"+std::to_string(stamp)+".ppm"), color);
}
} // namespace shadows::stik
