// SC-09-R3 offline exterior reducer. Compile with the meshoptimizer pin used by tools/shadows.
// Read consecutive indexed surfaces in the extract.gd format. Rasterize depth from opposite
// directions so internal faces and tiny buried components never consume the near mesh budget.
#include "meshoptimizer.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
#include <vector>

using Index = unsigned int;
using V3 = std::array<float, 3>;
// print = source UV and panel or finish ID from print_atlas.gd.
struct Vertex { V3 pos, color, print; };
static_assert(sizeof(Vertex) == 36 && sizeof(Index) == 4 && MESHOPTIMIZER_VERSION == 250);

static void read(std::istream& f, void* p, size_t n) {
    if (!f.read(static_cast<char*>(p), n)) throw std::runtime_error("truncated surface");
}

static float dot(const V3& a, const V3& b) {
    return a[0]*b[0] + a[1]*b[1] + a[2]*b[2];
}
static V3 cross(const V3& a, const V3& b) {
    return {a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]};
}
static V3 unit(V3 p) {
    const float d = std::sqrt(dot(p,p));
    for (float& x : p) x /= d;
    return p;
}

static void exterior_view(const std::vector<Vertex>& vertices, const std::vector<Index>& indices,
        std::vector<bool>& exterior, V3 direction, std::vector<float>* coverage = nullptr) {
    constexpr int pixels = 384;
    const V3 right = unit(cross(direction, direction[1] == 1 ? V3{1,0,0} : V3{0,1,0}));
    const V3 up = unit(cross(right, direction));
    V3 lo{1e10f,1e10f,1e10f}, hi{-1e10f,-1e10f,-1e10f};
    std::vector<V3> projected;
    projected.reserve(vertices.size());
    for (const auto& vertex : vertices) {
        V3 point{dot(right,vertex.pos),dot(up,vertex.pos),dot(direction,vertex.pos)};
        projected.push_back(point);
        for (int d=0; d<3; ++d) {lo[d]=std::min(lo[d],point[d]); hi[d]=std::max(hi[d],point[d]);}
    }
    const float scale = (pixels-2) / std::max(hi[0]-lo[0], hi[1]-lo[1]);
    for (auto& p : projected) for (int d=0;d<2;++d) p[d]=(p[d]-lo[d])*scale+0.5f;
    std::vector<float> front(pixels*pixels, -1e10f), back(pixels*pixels, 1e10f);
    std::vector<int> visible_front(pixels*pixels,-1), visible_back(pixels*pixels,-1);
    for (size_t i=0;i<indices.size();i+=3) {
        const V3 &a=projected[indices[i]], &b=projected[indices[i+1]], &c=projected[indices[i+2]];
        const float bx=b[0]-a[0], by=b[1]-a[1], cx=c[0]-a[0], cy=c[1]-a[1], det=bx*cy-by*cx;
        if (std::abs(det)<1e-8f) continue;
        const int xmax=int(std::max({a[0],b[0],c[0]})), ymax=int(std::max({a[1],b[1],c[1]}));
        for (int y=int(std::min({a[1],b[1],c[1]})); y<=ymax; ++y) {
            for (int x=int(std::min({a[0],b[0],c[0]})); x<=xmax; ++x) {
                const float px=x+0.5f-a[0], py=y+0.5f-a[1];
                const float u=(px*cy-py*cx)/det, v=(bx*py-by*px)/det;
                if (u<0 || v<0 || u+v>1) continue;
                const float depth=a[2]+u*(b[2]-a[2])+v*(c[2]-a[2]);
                const int pixel=y*pixels+x;
                if (depth>front[pixel]) { front[pixel]=depth; visible_front[pixel]=int(i/3); }
                if (depth<back[pixel]) { back[pixel]=depth; visible_back[pixel]=int(i/3); }
            }
        }
    }
    if (coverage) {  // pixels per triangle seen from this side only
        for (int triangle : visible_front) if (triangle>=0) (*coverage)[triangle]+=1;
        return;
    }
    for (int triangle : visible_front) if (triangle>=0) exterior[triangle]=true;
    for (int triangle : visible_back) if (triangle>=0) exterior[triangle]=true;
}

