#include "stik_check.hpp"
#include "sha256.hpp"
#include "stik_stream.hpp"
#include "../../tests/shadows/oracle.hpp"
#include "extent.hpp"
#include "phase_grid.hpp"
#include "../../tests/shadows/contact_edge.hpp"
#include <numeric>
#include <bit>

#include <algorithm>
#include <array>
#include <cmath>
#include <iostream>
#include <fstream>
#include <sstream>
#include <stdexcept>

namespace shadows::stik {
namespace {
constexpr int fixedSide = 1024, width = lab::outputWidth, height = lab::outputHeight;

// Authored surface ordinals in the digest-checked stik.asset, before batching.
// Exclude the moving skin only, retaining the fixed fin, horn and pushrod.
bool rudder(const Surface& s) { return s.slot==53 || s.slot==54; }
constexpr unsigned elevator = 45;
struct Point { double x, y, z; };
// Negative IDs never qualify as triangle witnesses. Keep edge hits on
// the rudder identifiable when measuring all isolated flight rays.
constexpr int rudderEdge=-2;
struct Hit { double depth = 1; unsigned role = 7; int witness = -1; };

// Use deformed edges independently of fragment derivatives after sidedness rejection.
Point normal(View view, Vertex a, Vertex b, Vertex c) {
    if (a.role>7) view.heading = 1;
    auto edge = [&](Vertex v) {
        return Point{(double(v.x)-a.x)*view.heading,double(v.y)-a.y,(double(v.z)-a.z)*view.heading};
    };
    const auto u = edge(b), v = edge(c);
    const Point n{u.y*v.z-u.z*v.y,u.z*v.x-u.x*v.z,u.x*v.y-u.y*v.x};
    double facing = view.altitude>0 ? view.slope*n.x+n.y : .6*n.y+.8*n.z;
    if (view.perspective) {
        const double y = a.y + (a.role>7 ? 0. : view.lift);
        const double z = a.z*view.heading + (a.role>7 ? 0. : view.travel);
        const double horizontal=view.distance*view.forward;
        facing = n.x*(view.center+view.axisX*horizontal-a.x*view.heading)
               + n.y*(view.distance*view.down-y)+n.z*(view.axisZ*horizontal-z);
    }
    const auto length = std::hypot(n.x,n.y,n.z);
    if (!(length>0)) throw std::runtime_error("degenerate Stik lighting witness");
    const double scale = std::copysign(1.,facing)/length;
    return {n.x*scale,n.y*scale,n.z*scale};
}

double axialDepth(View view, double depth) {
    return view.perspective ? view.distance/(1.5-depth) : 32*depth;
}

Point cameraPoint(View view, int x, int y, const Hit& face) {
    const double scale = double(view.width)/width * (view.perspective ? axialDepth(view,face.depth)/view.distance : 1);
    const double u = view.center+(x+.5-width/2)*scale, v = (y+.5-height/2)*scale;
    const double t = view.perspective ? view.distance-axialDepth(view,face.depth) : (.5-face.depth)*(view.altitude>0 ? 4 : 32);
    Point p{u,view.down*t-view.forward*v,view.down*v+view.forward*t};
    if (view.station) {
        const double along=p.z;
        p.x=view.axisZ*u+view.axisX*along;
        p.z=view.axisZ*along-view.axisX*u;
    } else if (view.altitude>0) {
        const double c = 1/std::hypot(1.,view.slope);
        p = {c*(u+view.slope*t), c*(t-view.slope*u),v};
    }
    return p;
}

// Intersect a ray through the actual map texel with the deformed triangle
// plane. Recover the receiver from the independent camera raster and invert
// each projection explicitly. Coordinates are relative to the same model CG.
double receiverPlane(View view, int x, int y, const Hit& face, Vertex a, Point n, size_t& texel,
                     ApronTile tile, int side) {
    const auto p=cameraPoint(view,x,y,face);
    const double lx = view.light_x, ly = view.light_y;
    const double pitch = double(tile.span)/side;
    const int i = int(std::floor(side/2+(p.x*ly-p.y*lx-tile.u)/pitch));
    const int j = view.altitude>0 && !view.station ?
        int(std::floor(side/2+int64_t(2*y+1-height)*std::lround(view.width*1000)*side/(4000.*width))) :
        int(std::floor(side/2+(p.z-tile.v)/pitch));
    if (i<0 || j<0 || i>=side || j>=side) {
        if (view.field==view.actor) throw std::runtime_error("Stik receiver outside map");
        // Preflight checked every caster in its own map plus a hard-tap guard.
        // No caster can cover this virtual border. Do not fetch the edge.
        texel=side*side;
        return 0;
    }
    const double at = a.role>7 ? double(a.x)*n.x+double(a.y)*n.y+double(a.z)*n.z :
                      (double(a.x)*n.x+double(a.z)*n.z)*view.heading + n.y*(double(a.y)+view.lift) +
                      n.z*view.travel;
    const double U = tile.u+(i+.5-side/2)*pitch, V = tile.v+(j+.5-side/2)*pitch;
    const double along = (at-(n.x*ly-n.y*lx)*U-n.z*V)/(n.x*lx+n.y*ly);
    const double z = .5-along/4;
    texel=j*side+i;
    return z;
}

Point runwayPoint(const View& view, double x, double y, double zWorld) {
    const double ground=x-(y+view.altitude)*view.light_x/view.light_y;
    const double screen=(ground+view.slope*view.altitude)/std::hypot(1.,view.slope);
    const double scale=width/double(view.width);
    if (view.station) {
        // Project along the sun to the plane, then from the fixed pilot.
        // Divide signed clearance by eye depth to interpolate its zero
        // crossing correctly on triangles intersecting the runway.
        const double along=ground*view.axisX+zWorld*view.axisZ;
        const double d=view.distance-view.forward*along+view.down*view.altitude;
        if (!(d>0)) throw std::runtime_error("runway behind station");
        const double factor=scale*view.distance/d;
        return {width/2+(ground*view.axisZ-zWorld*view.axisX)*factor,
                height/2+(along*view.down+view.forward*view.altitude)*factor,
                1-(y+view.altitude)/d};
    }
    if (view.pilotLens) {
        const double factor = scale*view.distance/(view.distance-view.forward*zWorld);
        return {width/2+(ground-view.center)*factor,height/2+view.down*zWorld*factor,1-y/128};
    }
    return {width/2+(screen-view.center)*scale,height/2+zWorld*(view.altitude>0 ? 1. : .6)*scale,
            1-(y+view.altitude)/128};
}

// Independent binary64 projection and barycentric depth at texel centres.
// Compare actual triangle coverage, including holes and thin components.
enum class Layer { Combined, Aircraft, Field, Runway, FieldRunway, ActorRunway, WithoutElevator };
struct Crop { int x,y,w,h,rate; bool stratified=false; };
// The pilot samples each of the 16x16 strata once. Evaluate the same
// ray on the original triangles without using the shader's projected tap.
static double phaseX(int x,int y) { return (((7*y+3*x)&15)+.5)/16; }
static double phaseY(int x,int y) { return (((7*x+5*y)&15)+.5)/16; }
std::vector<Hit> raster(const Fixture& fixture, unsigned pose, View view, bool eye, double snap = 0,
                        Layer layer = Layer::Combined, PhaseSnap rounding = PhaseSnap::Reference,
                        EyePlane plane = EyePlane::Snapped, const Crop* crop = nullptr) {
    const bool runway=layer==Layer::Runway || layer==Layer::FieldRunway || layer==Layer::ActorRunway;
    const int side=layer==Layer::Aircraft ? view.actorSide() : view.mapSide;
    const int fullW = eye || runway ? width : side, fullH = eye || runway ? height : side;
    const int w = crop ? crop->w*crop->rate : fullW, h = crop ? crop->h*crop->rate : fullH;
    if (crop && ((!eye && !runway) || snap || view.crop ||
                 (!view.pilotLens && !view.station && (view.altitude<=0 || view.perspective))))
        throw std::runtime_error("expected continuous runway projection");
    std::vector<Point> projected, original;
    projected.reserve(fixture.frames[pose].size());
    if (eye && snap && plane==EyePlane::Projected) original.reserve(fixture.frames[pose].size());
    for (auto p : fixture.frames[pose]) {
        if ((layer==Layer::Aircraft && p.role>7) || (layer==Layer::Field && p.role<7)) {
            projected.emplace_back(); // Preserve indices while projecting only this layer.
            continue;
        }
        const double x = p.role>7 ? p.x : double(p.x)*view.heading;
        const double zWorld = p.role>7 ? p.z : double(p.z)*view.heading + view.travel;
        const double y = p.role>7 ? p.y : double(p.y) + view.lift;
        if (fixture.landing.empty() && !view.altitude ? y <= 0 :
                !fixture.allowsGroundIntersection && y + view.altitude < -.01)
            throw std::runtime_error("incomplete Stik coverage");
        Point q{};
        if (fixture.shadows) {
            const double u = x*double(view.light_y) - y*view.light_x;
            const double z = .5 - (x*double(view.light_x) + y*view.light_y)/4;
            const auto tile = p.role<7 && (eye || layer==Layer::Aircraft) && view.sweep ? view.actor : view.field;
            if (std::max(std::abs(u-tile.u),std::abs(zWorld-tile.v)) > tile.span*.5-.01 || z <= 0 || z >= 1)
                throw std::runtime_error("incomplete Stik coverage");
            q = {side/2+(u-tile.u)*side/tile.span, side/2+(zWorld-tile.v)*side/tile.span, z};
        }
        if (runway) {
            q=runwayPoint(view,x,y,zWorld);
        } else if (eye) {
            const double scale = width/double(view.width);
            q = {width/2 + (x-view.center)*scale, height/2 + (.6*zWorld-.8*y)*scale,
                 .5 - (.6*y+.8*zWorld)/32};
            if (view.perspective) {
                const double along=x*view.axisX+zWorld*view.axisZ;
                const double across=x*view.axisZ-zWorld*view.axisX;
                const double distance = view.distance-view.down*y-view.forward*along;
                const double lens = view.distance*scale/distance;
                q = {width/2+(across-view.center)*lens,height/2+(view.down*along-view.forward*y)*lens,1.5-view.distance/distance};
            }
            if (view.altitude > 0 && !view.station) {
                const double c = 1/std::hypot(1.,view.slope);
                q = {width/2 + (c*(x-view.slope*y)-view.center)*scale, height/2 + zWorld*scale,
                     .5-c*(view.slope*x+y)/4};
            }
        }
        if (snap > 0) {
            if (eye && plane==EyePlane::Projected) original.push_back(q);
            // The phase atlas uses a power-of-two viewport and an axis-aligned
            // projection. Account for binary32 viewport rounding before snapping.
            auto quantize=[&](double a) {
                if (rounding==PhaseSnap::FloatEven) return std::nearbyint(float(a)*snap)/snap;
                if (rounding==PhaseSnap::FloatUp) return std::round(float(a)*snap)/snap;
                return std::round(a*snap)/snap;
            };
            q.x = quantize(q.x);
            q.y = quantize(q.y);
        }
        if (eye && view.crop) {
            if (!std::isfinite(q.x+q.y) || (p.role<7 && q.x<w))
                throw std::runtime_error("Stik caster intersects cropped camera");
        } else if (!runway && !(q.x >= 0 && q.x < fullW && q.y >= 0 && q.y < fullH))
            throw std::runtime_error("clipped Stik projection");
        if (crop) {
            q.x=(q.x-crop->x)*crop->rate;
            q.y=(q.y-crop->y)*crop->rate;
        }
        projected.push_back(q);
    }
    std::vector<Hit> result(w*h);
    if (eye && view.station) {
        // The shader discards buried fragments. Intersect each row with
        // the runway before resolving the first hit, including fine crops.
        const double heightAbove=view.distance*view.down+view.altitude;
        if (!(heightAbove>0)) throw std::runtime_error("pilot below runway");
        for (int y=0;y<h;++y) {
            if (crop && crop->stratified) {
                for (int x=0;x<w;++x) {
                    const double row=crop->y+(y+phaseY(x,y))/crop->rate;
                    const double den=view.distance*view.down+(row-height/2)*double(view.width)/width*view.forward;
                    result[y*w+x].depth=std::min(1.,1.5-den/heightAbove);
                }
                continue;
            }
            const double row=crop ? crop->y+(y+.5)/crop->rate : y+.5;
            const double delta=(row-height/2)*double(view.width)/width;
            const double den=view.distance*view.down+delta*view.forward;
            const double depth=1.5-den/heightAbove;
            if (depth<1) std::fill_n(result.begin()+y*w,w,Hit{depth,7});
        }
    } else if (eye && view.altitude > 0) {
        // Ray intersection with the runway in CG-relative camera space.
        for (int x = 0; x < w; ++x) {
            const double column = crop ? crop->x+(x+.5)/crop->rate : x+.5;
            const double screen = view.center + (column-width/2)*double(view.width)/width;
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
        if (layer==Layer::ActorRunway && fixture.frames[pose][idx[i]].role>7) continue;
        if (layer==Layer::FieldRunway && fixture.frames[pose][idx[i]].role<7) continue;
        if (eye && view.hideRoof && fixture.frames[pose][idx[i]].role==8) continue;
        if ((layer==Layer::Aircraft || layer==Layer::Field) && (fixture.frames[pose][idx[i]].role<7)!=(layer==Layer::Aircraft)) continue;
        auto a = projected[idx[i]], b = projected[idx[i+1]], c = projected[idx[i+2]];
        const double bx = b.x-a.x, by = b.y-a.y, cx = c.x-a.x, cy = c.y-a.y;
        const double det = bx*cy - by*cx;
        if (!fixture.surfaces.empty()) {
            while (range!=fixture.surfaces.end() && range->first+range->count<=i) ++range;
            if (range==fixture.surfaces.end() || range->first>i) throw std::runtime_error("missing Stik surface");
            if (layer==Layer::WithoutElevator && range->slot==elevator) continue;
            if ((runway || (view.station && !eye)) && view.gear && view.gear->arm) {
                const auto& part = phases::features[view.gear->arm-1];
                if (range->slot==part.slot && i-range->first>=part.offset &&
                    i-range->first<part.offset+part.count) continue;
            }
            if (!eye && !runway && view.omitRudder && rudder(*range)) continue;
            // Both projections have +Y down in framebuffer coordinates.
            if (!range->twoSided && det<=0) continue;
        }
        if (std::abs(det) < 1e-12) continue;
        // Keep snapped coverage, edge ownership and winding. The camera
        // probe determines which vertex coordinates define the depth plane.
        Point origin = a;
        double dzdx{}, dzdy{};
        if (!original.empty()) {
            origin = original[idx[i]];
            const auto p = original[idx[i+1]], q = original[idx[i+2]];
            const auto X = p.x-origin.x, Y = p.y-origin.y, Z = p.z-origin.z;
            const auto u = q.x-origin.x, v = q.y-origin.y, wDepth = q.z-origin.z;
            const double area = X*v-Y*u;
            if (std::abs(area)<1e-12) continue;
            dzdx = (Z*v-wDepth*Y)/area;
            dzdy = (wDepth*X-Z*u)/area;
        }
        const auto& vertices = fixture.frames[pose];
        // Pilot views can shrink every triangle below 32 px². Require
        // agreement on its exact triangle in both camera rasters below.
        const bool identify = eye ? ((view.pilotLens && !view.detail) || view.station || std::abs(det)>=64) :
            range!=fixture.surfaces.end() && ((view.projected() && view.flightSweep) || rudder(*range) || range->slot==elevator);
        const int witness = identify ? int(i) : -1;
        // After snapping, pixel centres can land exactly on long horizontal or
        // vertical edges. Apply the upper/left ownership rule only to that control.
        auto inclusive = [det](Point p, Point q) {
            if (det < 0) std::swap(p,q);
            return p.y > q.y || (p.y == q.y && p.x < q.x);
        };
        // A grazing projection can be many view widths outside a fine
        // crop. Bound in floating point before narrowing raster limits.
        const int x0=int(std::clamp(std::min({a.x,b.x,c.x}),0.,double(w)));
        const int x1=int(std::clamp(std::max({a.x,b.x,c.x}),-1.,double(w-1)));
        const int y0=int(std::clamp(std::min({a.y,b.y,c.y}),0.,double(h)));
        const int y1=int(std::clamp(std::max({a.y,b.y,c.y}),-1.,double(h-1)));
        for (int y = y0; y <= y1; ++y) {
            for (int x = x0; x <= x1; ++x) {
                const bool jitter=crop && crop->stratified;
                const double dx=x+(jitter ? phaseX(x,y) : .5)-a.x;
                const double dy=y+(jitter ? phaseY(x,y) : .5)-a.y;
                const double e0 = dx*cy-dy*cx, e1 = bx*dy-by*dx, e2 = det-e0-e1;
                if (e0*det < 0 || e1*det < 0 || e2*det < 0) continue;
                if (snap > 0 && ((e0 == 0 && !inclusive(c,a)) || (e1 == 0 && !inclusive(a,b)) ||
                                 (e2 == 0 && !inclusive(b,c)))) continue;
                const double s = e0/det, t = e1/det;
                const double z = original.empty() ? a.z+s*(b.z-a.z)+t*(c.z-a.z) :
                    origin.z+(x+.5-origin.x)*dzdx+(y+.5-origin.y)*dzdy;
                auto& hit = result[y*w+x];
                if (z>=hit.depth) continue;
                bool interior=std::min({s,t,1-s-t})>.05;
                // A large barycentric fraction of a thin projected face
                // can still be less than one raster subpixel from its edge.
                // Keep the pixel in the depth and silhouette comparisons.
                if (eye && view.station && snap>0)
                    interior=interior && std::abs(e0)*snap>std::abs(cx)+std::abs(cy)
                             && std::abs(e1)*snap>std::abs(bx)+std::abs(by)
                             && std::abs(e2)*snap>std::abs(cx-bx)+std::abs(cy-by);
                const bool edge=!eye && !runway && identify && !interior && rudder(*range);
                hit = {z, unsigned(vertices[idx[i]].role),interior ? witness : edge ? rudderEdge : -1};
            }
        }
    }
    return result;
}
// Select witnesses from the CPU geometry before inspecting either GPU output.
// The ray starts at the camera hit. The map tap may hit a different triangle
// on the same skin, or see the opposite side first when viewed from the sun.
void selectTail(TailPair& pair, const Fixture& f, unsigned pose, View v,
                std::span<const Hit> camera, std::span<const Hit> snappedEye,
                std::span<const Hit> light, std::span<const Hit> snappedLight, double grid, EyePlane eyePlane) {
    auto contains=[](Surface s,int i) { return i>=0 && unsigned(i)>=s.first && unsigned(i)<s.first+s.count; };
    Surface receiver{};
    std::vector<Surface> skin;
    for (auto s:f.surfaces) {
        if (s.slot==elevator) receiver=s;
        if (rudder(s)) skin.push_back(s);
    }
    if (receiver.count!=492 || skin.size()!=2) throw std::runtime_error("missing tail binding");
    auto onSkin=[&](int i) { return contains(skin[0],i) || contains(skin[1],i); };
    auto vertex=[&](unsigned i) { return f.frames[pose][f.indices[i]]; };
    auto world=[&](unsigned i) -> shadows::Point {
        const auto p=vertex(i);
        return {p.x,double(p.y)+v.lift,p.z};
    };
    // The side light has no longitudinal component. Reject triangles
    // outside the elevator's Z interval before tracing the two-sided rays.
    double lo=1,hi=-1;
    for (unsigned i=receiver.first;i<receiver.first+receiver.count;++i) {
        lo=std::min(lo,world(i).z);
        hi=std::max(hi,world(i).z);
    }
    Frame frame{};
    for (unsigned i=0;i<f.indices.size();i+=3) {
        const auto a=world(i),b=world(i+1),c=world(i+2);
        if (std::max({a.z,b.z,c.z})>=lo && std::min({a.z,b.z,c.z})<=hi)
            frame.triangles.push_back({i,true,a,b,c});
    }
    pair.samples.clear();
    pair.rays.clear();
    unsigned count[2]{};
    const unsigned quota=v.altitude>0 ? TailPair::flightQuota : 32;
    // In flight other surfaces also use role zero. Reject ambiguity if
    // another triangle can lie in the accepted depth interval of the eye.
    std::vector<Hit> behind, snappedBehind;
    if (v.altitude>0) {
        behind=raster(f,pose,v,true,0,Layer::WithoutElevator);
        snappedBehind=raster(f,pose,v,true,grid,Layer::WithoutElevator,PhaseSnap::Reference,eyePlane);
    }
    unsigned tested=0, rayOnly=0, mixed=0, other=0, edge=0, boundary=0, nearPlane=0;
    for (size_t k=0;k<camera.size() && (v.altitude>0 || count[0]<quota || count[1]<quota);++k) {
        const auto face=camera[k];
        const int i=face.witness;
        if (!contains(receiver,i) || snappedEye[k].witness!=i) continue;
        const int x=int(k%width),y=int(k/width);
        const Point n=normal(v,vertex(i),vertex(i+1),vertex(i+2));
        const double cosine=v.light_x*n.x+v.light_y*n.y;
        if (cosine<.2) continue;
        size_t tap;
        const double plane=receiverPlane(v,x,y,face,vertex(i),n,tap,v.field,v.mapSide);
        const int blocker=light[tap].witness;
        const bool shadow=onSkin(blocker);
        if (v.altitude<=0 && count[shadow]>=quota) continue;
        const auto p=cameraPoint(v,x,y,face);
        const auto hits=oracle::intersections(frame,{p.x,p.y,p.z},{v.light_x,v.light_y,0},false);
        auto skinHit=[&](auto hit){return onSkin(int(hit.second));};
        const bool isolated=!hits.empty() && std::all_of(hits.begin(),hits.end(),skinHit);
        ++tested;
        rayOnly+=isolated;
        mixed+=!isolated && std::any_of(hits.begin(),hits.end(),skinHit);
        if (!behind.empty() && (behind[k].depth-face.depth<=.00008 ||
            snappedBehind[k].depth-face.depth<=.00008)) continue;
        if (v.altitude>0 && isolated) {
            pair.rays.push_back({k,cosine,false});
            if (blocker==rudderEdge) ++edge;
            else if (!shadow) ++other;
            else if (snappedLight[tap].witness!=blocker) ++boundary;
            else if (light[tap].depth>=plane-.00025) ++nearPlane;
        }
        if (count[shadow]>=quota || snappedLight[tap].witness!=blocker ||
            (shadow ? !isolated || light[tap].depth>=plane-.00025 : !hits.empty() || blocker!=i)) continue;
        pair.samples.push_back({k,tap,i,shadow ? blocker : -1,shadow ? int(hits.front().second) : -1,0,cosine});
        ++count[shadow];
    }
    if (v.altitude>0)
        std::cout << " ray_edge=" << edge << " ray_other=" << other << " ray_boundary=" << boundary << " ray_near=" << nearPlane;
    if (count[0]!=quota || count[1]!=quota) {
        std::cout << " tested_elevator=" << tested << " isolated_rays=" << rayOnly << " mixed_rays=" << mixed;
        if (v.altitude>0) return;
        throw std::runtime_error("insufficient elevator samples lit="+std::to_string(count[0])+
                                 " shadow="+std::to_string(count[1]));
    }
}

void checkTail(TailPair& pair, const Fixture& f, unsigned pose, View v, unsigned stamp,
               std::span<const Hit> camera, std::span<const Hit> snappedEye,
               std::span<const Hit> light, std::span<const Hit> snappedLight,
               std::span<const float> depth, std::span<const float> diagnostics, std::span<const float> color,
               double grid, EyePlane eyePlane) {
    if (v.altitude>0) {
        if (!v.omitRudder) pair.eye.resize(camera.size());
        if (pair.eye.size()!=camera.size()) throw std::runtime_error("missing flight tail pair");
        for (size_t k=0; k<camera.size(); ++k) {
            const float role=color[4*k+3]-float(16*stamp);
            const float value=diagnostics[2*k+1];
            if (!v.omitRudder) pair.eye[k]={role,value};
            else if (role!=pair.eye[k].role || value!=pair.eye[k].value)
                throw std::runtime_error("rudder control changed eye depth or runway visibility");
        }
    }
    if (!v.omitRudder) selectTail(pair,f,pose,v,camera,snappedEye,light,snappedLight,grid,eyePlane);
    auto checkEnergy=[&](size_t k,bool blocked,double cosine) {
        const float energy=blocked ? .25f : .25f+.75f*float(cosine);
        constexpr float base[]={.86f,.15f,.035f};
        for (int c=0;c<3;++c)
            if (!(std::abs(color[4*k+c]-energy*base[c])<.003f))
                throw std::runtime_error("wrong elevator lighting");
    };
    if (v.altitude>0) {
        unsigned changed=0,lit=0,stillDark=0;
        for (auto& ray:pair.rays) {
            const size_t k=ray.pixel;
            const float id=float(16*stamp);
            const bool dark=diagnostics[2*k]==-id;
            if (color[4*k+3]!=id || !(std::abs(diagnostics[2*k+1]-camera[k].depth)<.00004) ||
                (!dark && diagnostics[2*k]!=id))
                throw std::runtime_error("ambiguous elevator receiver");
            checkEnergy(k,dark,ray.cosine);
            if (!v.omitRudder) ray.blocked=dark;
            else if (!ray.blocked && dark) throw std::runtime_error("rudder omission darkened elevator");
            else if (!ray.blocked) ++lit;
            else if (!dark) ++changed;
            else ++stillDark;
        }
        if (v.omitRudder)
            std::cout << " ray_changed=" << changed << " ray_lit=" << lit << " ray_dark=" << stillDark
                      << " ray_count=" << pair.rays.size();
    }
    if (pair.samples.empty() && v.altitude<=0) throw std::runtime_error("missing tail baseline");
    unsigned changed=0;
    for (auto& s:pair.samples) {
        const size_t k=s.pixel;
        const bool blocked=s.blocker>=0 && !v.omitRudder;
        const float id=float(16*stamp); // Role zero includes the elevator in both fixtures.
        const float z=diagnostics[2*k+1];
        if (camera[k].witness!=s.receiver || color[4*k+3]!=id ||
            !(std::abs(z-camera[k].depth)<.00004) || (v.omitRudder && z!=s.depth))
            throw std::runtime_error("changed elevator receiver");
        s.depth=z;
        if (diagnostics[2*k]!=(blocked ? -id : id) ||
            !(std::abs(depth[s.tap]-light[s.tap].depth)<.00025))
            throw std::runtime_error("wrong rudder shadow on elevator");
        checkEnergy(k,blocked,s.cosine);
        if (v.omitRudder && s.blocker>=0 && ++changed==1)
            std::cout << " elevator_pixel=" << k%width << "," << k/width << " triangle=" << s.receiver/3
                      << " ray_blocker=" << s.ray/3 << " map_blocker=" << s.blocker/3;
    }
    if (!v.omitRudder) return;
    std::cout << " rudder_transfer=" << changed << " elevator_lit=" << pair.samples.size()-changed;
    if (v.altitude>0) {
        const bool complete=changed==TailPair::flightQuota && pair.samples.size()==2*TailPair::flightQuota;
        std::cout << " tail_status=" << (complete ? "matched" : "unqualified");
        return;
    }
    const unsigned sideIndex=v.light_x<0;
    if (pose==0) pair.neutral[sideIndex]=pair.samples;
    if (pose==4) pair.held[sideIndex]=pair.samples;
    if ((pose==5 && pair.samples!=pair.held[sideIndex]) || (pose==6 && pair.samples!=pair.neutral[sideIndex]))
        throw std::runtime_error("tail samples changed across hold or restore");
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

// Keep the checked linear preview and the actual composited image separate.
void saveDisplay(const std::filesystem::path& directory,unsigned stamp,std::span<const std::uint8_t> bgra,bool srgb) {
    if (bgra.size()!=width*height*4) throw std::runtime_error("wrong display readback size");
    std::ofstream file(directory/("display-"+std::to_string(stamp)+".ppm"),std::ios::binary);
    file.exceptions(std::ios::badbit | std::ios::failbit);
    file << "P6\n" << width << " " << height << "\n255\n";
    std::array<unsigned char,256> curve;
    for (unsigned i=0;i<256;++i) {
        const double v=i/255.;
        curve[i]=static_cast<unsigned char>(srgb ? i :
            std::lround(255*(v<=.0031308 ? 12.92*v : 1.055*std::pow(v,1/2.4)-.055)));
    }
    std::array<unsigned char,width*3> row;
    for (int y=0;y<height;++y) {
        for (int x=0;x<width;++x) for (int j=0;j<3;++j)
            row[x*3+j]=curve[bgra[4*(y*width+x)+2-j]];
        file.write(reinterpret_cast<const char*>(row.data()),row.size());
    }
    file.close();
}

// 16 x 16 disjoint crops, each 64 x 64 actual D32 taps. Project the
// isolated part once per setting and move only the grid phase per crop.
PhaseAtlas::PhaseAtlas(const std::filesystem::path& path, std::string_view mode, Fixture& mesh) : asset(path) {
    while (feature<std::size(phases::features) && mode.substr(6)!=phases::features[feature].name) ++feature;
    if (feature==std::size(phases::features)) throw std::runtime_error("unknown phase feature");
    Pose pose;
    asset.positions(pose,poses[0]);
    if (phases::features[feature].role<=2)
        pose.compression={20*.001f,20*.001f,0};
    else pose.compression[2] = 60*.001f;
    asset.positions(pose,poses[1]);
    const auto count = 256*phases::features[feature].count;
    mesh.indices.resize(count);
    std::iota(mesh.indices.begin(),mesh.indices.end(),0u);
    mesh.surfaces.push_back({0,count,false});
    mesh.frames.emplace_back(count);
    std::cout << "stik_sha256=" << Asset::digest << '\n';
}

void PhaseAtlas::pack(Fixture& mesh, unsigned pass, bool collapse) {
    constexpr int elevations[]{2,5,12,30,90};
    const int size = 256<<((pass/10)%3), sun = elevations[(pass/2)%5];
    const auto f = phases::features[feature];
    const auto faces = phases::project(asset,poses.at(pass/30),f,(size==1024 ? 2. : 3.)/size,sun,pass%2);
    const auto scores = phases::sweep(faces);
    worst = scores.worst();
    double u0=1e6,v0=1e6,u1=-1e6,v1=-1e6;
    phases::Point extreme{};
    for (const auto& t:faces) for (auto p:{t.a,t.b,t.c}) {
        if (p.v<v0) extreme=p;
        u0=std::min(u0,p.u); u1=std::max(u1,p.u);
        v0=std::min(v0,p.v); v1=std::max(v1,p.v);
    }
    // Subtract whole texels only. Each lane retains its fractional origin.
    const double cx=std::round((u0+u1)/128), cy=std::round((v0+v1)/128);
    auto& dst=mesh.frames.front();
    unsigned lane=0;
    auto append = [&](double i,double j) {
        size_t k=lane*f.count;
        for (const auto& t:faces) for (auto p:{t.a,t.b,t.c}) {
            const double x=(p.u-(collapse ? 0 : i))/64-cx, y=(p.v-j)/64-cy;
            if (!(std::abs(x)<26 && std::abs(y)<26)) throw std::runtime_error("phase crop overlap");
            dst.at(k++) = {float((64*(lane%16)+32+x)/512-1),.5f,float((64*(lane/16)+32+y)/512-1),float(f.role)};
        }
        ++lane;
    };
    auto probe = [&](int k) {
        predicted.at(lane) = scores.scores[k].hits;
        append(k/64,k%64);
    };
    for (int k=0; k<4096; ++k) if (k/64%32==0 || k%32==0) probe(k);
    for (int k:worst) probe(k);
    // Straddle a centre crossing at the minimum V vertex by 1/128 texel.
    auto shift=[](double p) { return p-32-64*std::floor((p-32)/64); };
    for (double d:{-.5,.5}) append(shift(extreme.u),shift(extreme.v)+d);
    if (lane!=256) throw std::runtime_error("incomplete phase atlas");
    // Recover the translation from the actual binary32 buffers. Check the
    // axial set by membership, independently of the packing order.
    std::array<bool,4096> visited{};
    for (unsigned index=0; index<254; ++index) {
        const auto& p=dst[index*f.count];
        const double a=faces[0].a.u-64*(cx+512*(1+double(p.x))-64*(index%16)-32);
        const double b=faces[0].a.v-64*(cy+512*(1+double(p.z))-64*(index/16)-32);
        const int i=int(std::round(a)),j=int(std::round(b)),key=i*64+j;
        if (i<0 || i>63 || j<0 || j>63 || std::abs(a-i)>.002 || std::abs(b-j)>.002 ||
            (index<252 ? (i%32 && j%32) || visited[key] : key!=worst[index-252]))
            throw std::runtime_error("collapsed Stik phase");
        visited[key]=true;
    }
    std::cout << "part=" << f.name << " compression_mm=" << (f.role<=2 ? 20 : 60)*(pass/30) << " size=" << size
              << " sun=" << sun << " grid=" << 45*(pass%2) << ' ';
}

void PhaseAtlas::check(const Fixture& mesh, View v, unsigned bits, PhaseSnap snap, std::span<const float> depth) const {
    if (bits<8 || depth.size()!=fixedSide*fixedSide) throw std::runtime_error("invalid phase device");
    auto expected=raster(mesh,0,v,false,std::ldexp(1.,int(std::min(24u,bits))),Layer::Combined,snap);
    std::array<int,256> taps{};
    unsigned errors=0,empty=0,idealEmpty=0,changed=0;
    for (int y=0;y<fixedSide;++y) for (int x=0;x<fixedSide;++x) {
        const auto k=y*fixedSide+x;
        if (!(depth[k]>=0 && depth[k]<=1)) throw std::runtime_error("invalid phase depth");
        taps[(y/64)*16+x/64] += depth[k]<1;
        errors += !(std::abs(depth[k]-expected[k].depth)<1e-6);
    }
    for (int i=0;i<252;++i) {
        empty += !taps[i];
        idealEmpty += !predicted[i];
        changed += predicted[i]!=taps[i];
    }
    std::cout << " axial_empty=" << empty << " ideal_empty=" << idealEmpty << " changed=" << changed
              << " snapped_errors=" << errors;
    for (int i=0;i<2;++i)
        std::cout << (i ? " excess=" : " loss=") << worst[i]/64 << "," << worst[i]%64
                  << ":" << taps[252+i] << "/" << predicted[252+i];
    std::cout << " crossing=" << taps[254] << "," << taps[255] << '\n';
    if (errors) throw std::runtime_error("Stik phase raster mismatch");
}

WreckTrial::WreckTrial(const std::filesystem::path& path, Fixture& model)
    : asset(path,false), layout(path.parent_path()/"stik.wreck"), plan(layout.plan(4,false)) {
    model.receive = true;
    model.frames.emplace_back();
    model.digest = Asset::digest;
    sample(model,0);
    std::cout << "stik_sha256=" << model.digest << " wreck_sha256=" << WreckLayout::digest << '\n';
}

// Prescribed relative velocities in the falling core frame. Exercise
// scheduled topology changes and a hold without advancing any solver.
bool WreckTrial::sample(Fixture& model, unsigned pass) {
    const auto next = plan.at(age[pass]);
    const bool changed = !mesh || next!=active;
    if (changed) {
        active = next;
        mesh.emplace(layout,asset,plan,active);
        model.indices = mesh->indices;
        model.surfaces = mesh->surfaces;
    }
    WreckMesh::Transforms poses;
    auto since = [&](unsigned i) { return float(std::max(0.,age[pass]-plan.due[i])); };
    for (unsigned i=1; i<poses.size(); ++i) {
        if (!(active&(1u<<i))) continue;
        auto& p = poses[i];
        const float t = since(i);
        const auto& key = layout.group(i).key;
        if (key=="wing_left" || key=="wing_right" || key.starts_with("aileron_")) {
            p.origin[1] = float(age[pass])*.23f;
            if (key.starts_with("aileron_")) p.origin[2] = .35f*t;
        } else if (key=="engine" || key=="propeller") {
            p.origin[2] = -.24f*t;
            p.rotation = {std::cos(t),0,0,std::sin(t)};
        } else if (key=="tail_boom") p.origin[2] = .30f*t;
        else if (key=="wheel" || key.starts_with("wheel#")) p.origin[1] = -.35f*t;
    }
    mesh->evaluate(poses,model.frames.front());
    std::cout << "wreck_age=" << age[pass] << " active=" << active
              << " triangles=" << model.indices.size()/3 << '\n';
    return changed;
}

// Deliberate diagnostic sweep. Use the authored installation alone, with no capture or flight.
Fixture tailFixture(const std::filesystem::path& path) {
    Asset asset(path);
    Fixture f;
    f.digest = Asset::digest;
    f.receive = true;
    f.indices.assign(asset.indices().begin(),asset.indices().end());
    f.surfaces.assign(asset.surfaces().begin(),asset.surfaces().end());
    // Neutral, separate throws, combined motion, hold and restore.
    constexpr int throws[][2] = {{0,0},{0,18},{-10,0},{-6,10},{6,-10},{6,-10},{0,0}};
    for (auto [pitch,yaw] : throws) {
        Pose pose;
        pose.degrees = {0,0,float(pitch),float(yaw)};
        auto& vertices=f.frames.emplace_back();
        asset.positions(pose,vertices);
        // Keep the orange role 0 unique to the elevator in this fixture. The
        // rest of the airframe uses the gold diagnostic material in both draws.
        for (auto s : f.surfaces) if (s.slot!=elevator) {
            for (unsigned i=s.first; i<s.first+s.count; ++i) {
                auto& v = vertices[f.indices[i]];
                if (v.role==0) v.role=6;
            }
        }
    }
    return f;
}

void GearAudit::prepare(const Fixture& fixture, std::span<const Surface> batches, unsigned view) {
    static_assert(std::size(phases::features)+1==views);
    if (view>=views || fixture.withdrawn || fixture.digest!=Asset::digest || fixture.fieldStart)
        throw std::runtime_error("expected installed Stik for gear audit");
    arm=view;
    ranges.clear();
    if (!arm) {
        full.resize(width*height);
        return;
    }
    const auto& part=phases::features[arm-1];
    const auto s=part.bind(fixture.surfaces);
    for (unsigned k=0;k<part.count;++k)
        if (fixture.frames.at(0).at(fixture.indices.at(s.first+part.offset+k)).role!=part.role)
            throw std::runtime_error("wrong gear audit binding");
    const unsigned begin=s.first+part.offset, end=begin+part.count;
    firstIndex=begin;
    bool removed=false;
    for (auto batch:batches) {
        const auto after=batch.first+batch.count;
        if (batch.first>begin || after<end) {
            ranges.push_back(batch);
            continue;
        }
        if (batch.first<begin) ranges.push_back({batch.first,begin-batch.first,batch.twoSided});
        if (after>end) ranges.push_back({end,after-end,batch.twoSided});
        removed=true;
    }
    if (!removed || ranges.empty()) throw std::runtime_error("incomplete gear omission");
}

void TailPair::prepare(const Fixture& f, unsigned pose, bool stale) {
    control = f.frames.at(pose);
    // Flight uses a single mutable frame slot. The stale control replaces
    // only the rudder in the second aircraft light pass.
    const auto& previous=stale && pose ? f.frames.at(pose-1) : initial;
    unsigned count = 0;
    // Each surface owns disjoint vertices. Collapse the two skin surfaces
    // in the control buffer, leaving every other caster and the eye untouched.
    for (const auto& s : f.surfaces) if (rudder(s)) {
        for (unsigned i=s.first; i<s.first+s.count; ++i) {
            const auto j=f.indices[i];
            control[j]=stale ? previous.at(j) : Vertex{};
        }
        count+=s.count;
    }
    if (count!=2520) throw std::runtime_error("missing rudder binding");
}

// Extend the shelter and ramp for the wider, moving approach.
static void addApron(Fixture& model, bool flight) {
    const float toe=flight ? -1.05f : -1.18f;
    const float ramp=flight ? .65f : .37f;
    const float nearX=flight ? .54f : .88f;
    const float back=flight ? -.56f : -.26f;
    const float extent=flight ? .65f : .26f;
    model.fieldStart = uint32_t(model.indices.size());
    auto quad = [&](Vertex a, Vertex b, Vertex c, Vertex d) {
        const auto n = uint32_t(model.frames.front().size());
        for (auto& frame : model.frames) frame.insert(frame.end(),{a,b,c,d});
        model.surfaces.push_back({uint32_t(model.indices.size()),6,true});
        model.indices.insert(model.indices.end(),{n,n+1,n+2,n,n+2,n+3});
    };
    // Stationary shelter roof, sloped apron and angled side panel.
    quad({nearX,.89f,back,8},{1.26f,.89f,back,8},{1.26f,.89f,extent,8},{nearX,.89f,extent,8});
    quad({toe,.03f,-ramp,9},{-.83f,.20f,-ramp,9},{-.83f,.20f,ramp,9},{toe,.03f,ramp,9});
    quad({1.02f,.16f,-.22f,10},{1.14f,.16f,.22f,10},{1.14f,.89f,.22f,10},{1.02f,.89f,-.22f,10});
}

// Two independent runway sessions. Reuse their deformed, CG-relative
// geometry and accepted motion relative to a fixed site on each approach.
Fixture apronFlight(const std::filesystem::path& path, std::istream& input) {
    Fixture model;
    for (int leg=0;leg<2;++leg) {
        FlightInput reader(path,true);
        Fixture live;
        for (unsigned i=0;i<=11;++i) {
            const unsigned tick=i ? 4682+i : 0;
            char line[1024];
            const auto prefix="STIKG1 "+std::to_string(tick)+" 1 1 "+std::to_string(tick+1)+" "+
                              std::to_string(tick)+(i ? " step " : " initialize ");
            if (!input.getline(line,sizeof(line)) || input.eof() || !std::string_view(line).starts_with(prefix))
                throw std::runtime_error("unexpected apron flight endpoint");
            std::istringstream record(std::string(line,size_t(input.gcount()-1))+"\n");
            if (!reader.next(record,live,std::cerr) || live.withdrawn || live.map.metres!=1)
                throw std::runtime_error("invalid apron aircraft");
            if (!i) continue;
            if (model.frames.empty()) {
                model.digest=live.digest;
                model.indices=live.indices;
                model.surfaces=live.surfaces;
            } else if (model.indices!=live.indices || model.surfaces!=live.surfaces ||
                       model.frames.front().size()!=live.frames.front().size())
                throw std::runtime_error("changed apron flight roster");
            auto& vertices=model.frames.emplace_back();
            vertices.reserve(live.frames.front().size()+12);
            vertices.assign(live.frames.front().begin(),live.frames.front().end());
            // Anchor each reciprocal field at the tick 4688 site, 236 mm
            // along the approach from the CG. Rotate the basis 32 degrees
            // to align the 2 m grid with the track. The sweep applies the
            // return half-turn to all vertices, so undo it once here.
            const auto [north,east]=reader.horizontalPosition();
            const double sign=leg ? -1 : 1;
            const double n=sign*north-79.783822345795656;
            const double e=sign*east+271.10768354666368;
            if (std::hypot(n,e)>.32) throw std::runtime_error("wrong apron approach site");
            constexpr double c=.848048096156426, s=.529919264233205;
            for (auto& p : vertices) {
                const double x=sign*p.x+n, z=sign*p.z+e;
                p.x=float(c*x+s*z);
                p.z=float(c*z-s*x-.236);
                p.y+=live.altitude;
            }
            // The independent runner maps these vertices back to the
            // source coordinates, including the return heading.
            std::ostringstream binding;
            binding.precision(9);
            binding << "apron_pose=" << model.frames.size()-1;
            for (size_t index : {size_t(0),vertices.size()/2,vertices.size()-1}) {
                const auto& p=live.frames.front()[index];
                const auto& q=vertices[index];
                binding << ' ' << p.x << ' ' << p.y << ' ' << p.z
                        << ' ' << q.x << ' ' << q.y << ' ' << q.z;
            }
            std::cout << binding.str() << '\n';
        }
    }
    if (input.peek()!=std::char_traits<char>::eof() || input.bad())
        throw std::runtime_error("surplus apron flight records");
    addApron(model,true);
    return model;
}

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
    if (apron) addApron(model,false);
    return model;
}

View view(const Fixture& fixture, unsigned pose, unsigned orientation, bool flight) {
    if (fixture.altitude > 0) {
        const auto& camera = fixture.camera;
        if (!(camera.width>0 && camera.lightY>0))
            throw std::runtime_error("missing Stik flight camera");
        if (fixture.shadows && !fixture.withdrawn &&
            !fitsFlightMap(fixture.current,fixture.frames.at(pose),camera.lightX,camera.lightY))
            throw std::runtime_error("incomplete Stik flight map");
        View result{camera.lightX,camera.lightY,camera.center,camera.width,0,1,0,fixture.altitude,camera.slope};
        if (camera.distance>0) {
            result.station=result.perspective=true;
            result.axisX=camera.north;
            result.axisZ=camera.east;
            result.down=camera.down;
            result.forward=camera.horizontal;
            result.distance=camera.distance;
        }
        return result;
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
                low ? -1.95f : 0.f, low ? 7.f : 3.6f, flight ? 0.f : .002f+.02f*pose-minY, orientation%2 ? -1.f : 1.f, 0.f};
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

// Project every final caster before recording. Leave 10 mm for a hard fetch,
// raster rounding and depth clear. The ground is receiver-only.
ApronTile fitApron(const Fixture& fixture, unsigned pose, const View& v, bool fit, bool small, bool noBackup) {
    double left=1, right=-1, bottom=1, top=-1;
    double actor = 0, field = 0;
    for (const auto& p : fixture.frames.at(pose)) {
        const bool moving = p.role<7;
        const double x = moving ? double(p.x)*v.heading : p.x;
        const double y = moving ? double(p.y)+v.lift : p.y;
        const double z = moving ? double(p.z)*v.heading+v.travel : p.z;
        const double u = x*v.light_y-y*v.light_x;
        if (!(std::abs(x*v.light_x+y*v.light_y)<=1.99))
            throw std::runtime_error("Stik outside 2 m control");
        if (moving) {
            left=std::min(left,u);
            right=std::max(right,u);
            bottom=std::min(bottom,z);
            top=std::max(top,z);
        }
        auto& radius = moving ? actor : field;
        radius = std::max({radius,std::abs(u-v.field.u),std::abs(z-v.field.v)});
    }
    if (!(actor>0 && field>0 && left<right && bottom<top)) throw std::runtime_error("invalid Stik split control");
    if (field+.01>v.field.span*.5) throw std::runtime_error("clipped Stik field caster");
    // Fit the aircraft independently of the field grid in 125 mm
    // buckets. Recheck the actual snapped upload, including the hard tap guard.
    auto tile = [&](double span) {
        const double pitch=span/v.actorSide();
        auto snap = [&](double c) { return fit ? float(std::round(c/pitch)*pitch) : 0.f; };
        // Anchor the projected cue to its caster. A rigid translation
        // must move the light grid by the same amount as the aircraft.
        if (v.projected() && v.flightSweep)
            return ApronTile{float(std::midpoint(left,right)),float(std::midpoint(bottom,top)),float(span)};
        const float origin=v.projected() ? v.travel : 0;
        return ApronTile{snap(std::midpoint(left,right)),origin+snap(std::midpoint(bottom,top)-origin),float(span)};
    };
    auto covers = [&](ApronTile t) {
        const double radius = std::max({t.u-left,right-t.u,t.v-bottom,top-t.v});
        return radius+.01<=t.span*.5;
    };
    double span = 2;
    if (fit) {
        span=1;
        while (span<2 && !covers(tile(span))) span+=.125;
    }
    const auto request=tile(noBackup || small ? 1 : span);
    const bool failed=!covers(request);
    if (failed && noBackup) throw std::runtime_error("1 m Stik map too small with no backup");
    const auto chosen=failed ? tile(span) : request;
    if (!covers(chosen) || (fit && !(chosen.span>1 && chosen.span<2)))
        throw std::runtime_error("invalid Stik actor bucket");
    std::cout << "requested_m=" << request.span << " backup=" << failed
              << " actor_radius_m=" << actor << " field_radius_m=" << field << ' ';
    if (fit) std::cout << "fitted_span=" << chosen.span << " tile_u=" << chosen.u << " tile_v=" << chosen.v << ' ';
    return chosen;
}

// Compare every linear RGB value in consecutive primary and fallback views.
// Submission stamps in alpha are checked separately for each view.
void FadePair::check(bool backup, std::span<const float> color) {
    if (!backup) {
        rgb.assign(color.begin(),color.end());
        return;
    }
    if (rgb.size()!=color.size()) throw std::runtime_error("missing Stik split control");
    for (size_t i=0; i<color.size(); ++i)
        if (i%4!=3 && color[i]!=rgb[i]) throw std::runtime_error("Stik split fallback changed color");
    rgb.clear();
}

// Check Club registration from a double precision ground ray. Check the
// channel envelope everywhere and the independent material on a sparse grid.
static void checkGround(const Fixture::Club& club, View view, int x, int y,
                        std::span<const float> rgb, float visibility) {
    const float light = .22f+.78f*visibility;
    if (club.x==Fixture::Club::None) {
        constexpr std::array albedo{.42f,.46f,.49f};
        for (int k=0; k<3; ++k)
            if (!(std::abs(rgb[k]-albedo[k]*light)<=1e-5f))
                throw std::runtime_error("wrong Stik ground color");
        return;
    }
    if (!(rgb[2]>.05f*light && rgb[2]<rgb[0] && rgb[0]<rgb[1] &&
          rgb[1]>.18f*light && rgb[1]<.56f*light))
        throw std::runtime_error("invalid Club turf");
    if ((x+3*y)%32) return;
    const bool north = club.x==Fixture::Club::North;
    double pitch = double(view.width)*club.metres/width;
    const double stretch = std::hypot(1.,view.slope);
    double along = (view.center*club.metres+(x+.5-width/2)*pitch)*stretch-double(view.slope)*view.altitude*club.metres;
    double across = (y+.5-height/2)*pitch;
    if (view.station) {
        // Intersect from the fixed origin directly in Club coordinates.
        const double d=view.distance*club.metres;
        const double f=1.7/(d*view.down+across*view.forward);
        if (f*d>170) return;
        const double radial=f*(across*view.down-d*view.forward);
        const double right=f*along;
        along=radial*view.axisX+right*view.axisZ-(north ? club.north : club.east);
        across=radial*view.axisZ-right*view.axisX-(north ? club.east : -club.north);
        pitch*=f;
    }
    const double e = club.east+(north ? across : along);
    const double s = -club.north+(north ? -along : across);
    auto cubic = [](double t) {
        t=std::clamp(t,0.,1.);
        return t*t*(3-2*t);
    };
    auto noise = [&](double u,double v) {
        auto seed = [](int i,int j) {
            unsigned h=unsigned(i)*0x8da6b343u ^ unsigned(j)*0xd8163841u;
            return double(((h^(h>>16))*0x7feb352du)>>16)/65536;
        };
        const int i=int(std::floor(u)), j=int(std::floor(v));
        const double a=cubic(u-i), b=cubic(v-j);
        return std::lerp(std::lerp(seed(i,j),seed(i,j+1),b),std::lerp(seed(i+1,j),seed(i+1,j+1),b),a);
    };
    const double tone=.77+.22*noise(e*.65,s*.65)+.24*noise(e*5,s*5)+
        (1-cubic((pitch*stretch-.008)/.027))*.30*(noise(e*23,s*23)-.5);
    const double dist=50-std::abs(e), sideDist=std::abs(s+15);
    const double edge=.12+.33*noise(e/3.5+41,s/3.5+41)+.15*noise(e/1.1+7,s/1.1+7);
    const double coverage=std::clamp(5*(dist-edge),0.,1.)*std::clamp(5*(6-sideDist-edge),0.,1.);
    // Integrate the square wave by clipping the footprint to a mower pass.
    double mowing=1;
    if (!north && view.slope!=0) {
        const double d=s+15;
        const double start=std::floor((d+.5*pitch)/1.5)*1.5;
        double stripe=2*std::min(1.,(d+.5*pitch-start)/pitch)-1;
        if (std::fmod(std::abs(start),3.)>0) stripe=-stripe;
        mowing+=std::copysign(.026,view.slope)*stripe;
    }
    const double wear=.45*cubic((dist-6)/6)*(1-cubic((dist-26)/8))*(1-cubic((sideDist-.72)/1.98))*
        (.3+.7*noise(e/2.2+5,s/2.2+5));
    constexpr std::array ground{.19,.32,.095}, delta{.01,-.015,-.09};
    constexpr double grey=.2126*.19+.7152*.32+.0722*.095;
    for (int k=0; k<3; ++k) {
        const double cut=std::lerp(ground[k],grey,.075)*1.155*mowing*(1+wear*delta[k]);
        const double expected=light*tone*std::lerp(ground[k],cut,coverage);
        if (std::abs(rgb[k]-expected)>.001)
            throw std::runtime_error("misregistered Club surface");
    }
}

// Integrate a selected blocker across the visible runway. Fix the first
// camera hit at every subpixel and remove only the selected shadow caster.
constexpr int areaRates[]{16,23,32,41};
struct Footprint {
    Crop crop;
    std::vector<unsigned char> votes;
    std::array<unsigned,std::size(areaRates)> weights{}, peaks{};
    std::vector<unsigned char> samples{};
    std::vector<double> visible{}, isolated{};
};
// Low sun can spread a narrow caster across hundreds of output pixels.
// Retain the full reference rate, but bound each temporary hit buffer.
static Footprint stationArea(const Fixture& f,unsigned pose,View view,Crop crop,int rate) {
    if (rate!=32 && rate!=41 && rate!=83 && rate!=127)
        throw std::runtime_error("invalid station reference rate");
    const int size=crop.w*crop.h;
    Footprint result{};
    result.crop=crop;
    result.visible.resize(size);
    result.isolated.resize(size);
    View intact=view;
    intact.gear=nullptr;
    const int capacity=4194304/(rate*rate);
    const int cols=std::min(capacity,crop.w), rows=capacity/cols;
    for (int y=0;y<crop.h;y+=rows) for (int x=0;x<crop.w;x+=cols) {
        Crop tile{crop.x+x,crop.y+y,std::min(cols,crop.w-x),std::min(rows,crop.h-y),rate};
        auto sample=[&](View v,Layer layer) {
            return raster(f,pose,v,layer==Layer::Combined,0,layer,PhaseSnap::Reference,EyePlane::Snapped,&tile);
        };
        const auto eye=sample(intact,Layer::Combined);
        const auto full=sample(intact,Layer::Runway);
        const auto cut=sample(view,Layer::Runway);
        for (int j=0;j<tile.h;++j) for (int i=0;i<tile.w;++i) {
            int visible=0,isolated=0;
            for (int dy=0;dy<rate;++dy) {
                const int start=((j*rate+dy)*tile.w+i)*rate;
                for (int k=start;k<start+rate;++k) if (full[k].depth<1 && cut[k].depth==1) {
                    ++isolated;
                    visible+=eye[k].role==7;
                }
            }
            const int pixel=(y+j)*crop.w+x+i;
            result.visible[pixel]=double(visible)/(rate*rate);
            result.isolated[pixel]=double(isolated)/(rate*rate);
        }
    }
    return result;
}

static Footprint footprint(const Fixture& f, unsigned pose, View view, double bandShift=0, int refinement=0) {
    const bool pilot=view.pilotLens;
    const auto first=pilot ? 0u : view.gear->firstIndex;
    const auto count=pilot ? f.fieldStart : phases::features[view.gear->arm-1].count;
    int left=width, right=0, top=height, bottom=0;
    auto include=[&](const Point& q) {
        if (!std::isfinite(q.x) || !std::isfinite(q.y))
            throw std::runtime_error("nonfinite runway crop");
        const int x=int(std::floor(std::clamp(q.x,-2.,double(width+1))));
        const int y=int(std::floor(std::clamp(q.y,-2.,double(height+1))));
        left=std::min(left,x-1);
        top=std::min(top,y-1);
        right=std::max(right,x+2);
        bottom=std::max(bottom,y+2);
    };
    for (unsigned i=0; i<count; ++i) {
        const auto& p=f.frames[pose][f.indices[first+i]];
        const double x=double(p.x)*view.heading, y=double(p.y)+view.lift;
        const double z=double(p.z)*view.heading+view.travel;
        if (view.station) {
            // One light cell can span several magnified screen pixels at
            // grazing angles. Include its footprint and a snap guard, but
            // keep the geometric reference itself at the original vertices.
            const double pad=(.5+1./128)*view.field.span/view.mapSide;
            for (double u:{-pad,pad}) for (double v:{-pad,pad})
                include(runwayPoint(view,x+u/view.light_y,y,z+v));
        } else include(runwayPoint(view,x,y,z));
    }
    // Compare only visible output. An empty crop still has to explain
    // every changed ground pixel in the entire image (stationGear).
    if (view.station) {
        left=std::max(0,left);
        top=std::max(0,top);
        right=std::min(width,right);
        bottom=std::min(height,bottom);
        if (left>=right || top>=bottom) return {};
    }
    Crop crop{left,top,right-left,bottom-top,1};
    if (left<0 || top<0 || right>width || bottom>height || crop.w<=0 || crop.h<=0 ||
        crop.w*crop.h>2048) throw std::runtime_error("invalid runway area crop");
    if (view.station) return stationArea(f,pose,view,crop,refinement);
    Footprint result{crop,std::vector<unsigned char>(crop.w*crop.h)};
    View intact=view;
    intact.gear=nullptr;
    unsigned grid=0;
    for (int rate:areaRates) {
        if (view.resolve) {
            if (refinement!=83 && refinement!=127)
                throw std::runtime_error("invalid pilot reference rate");
            rate=refinement;
        }
        crop.rate=rate;
        if (view.detail) result.samples.resize(crop.w*crop.h*rate*rate);
        auto sample=[&](View v,Layer layer) {
            return raster(f,pose,v,layer==Layer::Combined,0,layer,PhaseSnap::Reference,EyePlane::Snapped,&crop);
        };
        const auto eye=sample(intact,Layer::Combined);
        const auto full=sample(intact,view.resolve ? Layer::ActorRunway : Layer::Runway);
        if (view.resolve) result.visible.resize(crop.w*crop.h);
        const auto cut=sample(view,pilot ? Layer::FieldRunway : Layer::Runway);
        for (int y=0; y<crop.h; ++y) for (int x=0; x<crop.w; ++x) {
            unsigned covered=0;
            for (int dy=0; dy<rate; ++dy) {
                const int start=((y*rate+dy)*crop.w+x)*rate;
                // Weight overlap by the field light left at this subpixel.
                // Unlike the single raster sample, the reference also tests
                // first-hit camera visibility on every fine ray.
                double overlap=0;
                if (view.resolve) {
                    const double row=(crop.y+y+(dy+.5)/rate-height/2)*double(view.width)/width;
                    const double z=row/(view.down+row*view.forward/view.distance);
                    const double t=std::clamp(.5-2*(z*view.forward+bandShift),0.,1.);
                    overlap=t*t*(3-2*t);
                }
                for (int k=start; k<start+rate; ++k) {
                    const bool contribution=full[k].depth<1 && cut[k].depth==1;
                    const bool shadow=eye[k].role==7 && contribution;
                    if (view.resolve && eye[k].role==7 && full[k].depth<1)
                        result.visible[y*crop.w+x]+=(shadow ? 1. : overlap)/(rate*rate);
                    covered+=shadow;
                    if (view.detail) result.samples[k]=shadow;
                }
            }
            result.votes[y*crop.w+x]+=2*covered>=unsigned(rate*rate);
            result.weights[grid]+=covered;
            result.peaks[grid]=std::max(result.peaks[grid],covered);
        }
        if (view.detail || view.resolve) break;
        ++grid;
    }
    return result;
}

static void scoreArea(const Fixture& f, unsigned pose, View view, std::span<const float> diagnostics,
                      unsigned changedTotal) {
    const auto& audit=*view.gear;
    const auto area=footprint(f,pose,view);
    const auto& crop=area.crop;
    unsigned hits=0, expected=0, extra=0, uncertain=0, uncertainHits=0;
    for (int y=0; y<crop.h; ++y) for (int x=0; x<crop.w; ++x) {
        const int k=(crop.y+y)*width+crop.x+x;
        const auto& pixel=audit.full[k];
        const bool changed=pixel.role==7 && diagnostics[2*k+1]>pixel.value;
        const auto n=area.votes[y*crop.w+x];
        if (n==std::size(areaRates)) {
            ++expected;
            hits+=changed;
        } else if (!n) extra+=changed;
        else {
            ++uncertain;
            uncertainHits+=changed;
        }
    }
    if (hits+extra+uncertainHits!=changedTotal) throw std::runtime_error("gear change outside area crop");
    std::cout << " area_crop=" << crop.x << "," << crop.y << "," << crop.w << "," << crop.h
              << " area_weight=";
    for (size_t i=0; i<area.weights.size(); ++i)
        std::cout << (i ? "," : "") << area.weights[i] << "/" << areaRates[i]*areaRates[i];
    std::cout << " area_recovered=" << hits << "/" << expected << " area_extra=" << extra
              << " area_uncertain=" << uncertainHits << "/" << uncertain;
}

// Slice a vertical tyre face in half at the runway. With a level lens
// and 1 cm per pixel at z=0, row 170 straddles 1.705 m below the eye.
static void checkStationClip() {
    Fixture f;
    f.allowsGroundIntersection=true;
    f.shadows=false;
    f.frames={{{-.08f,-1.65f,0,3},{.08f,-1.65f,0,3},{0,-1.76f,0,3}}};
    f.indices={0,1,2};
    View v{0,1,0,width*.01f,0,1,0,1.705f};
    v.station=v.perspective=true;
    v.down=0;
    v.forward=1;
    Crop crop{width/2,height/2+170,1,1,16};
    const auto eye=raster(f,0,v,true,0,Layer::Combined,PhaseSnap::Reference,EyePlane::Snapped,&crop);
    for (unsigned k=0;k<256;++k)
        if (eye[k].role!=(k<128 ? 3u : 7u)) throw std::runtime_error("buried station receiver");
}

// Per-ray check of the fine station tile. A visible mesh centre evaluates
// one mesh sample, never 256 ground tests. Keep that loss of ground
// coverage separate from a wrong light query on a visible receiver.
struct RayTile {
    static constexpr int side=1024, pixels=side*side;
    const std::vector<std::uint32_t>& words;
    unsigned code(int k) const { return words[8*pixels+k]; }
    unsigned role(int k) const { return (code(k)>>16)-1; }
    unsigned loss(int k) const { return code(k)&65535; }
    unsigned word(int k,int lane) const { return words[(lane/4)*4*pixels+4*k+lane%4]; }
    bool blocked(int k,int i) const { return (word(k,i/32)>>(i%32))&1; }
};

// Independent address reconstruction for the two device maps. Reject a
// different order even when the bit count and resolved colour are equal.
// Ignore uncertain addresses within 1/64 texel of an edge here only.
// Every sample still counts in the geometric comparison below.
struct RayOrder {
    unsigned checked=0, uncertain=0, reversed=0;
    void check(const View& v,double pitch,int u,int w,int bit,const RayTile& base,const RayTile& cut,
               std::span<const float> light,double heightAbove) {
        const int i=bit%16,j=bit/16;
        const double x=pitch*(u-512+(i+phaseX(i,j))/16);
        const double y=pitch*(w-512+(j+phaseY(i,j))/16);
        const double den=v.distance*v.down+y*v.forward;
        if (den<=v.distance*(1.7/21000)) return;
        const double right=x*heightAbove/den;
        const double along=(v.distance*(y-v.altitude*v.forward)+v.altitude*y*v.down)/den;
        const int side=v.mapSide;
        const double a=side*.5*(1+(v.axisX*along+v.axisZ*right)*v.light_y+v.altitude*v.light_x);
        const double b=side*.5*(1+v.axisZ*along-v.axisX*right);
        const int k=w*1024+u;
        if (std::abs(a-std::round(a))<1./64 || std::abs(b-std::round(b))<1./64) {
            ++uncertain;
            return;
        }
        bool full=false, omitted=false;
        if (a>=0 && a<side && b>=0 && b<side) {
            const double centre=(int(a)+.5)*2/side-1;
            const double z=.5-(centre*v.light_x-v.altitude)/(4*v.light_y);
            const int tap=int(b)*side+int(a);
            const float d=v.gear->intactLight[tap], c=light[tap];
            if (std::min(std::abs(z-d),std::abs(z-c))<1e-5) {
                ++uncertain;
                return;
            }
            full=d<std::min(z,1.);
            omitted=c<std::min(z,1.);
        }
        if (base.blocked(k,bit)!=full || cut.blocked(k,bit)!=omitted)
            throw std::runtime_error("station ray order mismatch");
        reversed+=base.blocked(k,255-bit)!=full || cut.blocked(k,255-bit)!=omitted;
        ++checked;
    }
};

static void stationRays(const Fixture& f,unsigned pose,View view,Crop crop,std::span<const float> color,
                        std::span<const float> light) {
    auto& audit=*view.gear;
    const int rate=f.camera.grid;
    if (!audit.resolved || (rate!=8 && rate!=4 && rate!=2) ||
        audit.rays.size()!=9*RayTile::pixels || (audit.arm && audit.intactRays.size()!=audit.rays.size()))
        throw std::runtime_error("missing fine ray samples");
    const RayTile now{audit.rays}, base{audit.arm ? audit.intactRays : audit.rays};
    unsigned changed=0;
    for (int k=0;k<RayTile::pixels;++k) {
        if (now.role(k)>7 || now.role(k)!=base.role(k))
            throw std::runtime_error("station ray receiver changed");
        if (now.role(k)!=7) {
            for (int i=0;i<4;++i) if (now.word(k,i)!=base.word(k,i))
                throw std::runtime_error("station mesh position changed");
            continue;
        }
        unsigned count=0;
        for (int i=0;i<8;++i) {
            const auto bits=now.word(k,i);
            if (bits & ~base.word(k,i)) throw std::runtime_error("gear omission darkened a ray");
            count+=std::popcount(bits);
        }
        if (count!=now.loss(k)) throw std::runtime_error("inconsistent station ray count");
        changed+=base.loss(k)-count;
    }
    // Verify that the actual resolved pixel carries this exact fraction.
    const int span=RayTile::side/rate;
    for (int y=0;y<span;++y) for (int x=0;x<span;++x) {
        const int pixel=(height/2-span/2+y)*width+width/2-span/2+x;
        unsigned blocked=0;
        for (int j=0;j<rate;++j) for (int i=0;i<rate;++i) {
            const int k=(y*rate+j)*RayTile::side+x*rate+i;
            if (now.role(k)==7) blocked+=now.loss(k);
        }
        const float alpha=color[4*pixel+3];
        if ((alpha-std::floor(alpha))*(2*rate*rate*256)!=blocked)
            throw std::runtime_error("station ray resolve mismatch");
    }
    if (!audit.arm) {
        audit.intactRays=audit.rays;
        audit.intactLight.assign(light.begin(),light.end());
        return;
    }
    RayOrder order;
    if (audit.intactLight.size()!=light.size()) throw std::runtime_error("changed station ray map size");
    unsigned matched=0, missed=0, extra=0, hidden=0, crossed=0, outside=0;
    View intact=view;
    intact.gear=nullptr;
    const int scale=16*rate;
    const int capacity=4194304/(scale*scale);
    const int cols=std::clamp(crop.w,1,capacity), rows=capacity/cols;
    for (int row=0;row<crop.h;row+=rows) for (int col=0;col<crop.w;col+=cols) {
        Crop part{crop.x+col,crop.y+row,std::min(cols,crop.w-col),std::min(rows,crop.h-row),scale,true};
        auto sample=[&](View v,Layer layer) {
            return raster(f,pose,v,layer==Layer::Combined,0,layer,PhaseSnap::Reference,EyePlane::Snapped,&part);
        };
        const auto eye=sample(intact,Layer::Combined);
        const auto full=sample(intact,Layer::Runway);
        const auto cut=sample(view,Layer::Runway);
        const int ox=512+(part.x-width/2)*rate, oy=512+(part.y-height/2)*rate;
        for (int y=0;y<part.h*scale;++y) for (int x=0;x<part.w*scale;++x) {
            const int index=y*part.w*scale+x;
            const bool wanted=eye[index].role==7 && full[index].depth<1 && cut[index].depth==1;
            const int u=ox+x/16, v=oy+y/16;
            if (u<0 || u>=1024 || v<0 || v>=1024) {
                outside+=wanted;
                continue;
            }
            const int k=v*1024+u;
            if (base.role(k)!=7) {
                hidden+=wanted;
                continue;
            }
            const int bit=(y%16)*16+x%16;
            order.check(view,double(view.width)/(width*rate),u,v,bit,base,now,light,1.7f/f.club.metres);
            const bool actual=base.blocked(k,bit) && !now.blocked(k,bit);
            if (actual && eye[index].role!=7) ++crossed;
            else if (actual && wanted) ++matched;
            else if (wanted) ++missed;
            else if (actual) ++extra;
        }
    }
    if (changed!=matched+extra+crossed) throw std::runtime_error("station ray outside crop");
    std::cout << " ray_rate=" << rate << " ray_hit=" << matched << " ray_miss=" << missed
              << " ray_extra=" << extra << " ray_hidden=" << hidden << " ray_crossed=" << crossed
              << " ray_outside=" << outside << " ray_checked=" << order.checked
              << " ray_uncertain=" << order.uncertain << " ray_reversed=" << order.reversed;
}

// The station uses fractional visibility. Compare each runway pixel with
// two independent geometric grids, including subpixel aircraft occlusion.
// Keep differences on the aircraft itself out of the ground contribution.
static void stationGear(const Fixture& f,unsigned pose,View view,std::span<const float> light,
                        std::span<const float> samples,
                        std::span<const float> color,unsigned stamp) {
    auto& audit=*view.gear;
    if (stamp==1) {
        checkStationClip();
        if (audit.resolved) audit.baseline.resize(width*height);
    }
    auto visibility=[&](int k) {
        const float code=color[4*k+3];
        return audit.resolved ? 1-2*(code-std::floor(code)) : samples[2*k+1];
    };
    unsigned changed=0;
    double loss=0;
    for (int k=0;k<width*height;++k) {
        auto& full=audit.full[k];
        const auto role=static_cast<unsigned char>(color[4*k+3]-16*stamp);
        const float value=samples[2*k+1];
        if (!audit.arm) full={value,role,false};
        else if (role!=full.role || (role!=7 && value!=full.value))
            throw std::runtime_error("station omission moved a receiver");
        if (role==7 || audit.resolved) {
            const float v=visibility(k);
            if (!(v>=0 && v<=1)) throw std::runtime_error("invalid station ground loss");
            loss+=1-v;
            if (!audit.arm) {
                if (audit.resolved) audit.baseline[k]=v;
            } else {
                const float original=audit.resolved ? audit.baseline[k] : full.value;
                if (v<original) throw std::runtime_error("station omission darkened ground");
                changed+=v>original;
            }
        }
    }
    std::cout << " gear_loss=" << loss;
    if (!audit.arm) {
        if (!audit.rays.empty()) stationRays(f,pose,view,{},color,light);
        return;
    }

    const bool detail=f.camera.detail;
    auto a=footprint(f,pose,view,0,detail ? 32 : 83), b=footprint(f,pose,view,0,detail ? 41 : 127);
    // At high magnification a single contour pixel can straddle the
    // half-coverage threshold. Retest the crop on two finer lattices.
    const bool refine=detail && !std::equal(a.visible.begin(),a.visible.end(),b.visible.begin(),
        [](double x,double y) { return (x>=.5)==(y>=.5); });
    if (refine) {
        a=footprint(f,pose,view,0,83);
        b=footprint(f,pose,view,0,127);
    }
    const auto& c=b.crop;
    if (!audit.rays.empty()) stationRays(f,pose,view,c,color,light);
    double reference=0,disagreement=0,recovered=0,extra=0;
    double isolated=0,hidden=0,samplingLoss=0;
    unsigned found=0,critical=0,matched=0,ambiguous=0,unexpected=0;
    for (int y=0;y<c.h;++y) for (int x=0;x<c.w;++x) {
        const int k=(c.y+y)*width+c.x+x, j=y*c.w+x;
        const double delta=visibility(k)-(audit.resolved ? audit.baseline[k] : audit.full[k].value);
        found+=delta>0;
        if ((a.visible[j]>=.5)!=(b.visible[j]>=.5)) ++ambiguous;
        else if (b.visible[j]>=.5) {
            ++critical;
            matched+=delta>=.25;
        } else unexpected+=delta>=.25;
        reference+=b.visible[j];
        isolated+=b.isolated[j];
        // Keep the remaining deficit at mesh centres separate. On a
        // mixed pixel either camera coverage or light sampling can err.
        const double missing=std::max(0.,b.visible[j]-delta);
        if (audit.full[k].role!=7) hidden+=missing;
        else samplingLoss+=missing;
        disagreement+=std::abs(a.visible[j]-b.visible[j]);
        recovered+=std::min(delta,b.visible[j]);
        extra+=std::max(0.,delta-b.visible[j]);
    }
    if (found!=changed) throw std::runtime_error("station gear outside reference crop");
    std::cout << " gear=" << phases::features[audit.arm-1].name
              << " area_crop=" << c.x << "," << c.y << "," << c.w << "," << c.h
              << " area_mask=" << matched << "/" << critical << " area_ambiguous=" << ambiguous
              << " area_refined=" << refine
              << " area_outside=" << unexpected
              << " area_isolated=" << isolated << " area_mesh_deficit=" << hidden << " area_ground_deficit=" << samplingLoss
              << " area_reference=" << reference << " area_disagreement=" << disagreement
              << " area_recovered=" << recovered << " area_extra=" << extra << " changed_px=" << changed;
}

// One binary sample per output pixel. The CPU ground mask and the
// rendered omission are independent. Never credit an aircraft pixel as road.
static unsigned scoreGear(GearAudit& audit, std::span<const Hit> camera, std::span<const Hit> snappedEye,
                      std::span<const Hit> ground,
                      std::span<const float> diagnostics, std::span<const float> color, unsigned stamp) {
    unsigned expected=0, recovered=0, extra=0, ambiguous=0;
    edges::Scan scan;
    using Gap=edges::WheelGap;
    Gap gap;
    const bool tire=audit.arm>=4;
    const unsigned wheel=tire ? phases::features[audit.arm-1].role : 0;
    std::array<unsigned char,width> line{};
    for (int y=0; y<height; ++y) {
        for (int x=0; x<width; ++x) {
            const int k=y*width+x;
            const auto role=static_cast<unsigned char>(color[4*k+3]-16*stamp);
            const float value=diagnostics[2*k+1];
            const bool blocked=ground[k].depth<1;
            auto& full=audit.full[k];
            if (!audit.arm) {
                full={value,role,blocked};
                continue;
            }
            if (role!=full.role || (role!=7 && value!=full.value))
                throw std::runtime_error("gear omission changed eye receiver");
            if ((!full.blocked && blocked) || (role==7 && value<full.value))
                throw std::runtime_error("gear removal darkened runway");
            const bool reference=full.blocked && !blocked;
            const bool changed=role==7 && value>full.value;
            if ((reference || changed) && (role==7)!=(camera[k].role==7)) ++ambiguous;
            const bool visible=reference && camera[k].role==7;
            expected+=visible;
            recovered+=visible && changed;
            extra+=!visible && changed;
            auto& bits=line[width-1-x];
            bits=(visible ? Gap::reference : 0) | (changed ? Gap::device : 0);
            if (tire) {
                if (role==wheel || camera[k].role==wheel || snappedEye[k].role==wheel) bits|=Gap::wheel;
                if (role==7) bits|=Gap::runway;
                if (camera[k].role!=role || snappedEye[k].role!=role ||
                    (role!=7 && (std::abs(camera[k].depth-value)>=.00004 ||
                                 std::abs(snappedEye[k].depth-value)>=.00004)))
                    bits|=Gap::uncertain;
                if (full.blocked) bits|=Gap::cpuDark;
                if (full.value==0) bits|=Gap::gpuDark;
            }
        }
        if (tire) gap.line(line);
        if (audit.arm) scan.line(width,[&](int x){ return line[x]; },2,1);
    }
    if (audit.arm) {
        const char* status = ambiguous ? "ambiguous" : !expected ? (extra ? "extra" : "unobserved") :
            expected<4 ? "small" : 10*recovered<9*expected ? "loss" :
            scan.rejected() || scan.unpaired ? "edge" : "matched";
        std::cout << " gear=" << phases::features[audit.arm-1].name << " centre=" << status << " recovered=" << recovered
                  << "/" << expected << " false_px=" << extra << " ambiguous=" << ambiguous
                  << " edge_rows=" << scan.matched << " delta_px=" << scan.low << "," << scan.high
                  << " lost_rows=" << scan.missing << " unpaired=" << scan.unpaired
                  << " detached=" << scan.detached << " split=" << scan.split;
        if (tire) {
            std::cout << " wheel_rows=" << gap.rows << " gap_rows=" << gap.paired
                      << " gap_missing=" << gap.missing << " gap_ambiguous=" << gap.ambiguous
                      << " gap_unobserved=" << gap.unobserved;
            if (gap.paired)
                std::cout << " min_clear_px=" << gap.closest << " min_reference_px=" << gap.referenceGap
                          << " gap_delta_px=" << gap.low << "," << gap.high;
        }
    }
    return recovered+extra;
}

// Resolve the footprint independently of both depth maps. At 100 m a
// centre ray can skip the entire runway shadow. Keep the mesh visible to
// the camera when testing the effect of removing just the aircraft caster.
static void pilotArea(const Fixture& f, unsigned pose, View v) {
    const auto area=footprint(f,pose,v);
    for (unsigned i=0;i<std::size(areaRates);++i) {
        const int rate=areaRates[i];
        if (!area.weights[i]) throw std::runtime_error("empty distant runway reference");
        std::cout << " area" << rate << "=" << double(area.weights[i])/(rate*rate)
                  << " peak" << rate << "=" << double(area.peaks[i])/(rate*rate);
    }
}

// Match the 16x centre crop to the same fine samples of the output
// pixels. The full camera depth test runs before this resolve.
static void detailArea(const Fixture& f, unsigned pose, View view, std::span<const unsigned char> observed) {
    static_assert(areaRates[0]==16);
    view.width*=16;
    const auto area=footprint(f,pose,view);
    const auto& c=area.crop;
    const int left=width/2+(c.x-width/2)*16, top=height/2+(c.y-height/2)*16;
    if (left<0 || top<0 || left+16*c.w>width || top+16*c.h>height)
        throw std::runtime_error("clipped pilot detail");
    const unsigned expected=area.weights[0];
    unsigned matches=0, peak=0;
    for (int y=0;y<c.h;++y) for (int x=0;x<c.w;++x) {
        unsigned count=0;
        for (int j=0;j<16;++j) for (int i=0;i<16;++i) {
            const int dx=x*16+i, dy=y*16+j;
            const bool hit=observed[(top+dy)*width+left+dx];
            count+=hit;
            matches+=hit && area.samples[dy*c.w*16+dx];
        }
        peak=std::max(peak,count);
    }
    const unsigned seen=unsigned(std::count(observed.begin(),observed.end(),1));
    std::cout << " detail_expected=" << expected << " recovered=" << matches << " excess=" << seen-matches
              << " resolved_area=" << seen/256. << " resolved_peak=" << peak/256.;
    if (!expected || 10*matches<9*expected || 10*(seen-matches)>expected)
        throw std::runtime_error("lost distant pilot shadow");
}

// Measure the filtered shadow against two independent controls. The maps
// check address and fade math. Direct triangle projection includes camera
// occlusion and measures the visible contribution of the aircraft alone.
struct PilotResolve {
    double runwayLoss=0, resolveError=0, resolvePeak=0;
    unsigned resolvedPixels=0;
    std::vector<float> mesh;
    struct Coverage {
        Footprint area{};
        double recovered=0, spill=0, predicted=0;
        void prepare(Footprint input) {
            area=std::move(input);
            predicted=std::accumulate(area.visible.begin(),area.visible.end(),0.);
        }
        void compare(int x,int y,double change) {
            const auto& c=area.crop;
            const int u=x-c.x, v=y-c.y;
            const double ref=u>=0 && u<c.w && v>=0 && v<c.h ? area.visible[v*c.w+u] : 0;
            recovered+=std::min(ref,change);
            spill+=std::max(0.,change-ref);
        }
        bool valid() const {
            return predicted>0 && recovered>=.90*predicted && spill<=.10*predicted;
        }
    } base, fine;
    double drift=0;

    void prepare(const Fixture& f,unsigned pose,View view,double shift) {
        // Compare each grid independently and report the spatial
        // disagreement even when their total areas happen to match.
        base.prepare(footprint(f,pose,view,shift,83));
        fine.prepare(footprint(f,pose,view,shift,127));
        for (size_t i=0;i<base.area.visible.size();++i)
            drift+=std::abs(fine.area.visible.at(i)-base.area.visible[i]);
    }
    void check(const View& view,int x,int y,float sample,
               const std::vector<Hit>& field,const std::vector<Hit>& actor,
               const std::vector<Hit>& gridField,const std::vector<Hit>& gridActor,
               const auto& visibility,const auto& matches,int& snappedGround,int& wrongGround) {
        // Reference the entire output independently of the shader's
        // fitted box. All blockers lie within 2 m at this 100 m cut.
        const double pitch=double(view.width)/width;
        double loss=0, snappedLoss=0, fieldLoss=0;
        if (std::abs(x+.5-width/2)*pitch<4 && std::abs((y+.5-height/2)*pitch)<.15) {
            for (int j=0;j<16;++j) for (int i=0;i<16;++i) {
                const double sy=(j*16+(7*i+5*j)%16+.5)/256;
                const double sx=(i*16+(7*j+3*i)%16+.5)/256;
                const double dy=(y-height/2+sy)*pitch;
                const double z=dy/(view.down+dy*view.forward/view.distance);
                const double axial=view.distance-view.forward*z;
                const double pos=view.center+(x-width/2+sx)*pitch*axial/view.distance;
                auto occluded=[&](const std::vector<Hit>& map, ApronTile tile) {
                    const double unit=double(tile.span)/fixedSide;
                    const int col=int(std::floor((pos*view.light_y-tile.u)/unit+fixedSide/2));
                    const int line=int(std::floor((z-tile.v)/unit+fixedSide/2));
                    if (col<0 || col>=fixedSide || line<0 || line>=fixedSide) return false;
                    const double u=tile.u+(col+.5-fixedSide/2)*unit;
                    const double plane=.5-u*view.light_x/(4*view.light_y);
                    return map[line*fixedSide+col].depth<std::min(plane,1.);
                };
                auto light=[&](const auto& f,const auto& a) {
                    return visibility(occluded(f,view.field),!view.fieldOnly && occluded(a,view.actor),axial);
                };
                loss+=1-light(field,actor);
                snappedLoss+=1-light(gridField,gridActor);
                fieldLoss+=1-visibility(occluded(gridField,view.field),false,axial);
            }
        }
        const double actual=1.-sample;
        if (!view.fieldOnly) {
            const double change=std::max(0.,actual-fieldLoss/256);
            base.compare(x,y,change);
            fine.compare(x,y,change);
        }
        runwayLoss+=actual;
        resolvePeak=std::max(resolvePeak,actual);
        resolvedPixels+=actual>0;
        resolveError+=std::abs(snappedLoss/256-actual);
        snappedGround+=!matches(sample,float(1-snappedLoss/256));
        wrongGround+=!matches(sample,float(1-loss/256));
    }
    void report(const View& view) const {
        std::cout << " field_control=" << view.fieldOnly << " runway_loss=" << runwayLoss
                  << " shaded_pixels=" << resolvedPixels << " max_loss=" << resolvePeak
                  << " resolve_error=" << resolveError << " mesh_sha256="
                  << sha256({reinterpret_cast<const std::uint8_t*>(mesh.data()),mesh.size()*sizeof(float)});
        if (!view.fieldOnly)
            std::cout << " projected=" << base.predicted << " recovered=" << base.recovered << " spill=" << base.spill
                      << " projected127=" << fine.predicted << " recovered127=" << fine.recovered
                      << " spill127=" << fine.spill << " drift=" << drift;
        if (resolveError>.05 || (!view.fieldOnly && !resolvedPixels))
            throw std::runtime_error("wrong pilot runway resolve");
        if (!view.fieldOnly && (!base.valid() || !fine.valid()))
            throw std::runtime_error("distant shadow outside projected coverage");
    }
};

// Independently project the four tile corners, then trace from the Club
// origin in physical coordinates. This does not use the shader edge bound.
struct StationRunway {
    double x0=width,x1=0,y0=height,y1=0,loss=0,error=0;
    double d=0,down=0,forward=0,axisX=0,axisZ=0,uploadError=0;
    unsigned pixels=0;
    void prepare(const Fixture::Club& site,const View& v) {
        // Reconstruct the physical ray from the original Club coordinates.
        // Rounded camera axes no longer intersect the exact tracking point.
        const bool north=site.x==Fixture::Club::North;
        const double range=std::hypot(site.north,site.east);
        const double up=1.7-double(v.altitude)*site.metres;
        d=std::hypot(range,up);
        down=up/d;
        forward=range/d;
        axisX=-(north ? site.north : site.east)/range;
        axisZ=-(north ? site.east : -site.north)/range;
        for (const double u:{-1.,1.}) for (const double z:{-1.,1.}) {
            const double x=(u-v.altitude*v.light_x)/v.light_y;
            const double along=x*v.axisX+z*v.axisZ;
            const double depth=v.distance-v.forward*along+v.down*v.altitude;
            if (!(depth>0)) throw std::runtime_error("Club tile behind camera");
            const double scale=width*v.distance/(v.width*depth);
            const double px=width/2+scale*(x*v.axisZ-z*v.axisX);
            const double py=height/2+scale*(along*v.down+v.forward*v.altitude);
            x0=std::min(x0,px-1);
            x1=std::max(x1,px+1);
            y0=std::min(y0,py-1);
            y1=std::max(y1,py+1);
        }
    }
    void check(const Fixture::Club& site,const View& v,int x,int y,float sample,
               std::span<const float> depth) {
        const int side=v.mapSide;
        unsigned hits=0,uploaded=0;
        if (x>=x0 && x<=x1 && y>=y0 && y<=y1) {
            auto blocked=[&](double along,double across) {
                const int col=int(std::floor(side/2*(1+along*v.light_y+v.altitude*v.light_x)));
                const int line=int(std::floor(side/2*(1+across)));
                if (col<0 || col>=side || line<0 || line>=side) return false;
                const double u=(col+.5)*2/side-1;
                const double receiver=.5-(u*v.light_x-v.altitude)/(4*v.light_y);
                return depth[line*side+col]<std::min(1.,receiver);
            };
            const double pitch=double(v.width)/width;
            const bool north=site.x==Fixture::Club::North;
            for (int j=0;j<16;++j) for (int i=0;i<16;++i) {
                const double sy=(j*16+(7*i+5*j)%16+.5)/256;
                const double sx=(i*16+(7*j+3*i)%16+.5)/256;
                const double dx=(x-width/2+sx)*pitch,dy=(y-height/2+sy)*pitch;
                // Evaluate the rounded device inputs separately, including
                // the uploaded pilot height in the rescaled wreck frame.
                const double divisor=v.distance*v.down+dy*v.forward;
                if (divisor>v.distance*(1.7/21000)) {
                    const double right=dx*(1.7f/site.metres)/divisor;
                    const double along=(v.distance*(dy-v.altitude*v.forward)+v.altitude*dy*v.down)/divisor;
                    uploaded+=blocked(v.axisX*along+v.axisZ*right,v.axisZ*along-v.axisX*right);
                }
                const double row=dy*site.metres;
                const double den=d*down+row*forward;
                if (den<=d*(1.7/21000)) continue;
                const double scale=1.7/den;
                const double right=dx*site.metres*scale;
                const double radial=(row*down-d*forward)*scale;
                hits+=blocked((axisX*radial+axisZ*right-(north ? site.north : site.east))/site.metres,
                              (axisZ*radial-axisX*right-(north ? site.east : -site.north))/site.metres);
            }
        }
        error+=std::abs(1.-sample-hits/256.);
        uploadError+=std::abs(1.-sample-uploaded/256.);
        loss+=1.-sample;
        pixels+=sample<1;
    }
};

// Quantize the independently snapped raster only after the ordinary
// continuous comparison. Bound conversion error where both rasters
// agree on the surface and the nearest UNORM code.
static void checkCodes(const char* name,const Fixture& fixture,unsigned pose,const View& view,
                       double halfStep,const std::vector<Hit>& ideal,
                       std::vector<Hit>& snapped,std::span<const float> values) {
    unsigned covered=0, clear=0, errors=0, sloped=0;
    for (size_t i=0;i<values.size();++i) {
        auto& hit=snapped[i];
        const auto expected=std::lround(hit.depth*65535.);
        hit.depth=expected/65535.;
        if (hit.role!=ideal[i].role || expected!=std::lround(ideal[i].depth*65535.)) continue;
        const auto actual=std::lround(values[i]*65535.);
        if (expected==65535) {
            ++clear;
            errors+=actual!=expected;
        } else {
            ++covered;
            const auto delta=std::abs(actual-expected);
            if (delta<=1) continue;
            // Bound motion in light depth over half a raster subpixel.
            // Only credit a common interior triangle. Keep a four-code
            // ceiling even when the plane is almost parallel to the ray.
            if (delta<=4 && halfStep>0 && hit.witness>=0 && hit.witness==ideal[i].witness) {
                auto vertex=[&](int j) { return fixture.frames[pose][fixture.indices[hit.witness+j]]; };
                const Point n=normal(view,vertex(0),vertex(1),vertex(2));
                const double incident=std::abs(n.x*view.light_x+n.y*view.light_y);
                const double gradient=std::abs(n.x*view.light_y-n.y*view.light_x)+std::abs(n.z);
                if (incident>0 && (delta-1)*incident*4<halfStep*gradient*65535.) {
                    ++sloped;
                    continue;
                }
            }
            ++errors;
        }
    }
    std::cout << " " << name << "_code_errors=" << errors << "/" << covered << "/" << clear;
    if (halfStep>0) std::cout << " sloped_codes=" << sloped;
    if (covered<1000 || clear<1000 || errors) throw std::runtime_error("Stik D16 depth mismatch");
}

void compare(const Fixture& fixture, unsigned pose, View view, unsigned stamp, unsigned subpixelBits,
             std::span<const float> fieldDepth, std::span<const float> diagnostics,
             std::span<const float> color, const std::filesystem::path& directory,
             std::span<const float> actorDepth, EyePlane eyePlane, TailPair* tail) {
    const bool cueOff=view.cueOff();
    const bool paired = !actorDepth.empty() || cueOff;
    const int side=view.mapSide;
    if (side!=fixedSide && !((view.station || view.ground) && fixture.shadows && !paired && side==2048))
        throw std::runtime_error("unexpected light map size");
    if (!fixture.shadows && (view.ground || paired || fixture.receive || view.altitude<=0))
        throw std::runtime_error("invalid unshadowed Stik comparison");
    const int aid=view.actorSide();
    const bool compact=view.projected();
    if (cueOff && (!compact || !actorDepth.empty())) throw std::runtime_error("invalid field-only map");
    if (compact && (!paired || !view.sweep || (!cueOff && view.actor==view.field) || side!=1024))
        throw std::runtime_error("invalid reduced tile pairing");
    if ((paired && !cueOff && actorDepth.size()!=aid*aid) || fieldDepth.size() != (fixture.shadows ? side*side : 0) || diagnostics.size() != 2*width*height || color.size() != 4*width*height)
        throw std::runtime_error("wrong Stik readback size");
    if (fixture.withdrawn) {
        if (paired || !fixture.indices.empty() || !fixture.surfaces.empty() || !fixture.frames.at(pose).empty() ||
            !std::all_of(fieldDepth.begin(),fieldDepth.end(),[](float d){ return d==1; }))
            throw std::runtime_error("stale terminal caster");
        const float code = 16*stamp+7;
        for (int k=0; k<width*height; ++k) {
            if (diagnostics[2*k]!=code || diagnostics[2*k+1]!=1 || color[4*k+3]!=code)
                throw std::runtime_error("stale terminal aircraft or shadow");
            const auto rgb=color.subspan(4*k,3);
            const double row=(k/width+.5-height/2)*double(view.width)/width;
            if (view.station && view.distance*view.down+view.forward*row<=view.distance*(1.7/21000)) {
                if (std::abs(rgb[0]-.42)>.00001 || std::abs(rgb[1]-.65)>.00001 ||
                    std::abs(rgb[2]-.9)>.00001) throw std::runtime_error("wrong withdrawn sky");
            } else checkGround(fixture.club,view,k%width,k/width,rgb,1);
        }
        std::cout << " eye_px=0 shadow_px=0 runway_px=" << width*height << '\n';
        if (!directory.empty()) save(directory/("view-"+std::to_string(stamp)+".ppm"), color);
        return;
    }
    const bool fitted = view.actor!=view.field || cueOff;
    // Only independent layer comparisons handle virtual border taps.
    // Combined and tail checks index one real texel for every receiver.
    if (fitted && (!paired || !view.sweep || tail)) throw std::runtime_error("unexpected aircraft tile");
    // Only identical grids admit the combined-map depth check. Keep the
    // actor raster as the per-part depth reference on unequal grids.
    std::vector<Hit> full, snappedFull, field, actor, gridField, gridActor;
    if (fixture.shadows && !fitted) full=raster(fixture,pose,view,false);
    const auto& reference = fitted ? actor : full;
    const double grid = std::ldexp(1., int(std::min(24u, subpixelBits)));
    const auto camera = raster(fixture, pose, view, true);
    const auto snappedEye = raster(fixture,pose,view,true,grid,Layer::Combined,PhaseSnap::Reference,eyePlane);
    if (fixture.shadows && !fitted) snappedFull=raster(fixture,pose,view,false,grid);
    const auto& snapped = fitted ? gridActor : snappedFull;
    if (tail && view.ground) std::cout << " map_side=" << side;
    if (tail) checkTail(*tail,fixture,pose,view,stamp,camera,snappedEye,reference,snapped,
                        fieldDepth,diagnostics,color,grid,eyePlane);
    std::vector<Hit> ground,gridGround;
    unsigned originalErrors=0;
    if (view.ground) {
        ground=raster(fixture,pose,view,false,0,Layer::Runway);
        gridGround=raster(fixture,pose,view,false,grid,Layer::Runway);
    }
    std::vector<float> combined;
    auto depth = fieldDepth;
    // Derive the expected station from submission order, independently
    // of the uploaded band. Every position has a primary and a fallback.
    const int station = int((stamp-1)/2);
    const int step = station<=10 ? station-5 : 16-station;
    if (paired) {
        if (view.sweep) {
            const unsigned expectedPose=view.flightSweep ? unsigned(station) : 0u;
            const float expectedTravel=view.flightSweep ? 0.f : -step/64.f;
            if (station>21 || pose!=expectedPose || view.heading!=(station<=10 ? 1 : -1) ||
                view.travel!=expectedTravel)
                throw std::runtime_error("wrong Stik fade trajectory");
            if (view.flightSweep)
                std::cout << " approach=" << (station<=10 ? "west" : "east") << " tick=" << 4683+station%11;
            if (view.perspective) {
                const float expected = view.crop ? (88+step)/64.f : ((view.flightSweep ? 136 : 112)+step)/32.f;
                if ((!view.pilotLens && view.width!=expected) || view.pan==view.crop)
                    throw std::runtime_error("wrong Stik lens trajectory");
                std::cout << " perspective=1 lens_m=" << view.width;
                if (view.pilotLens) std::cout << " range_m=" << view.distance;
            }
            if (view.pan) {
                const float span=view.varyingField ? (65-std::abs(step))/32.f : 2.f;
                const float pitch=span/1024;
                if (!fitted || view.center!=step/32.f || view.hideRoof!=(std::abs(step)<=2) ||
                    view.field.span!=span || view.field.u!=step*10*pitch ||
                    view.field.v!=-(step+(view.varyingField ? 96 : 0))*pitch)
                    throw std::runtime_error("wrong Stik camera or field trajectory");
                std::cout << " pan=1 field_u=" << view.field.u << " field_v=" << view.field.v << " field_span=" << span;
            }
            std::cout << " step=" << step << " travel_m=" << view.travel << " eye_x=" << view.center;
        } else if (stamp>=11 && stamp<=22) {
            constexpr float fades[] = {0,0,.5f,.5f,1,1};
            if (view.fade!=fades[(stamp-11)%6] || view.heading!=(stamp<=16 ? 1 : -1))
                throw std::runtime_error("wrong Stik fade sweep");
        }
        field = raster(fixture,pose,view,false,0,Layer::Field);
        if (!cueOff) actor = raster(fixture,pose,view,false,0,Layer::Aircraft);
        gridField = raster(fixture,pose,view,false,grid,Layer::Field);
        if (!cueOff) gridActor = raster(fixture,pose,view,false,grid,Layer::Aircraft);
        unsigned badField=0, badActor=0;
        std::array<unsigned,7> seen{}, lostActor{};
        if (!fitted) combined.resize(depth.size());
        for (size_t i=0; i<fieldDepth.size(); ++i) {
            if (!(fieldDepth[i]>=0 && fieldDepth[i]<=1)) throw std::runtime_error("invalid field depth");
            badField += std::abs(field[i].depth-fieldDepth[i])>.00025;
        }
        for (size_t i=0; i<actorDepth.size(); ++i) {
            if (!(actorDepth[i]>=0 && actorDepth[i]<=1)) throw std::runtime_error("invalid actor depth");
            const bool wrong = std::abs(actor[i].depth-actorDepth[i])>.00025;
            badActor += wrong;
            if (actor[i].role<7) {
                ++seen[actor[i].role];
                lostActor[actor[i].role] += wrong;
            }
            if (fitted) continue;
            combined[i] = std::min(fieldDepth[i],actorDepth[i]);
            if (std::min(field[i].depth,actor[i].depth)!=reference[i].depth)
                throw std::runtime_error("inconsistent Stik split oracle");
        }
        if (!view.sweep) std::cout << " fade=" << view.fade;
        std::cout << " field_errors=" << badField << " actor_errors=" << badActor;
        if (badField>16 || badActor>200) throw std::runtime_error("Stik map ownership mismatch");
        if (compact) {
            checkCodes("field",fixture,pose,view,0,field,gridField,fieldDepth);
            if (!cueOff) {
                const double halfStep=view.flightSweep ? view.actor.span/(2*grid*aid) : 0;
                checkCodes("cue",fixture,pose,view,halfStep,actor,gridActor,actorDepth);
            }
        }
        std::cout << " actor_strut=" << lostActor[5] << "/" << seen[5];
        if (!cueOff && !seen[5]) throw std::runtime_error("missing independent strut witness");
        for (size_t r=1; r<seen.size(); ++r)
            if (lostActor[r]>4+seen[r]/20) throw std::runtime_error("Stik isolated part depth mismatch");
        if (fitted) depth = actorDepth;
        else depth = combined;
    }
    // Infer the expected fade from station order, including the reverse
    // sweep through the edge. The span trial ends at +/- 1.5 m.
    constexpr double reverseBand[]{-1.5,-.75,-.5625,-.375,-.1875,0,.1875,.375,.5625,.75,1.5};
    const double shift = view.varyingField ? reverseBand[step+5] : -.3*step;
    auto inBand = [&](double axial) { return std::abs(axial-view.distance-shift)<.24; };
    // Evaluate the four binary cases independently of the shader formula.
    auto visibility = [&](bool worldBlocked, bool actorBlocked, double depth) {
        if (actorBlocked) return 0.f;
        if (!worldBlocked) return 1.f;
        if (!view.sweep) return view.fade;
        const double t = std::clamp(.5+2*(depth-view.distance-shift),0.,1.);
        return float(t*t*(3-2*t));
    };
    // The signed stamp includes the direct fraction. Its largest magnitude
    // in this sweep is below 1024 (binary32 half-ulp <= 1/32768).
    auto matches = [&](float a, float b) {
        return view.sweep && b>0 && b<1 ? std::abs(a-b)<=.00005f : a==b;
    };
    unsigned both=0, fieldOnly=0, actorOnly=0, border=0, roofPixels=0;
    unsigned outsideRunway=0, outsideMesh=0, bandRunway=0, bandMesh=0;
    int snappedDiff = 0, eyeErrors = 0, snappedEyeErrors = 0, snappedGround = 0;
    int missed = 0, extra = 0, wrongDepth = 0, visible = 0, blocked = 0, wrongGround = 0;
    unsigned extraSelf=0, missingSelf=0, gridErrors=0, deviceErrors=0;
    unsigned lighting=0, wrongLighting=0, self=0, grazing=0, tested=0;
    unsigned fieldShadows=0, fieldHits=0, jointHits=0, partialHits=0, suppressed=0;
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
    unsigned aircraftPixels=0, uncertainLighting=0;
    // Hash the aircraft and runway outside a conservative projection of
    // the actual caster vertices. Neither the shader nor the tile fit can
    // choose the protected pixels. The 10 mm guard exceeds a D16 hard tap.
    double left=1,right=-1,bottom=1,top=-1;
    std::vector<float> protectedColor;
    if (compact) {
        for (const auto& p:fixture.frames.at(pose)) if (p.role<7) {
            const double u=double(p.x)*view.heading*view.light_y-(double(p.y)+view.lift)*view.light_x;
            const double z=double(p.z)*view.heading+view.travel;
            left=std::min(left,u);
            right=std::max(right,u);
            bottom=std::min(bottom,z);
            top=std::max(top,z);
        }
        protectedColor.reserve(4*width*height);
    }
    StationRunway runway;
    if (view.station && fixture.shadows) runway.prepare(fixture.club,view);
    PilotResolve resolve;
    if (view.resolve && !view.fieldOnly) resolve.prepare(fixture,pose,view,shift);
    std::vector<unsigned char> observed;
    if (view.detail) observed.resize(width*height);
    for (int y = 0; y < height; ++y) {
        const int64_t numer = int64_t(2*y+1-height)*spanMM*side*5;
        const int64_t denom = 4LL*1000*3*width;
        const double row = (y+.5-height/2)*view.width/width;
        const double ray = view.distance*view.down+row*view.forward;
        const bool sky = view.station ? ray<=view.distance*(1.7/21000) : view.pilotLens && ray<=0;
        const double ratio = view.perspective && !sky ? view.distance*view.down/ray : 1;
        const double groundZ = view.station ? 0 : row*ratio/view.down;
        const double fieldPitch = double(view.field.span)/side;
        const int v = view.perspective ? int(std::floor(side/2+(groundZ-view.field.v)/fieldPitch)) :
            int(std::floor(side/2 - view.field.v*side/2 + double(numer)/denom*(view.altitude > 0 ? .6 : 1.)));
        const double actorPitch = double(view.actor.span)/aid;
        const int actorRow = view.perspective ? int(std::floor(aid/2+(groundZ-view.actor.v)/actorPitch)) :
            fitted ? int(std::floor(aid/2-view.actor.v/actorPitch+
            double(numer)*aid/(side*denom*view.actor.span*.5))) : v;
        for (int x = 0; x < width; ++x) {
            const auto sample = diagnostics.subspan(2*(y*width+x), 2);
            const bool shaded = fixture.receive && sample[0]<0;
            const float code = (shaded ? -sample[0] : sample[0])-16*stamp;
            // Near full visibility the stamp can round to the next integer.
            // Color alpha retains the original unshaded surface identity.
            const auto rgb = color.subspan(4*(y*width+x), 4);
            const float role = paired && shaded ? rgb[3]-16*stamp : code;
            const float direct = shaded ? code-role : 1;
            if (shaded && !(direct==0 || (view.sweep ? direct>0 && direct<=1 : direct==.5f)))
                throw std::runtime_error("invalid Stik visibility");
            if (!(role >= 0 && role <= (fixture.fieldStart ? 10 : 7) && role == std::floor(role)))
                throw std::runtime_error("wrong Stik surface or stale stamp");
            const float identity=view.gear && view.gear->resolved ? std::floor(rgb[3]) : rgb[3];
            if (identity != 16*stamp+role || !std::isfinite(rgb[0]+rgb[1]+rgb[2]))
                throw std::runtime_error("invalid Stik color");
            if (compact && role<=7) {
                const double u=(view.center+(x+.5-width/2)*view.width/width*ratio)*view.light_y;
                if (role<7 || u<left-.01 || u>right+.01 || groundZ<bottom-.01 || groundZ>top+.01)
                    protectedColor.insert(protectedColor.end(),rgb.begin(),rgb.end());
            }
            auto mismatch = [&](Hit expected) {
                return role != expected.role || (role != 7 && !(std::abs(sample[1]-expected.depth) < .00004));
            };
            eyeErrors += mismatch(camera[y*width+x]);
            snappedEyeErrors += mismatch(snappedEye[y*width+x]);
            if (role != 7) {
                if (view.resolve) {
                    resolve.mesh.push_back(float(y*width+x));
                    resolve.mesh.insert(resolve.mesh.end(),rgb.begin(),rgb.end());
                }
                if (view.crop && role<7) throw std::runtime_error("visible aircraft in cropped view");
                roofPixels += role==8;
                aircraftPixels += role<7;
                const auto& face = camera[y*width+x];
                const auto& snappedFace=snappedEye[y*width+x];
                if (view.station && face.witness>=0 && face.witness!=snappedFace.witness)
                    ++uncertainLighting;
                if (face.witness>=0 && (!(view.pilotLens || view.station) || face.witness==snappedFace.witness) &&
                    !mismatch(face) && !mismatch(snappedFace)) {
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
                        const double plane = receiverPlane(view,x,y,face,point(0),n,tap,view.field,side);
                        const double slope = (std::abs(n.x*view.light_y-n.y*view.light_x)+std::abs(n.z))/cosine;
                        const double bias=(8e-6+4e-6*slope)/4+(compact ? .5/65535 : 0);
                        const double ref = plane-bias;
                        auto occludes = [ref](double z) { return z<1 && z<ref; };
                        size_t at = tap;
                        const double localBias=compact ?
                            (8e-6+std::max(4e-6,actorPitch/512)*slope)/4+.5/65535 : bias;
                        const double actorRef = fitted && !cueOff ?
                            receiverPlane(view,x,y,face,point(0),n,at,view.actor,aid)-localBias : ref;
                        auto blocks = [&](double z) { return z<1 && z<actorRef; };
                        const bool suppress=compact && face.role<7;
                        const bool inside = !suppress && at<actor.size();
                        const bool a = inside && blocks(actor[at].depth);
                        const bool deviceA = inside && blocks(actorDepth[at]);
                        const bool onField = tap<field.size();
                        const bool world = onField && occludes(field[tap].depth);
                        const bool worldGrid = onField && occludes(gridField[tap].depth);
                        const bool worldDevice = onField && occludes(fieldDepth[tap]);
                        if (suppress && at<actor.size() && blocks(actor[at].depth) &&
                            blocks(actorDepth[at]) && !world && !worldDevice && direct==1) ++suppressed;
                        const bool expectedShadow = paired ? world || a : occludes(reference[tap].depth);
                        // Keep the ideal fade independent of device depth.
                        const double axial = axialDepth(view,face.depth);
                        const auto ideal = paired ? visibility(world,a,axial)
                                                  : float(!expectedShadow);
                        const double dx=(x+.5-width/2)*view.width/(width*view.distance);
                        const double dy=(y+.5-height/2)*view.width/(width*view.distance);
                        const bool planeFade=compact && view.perspective &&
                            std::abs(n.x*dx-n.y*(view.down+dy*view.forward)+n.z*(view.down*dy-view.forward))>=.01;
                        const auto rounded = paired ? visibility(worldGrid,inside && blocks(gridActor[at].depth),
                                planeFade ? axial : axialDepth(view,snappedEye[y*width+x].depth))
                                                    : float(!occludes(snapped[tap].depth));
                        const auto sampled = paired ? visibility(worldDevice,deviceA,planeFade ? axial : axialDepth(view,sample[1]))
                                                    : float(!occludes(depth[tap]));
                        const bool correct = matches(direct,ideal);
                        extraSelf += !correct && direct<ideal;
                        missingSelf += !correct && direct>ideal;
                        gridErrors += !matches(direct,rounded);
                        deviceErrors += !matches(direct,sampled);
                        errors[face.role] += !correct;
                        self += expectedShadow;
                        if (fixture.fieldStart && expectedShadow && correct && matches(direct,sampled)) {
                            const bool common = !fitted && reference[tap].role==snapped[tap].role &&
                                occludes(depth[tap]) && std::abs(depth[tap]-reference[tap].depth)<.00025;
                            const bool fieldMatch = fitted ? onField && field[tap].role==gridField[tap].role &&
                                std::abs(fieldDepth[tap]-field[tap].depth)<.00025 : common;
                            const bool actorMatch = fitted ? inside && actor[at].role==gridActor[at].role &&
                                std::abs(actorDepth[at]-actor[at].depth)<.00025 : common;
                            const auto caster = fitted ? (onField ? field[tap].role : 7u) : reference[tap].role;
                            const bool onlyField = fieldMatch && caster>7 && (!paired || (!a && !deviceA &&
                                world && worldDevice));
                            const bool onlyActor = actorMatch && (paired ? a && deviceA && !world &&
                                !worldDevice : caster<7);
                            if (paired && face.role<7 && onlyField) {
                                ++fieldHits;
                                fieldShadows += direct<1;
                                partialHits += direct>.01f && direct<.99f;
                            }
                            if (paired && !onField && onlyActor && face.role<7) {
                                ++outsideMesh;
                                bandMesh += inBand(axial);
                            }
                            jointHits += paired && actorMatch && fieldMatch && a && deviceA &&
                                world && worldDevice;
                            roof += onlyField && caster==8 && face.role<7;
                            wall += onlyField && caster==10 && face.role<7;
                            ramp += onlyActor && face.role==9;
                            aircraft += onlyActor && face.role<7;
                        }
                    }
                    const float expected = .25f+.75f*(direct * float(cosine));
                    const auto base = face.role>7 ? std::array{.25f,.46f,.54f} :
                        face.role==0 ? std::array{.86f,.15f,.035f} :
                        face.role<=3 ? std::array{.055f,.055f,.055f} : std::array{.85f,.72f,.34f};
                    wrongLighting += std::abs(rgb[0]-base[0]*expected)>.003f ||
                        std::abs(rgb[1]-base[1]*expected)>.003f || std::abs(rgb[2]-base[2]*expected)>.003f;
                }
                ++visible;
                continue;
            }
            const bool fractional = view.sweep || view.station ? sample[1]>0 && sample[1]<1 : sample[1]==.5f;
            if (shaded || (sample[1]!=0 && sample[1]!=1 && !((paired || view.station) && fractional)))
                throw std::runtime_error("invalid visibility");
            if (sky) {
                if (sample[1]!=1 || std::abs(rgb[0]-.42)>.00001 || std::abs(rgb[1]-.65)>.00001 ||
                    std::abs(rgb[2]-.90)>.00001) throw std::runtime_error("wrong pilot horizon");
                continue;
            }
            checkGround(fixture.club,view,x,y,rgb,sample[1]);
            if (!fixture.shadows) {
                if (sample[1]!=1) throw std::runtime_error("unexpected runway shadow");
                continue;
            }
            if (view.resolve) {
                resolve.check(view,x,y,sample[1],field,actor,gridField,gridActor,
                              visibility,matches,snappedGround,wrongGround);
                continue;
            }
            if (view.station) {
                runway.check(fixture.club,view,x,y,sample[1],depth);
                continue;
            }
            const double worldX = view.center + (x+.5-width/2)*view.width/width*ratio;
            const double receiverX = view.altitude > 0 ? worldX*std::hypot(1.,view.slope)-double(view.slope)*view.altitude : worldX;
            const int u = int(std::floor(side/2+(receiverX*view.light_y+double(view.altitude)*view.light_x-view.field.u)/fieldPitch));
            const bool inside = u >= 0 && u < side && v >= 0 && v < side;
            const double tapX = (view.field.u+(u+.5-side/2)*fieldPitch)/view.light_y;
            const double plane = std::min(1., .5-(tapX*view.light_x-view.altitude/view.light_y)/4);
            float ideal=1, rounded=1;
            if (paired || inside) {
                const auto tap = v*side+u;
                if (paired) {
                    const int col = fitted ? int(std::floor(aid/2+(receiverX*view.light_y-view.actor.u)/actorPitch)) : u;
                    const bool covered = !cueOff && col>=0 && col<aid && actorRow>=0 && actorRow<aid;
                    const int at = actorRow*aid+col;
                    const double centerU = view.actor.u+(col+.5-aid/2)*actorPitch;
                    const double actorPlane = fitted ? std::min(1.,.5-centerU*view.light_x/(4*view.light_y)) : plane;
                    const bool w = inside && field[tap].depth<plane, a = covered && actor[at].depth<actorPlane;
                    const double axial = view.distance-view.forward*groundZ;
                    ideal = visibility(w,a,axial);
                    rounded = visibility(inside && gridField[tap].depth<plane,covered && gridActor[at].depth<actorPlane,axial);
                    if (view.detail) observed[y*width+x]=sample[1]==0 && covered && actorDepth[at]<actorPlane &&
                        (!inside || fieldDepth[tap]>=plane);
                    if (matches(sample[1],ideal) && ideal==rounded && (inside && fieldDepth[tap]<plane)==w &&
                        (covered && actorDepth[at]<actorPlane)==a) {
                        border += !covered && w;
                        both += w && a;
                        fieldOnly += w && !a;
                        if (!inside && a) {
                            ++outsideRunway;
                            bandRunway += inBand(axial);
                        }
                        actorOnly += a && !w;
                    }
                } else {
                    ideal = float(reference[tap].depth>=plane);
                    rounded = float(snapped[tap].depth>=plane);
                }
            }
            if (view.ground) {
                const auto k=y*width+x;
                originalErrors+=ideal!=float(ground[k].depth>=1);
                ideal=float(ground[k].depth>=1);
                rounded=float(gridGround[k].depth>=1);
            }
            snappedGround += !matches(sample[1],rounded);
            blocked += sample[1] == 0;
            wrongGround += !matches(sample[1],ideal);
        }
    }
    if (!fixture.landing.empty()) {
        const auto& sample = fixture.landing.at(pose);
        std::cout << " run=" << pose/6+1 << " tick=" << sample.tick << " east_m=" << sample.east << " height_m=" << -sample.down;
    }
    if (view.station) {
        const bool north=fixture.club.x==Fixture::Club::North;
        std::cout << " map_side=" << (fixture.shadows ? side : 0) << " distance_m=" << view.distance << " target_width=" << view.width
                  << " sun_n=" << (north ? view.light_x : 0) << " sun_e=" << (north ? 0 : view.light_x)
                  << " sun_up=" << view.light_y
                  << " uncertain_light=" << uncertainLighting << " runway_pixels=" << runway.pixels << " runway_loss=" << runway.loss << " runway_error=" << runway.error
                  << " upload_error=" << runway.uploadError
                  << " az_n=" << (north ? view.axisX : -view.axisZ) << " az_e=" << (north ? view.axisZ : view.axisX)
                  << " pitch_sin=" << view.down
                  << " width_px=" << width << " height_px=" << height;
    }
    if (compact) {
        if (protectedColor.size()<4*1000000) throw std::runtime_error("insufficient projected controls");
        std::cout << " protected_hash=" << sha256({reinterpret_cast<const uint8_t*>(protectedColor.data()),
                                                 protectedColor.size()*sizeof(float)});
        std::cout << " cue_excluded=" << suppressed
                  << " field_depth_hash=" << sha256({reinterpret_cast<const uint8_t*>(fieldDepth.data()),fieldDepth.size_bytes()});
        if (!cueOff) std::cout << " cue_depth_hash=" <<
            sha256({reinterpret_cast<const uint8_t*>(actorDepth.data()),actorDepth.size_bytes()});
    }
    if (view.sweep) std::cout << " partial_actor=" << partialHits;
    if (view.resolve) resolve.report(view);
    else if (view.detail) detailArea(fixture,pose,view,observed);
    else if (view.pilotLens && view.distance==100) {
        if (stamp%2) pilotArea(fixture,pose,view);
        std::cout << " runway_centres=" << (actorOnly ? "sampled" : "unresolved");
    }
    if (view.pilotLens)
        std::cout << " aircraft_px=" << aircraftPixels << " width_px=" << width << " height_px=" << height
                  << " linear_sha256=" << sha256({reinterpret_cast<const std::uint8_t*>(color.data()),color.size_bytes()});
    if (view.crop) std::cout << " off_camera=1";
    if (fitted) std::cout << " outside_actor=" << border << " roof_pixels=" << roofPixels;
    if (view.gear && view.station) stationGear(fixture,pose,view,fieldDepth,diagnostics,color,stamp);
    else if (view.gear) {
        const auto changed=scoreGear(*view.gear,camera,snappedEye,ground,diagnostics,color,stamp);
        if (view.gear->arm && view.gearArea) scoreArea(fixture,pose,view,diagnostics,changed);
    }
    if (view.ground) std::cout << " tile_reference_errors=" << originalErrors;
    if (paired)
        std::cout << " field_actor_active=" << fieldShadows << "/" << fieldHits
                  << " joint_mesh=" << jointHits << " both=" << both << " field_only=" << fieldOnly << " actor_only=" << actorOnly;
    if (view.varyingField)
        std::cout << " outside_runway=" << outsideRunway << " outside_mesh=" << outsideMesh
                  << " band_runway=" << bandRunway << " band_mesh=" << bandMesh;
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
    if (fixture.shadows && !cueOff && !hits[5] && !view.gear) throw std::runtime_error("no observable nose strut");
    if (snappedEyeErrors > 150) throw std::runtime_error("Stik camera mismatch");
    if (view.station) {
        // At pilot scale all reliable face centres can point away from
        // the light. Report the gap and check observability over the tape.
        if (fixture.receive && !tested)
            std::cout << "station_self=unobserved\n";
        if (!aircraftPixels || runway.error>.1 || runway.uploadError>.1 || snappedEyeErrors>8 ||
            extraSelf+missingSelf>4+tested/1000 || wrongGround>4)
            throw std::runtime_error("Club pilot mismatch");
    } else if (view.pilotLens) {
        // The wide lens can put the complete runway footprint between
        // scanlines. Test every centre and report an empty contribution.
        if (snappedEyeErrors>8 || extraSelf+missingSelf>4+tested/1000 || wrongGround>4 ||
            !aircraftPixels || !tested || (view.distance==20 && (!ramp || !roof || !actorOnly)))
            throw std::runtime_error("pilot lens mismatch");
    } else {
        if (paired && (extraSelf+missingSelf>5+tested/1000 || wrongGround>500 || (!cueOff && actorOnly<1000) ||
                       (!view.crop && (fieldOnly<1000 || (!cueOff && both<1000)))))
            throw std::runtime_error("Stik split visibility mismatch");
        if (view.crop && (!fitted || roofPixels || visible<1000 || ramp<1000))
            throw std::runtime_error("missing off-camera Stik shadow");
        if (fitted && !view.crop && ((!cueOff && border<1000) || (view.hideRoof ? roofPixels!=0 : roofPixels<1000)))
            throw std::runtime_error("missing independent Stik coverage");
        if (fixture.receive && (tested<100 || extraSelf+missingSelf>5+tested/1000))
            throw std::runtime_error("Stik self-shadow mismatch");
        if (fixture.fieldStart && !view.crop) {
            const bool low = view.light_y<.1f;
            const bool requireRoof = view.travel==0 || view.sweep;
            const bool endpoint = !view.sweep || std::abs(step)==5;
            const bool clear = view.sweep ? step==(view.varyingField ? -5 : 5) : view.fade==1;
            if (cueOff && (actorOnly || both || ramp || suppressed || !actor.empty() || !gridActor.empty()))
                throw std::runtime_error("unexpected aircraft cue");
            if (compact && (aircraft || (!cueOff && suppressed<500) || jointHits))
                throw std::runtime_error("projected cue reached aircraft");
            if (paired && requireRoof && (fieldHits<1000 || (endpoint && fieldShadows!=(clear ? 0 : fieldHits)) ||
                (view.sweep && ((!compact && !jointHits) || (step==0 && partialHits<1000)))))
                throw std::runtime_error("missing Stik field fade witness");
            if ((!compact && aircraft<500) || (low ? wall<1000 : (!cueOff && ramp<1000) || (requireRoof && roof<1000)))
                throw std::runtime_error("missing Stik apron shadow");
        }
    }
    for (size_t r=1; r<roles; ++r)
        if (errors[r]>2+checked[r]/100) throw std::runtime_error("Stik part self-shadow mismatch");
    if (lighting<((view.pilotLens || view.station) ? 1u : 250u) || wrongLighting*100>lighting) throw std::runtime_error("Stik lighting mismatch");
    if (lost[5] > 4 + hits[5]/20) throw std::runtime_error("missing nose strut depth");
    for (size_t r = 1; r < roles; ++r)
        if (lost[r] > 4 + hits[r]/20) throw std::runtime_error("lost Stik part depth");
    if (view.ground && (snappedGround>80 || wrongGround>500))
        throw std::runtime_error("Stik runway projection mismatch");
    if (compact && view.flightSweep && (deviceErrors>4 || gridErrors>4 || snappedGround>4 || wrongGround>32))
        throw std::runtime_error("Stik projected approach mismatch");
    if (compact && !view.flightSweep && (deviceErrors || gridErrors || snappedGround>4 || wrongGround>4))
        throw std::runtime_error("Stik projected visibility mismatch");
    if (snappedDiff > 8 || snappedGround > 80)
        throw std::runtime_error("Stik raster mismatch");
    if ((!view.pilotLens && !view.station && (visible < 1000 || (fixture.shadows && !cueOff && blocked < 1000))) || missed+extra > 100 || wrongDepth > 200 || wrongGround > 500)
        throw std::runtime_error("Stik coverage mismatch");
    if (!directory.empty()) save(directory/("view-"+std::to_string(stamp)+".ppm"), color);
}
} // namespace shadows::stik
