// VQ-04b-S05 Q03. Opaque, fixed-pose, parallel rays on a flat receiver.
// The visible primary remains frozen when toggling an individual blocker.
#include "../../render/device/phase_grid.hpp"
#include "tape_io.hpp"
#include "../../render/shadows/core/gear.hpp"
#include "contact_edge.hpp"
#include <iostream>
#include <sstream>
#include <string_view>
#include <vector>

using namespace shadows::stik;
using namespace shadows::stik::phases;
namespace {
constexpr int width=1920, height=1080;
constexpr double pixel=3.6/width;
constexpr unsigned other=16, eye=32, body=64;
struct Sun { double x,y; bool alongZ; };
// Each camera tracks its part's ground footprint by an integer translation.
// The crop is always centered in that camera's 1920 x 1080 output.
struct Crop { int cameraX,cameraY,w,h; };
struct Trial { int lift,degrees; Sun sun; double dy; std::array<Crop,4> crops; };
struct Mask {
    int w,h;
    std::vector<unsigned char> samples;
    Mask(int w,int h) : w(w),h(h),samples(w*h) {}
};

// Ray/triangle intersection in the plane perpendicular to the query.
// Include back faces only on authored double-sided surfaces. With the whole
// aircraft on or above the receiver, any upstream hit is sufficient.
template<class Project>
Mask trace(const Asset& asset,const std::vector<Vertex>& vertices,const std::array<unsigned,4>& first,
           int w,int h,bool camera,Project project) {
    Mask out(w,h);
    std::vector<Point> points;
    points.reserve(vertices.size());
    for (auto p:vertices) points.push_back(project(p));
    auto edge=[](Point a,Point b,double x,double y) {
        const double q=(b.u-a.u)*(y-a.v)-(b.v-a.v)*(x-a.u);
        return q>0 || (q==0 && (a.v>b.v || (a.v==b.v && a.u<b.u)));
    };
    const auto idx=asset.indices();
    const auto gearBegin=asset.surfaces()[77].first,gearEnd=asset.surfaces()[95].first;
    for (auto s:asset.surfaces()) for (unsigned k=s.first;k<s.first+s.count;k+=3) {
        auto a=points[idx[k]],b=points[idx[k+1]],c=points[idx[k+2]];
        const int left=std::max(0,int(std::floor(std::min({a.u,b.u,c.u}))));
        const int right=std::min(w-1,int(std::floor(std::max({a.u,b.u,c.u}))));
        const int top=std::max(0,int(std::floor(std::min({a.v,b.v,c.v}))));
        const int bottom=std::min(h-1,int(std::floor(std::max({a.v,b.v,c.v}))));
        if (left>right || top>bottom) continue;
        const double det=(b.u-a.u)*(c.v-a.v)-(c.u-a.u)*(b.v-a.v);
        if (det==0 || (det<0 && !s.twoSided)) continue;
        if (det<0) std::swap(b,c);
        unsigned bit=camera ? eye : (k>=gearBegin && k<gearEnd ? other : body);
        if (!camera) for (unsigned r=0;r<first.size();++r)
            if (k>=first[r] && k<first[r]+features[r].count) bit=1u<<r;
        for (int y=top;y<=bottom;++y) for (int x=left;x<=right;++x)
            if (edge(a,b,x+.5,y+.5) && edge(b,c,x+.5,y+.5) && edge(c,a,x+.5,y+.5))
                out.samples[y*w+x]|=bit;
    }
    return out;
}

struct Scene {
    Asset asset;
    std::vector<Vertex> vertices;
    std::array<unsigned,4> first;
    std::vector<Trial> cases;
    explicit Scene(const char* path) : asset(path) {
        asset.positions({},vertices);
        double minY=0;
        for (auto p:vertices) minY=std::min(minY,double(p.y));
        for (unsigned i=0;i<4;++i) {
            const auto f=features[i];
            const auto s=asset.surfaces()[f.surface];
            require(s.count==f.size && s.count>=f.offset+f.count,"wrong contact roster");
            first[i]=s.first+f.offset;
        }
        constexpr std::pair<int,bool> lights[]{{90,false},{2,false},{5,false},{12,false},{30,false},{5,true}};
        for (auto [degrees,alongZ]:lights) for (int lift:{0,20,100,500}) {
            const double a=degrees*std::numbers::pi/180;
            const Sun sun{degrees==90?0:std::cos(a),std::sin(a),alongZ};
            Trial trial{lift,degrees,sun,lift*.001-minY,{}};
            for (unsigned i=0;i<4;++i) {
                double x0=1e6,x1=-1e6,y0=1e6,y1=-1e6;
                for (unsigned k=first[i];k<first[i]+features[i].count;++k) {
                    const auto p=vertices[asset.indices()[k]];
                    const auto shift=(p.y+trial.dy)*sun.x/sun.y;
                    const auto x=(p.x-(sun.alongZ?0:shift))/pixel,y=.6*(p.z-(sun.alongZ?shift:0))/pixel;
                    x0=std::min(x0,x); x1=std::max(x1,x); y0=std::min(y0,y); y1=std::max(y1,y);
                }
                // Track by whole pixels. Include the largest nearest-cell radius
                // at either grid rotation and two extra pixels at each edge.
                const int w=2*int(std::ceil((x1-x0)*.5+.012/(pixel*sun.y)+3));
                const int h=2*int(std::ceil((y1-y0)*.5+.012/(pixel*(sun.alongZ?sun.y:1))+3));
                require(w<=width && h<=height,"clipped contact crop");
                trial.crops[i]={int(std::round((x0+x1)*.5)),int(std::round((y0+y1)*.5)),w,h};
            }
            cases.push_back(trial);
        }
    }

