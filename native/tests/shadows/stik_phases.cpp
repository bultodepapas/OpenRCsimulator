#include "../../render/device/phase_grid.hpp"
#include <iostream>
#include <string_view>

using namespace shadows::stik;
using namespace shadows::stik::phases;
namespace {
// The neutral wire has a 4 mm extent on Z and projects more than
// one pitch along U through 30 degrees. Every axial Z line inside its
// silhouette must hit at every U phase. This test uses no raster masks.
void wireControl(const Sweep& r, double pitch) {
    for (int j=0;j<n;++j) {
        const double fraction=.5+double(j)/n;
        const double z=pitch*(fraction+std::round(-.251276/pitch-fraction));
        const bool inside=std::abs(z+.251276)<.002;
        for (int i=0;i<n;++i)
            require((r.scores[i*n+j].hits>0)==inside,"authored wire phase mismatch");
    }
}

// A blade swap compacts two different surface lists. Every test must
// still remove exactly the same installed gear triangles in either list.
void checkRosters(const Asset& asset) {
    std::vector<Vertex> intact,broken;
    Pose pose;
    pose.compression={.020f,.008f,.060f};
    pose.steering=-.2f;
    asset.positions(pose,intact);
    pose.broken=true;
    asset.positions(pose,broken);
    for (const auto& part:features) {
        const auto a=part.bind(asset.surfaces()),b=part.bind(asset.surfaces(true));
        require(a.first!=b.first,"missing roster compaction control");
        for (unsigned k=part.offset;k<part.offset+part.count;++k) {
            const auto& v=intact.at(asset.indices()[a.first+k]);
            const auto& w=broken.at(asset.indices(true)[b.first+k]);
            require(v.role==part.role && v==w,"changed gear triangles after blade swap");
        }
        auto reject=[&](std::span<const Surface> roster) {
            try { (void)part.bind(roster); }
            catch (const std::runtime_error&) { return; }
            throw std::runtime_error("accepted invalid gear binding");
        };
        reject({});
        reject(std::array{a,b});
        auto bad=a;
        bad.twoSided=true;
        reject(std::array{bad});
        bad=a;
        bad.count-=3;
        reject(std::array{bad});
    }
}

void control() {
    // Quarter-texel vertical rectangle across two rows. Duplicate faces,
    // negative coordinates, reversed winding and half-open grid boundaries.
    Point a{-8,-64},b{8,-64},c{8,64},d{-8,64};
    const auto r=sweep({{a,b,c},{a,c,d},{a,b,c},{{-50,0},{-50,20},{-10,20}}});
    require(r.reference==2048,"rectangle area");
    int axial=0;
    for (int i=0;i<n;++i) for (int j=0;j<n;++j) {
        const auto& s=r.scores[i*n+j];
        axial+=i%32==0 || j%32==0;
        const bool hit=i>=24 && i<40;
        require(s.hits==(hit?2:0),"rectangle phase");
        require(s.recovered==(hit?16*(128-std::min(j,n-j)):0),"rectangle overlap");
    }
    require(axial==252,"wrong axial count");
}

} // namespace

int main(int argc,char** argv) try {
    const bool all=argc==3 && std::string_view(argv[2])=="--all";
    require(argc==2 || all,"expected Stik asset [--all]");
    control();
    Asset asset(argv[1]);
    checkRosters(asset);
    std::cout<<"sha256="<<Asset::digest<<'\n';
    unsigned cases=0, empty=0, lost=0;
    // Append the mains after the original 240 cases so retained sample
    // numbers and poses still identify exactly the same geometry.
    for (bool mains:{false,true}) for (int compressed:{0,mains ? 20 : 60}) {
        Pose pose;
        if (mains) pose.compression={compressed*.001f,compressed*.001f,0};
        else pose.compression[2]=compressed*.001f;
        auto parts=std::span(features).subspan(mains ? 4 : 0,mains ? 2 : 4);
        std::vector<Vertex> vertices;
        asset.positions(pose,vertices);
        for (auto f:parts) for (int size:{256,512,1024}) for (int sun:{2,5,12,30,90}) for (bool rotated:{false,true}) {
            const double pitch=(size==1024 ? 2. : 3.)/size;
            const auto r=sweep(project(asset,vertices,f,pitch,sun,rotated));
            if (std::string_view(f.name)=="wire" && !compressed && !rotated && sun<90)
                wireControl(r,pitch);
            const auto [worst,widest]=r.worst();
            int missing=0,axial=0;
            for (int k=0;k<n*n;++k) {
                const auto s=r.scores[k];
                if (!s.hits && r.reference) {
                    ++missing;
                    axial+=k/n%32==0 || k%32==0;
                }
                if (all) std::cout<<"sample "<<cases<<" "<<k/n<<" "<<k%n<<" "<<s.hits<<" "
                                 <<r.reference-s.recovered<<" "<<r.excess(k)<<'\n';
            }
            std::cout<<"case="<<cases++<<" part="<<f.name<<" compression_mm="<<compressed
                     <<" span_m="<<(size==1024?2:3)<<" size="<<size<<" sun="<<sun<<" grid="<<(rotated?45:0)
                     <<" reference="<<r.reference<<" empty="<<missing<<" axial_empty="<<axial
                     <<" loss="<<r.reference-r.scores[worst].recovered<<" at="<<worst/n<<","<<worst%n
                     <<" excess="<<r.excess(widest)<<" at="<<widest/n<<","<<widest%n<<'\n';
            const bool endOn=!compressed && sun==90 && std::string_view(f.name)=="wire";
            require((r.reference==0)==endOn,"unresolved critical part");
            if (mains) require(!missing,"main tyre vanished in phase sweep");
            empty+=r.reference==0;
            lost+=missing>0;
        }
    }
    require(cases==360 && lost>0 && empty==6,"inconclusive joint phase sweep");
    std::cout<<"PASS cases="<<cases<<" no_area="<<empty<<" with_misses="<<lost<<'\n';
} catch (const std::exception& e) {
    std::cerr<<"FAIL "<<e.what()<<'\n';
    return 1;
}
