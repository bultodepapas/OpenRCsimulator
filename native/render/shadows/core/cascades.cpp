#include "cascades.hpp"

#include <algorithm>
#include <cmath>
#include <limits>
#include <stdexcept>

namespace shadows::core {
namespace {
void require(bool ok, const char* reason) {
    if (!ok) throw std::invalid_argument(reason);
}
bool finite(Point p) { return std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z); }
Point operator+(Point p, Point q) { return {p.x+q.x,p.y+q.y,p.z+q.z}; }
Point operator-(Point p, Point q) { return {p.x-q.x,p.y-q.y,p.z-q.z}; }
Point operator*(Point p, double k) { return {p.x*k,p.y*k,p.z*k}; }
double dot(Point p, Point q) { return p.x*q.x+p.y*q.y+p.z*q.z; }
Point cross(Point a, Point b) {
    return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};
}
double length(Point p) { return std::hypot(p.x,p.y,p.z); }
Point unit(Point p) {
    const double norm=length(p);
    require(norm>0 && std::isfinite(norm),"invalid light vector");
    return {p.x/norm,p.y/norm,p.z/norm};
}

bool partition(Cascades& out, const Lens& lens, double farPlane, double lambda) {
    const double n=lens.nearPlane;
    double previous=n;
    for (unsigned i=0; i<out.count; ++i) {
        auto& slice=out.slices[i];
        const double t=double(i+1)/out.count;
        const double linear=std::lerp(n,farPlane,t);
        const double logarithmic=std::exp(std::lerp(std::log(n),std::log(farPlane),t));
        const double end=i+1==out.count ? farPlane :
            lens.orthographic ? linear : std::lerp(linear,logarithmic,lambda);
        if (!(previous<end && float(previous)<float(end))) return false;
        slice.expandedBegin=slice.begin=previous;
        slice.expandedEnd=slice.end=end;
        previous=end;
    }
    for (unsigned i=1; i<out.count; ++i) {
        auto& a=out.slices[i-1];
        auto& b=out.slices[i];
        const double overlap=.05*std::min(a.end-a.begin,b.end-b.begin);
        a.expandedEnd+=overlap;
        b.expandedBegin-=overlap;
        if (!(float(b.expandedBegin)<float(a.end) && float(a.end)<float(a.expandedEnd))) return false;
    }
    return true;
}

void place(Slice& slice, Axes axes, Support support) {
    const Point world=slice.centre;
    auto snap=[&](Point axis) {
        const double cell=dot(world,axis)/slice.pitch;
        require(std::abs(cell)<0x1p51,"unrepresentable absolute centre");
        return std::round(cell)*slice.pitch;
    };
    slice.centreU=snap(axes.u);
    slice.centreV=snap(axes.v);
    for (auto p : slice.receivers) {
        const double extent=std::max(std::abs(dot(p,axes.u)-slice.centreU),
                                     std::abs(dot(p,axes.v)-slice.centreV));
        require((extent+support.extraMetres)/slice.pitch+support.reachTexels+support.reserveTexels
                <= .5*support.pixels,"insufficient receiver border");
    }
}