    std::string manifest(bool alongZ) const {
        std::ostringstream text;
        text<<Asset::digest<<" Q03v1 1920 1080 3.6 eye_0.6_0.8 ground_min_y uniform4_8_12 "<<(alongZ?"+Z":"+X")
            <<" 3m256 3m512 2m1024 0deg 45deg center\n";
        for (unsigned i=0;i<4;++i)
            text<<features[i].name<<" "<<first[i]<<" "<<features[i].count<<"\n";
        for (const auto& t:cases) if (t.sun.alongZ==alongZ) for (auto c:t.crops)
            text<<t.degrees<<" "<<t.lift<<" "<<c.cameraX<<" "<<c.cameraY<<" "<<c.w<<" "<<c.h<<"\n";
        return text.str();
    }
};

// Independent 3D ray check on the same ground sample. The mask records
// every upstream owner, even behind a closer blocker.
struct Vec { double x,y,z; };
Vec cross(Vec a,Vec b) { return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x}; }
double dot(Vec a,Vec b) { return a.x*b.x+a.y*b.y+a.z*b.z; }
Vec operator-(Vec a,Vec b) { return {a.x-b.x,a.y-b.y,a.z-b.z}; }
unsigned cast(const Scene& scene,Vec origin,Vec direction) {
    auto point=[&](unsigned k) {
        const auto p=scene.vertices[scene.asset.indices()[k]];
        return Vec{p.x,p.y,p.z};
    };
    unsigned mask=0;
    for (auto s:scene.asset.surfaces()) for (unsigned k=s.first;k<s.first+s.count;k+=3) {
        const auto a=point(k),u=point(k+1)-a,v=point(k+2)-a;
        const auto h=cross(direction,v);
        const auto det=dot(u,h);
        if (det==0 || (det<0 && !s.twoSided)) continue;
        const auto m=origin-a;
        const auto x=dot(m,h)/det;
        if (x<0 || x>1) continue;
        const auto q=cross(m,u);
        const auto y=dot(direction,q)/det;
        if (y<0 || x+y>1 || dot(v,q)/det<=0) continue;
        unsigned bit=k>=scene.asset.surfaces()[77].first && k<scene.asset.surfaces()[95].first ? other : body;
        for (unsigned r=0;r<4;++r)
            if (k>=scene.first[r] && k<scene.first[r]+features[r].count) bit=1u<<r;
        mask|=bit;
    }
    return mask;
}

struct Setup { int size; bool rotated; double pitch; Mask map; };
Point light(double x,double y,double z,Sun sun,double pitch,bool rotate) {
    const double u=((sun.alongZ ? z : x)*sun.y-y*sun.x)/pitch;
    const double v=(sun.alongZ ? -x : z)/pitch;
    constexpr double q=std::numbers::sqrt2/2;
    return rotate ? Point{q*(u-v),q*(u+v)} : Point{u,v};
}
std::vector<Setup> build(const Scene& scene,const Trial& t) {
    std::vector<Setup> result;
    for (int size:{256,512,1024}) for (bool rotate:{false,true}) {
        const double pitch=(size==1024?2.:3.)/size;
        auto map=trace(scene.asset,scene.vertices,scene.first,size,size,false,[&](Vertex p){
            auto q=light(p.x,p.y,p.z,t.sun,pitch,rotate);
            require(std::max(std::abs(q.u),std::abs(q.v))<size*.5-1,"incomplete contact map");
            return Point{q.u+size/2,q.v+size/2};
        });
        result.push_back({size,rotate,pitch,std::move(map)});
    }
    return result;
}

