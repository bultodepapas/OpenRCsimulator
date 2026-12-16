#pragma once
#include <algorithm>
#include <array>
#include <vector>

namespace shadows::edges {

// All distances are output pixels along a scan from the light toward the shadow.
// Track the first *connected* reference interval. A detached false positive
// before the interval cannot hide an absent or displaced shadow.
struct Scan {
    int empty=0, unstable=0, stable=0, missing=0, detached=0, split=0;
    int matched=0, unpaired=0, low=0, high=0, widened=0;

    template<class Read>
    void line(int length,Read read,unsigned candidate,unsigned all=15) {
        // Default to agreement at 4, 8, 12 and 13 samples per axis.
        auto ref=[&](int i){return read(i)&all;};
        auto hit=[&](int i){return (read(i)&candidate)!=0;};
        // Include the entire crop, even lines with no reference or an unstable start.
        for (int i=0;i<length;++i) widened+=!ref(i) && hit(i);
        int begin=0;
        while (begin<length && !ref(begin)) ++begin;
        if (begin==length) { ++empty; return; }
        if (ref(begin)!=all) { ++unstable; return; }
        ++stable;
        int end=begin+1;
        while (end<length && ref(end)==all) ++end;
        int first=begin;
        while (first<end && !hit(first)) ++first;
        // A thin band may move by one pixel and lose all overlap. Pair disjoint
        // bands only when both are unique and the reference ends unambiguously.
        if (first==end) {
            first=0;
            while (first<length && !hit(first)) ++first;
            if (first==length) { ++missing; return; }
            int after=first+1;
            while (after<length && hit(after)) ++after;
            for (int i=after;i<length;++i) if (hit(i)) { ++unpaired; return; }
            for (int i=end;i<length;++i) if (ref(i)) { ++unpaired; return; }
        }
        int start=first;
        while (start>0 && hit(start-1)) --start;
        for (int i=0;i<start;++i) if (hit(i)) { ++detached; break; }
        const int delta=start-begin;
        low=matched ? std::min(low,delta) : delta;
        high=matched ? std::max(high,delta) : delta;
        ++matched;
        int tail=first+1;
        while (tail<end && hit(tail)) ++tail;
        while (tail<end && !hit(tail)) ++tail;
        if (tail<end) ++split;
    }
    bool rejected() const { return missing || detached || split || widened || (matched && high>2); }
};

struct Image {
    int width,height,area=0;
    std::vector<unsigned short> pixels;
    Image(int w,int h):width(w),height(h),pixels(w*h){}
    void sample(int x,int y,int ss,int reference,const std::array<int,6>& coverage) {
        auto& mask=pixels[y*width+x];
        if (2*reference>=ss*ss) mask|=ss==4?1:ss==8?2:ss==12?4:8;
        if (ss==12) {
            if ((mask&15)==15) area+=reference;
            for (unsigned i=0;i<coverage.size();++i)
                if (2*coverage[i]>=ss*ss) mask|=16u<<i;
        }
    }
    Scan measure(unsigned grid,bool alongZ,bool noon) const {
        Scan out;
        if (alongZ || noon) {
            for (int x=0;x<width;++x)
                out.line(height,[&](int i){return pixels[(noon?i:height-1-i)*width+x];},16u<<grid);
        } else {
            for (int y=0;y<height;++y)
                out.line(width,[&](int i){return pixels[y*width+width-1-i];},16u<<grid);
        }
        return out;
    }
};
} // namespace shadows::edges
