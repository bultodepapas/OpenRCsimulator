// ONE-4d. Read-only presentation report for the constant-mass Stik.
// HullContact chooses the terminal point. HullCrossing independently
// estimates the first flat-plane crossing anywhere on the airframe.
#pragma once
#include "airborne.hpp"
#include "stik_impact.hpp"

namespace stik::contact {
using namespace shadows::impact;
using Quaternion = std::array<double,4>;

// First increasing zero of the cubic on [0,1]. A near tangent invalidates
// the entire reconstruction, even if another point has a clear crossing.
inline std::optional<double> first_root(std::array<double,4> c) {
	constexpr double epsilon = 0x1p-45;
	double scale = 0;
	for (double v : c) scale = std::max(scale,std::abs(v));
	if (!scale || !std::isfinite(scale)) return {};
	for (double& v : c) v /= scale;
	auto value = [&](double x) { return ((c[3]*x+c[2])*x+c[1])*x+c[0]; };
	std::array<double,3> ends{1,1,1};
	unsigned count = 1;
	auto add = [&](double x) {
		if (x>0 && x<1 && x!=ends[1]) ends[count++] = x;
	};
	const double a = 3*c[3], b = 2*c[2], d = c[1], disc = b*b-4*a*d;
	if (a==0) {
		if (b!=0) add(-d/b);
	} else if (disc>=0) {
		const double q = -.5*(b+(b>=0 ? 1 : -1)*std::sqrt(disc));
		if (!q) add(-b/(2*a));
		else { add(q/a); add(d/q); }
	} else if (std::abs(disc)<=epsilon*(b*b+std::abs(4*a*d))) add(-b/(2*a));
	std::sort(ends.begin(),ends.end());
	double lo = 0;
	if (std::abs(c[0])<=epsilon) return {};
	for (double hi : ends) {
		const double v = value(hi);
		if (hi<1 && std::abs(v)<=epsilon) return {};
		if (v>=0) {
			for (unsigned i=0; i<60; ++i) {
				const double mid = lo+(hi-lo)*.5;
				if (lo==mid || hi==mid) break;
				if (value(mid)>=0) hi = mid;
				else lo = mid;
			}
			return hi;
		}
		lo = hi;
	}
	return -1.; // Clear throughout.
}

inline void crossing(Contact& out, DisplayPose& display, const State& state, const Installation& model) {
	const auto& from = state.previous;
	const auto& to = state.body;
	Quaternion a{}, b{};
	double dot = 0, n0 = 0, n1 = 0, n2 = 0;
	for (unsigned k=0; k<4; ++k) dot += from[k+6]*to[k+6];
	for (unsigned k=0; k<4; ++k) {
		a[k] = from[k+6];
		b[k] = (dot<0 ? -to[k+6] : to[k+6])-a[k];
		n0 += a[k]*a[k];
		n1 += 2*a[k]*b[k];
		n2 += b[k]*b[k];
	}
	// Multiply interpolated point down by the squared nlerp denominator.
	double best = 2;
	unsigned index = 0;
	const double z = from[2], dz = to[2]-z;
	for (unsigned i=0; i<model.hull.size(); i+=3) {
		const double x = model.hull[i], y = model.hull[i+1], h = model.hull[i+2];
		auto down = [&](const Quaternion& q) {
			return 2*(q[1]*q[3]-q[0]*q[2])*x + 2*(q[2]*q[3]+q[0]*q[1])*y +
			       (q[0]*q[0]-q[1]*q[1]-q[2]*q[2]+q[3]*q[3])*h;
		};
		const double mixed = 2*((a[1]*b[3]+b[1]*a[3]-a[0]*b[2]-b[0]*a[2])*x +
			(a[2]*b[3]+b[2]*a[3]+a[0]*b[1]+b[0]*a[1])*y +
			(a[0]*b[0]-a[1]*b[1]-a[2]*b[2]+a[3]*b[3])*h);
		const std::array<double,4> c{z*n0+down(a),z*n1+dz*n0+mixed,z*n2+dz*n1+down(b),dz*n2};
		if (c[0]>=0) return;
		const auto root = first_root(c);
		if (!root) return;
		if (*root>=0 && *root<best-1e-12) { best = *root; index = i; }
	}
	if (best>1) return;
	std::array<nk::R,4> q;
	double norm = 0;
	for (unsigned k=0; k<4; ++k) {
		q[k] = a[k]+b[k]*best;
		norm += q[k].v*q[k].v;
	}
	for (auto& v : q) v = v.v/std::sqrt(norm);
	const auto offset = nk::q_rotate3(q.data(),model.hull.data()+index);
	auto point = [&](unsigned k) { return from[k]+(to[k]-from[k])*best+offset[k].v; };
	if (std::abs(point(2))>1e-10) return;
	out.north = point(0);
	out.east = point(1);
	out.crossing = index/3+1;
	display.fraction = best;
	for (unsigned k=0; k<3; ++k) display.position[k] = from[k]+(to[k]-from[k])*best;
	for (unsigned k=0; k<4; ++k) display.attitude[k] = q[k];
}

inline unsigned grade(double specific) {
	return unsigned(specific>.5)+unsigned(specific>2.5)+unsigned(specific>25)+unsigned(specific>150);
}

struct Report : Contact {
	DisplayPose display;
};

inline Report describe(const State& state, const Installation& model) {
	const bool gear = state.guard==Step::gear_limit;
	if (gear ? state.point>=3 : state.guard!=Step::hull_contact || state.point>=26)
		throw std::invalid_argument("invalid terminal contact");
	Report out;
	std::copy_n(state.body.begin(),3,out.display.position.begin());
	std::copy_n(state.body.begin()+6,4,out.display.attitude.begin());
	out.point = unsigned(state.point)+(gear ? 26 : 0);
	std::array<nk::R,13> s;
	std::copy(state.body.begin(),state.body.end(),s.begin());
	const auto* p = gear ? model.stage.ground.gear.contacts[state.point].position :
		model.hull.data()+3*state.point;
	const nk::Vec3 arm{p[0],p[1],p[2]};
	const auto cg = nk::q_rotate3(s.data()+6,s.data()+3);
	auto velocity = cg;
	out.north = s[0];
	out.east = s[1];
	if (!gear) {
		const auto offset = nk::q_rotate3(s.data()+6,p);
		out.north += offset[0].v;
		out.east += offset[1].v;
		crossing(out,out.display,state,model);
		auto local = nk::cross3({s[10],s[11],s[12]},arm);
		for (unsigned i=0; i<3; ++i) local[i] = s[3+i]+local[i];
		velocity = nk::q_rotate3(s.data()+6,local.data());
		if (model.stage.soft_hull)
			out.rule = SoftRules::depth(s.data(),nk::wheel_rotation(s.data()),arm)>model.rules.crush ?
				Rule::Depth : Rule::Energy;
	}
	// Gear uses CG speed but still has an undeformed reference arm.
	const nk::R inverse[]{s[6],-s[7],-s[8],-s[9]}, up[]{0.,0.,-1.};
	const auto angular = nk::cross3(arm,nk::q_rotate3(inverse,up));
	const auto product = nk::live_hull_inertia_mul(model.stage.inverse,angular);
	const double mass = model.mass_kg;
	const double effective = std::min(mass,1./(1./mass+nk::dot3(angular,product).v));
	const double closing = velocity[2], normal = std::max(0.,closing);
	const double slide = std::sqrt(std::max(0.,nk::dot3(velocity,velocity).v-closing*closing));
	out.ground = surface(out.north,out.east);
	const double transfer = out.ground==Surface::Rough ? .88 : .82;
	const double friction = out.ground==Surface::Runway ? .40 : out.ground==Surface::Mown ? .45 : .55;
	const double energy = .5*effective*(normal*normal);
	out.massKg = mass;
	out.normalJ = energy;
	const double slap = cg[2]>0. ? std::max(0.,.5*mass*cg[2].v*cg[2].v-energy) : 0.;
	const double abrasion = std::min(friction*effective*normal*slide,.5*effective*(slide*slide));
	out.level = std::max({grade(energy*transfer/mass),grade(slap*transfer/mass),
		unsigned(abrasion/mass>=1),out.rule==Rule::Rigid ? 0u : 2u});
	return out;
}
} // namespace stik::contact