// Project the final 18 intact gear surfaces (including the bearing)
// through the light plane into the flat receiver grid. All other geometry
// remains in a separate term of the current complete hard map.
shadows::core::GearWork refine(const Scene& scene,const Trial& t,Crop c,int ss,Mask& output,
                               shadows::core::GearLimit cap) {
    using namespace shadows::core;
    const int x0=c.cameraX-c.w/2,y0=c.cameraY-c.h/2;
    auto vertex=[&](unsigned k) {
        const auto p=scene.vertices[scene.asset.indices()[k]];
        const double altitude=p.y+t.dy;
        auto uv=light(p.x,altitude,p.z,t.sun,pixel,false);
        const double x=t.sun.alongZ ? -uv.v : uv.u/t.sun.y;
        const double z=t.sun.alongZ ? uv.u/t.sun.y : uv.v;
        return GearPoint{(x-x0)*ss,(.6*z-y0)*ss,altitude};
    };
    constexpr unsigned triangles=8736;
    if (cap.triangles<triangles || cap.bytes<triangles*sizeof(GearTriangle)+output.samples.size()) return {};
    std::vector<GearTriangle> gear;
    gear.reserve(triangles);
    for (unsigned index=77;index<95;++index) {
        const auto s=scene.asset.surfaces()[index];
        for (auto k=s.first;k<s.first+s.count;k+=3) {
            std::uint8_t tag=other;
            for (unsigned r=0;r<4;++r)
                if (k>=scene.first[r] && k<scene.first[r]+features[r].count) tag=1u<<r;
            gear.push_back({vertex(k),vertex(k+1),vertex(k+2),tag,s.twoSided});
        }
    }
    require(gear.size()==triangles,"changed contact gear");
    return refineGear(gear,output.w,output.h,output.samples,cap);
}

struct Counts { int reference=0, ambiguous=0, eligible=0, area=0; std::array<int,6> recovered{},extra{},lost{};
    shadows::core::GearWork work; };