void fit_slice(Slice& slice, const Lens& lens, const Camera& camera, Axes axes,
               Support support, double casterMin, double casterMax) {
    const double n=slice.expandedBegin, f=slice.expandedEnd;
    Point centre{};
    unsigned i=0;
    for (double z : {n,f}) for (double y : {lens.bottom,lens.top}) for (double x : {lens.left,lens.right}) {
        const double scale=lens.orthographic ? 1. : z;
        const Point p{x*scale,y*scale,z};
        require(finite(p),"invalid slice corner");
        slice.receivers[i++]=p;
        centre=centre+p*.125;
    }
    if (!lens.orthographic && lens.left==-lens.right && lens.bottom==-lens.top) {
        const double k=std::hypot(lens.right,lens.top);
        centre={0,0,std::min(f,.5*(n+f)*(1+k*k))};
    }
    auto absolute = [&](Point p) {
        return camera.position+camera.right*p.x+camera.up*p.y+camera.forward*p.z;
    };
    double radius=0, low=casterMin, high=casterMax;
    for (auto& p : slice.receivers) {
        radius=std::max(radius,length(p-centre));
        p=absolute(p);
        const double depth=dot(p,axes.w);
        require(finite(p) && std::isfinite(depth),"invalid receiver");
        low=std::min(low,depth);
        high=std::max(high,depth);
    }
    const double freeTexels=support.pixels-2*(support.reachTexels+support.reserveTexels)-1;
    slice.radius=std::nextafter(radius,std::numeric_limits<double>::infinity());
    const double pitch=2*(slice.radius+support.extraMetres)/freeTexels;
    require(pitch>0 && pitch<std::numeric_limits<float>::max(),"invalid pitch");
    // Round upward to a representable pitch before snapping. Do not let a
    // change of floating origin move a world-space texel.
    slice.pitch=std::nextafter(float(pitch),std::numeric_limits<float>::infinity());
    require(std::isfinite(slice.pitch),"pitch overflow");
    slice.centre=absolute(centre);
    place(slice,axes,support);
    const double margin=std::max(.001,(high-low)*1e-5);
    slice.z0=low-margin;
    slice.z1=high+margin;
    require(std::isfinite(slice.z1-slice.z0) && slice.z0<low && slice.z1>high &&
            float((high-slice.z0)/(slice.z1-slice.z0))<1.f,"unsafe depth interval");
}
} // namespace

Axes celestial(Point toSource) {
    const auto w=unit(toSource)*-1;
    require(1-w.y>=.5,"outside celestial domain");
    const double k=w.x/(1-w.y);
    const auto u=unit({1-w.x*k,w.x,-w.z*k});
    return {u,unit(cross(w,u)),w};
}

Cascades fit(const Lens& lens, const Camera& camera, Point toSource,
             const Request& request, std::span<const Point> casterBounds) {
    for (double x : {lens.left,lens.right,lens.bottom,lens.top,lens.nearPlane,lens.farPlane,
                     request.distance,request.activityLimit})
        require(std::isfinite(x),"nonfinite lens or range");
    const double farPlane=std::min({lens.farPlane,request.distance,request.activityLimit});
    require(lens.left<lens.right && lens.bottom<lens.top && lens.nearPlane>0 &&
            farPlane>lens.nearPlane && farPlane<=std::numeric_limits<float>::max() &&
            float(lens.nearPlane)>0,"invalid lens");
    require(finite(camera.position),"invalid camera");
    for (auto axis : {camera.forward,camera.right,camera.up})
        require(std::abs(dot(axis,axis)-1)<1e-10,"non-unit camera axis");
    require(std::abs(dot(camera.forward,camera.right))<1e-10 &&
            std::abs(dot(camera.forward,camera.up))<1e-10 &&
            std::abs(dot(camera.right,camera.up))<1e-10,"non-orthogonal camera");
    const auto s=request.support;
    require(request.layers && request.layers<=Cascades::capacity &&
            request.lambda>=0 && request.lambda<=1 && s.extraMetres>=0 &&
            s.reachTexels>=0 && s.reserveTexels>0 &&
            s.pixels>2*(s.reachTexels+s.reserveTexels)+1,"unsafe split or support");
    Cascades out{request.layers,celestial(toSource),s,{}};
    double low=std::numeric_limits<double>::infinity(), high=-low;
    for (auto p : casterBounds) {
        const double z=dot(p,out.light.w);
        require(finite(p) && std::isfinite(z),"invalid caster bounds");
        low=std::min(low,z);
        high=std::max(high,z);
    }
    while (!partition(out,lens,farPlane,request.lambda)) {
        require(out.count>1,"no representable depth partition");
        --out.count;
        out.slices={};
    }
    for (unsigned i=0; i<out.count; ++i)
        fit_slice(out.slices[i],lens,camera,out.light,s,low,high);
    return out;
}