static void cook(const char* source, const char* stem, size_t light_budget, float light_coverage) {
    std::ifstream f(source,std::ios::binary);
    if (!f) throw std::runtime_error("cannot open input");
    std::vector<Vertex> vertices;
    std::vector<Index> indices;
    while (f.peek()!=EOF) {
        Index n, count; read(f,&n,4);read(f,&count,4);
        if (n>10000000 || count>30000000 || count%3) throw std::runtime_error("invalid surface size");
        size_t base=vertices.size(), start=indices.size();
        std::vector<Vertex> surface(n);
        indices.resize(start+count);
        read(f,surface.data(),n*sizeof(Vertex));read(f,indices.data()+start,count*4);
        // A vertex that no triangle uses could become the root of a part and break the lookups below.
        std::vector<Index> used(n,~0u);
        for (size_t i=start;i<indices.size();++i) {
            if (indices[i]>=n) throw std::runtime_error("invalid surface index");
            used[indices[i]]=0;
        }
        for (Index i=0;i<n;++i) if (used[i]==0) {used[i]=Index(base++);vertices.push_back(surface[i]);}
        for (size_t i=start;i<indices.size();++i) indices[i]=used[indices[i]];
    }
    if (indices.empty()) throw std::runtime_error("empty input");
    std::vector<bool> exterior(indices.size()/3,false);
    for (const V3& dir : std::vector<V3>{{1,0,0},{0,1,0},{0,0,1},{1,1,1},{1,1,-1},{1,-1,1},{-1,1,1}})
        exterior_view(vertices,indices,exterior,unit(dir));
    // Remove whole enclosed components only. Weld positions for this visibility decision
    // so an occluded triangle behind a wheel or strut never leaves a hole in its parent.
    std::vector<Index> position_ids(vertices.size());
    meshopt_generatePositionRemap(position_ids.data(),vertices.front().pos.data(),
            vertices.size(),sizeof(Vertex));
    std::vector<Index> parent(vertices.size());
    for (size_t i=0;i<parent.size();++i) parent[i]=Index(i);
    auto root=[&](Index v) {
        while (parent[v]!=v) {parent[v]=parent[parent[v]]; v=parent[v];}
        return v;
    };
    for (size_t i=0;i<indices.size();i+=3) {
        Index a=root(position_ids[indices[i]]);
        parent[root(position_ids[indices[i+1]])]=a;
        parent[root(position_ids[indices[i+2]])]=a;
    }
    std::vector<bool> keep(vertices.size(),false);
    for (size_t i=0;i<indices.size();i+=3) if (exterior[i/3]) keep[root(position_ids[indices[i]])]=true;
    std::vector<Index> shell;
    for (size_t i=0;i<indices.size();i+=3) if (keep[root(position_ids[indices[i]])])
        shell.insert(shell.end(),indices.begin()+i,indices.begin()+i+3);
    std::vector<Index> remap(vertices.size());
    size_t n=meshopt_generateVertexRemap(remap.data(),shell.data(),shell.size(),vertices.data(),vertices.size(),sizeof(Vertex));
    std::vector<Vertex> welded(n);
    meshopt_remapVertexBuffer(welded.data(),vertices.data(),vertices.size(),sizeof(Vertex),remap.data());
    meshopt_remapIndexBuffer(shell.data(),shell.data(),shell.size(),remap.data());
    // Preserve samples of each tire footprint: unrestricted component pruning can
    // erase an entire narrow landing strut and leave an otherwise intact jet airborne.
    V3 minimum=welded.front().pos, maximum=minimum;
    for (const auto& v : welded) for (int d=0;d<3;++d) {
        minimum[d]=std::min(minimum[d],v.pos[d]);
        maximum[d]=std::max(maximum[d],v.pos[d]);
    }
    constexpr int cells=40;
    std::array<int,cells*cells> lowest;
    lowest.fill(-1);
    std::vector<unsigned char> locks(n,0);
    for (size_t i=0;i<n;++i) {
        const auto& p=welded[i].pos;
        if (p[1]>minimum[1]+0.12f*(maximum[1]-minimum[1])) continue;
        const int x=std::clamp(int((p[0]-minimum[0])/(maximum[0]-minimum[0])*cells),0,cells-1);
        const int z=std::clamp(int((p[2]-minimum[2])/(maximum[2]-minimum[2])*cells),0,cells-1);
        int& local=lowest[z*cells+x];
        if (local<0 || p[1]<welded[local].pos[1]) local=int(i);
    }
    for (int i:lowest) if (i>=0) locks[i]=meshopt_SimplifyVertex_Lock;
    // Protect each deployed strut, tyre and blade independently. A global
    // extreme on a twin can preserve one propeller at the expense of the other.
    struct Bounds { std::array<Index,3> lo, hi; };
    std::vector<Bounds> bounds(vertices.size());
    for (Index i=0;i<vertices.size();++i) bounds[i]={{i,i,i},{i,i,i}};
    for (Index i=0;i<vertices.size();++i) {
        if (remap[i]==~0u) continue;
        auto& part=bounds[root(position_ids[i])];
        for (int d=0;d<3;++d) {
            if (vertices[i].pos[d]<vertices[part.lo[d]].pos[d]) part.lo[d]=i;
            if (vertices[i].pos[d]>vertices[part.hi[d]].pos[d]) part.hi[d]=i;
        }
    }
    for (Index i=0;i<vertices.size();++i) {
        if (remap[i]==~0u || root(position_ids[i])!=i) continue;
        const auto& part=bounds[i];
        V3 extent;
        for (int d=0;d<3;++d) extent[d]=vertices[part.hi[d]].pos[d]-vertices[part.lo[d]].pos[d];
        const bool strut=vertices[part.lo[1]].pos[1]<0.10f && extent[1]>0.028f &&
                extent[0]<0.07f && extent[2]<0.18f;
        const float tag=vertices[i].print[2];
        const bool rotating=(tag==-4.f || tag==-5.f) && *std::max_element(extent.begin(),extent.end())>0.035f;
        if (!strut && !rotating) continue;
        for (int d=0;d<3;++d) {
            locks[remap[part.lo[d]]]=meshopt_SimplifyVertex_Lock;
            locks[remap[part.hi[d]]]=meshopt_SimplifyVertex_Lock;
        }
    }
    // A permissive collapse may join two different atlas panels sharing a
    // position. Keep those discontinuities even on the smallest shell.
    std::vector<Index> position(n);
    meshopt_generatePositionRemap(position.data(),welded.front().pos.data(),n,sizeof(Vertex));
    for (size_t i=0;i<n;++i) {
        Index twin=position[i];
        const auto& a=welded[twin].print;
        const auto& b=welded[i].print;
        if (a[2]!=b[2]) {
            locks[i]|=meshopt_SimplifyVertex_Protect;
            locks[twin]|=meshopt_SimplifyVertex_Protect;
        }
    }
    const float weights[]={0.25f,0.25f,0.25f,0.07f,0.07f,0.025f};
    // A finely fitted model can spend the light tier on frames, seals and wheel-well ribs that cannot collapse further.
    // Leave out the parts that cover too few pixels for a standing viewer in return for the triangles they keep.
    // Anything that touches the ground stays.
    std::vector<Index> light=shell;
    if (light_coverage>0) {
        std::vector<float> seen(shell.size()/3,0), pixels(n,0), cost(n,0);
        std::vector<bool> unused;
        for (const V3& dir : std::vector<V3>{{0,1,0},{1,1,1},{1,1,-1},{-1,1,1},{-1,1,-1},{1,.25f,0},{-1,.25f,0},{0,.25f,1},{0,.25f,-1}})
            exterior_view(welded,shell,unused,unit(dir),&seen);
        std::vector<Index> owner(n);
        for (size_t i=0;i<vertices.size();++i) if (remap[i]!=~0u) owner[remap[i]]=remap[root(position_ids[i])];
        std::vector<Index> least(shell.size());
        least.resize(meshopt_simplifyWithAttributes(least.data(),shell.data(),shell.size(),
            welded.front().pos.data(),n,sizeof(Vertex),welded.front().color.data(),sizeof(Vertex),
            weights,6,locks.data(),0,0.05f,meshopt_SimplifyPermissive));
        for (size_t i=0;i<shell.size();i+=3) pixels[owner[shell[i]]]+=seen[i/3];
        for (size_t i=0;i<least.size();i+=3) cost[owner[least[i]]]+=1;
        for (size_t i=0;i<n;++i) if (welded[i].pos[1]<minimum[1]+0.012f) cost[owner[i]]=0;
        light.clear();
        for (size_t i=0;i<shell.size();i+=3) {
            const Index part=owner[shell[i]];
            if (cost[part]==0 ? pixels[part]>0 : pixels[part]>=light_coverage*cost[part]) light.insert(light.end(),shell.begin()+i,shell.begin()+i+3);
        }
    }
    for (const auto& tier : std::array<std::pair<std::string,size_t>,3>{{{"low",light_budget},{"standard",14000},{"high",64000}}}) {
        const auto& from=tier.first=="low" ? light : shell;
        std::vector<Index> dest(from.size());
        size_t count=meshopt_simplifyWithAttributes(dest.data(),from.data(),from.size(),
            welded.front().pos.data(),n,sizeof(Vertex),welded.front().color.data(),sizeof(Vertex),
            weights,6,locks.data(),std::min(tier.second*3,from.size()),0.05f,meshopt_SimplifyPermissive);
        for (size_t i=0;i<count;i+=3) {
            const float tag=welded[dest[i]].print[2];
            if (welded[dest[i+1]].print[2]!=tag || welded[dest[i+2]].print[2]!=tag)
                throw std::runtime_error("mixed finishes on reduced triangle");
        }
        dest.resize(count);
        if (dest.empty() || dest.size()>tier.second*3) throw std::runtime_error(std::string(stem)+" "+tier.first+" outside budget: "+std::to_string(dest.size()/3));
        std::vector<Vertex> compact(n);
        Index nv=Index(meshopt_optimizeVertexFetch(compact.data(),dest.data(),count,welded.data(),n,sizeof(Vertex)));
        Index ni=Index(count);
        std::ofstream out(std::string(stem)+"_"+tier.first+".shell",std::ios::binary);
        out.write(reinterpret_cast<char*>(&nv),4);out.write(reinterpret_cast<char*>(&ni),4);
        out.write(reinterpret_cast<char*>(compact.data()),nv*sizeof(Vertex));
        out.write(reinterpret_cast<char*>(dest.data()),count*sizeof(Index));
        if (!out) throw std::runtime_error("cannot write output");
        std::cout<<stem<<" "<<tier.first<<" "<<ni/3<<" triangles\n";
    }
}