Counts score(const Scene& scene,const Trial& t,unsigned feature,const std::vector<Setup>& grids,bool local,
             shadows::core::GearLimit cap,shadows::edges::Image* edges=nullptr) {
    const auto c=t.crops[feature];
    const int x0=c.cameraX-c.w/2,y0=c.cameraY-c.h/2;
    Counts counts;
    std::vector<int> votes(c.w*c.h);
    // The odd grid checks near-threshold edges before the final area count.
    for (int ss:{4,8,13,12}) {
        if (ss==13 && !edges) continue;
        const int w=c.w*ss,h=c.h*ss;
        auto primary=trace(scene.asset,scene.vertices,scene.first,w,h,true,[&](Vertex p){
            return Point{(p.x/pixel-x0)*ss,((.6*p.z-.8*(p.y+t.dy))/pixel-y0)*ss};
        });
        auto exact=trace(scene.asset,scene.vertices,scene.first,w,h,false,[&](Vertex p){
            const auto shift=(p.y+t.dy)*t.sun.x/t.sun.y;
            return Point{((p.x-(t.sun.alongZ?0:shift))/pixel-x0)*ss,
                         (.6*(p.z-(t.sun.alongZ?shift:0))/pixel-y0)*ss};
        });
        Mask gear(0,0);
        if (ss==12 && local) {
            try {
                if (std::size_t(w)*h<=cap.bytes) {
                    gear=Mask(w,h);
                    counts.work=refine(scene,t,c,ss,gear,cap);
                }
            } catch (const std::bad_alloc&) {
                counts.work={};
            }
            if (counts.work.complete) {
                for (size_t k=0;k<gear.samples.size();++k)
                    require(gear.samples[k]==(exact.samples[k]&~body),"local gear coverage mismatch");
            }
        }
        if (ss==12) {
            // Check the centre and, when present, one exclusive sample.
            auto verify=[&](int k) {
                const Vec origin{(x0+(k%w+.5)/ss)*pixel,-t.dy,(y0+(k/w+.5)/ss)*pixel/.6};
                const Vec direction{t.sun.alongZ?0:t.sun.x,t.sun.y,t.sun.alongZ?t.sun.x:0};
                require(bool(cast(scene,origin,{0,.6,.8}))==bool(primary.samples[k]) &&
                        cast(scene,origin,direction)==exact.samples[k],"contact ray disagreement");
            };
            verify((h/2)*w+w/2);
            for (int k=0;k<w*h;++k) if (!primary.samples[k] && exact.samples[k]==(1u<<feature)) {
                verify(k);
                break;
            }
        }
        for (int y=0;y<c.h;++y) for (int x=0;x<c.w;++x) {
            int litChange=0,eligible=0;
            std::array<int,6> coverage{};
            for (int j=y*ss;j<(y+1)*ss;++j) for (int i=x*ss;i<(x+1)*ss;++i) {
                if (primary.samples[j*w+i]) continue;
                ++eligible;
                // Removing one blocker matters only if no other part occludes.
                const bool present=exact.samples[j*w+i]==(1u<<feature);
                litChange+=present;
                if (ss!=12) continue;
                const double u=(x0+(i+.5)/ss)*pixel, v=(y0+(j+.5)/ss)*pixel/.6;
                for (size_t k=0;k<grids.size();++k) {
                    const auto& g=grids[k];
                    const auto p=light(u,-t.dy,v,t.sun,g.pitch,g.rotated);
                    const int a=int(std::floor(p.u+g.size/2)),b=int(std::floor(p.v+g.size/2));
                    const auto map=a>=0 && a<g.size && b>=0 && b<g.size ? g.map.samples[b*g.size+a] : 0;
                    const auto combined=counts.work.complete ? (map&body)|gear.samples[j*w+i] : map;
                    const bool candidate=combined==(1u<<feature);
                    coverage[k]+=candidate;
                    counts.extra[k]+=candidate && !present;
                    counts.lost[k]+=!candidate && present;
                }
            }
            if (edges) edges->sample(x,y,ss,litChange,coverage);
            if (ss==13) continue;
            auto& vote=votes[y*c.w+x];
            vote+=litChange*2>=ss*ss;
            if (ss!=12) continue;
            counts.eligible+=eligible;
            if (vote!=0 && vote!=3) { ++counts.ambiguous; continue; }
            counts.reference+=vote==3;
            if (vote==3) counts.area+=litChange;
            if (vote==3) for (size_t k=0;k<grids.size();++k)
                counts.recovered[k]+=coverage[k]*4>=ss*ss;
        }
    }
    return counts;
}

void checkEdges() {
    using Gap=shadows::edges::WheelGap;
    auto measure=[](int ref,int gpu,int change=-1,unsigned char flag=0) {
        std::array<unsigned char,16> row{};
        for (int i=0;i<16;++i) {
            row[i]=i>=1 && i<4 ? Gap::wheel : Gap::runway;
            if (i>=ref && i<ref+2) row[i]|=Gap::reference|Gap::cpuDark;
            if (i>=gpu && i<gpu+2) row[i]|=Gap::device|Gap::gpuDark;
            if (i==change) row[i]|=flag;
        }
        Gap result;
        result.line(row);
        return result;
    };
    const auto touching=measure(4,4),late=measure(5,8),earlyGap=measure(8,5);
    require(touching.paired && !touching.closest && !touching.referenceGap &&
            late.high==3 && late.closest==4 && late.referenceGap==1 && earlyGap.low==-3,
            "incorrect visible wheel gap");
    require(measure(7,7,5,Gap::cpuDark).ambiguous && measure(7,7,4,Gap::gpuDark).ambiguous &&
            measure(7,7,3,Gap::uncertain).ambiguous && measure(7,7,11,Gap::device).ambiguous &&
            measure(7,14).ambiguous && measure(7,17).missing && measure(17,7).unobserved,
            "invalid wheel gap credited");
    using shadows::edges::Scan;
    auto trial=[](unsigned candidate) {
        Scan result;
        // Stable interval [3,9), projection travels toward increasing indices.
        result.line(10,[&](int i){return (i>=3 && i<9?15:0) | ((candidate>>i)&1)*16;},16);
        return result;
    };
    const auto limit=trial(0b111100000), excess=trial(0b111000000);
    require(limit.high==2 && !limit.rejected() && excess.high==3 && excess.rejected(),"gap limit");
    const auto early=trial(0b111111100), ghost=trial(0b111000010);
    require(early.low==-1 && ghost.detached && ghost.high==3 && ghost.rejected(),"wrong leading edge");
    require(trial(0b111011000).split && trial(0).missing && trial(0).rejected(),"lost missing or divided edge");
    Scan invalid;
    invalid.line(4,[](int){return 0;},16);
    invalid.line(4,[](int){return 7;},16);
    require(invalid.empty==1 && invalid.unstable==1 && !invalid.matched && !invalid.missing,"invalid reference edge");
    invalid.line(4,[](int i){return i==2?16:0;},16);
    require(invalid.widened==1 && invalid.rejected(),"missed isolated false shadow");
    for (int shift:{1,2,3}) {
        Scan single;
        single.line(4,[&](int i){return i==0?15:i==shift?16:0;},16);
        require(single.matched==1 && single.high==shift && !single.missing,"displaced single pixel");
        single.line(4,[&](int i){return i==0?16:i==shift?15:0;},16);
        require(single.matched==2 && single.low==-shift && !single.detached,"advanced single pixel");
    }
    Scan disjoint;
    disjoint.line(5,[](int i){return i==0?15:i==2 || i==4?16:0;},16);
    require(disjoint.unpaired && !disjoint.missing && !disjoint.matched,"ambiguous association");
}