PackedLayer pack(const Cascades& fit, unsigned layer, Point origin,
                 std::span<const Point> casterBounds) {
    require(finite(origin) && layer<fit.count && layer<Cascades::capacity,"invalid layer or origin");
    const auto& slice=fit.slices[layer];
    const auto support=fit.support;
    const double side=support.pixels*slice.pitch;
    auto narrow=[](double x) {
        require(std::abs(x)<=std::numeric_limits<float>::max(),"upload overflow");
        return float(x);
    };
    auto row=[&](Point axis, double offset, double span, double shift) {
        return std::array{narrow(axis.x/span),narrow(axis.y/span),narrow(axis.z/span),
                          narrow((dot(origin,axis)-offset)/span+shift)};
    };
    const PackedLayer result{row(fit.light.u,slice.centreU,side,.5),
                             row(fit.light.v,slice.centreV,side,.5),
                             row(fit.light.w,slice.z0,slice.z1-slice.z0,0)};
    auto project=[&](Point p, const std::array<float,4>& axis) {
        const auto d=p-origin;
        return narrow(d.x)*axis[0]+narrow(d.y)*axis[1]+narrow(d.z)*axis[2]+axis[3];
    };
    auto checkDepth=[&](Point p) {
        const auto z=project(p,result.z);
        require(z>0 && z<1,"unsafe packed depth");
    };
    for (auto p : casterBounds) checkDepth(p);
    auto checkAxis=[&](Point p, const std::array<float,4>& axis, Point unitAxis, double centre) {
        const float address=project(p,axis)*float(support.pixels);
        const double ideal=.5*support.pixels+(dot(p,unitAxis)-centre)/slice.pitch;
        const double reach=support.reachTexels+support.extraMetres/slice.pitch;
        require(std::abs(address-ideal)<support.reserveTexels,"packed projection exceeds reserve");
        require(std::floor(address-reach)>=0 && std::floor(address+reach)<support.pixels,
                "outside packed texture");
    };
    for (auto p : slice.receivers) {
        checkDepth(p);
        checkAxis(p,result.u,fit.light.u,slice.centreU);
        checkAxis(p,result.v,fit.light.v,slice.centreV);
    }
    return result;
}

PreparedCascades CascadeTracker::prepare(const Lens& lens, const Camera& camera, Point toSource,
        const Request& request, std::span<const Point> casterBounds, Point renderOrigin,
        FitFrame frame, double shrinkDelay) {
    const auto [current,sequence,seconds]=frame;
    require(sequence>last.sequence, "stale cascade request");
    require(current.view && current.source && current.basis, "missing cascade epoch");
    require(seconds>=0 && std::isfinite(seconds) && shrinkDelay>=0 && std::isfinite(shrinkDelay),
            "invalid zoom clock");
    const bool sameView = current==last.epoch && renderOrigin.x==origin.x && renderOrigin.y==origin.y &&
        renderOrigin.z==origin.z && orthographic==lens.orthographic && support==request.support;
    require(!sameView || seconds>=last.seconds, "rewound zoom clock without a cut");

    PreparedCascades result{frame,fit(lens,camera,toSource,request,casterBounds),{}};
    auto& layers=result.layers;
    auto next=scales;
    for (unsigned i=0; i<layers.count; ++i) {
        auto& slice=layers.slices[i];
        auto& scale=next[i];
        if (sameView && count==layers.count && slice.pitch<scale.pitch) {
            if (scale.smallerSince<0) scale.smallerSince=seconds;
            if (seconds-scale.smallerSince<shrinkDelay) {
                slice.pitch=scale.pitch;
                place(slice,layers.light,layers.support);
            } else scale={slice.pitch};
        } else scale={slice.pitch};
        result.upload[i]=pack(layers,i,renderOrigin,casterBounds);
    }
    // A failed layer must not partially advance the next frame's policy.
    scales=next;
    last=frame;
    origin=renderOrigin;
    support=request.support;
    orthographic=lens.orthographic;
    count=layers.count;
    return result;
}

Choice select(const Cascades& fit, double depth) {
    require(fit.count && fit.count<=Cascades::capacity && depth>=fit.slices[0].begin &&
            depth<=fit.slices[fit.count-1].end,"outside camera range");
    for (unsigned i=1; i<fit.count; ++i) {
        const double left=fit.slices[i].expandedBegin, right=fit.slices[i-1].expandedEnd;
        require(left<right,"invalid transition interval");
        if (depth<left) return {i-1,i-1,0};
        if (depth<=right) {
            const double t=(depth-left)/(right-left);
            return {i-1,i,t*t*(3-2*t)};
        }
    }
    return {fit.count-1,fit.count-1,0};
}
} // namespace shadows::core
