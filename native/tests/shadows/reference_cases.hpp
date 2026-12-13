#pragma once
// Binary64 controls for the reviewed M02–M05 and M09–M17 inputs. No device dependencies.
#include <algorithm>
#include <array>
#include <cmath>
#include <complex>
#include <iostream>
#include <numbers>
#include <numeric>
#include <span>
#include <stdexcept>
#include <string_view>
#include <vector>

namespace shadows::reference {
using Values = std::span<const double>;
constexpr double pi = std::numbers::pi, degrees = pi/180;

inline int count(double x, int limit = 10000) {
    if (!(x >= 1 && x <= limit && x == std::floor(x))) throw std::runtime_error("invalid reference count");
    return int(x);
}

inline double disc(double x) {
    x = std::clamp(x, -1., 1.);
    return .5 + (std::asin(x)+x*std::sqrt(1-x*x))/pi;
}

inline void perspective(Values v) {
    const double nearZ = v[0], farZ = v[1], k = std::tan(v[2]*degrees/2)*std::hypot(1.,v[3]);
    auto radius = [&](double c) {
        return std::max(std::hypot(nearZ-c, k*nearZ), std::hypot(farZ-c, k*farZ));
    };
    const double mid = (nearZ+farZ)/2, center = std::min(farZ,mid*(1+k*k));
    std::cout << center << ' ' << radius(center) << ' ' << radius(mid) << ' ' << radius(center)/radius(mid);
}

inline void footprint(Values v) {
    const double d = v[1]/std::sin(v[0]*degrees), r = d*std::tan(v[2]*degrees/2);
    const double usable = v[4]-2*v[5]-1, pitch = 2*v[3]/usable, padded = 2*(v[3]+r)/usable;
    std::cout << d << ' ' << r << ' ' << pitch << ' ' << padded << ' ' << padded/pitch
              << ' ' << disc((v[3]-v[6])/r);
}

inline void strip(Values v) {
    const double a = v[0]*degrees, k = std::tan(v[2]*degrees/2), d = v[1]/std::sin(a);
    const double r = d*k, mk = k/std::tan(a);
    if (mk >= 1 || r/(1-mk) >= v[3]) throw std::runtime_error("strip does not cover chord");
    const double visibility = 1-disc(1/(1+mk));
    // The centered mean-depth disc just fits the horizontal extent.
    const double meanVisibility = 2*(1-disc(r/(d*k)));
    std::cout << d << ' ' << r << ' ' << -r/(1+mk) << ' ' << r/(1-mk) << ' ' << meanVisibility << ' '
              << visibility << ' ' << visibility/std::pow(1+k*k,1.5);
}

inline void cone(Values v) {
    const double a = v[0]*degrees, c = std::cos(a), s = std::sin(a);
    for (int i : {2,4}) {
        const double t = v[i], rho = v[i+1];
        std::cout << (t*c+rho*s <= 0 ? std::hypot(t,rho) : std::max(0.,rho*c-t*s)) << ' ';
    }
    std::cout << v[1]+(v[2]+v[1])*std::tan(a);
}

inline void halves(Values v) {
    const double a = v[0]*degrees, s = std::sin(a);
    const double tangent = (a-s*std::cos(a))/(pi*s*s);
    for (int sign : {1,-1})
        for (double angle : v.subspan(1)) std::cout << .5+sign*tangent/std::tan(angle*degrees) << ' ';
    std::cout << tangent;
}

inline void lobes(Values v) {
    const double delta = 2*std::pow(std::sin(v[0]*degrees/2),2);
    for (double p : v.subspan(1,2))
        std::cout << std::expm1((p+2)*std::log1p(-delta/2))/std::expm1((p+2)*std::log1p(-delta)) << ' ';
    const auto weights = v.subspan(3,4), factors = v.subspan(7,4);
    const double energy = std::inner_product(weights.begin(),weights.end(),factors.begin(),0.);
    double bound = 0;
    if (energy > 0)
        for (int i=0; i<4; ++i) bound += weights[i]*std::abs(factors[i]/energy-1)/2;
    std::cout << bound << ' ' << 1920*1080*2*2;
}

inline void lunar(Values v) {
    const auto knots = v.subspan(7,9), red = v.subspan(16,9), blue = v.subspan(25,9);
    auto luminance = [&](double d) {
        if (d >= v[2]) return 1.;
        const double u = std::min(1.,d/v[1]);
        const auto j = std::clamp<std::ptrdiff_t>(std::lower_bound(knots.begin(),knots.end(),u)-knots.begin(),1,8);
        const double t = (u-knots[j-1])/(knots[j]-knots[j-1]);
        const double a = std::lerp(red[j-1],red[j],t), b = std::lerp(blue[j-1],blue[j],t);
        const double floor = disc(2*(d-v[1])/(v[2]-v[1])-1);
        double light = 0;
        for (int i=0; i<3; ++i) light += v[37+i]*std::max(floor,std::pow(10.,b+v[34+i]*(a-b)));
        return light;
    };
    for (int grid : {3,5}) {
        const int rings = count(v[grid],512), spokes = count(v[grid+1],1024);
        double area = 0, light = 0, bright = 0;
        for (int i=0; i<rings; ++i) {
            const double r = (i+.5)/rings;
            for (int j=0; j<spokes; ++j) {
                const double c = std::cos(2*pi*(j+.5)/spokes);
                const double value = r*luminance(std::sqrt(v[0]*v[0]+r*r+2*v[0]*r*c));
                area += r;
                light += value;
                if (c > 0) bright += value;
            }
        }
        std::cout << light/area << ' ' << bright/light << ' ' << 1-bright/light << ' ';
    }
}

inline void occupancy(Values v) {
    if (!(v[0] > 0 && std::abs(v[1]*v[2]-2*pi) < 1e-12 && std::abs(v[5]) < 1))
        throw std::runtime_error("invalid shutter path");
    const int segments = count(v[6]);
    std::array<double,2> exact{}, linear{};
    for (int i=0; i<2; ++i) {
        auto time = [&](double q) { return q+(1-2*i)*v[5]*(1-std::cos(2*pi*q))/(2*pi); };
        exact[i] = time(v[4])-time(v[3]);
        double start = 0;
        for (int j=1; j<=segments; ++j) {
            double lo = 0, hi = 1;
            for (int n=0; n<64; ++n) {
                const double mid = (lo+hi)/2;
                if (time(mid) < double(j)/segments) lo = mid;
                else hi = mid;
            }
            const double end = (lo+hi)/2;
            const double overlap = std::max(0.,std::min(end,v[4])-std::max(start,v[3]));
            linear[i] += overlap/((end-start)*segments);
            start = end;
        }
    }
    for (auto x : exact) std::cout << x << ' ';
    for (auto x : linear) std::cout << x << ' ';
    for (int n : {64,256,1024}) {
        int hits = 0;
        for (int i=0; i<n; ++i) hits += (i+.5)/n >= v[3] && (i+.5)/n < v[4];
        std::cout << double(hits)/n << ' ';
    }
    std::cout << std::abs(exact[0]-exact[1])/2;
}

inline void beat(Values v) {
    const double rate = v[0]*v[1]/60, duty = v[6];
    const int frames = count(v[3]);
    const auto prefix = [duty](double x) { return duty*std::floor(x)+std::min(duty,x-std::floor(x)); };
    for (double shutter : v.subspan(4,2)) {
        const double h = rate*shutter;
        double mean = 0, lo = 1, hi = 0;
        std::complex<double> harmonic{};
        for (int i=0; i<frames; ++i) {
            const double x = i*rate/v[2];
            const double value = (prefix(x+h)-prefix(x))/h;
            mean += value/frames;
            lo = std::min(lo,value);
            hi = std::max(hi,value);
            harmonic += value*std::polar(1.,-2*pi*i/frames);
        }
        std::cout << mean << ' ' << lo << ' ' << hi << ' ' << 2*std::abs(harmonic)/frames << ' ';
    }
}

inline void allocation(Values v) {
    const auto world = v.subspan(15,3), actor = v.subspan(18,3);
    auto loss = [&](Values sizes) {
        double worst = 0;
        for (int i=0; i<4; ++i) {
            const double a = v[5+i]*v[9+i]/v[13];
            if (a != v[1+i]) throw std::runtime_error("inconsistent sensitivity");
            worst = std::max(worst,a/(sizes[i]-2*v[14]-1));
        }
        return worst;
    };
    auto memory = [](Values sizes) {
        return 2*std::inner_product(sizes.begin(),sizes.end(),sizes.begin(),0.)/(1024*1024);
    };
    int total = 0, feasible = 0;
    double best = INFINITY;
    std::array<double,4> winner{};
    for (double a : world) for (double b : world) for (double c : world) for (double d : actor) {
        const std::array sizes{a,b,c,d};
        ++total;
        if (memory(sizes) > v[0]) continue;
        ++feasible;
        if (loss(sizes) < best) {
            winner = sizes;
            best = loss(sizes);
        }
    }
    std::cout << total << ' ' << feasible << ' ';
    for (auto side : winner) std::cout << side << ' ';
    const double padded = std::max({winner[0],winner[1],winner[2]});
    std::cout << loss(v.subspan(21,4)) << ' ' << best << ' '
              << memory(std::array{padded,padded,padded,winner[3]});
}

inline double percentile(std::vector<double> series, unsigned percent) {
    if (series.empty() || percent < 1 || percent > 100) throw std::runtime_error("invalid series");
    const auto rank = (percent*series.size()+99)/100-1;
    std::nth_element(series.begin(),series.begin()+rank,series.end());
    return series[rank];
}

inline void tails(Values v) {
    const int frames = count(v[0]);
    std::size_t index = 1;
    auto expand = [&]() {
        std::vector<double> data;
        while (int(data.size()) < frames) {
            if (index+1 >= v.size()-5) throw std::runtime_error("missing frame runs");
            const int n = count(v[index],frames-int(data.size()));
            data.insert(data.end(),n,v[index+1]);
            index += 2;
        }
        return data;
    };
    for (int run=0; run<3; ++run) {
        auto a = expand(), b = expand();
        const double sign = run < 2 ? -1 : 1;
        const double separate = percentile(b,95)+sign*percentile(a,95);
        for (int i=0; i<frames; ++i) b[i] += sign*a[i];
        std::cout << separate << ' ' << percentile(b,95) << ' ';
    }
    if (index != v.size()-5) throw std::runtime_error("extra frame runs");
    const int size = count(v[index+2]);
    for (auto stalls : v.subspan(index,2)) {
        std::vector<double> data(size,v[index+4]);
        std::fill_n(data.begin(),count(stalls,size),v[index+3]);
        std::cout << percentile(data,99) << ' ';
    }
}

// Propagate only paths that have not yet crossed an interim stopping threshold.
inline double rejection(double p, const std::vector<std::pair<int,int>>& looks) {
    std::vector<double> dist(looks.back().first+1);
    dist[0] = 1;
    int n = 0;
    double total = 0;
    for (auto [size,wins] : looks) {
        if (size <= n || wins > size) throw std::runtime_error("invalid stopping schedule");
        while (n < size) {
            ++n;
            for (int i=n; i>0; --i) dist[i] = p*dist[i-1]+(1-p)*dist[i];
            dist[0] *= 1-p;
        }
        total += std::accumulate(dist.begin()+wins,dist.end(),0.);
        std::fill(dist.begin()+wins,dist.end(),0.);
    }
    return total;
}

inline void confirmation(Values v) {
    std::vector<std::pair<int,int>> fixed, interim;
    for (int i=0; i<8; i+=2) fixed.emplace_back(count(v[i],1000),count(v[i+1],1000));
    for (auto n : v.subspan(9)) {
        const auto it = std::find_if(fixed.begin(),fixed.end(),[n](auto pair){ return pair.first == n; });
        if (it == fixed.end()) throw std::runtime_error("missing interim threshold");
        interim.push_back(*it);
    }
    for (double p : {.5,v[8]})
        for (auto threshold : fixed) std::cout << rejection(p,{threshold}) << ' ';
    std::cout << rejection(.5,interim) << ' ' << 1-std::pow(1-rejection(.5,{interim[1]}),10);
}

inline void solid_angle(Values v) {
    const double a = v[0]*degrees/2, k = std::tan(a), delta = 2*std::pow(std::sin(a/2),2);
    const double e = delta/std::cos(a);
    auto cdf = [&](double x) {
        const double s = std::clamp(x/k,-1.,1.), c = std::sqrt(1-s*s);
        return .5+(std::atan2(e*s*c,1+e*s*s)+delta*std::asin(s))/(pi*delta);
    };
    const int extent = count(std::round(v[4]/v[5]));
    if (v[3] != -v[4] || v[5] <= 0 || v[1] <= 0) throw std::runtime_error("invalid crop");
    auto exact = [&](double u) { return cdf((u+v[2])/v[1])-cdf((u-v[2])/v[1]); };
    std::cout << exact(0) << ' ' << exact(v[4]) << ' ';
    for (auto samples : v.subspan(6)) {
        const int n = count(samples,1024);
        std::vector<double> rays(n,0.);
        for (int i=0; i<n/2; ++i) {
            double lo = 0, hi = k;
            for (int step=0; step<64; ++step) {
                const double mid = (lo+hi)/2;
                if (cdf(mid) < 1-(i+.5)/n) lo = mid;
                else hi = mid;
            }
            rays[n-i-1] = (lo+hi)/2 * (v[1]/v[5]);
            rays[i] = -rays[n-i-1];
        }
        double sum = 0, worst = 0;
        int missed = 0;
        for (int i=-extent; i<=extent; ++i) {
            const auto hits = std::count_if(rays.begin(),rays.end(),[&](double x){
                return std::abs(x-i) <= v[2]/v[5];
            });
            if (n == 37 && std::abs(i) == v[2]/v[5] && hits != 2) throw std::runtime_error("closed chord lost");
            const double error = std::abs(double(hits)/n-exact(i*v[5]));
            sum += error;
            worst = std::max(worst,error);
            missed += !hits;
        }
        std::cout << sum/(2*extent+1) << ' ' << worst << ' ' << missed << ' ';
    }
}

inline void evaluate(std::string_view id, Values v) {
    struct Case { std::string_view name; std::size_t size; void (*run)(Values); };
    constexpr Case cases[] = {
        {"M02",4,perspective}, {"M03",7,footprint}, {"M04",4,strip}, {"M05",6,cone},
        {"M09",4,halves}, {"M10",11,lobes}, {"M11",40,lunar}, {"M12",7,occupancy},
        {"M13",7,beat}, {"M14",25,allocation}, {"M15",34,tails}, {"M16",12,confirmation},
        {"M17",11,solid_angle}
    };
    for (const auto& test : cases)
        if (test.name == id && test.size == v.size()) return test.run(v);
    throw std::runtime_error("unknown math case or wrong input size");
}
} // namespace shadows::reference