void tireEdges(const Scene& scene,bool local,bool brief) {
    unsigned matched=0,missing=0,unresolved=0,rejected=0;
    for (const auto& t:scene.cases) {
        if (brief && !(t.degrees==5 && t.lift==0)) continue;
        const auto grids=build(scene,t);
        const auto crop=t.crops[3];
        shadows::edges::Image image(crop.w,crop.h);
        auto counts=score(scene,t,3,grids,local,{},&image);
        require(counts.work.complete==local,"wrong tire projection");
        const auto ambiguous=std::count_if(image.pixels.begin(),image.pixels.end(),
            [](auto mask){return (mask&15)!=0 && (mask&15)!=15;});
        for (unsigned k=0;k<grids.size();++k) {
            const auto result=image.measure(k,t.sun.alongZ,t.degrees==90);
            const bool enough=image.area>=4*144 && result.stable;
            const bool gap=enough && result.matched && result.high>2;
            const bool coverage=result.widened || (enough && (result.missing || result.detached || result.split));
            const bool reject=gap || coverage;
            rejected+=reject;
            unresolved+=!enough || ambiguous || result.unpaired;
            if (enough) {
                matched+=result.matched;
                missing+=result.missing;
                if (local) require(!reject && !result.unpaired && result.low==0 && result.high==0,"refined tire edge regression");
            }
            if (t.degrees==5 && t.lift==0 && !local && k==2) {
                require(enough && result.high>2 && (!t.sun.alongZ || result.high==22),
                        "lost tire gap control");
            }
            std::cout<<"toward="<<(t.sun.alongZ?"Z":"X")<<" sun="<<t.degrees<<" lift_mm="<<t.lift
                     <<" size="<<grids[k].size<<" grid="<<45*grids[k].rotated<<" area_samples="<<image.area
                     <<" ambiguous_px="<<ambiguous<<" empty="<<result.empty<<" unstable="<<result.unstable
                     <<" unpaired="<<result.unpaired<<" missing="<<result.missing
                     <<" detached="<<result.detached<<" split="<<result.split<<" widened_px="<<result.widened
                     <<" extra_samples="<<counts.extra[k]<<" lost_samples="<<counts.lost[k]<<" matched="<<result.matched;
            if (result.matched) std::cout<<" min_px="<<result.low<<" max_px="<<result.high;
            std::cout<<" gap_reject="<<gap<<" coverage_reject="<<coverage<<" reject="<<reject<<'\n';
        }
    }
    require(matched && unresolved && (local || (rejected && missing)),"missing tire edge control");
    std::cout<<"edge_screen local="<<local<<" matched="<<matched<<" missing="<<missing
             <<" rejected="<<rejected<<" unresolved="<<unresolved<<'\n';
}
} // namespace