// Preserve the original normals by returning indices into the posed source.
static void reduce_indices(const char* source, const char* output, const std::string& mode) {
    const bool exhaust = mode == "--exhaust";
    const bool engine = mode == "--engine" || exhaust;
    const bool outfit = mode == "--outfit";
    std::ifstream f(source, std::ios::binary);
    Index n, count;
    read(f, &n, 4);
    read(f, &count, 4);
    if (!n || n > 1000000 || !count || count > 3000000 || count % 3)
        throw std::runtime_error("invalid surface");
    std::vector<V3> positions(n);
    const size_t channels = exhaust ? 3 : (engine ? 2 : 4);
    std::vector<float> attributes(n * channels);
    std::vector<Index> indices(count), reduced(count);
    read(f, positions.data(), n * sizeof(V3));
    read(f, attributes.data(), attributes.size() * sizeof(float));
    read(f, indices.data(), count * sizeof(Index));
    if (*std::max_element(indices.begin(), indices.end()) >= n)
        throw std::runtime_error("invalid surface index");
    std::vector<unsigned char> locks(n);
    if (engine) {
        // A locked vertex can still lose all its triangles. Pin one complete
        // face at each indexed extremum of the casting, including UV seams.
        for (int axis = 0; axis < 3; ++axis) {
            auto ends = std::minmax_element(indices.begin(), indices.end(),
                [&](Index a, Index b) { return positions[a][axis] < positions[b][axis]; });
            for (auto corner : {ends.first, ends.second}) {
                const size_t start = (corner - indices.begin()) / 3 * 3;
                for (size_t j = start; j < start + 3; ++j)
                    locks[indices[j]] = meshopt_SimplifyVertex_Lock;
            }
        }
    } else {
        for (size_t i = 0; i < n; ++i)
            if (positions[i][1] < .003f) locks[i] = meshopt_SimplifyVertex_Lock;
    }
    // Clothing needs a lower colour weight so hair and atlas seams do not
    // monopolise the triangles needed by the hands, boots and upper body.
    // Follow the metal highlight on the curved exhaust. On the other
    // engine pieces the small printed details benefit more from UVs.
    const float weight = exhaust ? .08f : (engine ? .015f : (outfit ? .012f : .06f));
    const float weights[] = {weight, weight, weight};
    const size_t budget = engine ? 96 : (outfit ? 1320 : 1450);
    // Engine coordinates are metres. Work to a 2 mm error before the
    // renderer switches to this index buffer at a 4 mm screen-space step.
    unsigned int options = meshopt_SimplifyPermissive;
    if (engine) options |= meshopt_SimplifyErrorAbsolute;
    size_t kept = meshopt_simplifyWithAttributes(reduced.data(), indices.data(), count,
        positions[0].data(), n, sizeof(V3), attributes.data(), channels * sizeof(float),
        weights, std::min<size_t>(channels, 3), locks.data(), std::min<size_t>(count, budget * 3),
        engine ? .002f : .03f, options);
    if (!kept || (!engine && kept > (outfit ? 1380 : 1750) * 3))
        throw std::runtime_error("surface outside budget");
    std::ofstream out(output, std::ios::binary);
    out.write(reinterpret_cast<const char*>(reduced.data()), kept * sizeof(Index));
    if (!out) throw std::runtime_error("cannot write reduced indices");
}

int main(int argc,char**argv) {
    if (argc<3 || argc>5) {std::cerr<<"usage: reduce input.bin output_stem [light_triangles [light_pixels_per_triangle]] | --fittings/--outfit/--engine/--exhaust input.bin output.idx\n";return 2;}
    try {
        const std::string mode = argv[1];
        if (argc == 4 && (mode == "--fittings" || mode == "--outfit" || mode == "--engine" || mode == "--exhaust")) {
            reduce_indices(argv[2], argv[3], mode);
            return 0;
        }
        const size_t light_budget = argc>=4 ? std::stoul(argv[3]) : 1500;
        const float light_coverage = argc==5 ? std::stof(argv[4]) : 0.f;
        if (light_budget<100 || light_budget>4400) throw std::runtime_error("invalid light tier budget");
        cook(argv[1],argv[2],light_budget,light_coverage);
    }
    catch(const std::exception& e) {std::cerr<<e.what()<<"\n";return 1;}
}