int main(int argc,char** argv) try {
    const bool focused=argc==3 && std::string_view(argv[2])=="--refine-screen";
    const bool brief=focused || (argc==3 && std::string_view(argv[2])=="--screen");
    const bool listing=argc==3 && std::string_view(argv[2])=="--manifest";
    const bool local=focused || (argc==3 && std::string_view(argv[2])=="--refine");
    const bool edgeScreen=argc==3 && std::string_view(argv[2])=="--edge-screen";
    const bool edges=edgeScreen || (argc==3 && (std::string_view(argv[2])=="--edges" || std::string_view(argv[2])=="--refine-edges"));
    require(argc==2 || brief || listing || local || edges,"expected Stik asset [--manifest|--screen|--refine|--refine-screen|--edges|--refine-edges|--edge-screen]");
    Scene scene(argv[1]);
    for (bool alongZ:{false,true}) {
        const auto spec=scene.manifest(alongZ);
        const auto digest=shadows::sha256({reinterpret_cast<const uint8_t*>(spec.data()),spec.size()});
        std::cout<<"manifest_sha256="<<digest<<'\n';
        if (listing) { std::cout<<spec; continue; }
        require(digest==(alongZ ? "75e5ffd9ed3b9e604a72c825cb8cd928c136a8ce6361d7cbb8b8b9dbbf1f02f7" :
                "d4297725a7eb4823f0509c24a6ef087d54fdf9671299433153e985d04a43f75b"),"changed contact manifest");
    }
    if (listing) return 0;
    if (edges) {
        checkEdges();
        if (edgeScreen) tireEdges(scene,false,true);
        tireEdges(scene,std::string_view(argv[2])!="--edges",edgeScreen);
        return 0;
    }
    std::array<std::array<unsigned,4>,2> positives{};
    unsigned rejected=0,unresolved=0,refined=0,refused=0;
    for (const auto& t:scene.cases) {
        if (brief && !(t.degrees==5 && t.lift==(t.sun.alongZ?100:0))) continue;
        const auto grids=build(scene,t);
        for (unsigned i=0;i<4;++i) {
            if (brief && t.sun.alongZ!=(i==1)) continue;
            const auto c=score(scene,t,i,grids,local,{});
            if (local) {
                refined+=c.work.complete;
                refused+=!c.work.complete;
                std::cout<<"gear="<<c.work.complete<<" tiles="<<c.work.tiles<<" links="<<c.work.links
                         <<" tests="<<c.work.tests<<" bytes="<<c.work.bytes<<'\n';
            }
            if (i==0 && t.degrees==5 && t.lift==0 && !t.sun.alongZ) {
                require(c.reference==225 && !c.ambiguous,"lost wire reference");
                if (!local) require(c.recovered[2]==0 && c.recovered[4]>=203,"lost wire control or fine-grid recovery");
                if (local) require(c.recovered[2]==225 && !c.lost[2] && !c.extra[2],"missing local wire");
                if (focused) {
                    const auto base=score(scene,t,i,grids,false,{});
                    shadows::core::GearLimit denied;
                    denied.links=1;
                    const auto retry=score(scene,t,i,grids,true,denied);
                    require(!retry.work.complete && retry.recovered==base.recovered && retry.lost==base.lost &&
                            retry.extra==base.extra && !retry.recovered[2],"wrong current-map fallback");
                }
            }
            const bool resolvedArea=c.area>=4*144;
            positives[t.sun.alongZ][i]+=resolvedArea;
            for (size_t k=0;k<grids.size();++k) {
                const bool low=resolvedArea && c.recovered[k]*10<c.reference*9;
                rejected+=low;
                unresolved+=!resolvedArea || c.ambiguous>0;
                std::cout<<"toward="<<(t.sun.alongZ?"Z":"X")<<" sun="<<t.degrees<<" lift_mm="<<t.lift<<" part="<<features[i].name
                         <<" size="<<grids[k].size<<" grid="<<45*grids[k].rotated
                         <<" ground_samples="<<c.eligible<<" area_samples="<<c.area<<" reference="<<c.reference<<" ambiguous="<<c.ambiguous
                         <<" recovered="<<c.recovered[k]<<" lost_samples="<<c.lost[k]<<" extra_samples="<<c.extra[k]<<" reject="<<low<<'\n';
            }
        }
    }
    if (local) {
        require(!refused && !rejected && refined==(brief?4:96),"local coverage regression");
        std::cout<<"refined="<<refined<<" refused="<<refused<<' ';
    }
    else require(rejected>0,"missing low-resolution rejection");
    for (unsigned i=0;i<4;++i)
        require(positives[i==1][i]>0,"missing directional contact witness");
    std::cout<<"screen rejected="<<rejected<<" unresolved="<<unresolved;
    for (int axis=0;axis<2;++axis) {
        std::cout<<(axis ? " positives_Z=" : " positives_X=");
        for (auto n:positives[axis]) std::cout<<n<<",";
    }
    std::cout<<'\n';
} catch (const std::exception& e) {
    std::cerr<<"FAIL "<<e.what()<<'\n';
    return 1;
}
