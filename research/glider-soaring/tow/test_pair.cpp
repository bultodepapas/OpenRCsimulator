// SG-07/08 contact-free M2a checks. Optional path emits the native parity tape.
#include "pair.hpp"
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>

using namespace tow;

#define CHECK(expr) do { if (!(expr)) { std::cerr << __LINE__ << " failed " #expr "\n"; std::exit(1); } } while (false)

static void near(double a, double b, double tolerance = 1e-12) {
	CHECK(std::abs(a-b) <= tolerance * (1 + std::abs(b)));
}

static void near_vec(const Vec &a, const Vec &b, double tol = 1e-12) {
	for (int i = 0; i < 3; ++i) near(a[i], b[i], tol);
}

static State stretched() {
	State s{};
	s[0] = 10.01;
	s[6] = s[19] = 1;
	return s;
}

static Fixture offset_hooks() {
	Fixture f{};
	f.actors[tug] = {2, {1, 1.3, 1.4}, {0.2, 0, 0}};
	f.actors[glider] = {1, {0.4, 0.5, 0.6}, {0.1, 0, 0}};
	f.damping = 0.4;
	return f;
}

static State rotating() {
	State s{};
	s[0] = 10.05;
	s[6] = s[9] = s[19] = std::sqrt(0.5);
	s[22] = -s[19];
	s[10] = 0.2;
	s[12] = 0.5;
	s[23] = -0.4;
	s[25] = -0.3;
	return s;
}

static Line sample(const Fixture &f, const Frame &frame) {
	Line line;
	State derivative;
	CHECK(evaluate(f, frame.bodies.data(), frame.attached(), line, derivative.data()));
	return line;
}

struct Ledger {
	Vec linear{}, angular{};
	double energy = 0, power = 0;
};

static Ledger ledger(const Fixture &f, const Frame &frame, const Line &line) {
	Ledger sum;
	sum.energy = line.stored + frame.departed_energy;
	for (int i : {tug, glider}) {
		const auto &a = f.actors[i];
		const R *b = frame.bodies.data()+13*i;
		const Vec v = xyz(b+3), w = xyz(b+10);
		const Vec jw{a.inertia[0]*w[0], a.inertia[1]*w[1], a.inertia[2]*w[2]};
		const Vec momentum = scale(nk::q_rotate3(b+6, b+3), a.mass);
		sum.linear = add(sum.linear, momentum);
		sum.angular = add(sum.angular, add(cross(xyz(b), momentum), nk::q_rotate3(b+6, jw.data())));
		sum.energy += 0.5 * (a.mass * dot(v,v) + dot(w,jw));
		const R *l = line.loads[i].data();
		sum.power += dot(v, xyz(l)) + dot(w, xyz(l+3));
		near(q_norm(b+6), 1);
	}
	near(sum.power, -line.tension * line.rate);
	return sum;
}

// Negative control. Exchange the left-boundary force only once per interval
// and integrate the resulting constant relative acceleration exactly.
static double held_force_error(double dt, int intervals) {
	double x = 0.01, v = 0;
	for (int n = 0; n < intervals; ++n) {
		const double acceleration = -200 * std::max(0.0, x);
		x += dt * v + 0.5 * dt * dt * acceleration;
		v += dt * acceleration;
	}
	return std::abs(x - 0.01 * std::cos(std::sqrt(200.0) * dt * intervals));
}

static void oscillator() {
	const double omega = std::sqrt(200.0);
	double previous = 0;
	for (int r : {1, 2, 4, 8}) {
		Fixture f{};
		f.refinement = r;
		Pair pair(f);
		CHECK(pair.reset(stretched(), 1));
		double max_tension = 0;
		for (int n = 0; n <= 24*r; ++n) {
			if (n > 0) CHECK(pair.step({1, 0}) == Result::Committed);
			const auto frame = pair.frame();
			const auto &s = frame.bodies;
			const Line l = sample(f, frame);
			const Ledger sum = ledger(f, frame, l);
			const double e = 0.01*std::cos(omega*n*f.dt());
			const double v = -0.01*omega*std::sin(omega*n*f.dt());
			near(l.extension, e, 2e-9);
			near(l.rate, v, 2e-8);
			near(l.tension, 100*e, 2e-7);
			near(s[0], 5.005 + (10+e)/2, 1e-9);
			near(s[13], 5.005 - (10+e)/2, 1e-9);
			near(s[3], v/2, 1e-8);
			near(s[16], -v/2, 1e-8);
			near_vec(sum.linear, {});
			near(sum.energy, 0.005, 1e-10);
			max_tension = std::max(max_tension, l.tension.v);
		}
		near(max_tension, 1);
		const auto last = sample(f, pair.frame());
		const double error = std::abs(last.extension - 0.01*std::cos(omega*0.1));
		if (previous) CHECK(previous / error > 14 && previous / error < 18);
		const double held_error = held_force_error(f.dt(), 24*r);
		CHECK(error < held_error / 1000);
		previous = error;
		while (sample(f, pair.frame()).tension > 0.0 && pair.frame().tick < 40*r)
			CHECK(pair.step({1, 0}) == Result::Committed);
		const double slack_lag = pair.frame().tick*f.dt() - std::acos(0.0)/omega;
		CHECK(slack_lag >= 0 && slack_lag < f.dt());
		std::cout << "SC-05 subdivisions " << r << " stages " << 96*r
			<< " extension error (m) " << error << " held error (m) " << held_error
			<< " first slack lag (s) " << slack_lag << "\n";
	}
}

static void branches() {
	Fixture f{};
	f.damping = 2;
	Frame frame{stretched()};
	for (double d : {0.0, 9.9, 10.0, 10.01}) {
		frame.bodies[0] = d;
		frame.bodies[3] = 1;
		auto l = sample(f, frame);
		near(l.tension, d > 10 ? 3 : 0);
		if (d > 10) near(ledger(f, frame, l).power + f.stiffness*l.extension*l.rate, -2);
	}
	frame.bodies[3] = -1;
	auto clipped = sample(f, frame);
	near(clipped.tension, 0);
	near(ledger(f, frame, clipped).power + f.stiffness*clipped.extension*clipped.rate, -1);
	near(clipped.stored, 0.005);
	frame.bodies[0] = 9.999;
	frame.bodies[3] = 1;
	Pair pair(f);
	CHECK(pair.reset(frame.bodies, 1));
	CHECK(pair.step({1, 0}) == Result::Committed);
	CHECK(sample(f, pair.frame()).tension > 2.0);
	const Frame before = pair.frame();
	const auto initial = ledger(f, before, sample(f, before));
	CHECK(pair.step({1, 1}) == Result::Committed);
	const Frame after = pair.frame();
	CHECK(!after.attached() && after.released_at == 1);
	near(after.departed_energy, sample(f, before).stored);
	near(ledger(f, after, sample(f, after)).energy, initial.energy);
	for (int offset : {0, 13}) {
		near(before.bodies[offset+3], after.bodies[offset+3]);
		near(after.bodies[offset], before.bodies[offset]+f.dt()*before.bodies[offset+3]);
	}
	for (int tick = 0; tick < 60; ++tick) {
		CHECK(pair.step({1, 1}) == Result::Committed);
		near(sample(f, pair.frame()).tension, 0);
		CHECK(pair.frame().released_at == 1);
	}
}

// SC-06. Free separation for 1 ms, then e'' + 4 e' + 200 e = 0 with
// e = 0 and e' = 1 at engagement. The damping jump crosses an RK interval.
static void engagement() {
	const double t = 0.05 - 0.001;
	const double x = std::exp(-2*t) * std::sin(14*t) / 14;
	const double v = std::exp(-2*t) * std::cos(14*t) - 2*x;
	// T is increasing on this short interval. Reduced mass is 0.5 kg.
	const double peak = 100*x + 2*v;
	const double energy = 0.25 + 0.25*v*v + 50*x*x;
	for (int r : {1, 2, 4, 8}) {
		Fixture f{};
		f.refinement = r;
		f.damping = 2;
		auto initial = stretched();
		initial[0] = 9.999;
		initial[3] = 1;
		Pair pair(f);
		CHECK(pair.reset(initial, 1));
		double first = 0, maximum = 0;
		for (int n = 1; n <= 12*r; ++n) {
			CHECK(pair.step({1, 0}) == Result::Committed);
			const auto line = sample(f, pair.frame());
			if (line.tension > 0.0 && first == 0) first = n*f.dt();
			maximum = std::max(maximum, line.tension.v);
		}
		const auto last = sample(f, pair.frame());
		const double residual = ledger(f, pair.frame(), last).energy - energy;
		std::cout << "SC-06 subdivisions " << r << " engagement lag (s) " << first - 0.001
			<< " peak error (N) " << maximum - peak << " energy error (J) " << residual << "\n";
		CHECK(first >= 0.001 && first - 0.001 <= f.dt());
		CHECK(std::abs(last.extension - x) < 0.06*f.dt());
		CHECK(std::abs(maximum - peak) < 7*f.dt());
		CHECK(std::abs(residual) < 0.5*f.dt());
	}
}

static void rotating_hooks() {
	Fixture f = offset_hooks();
	State raw = rotating();
	for (int j = 6; j < 10; ++j) {
		raw[j] = raw[j]*2.0;
		raw[j+13] = raw[j+13]*0.5;
	}
	const auto before = raw;
	const Line l = sample(f, Frame{raw});
	CHECK(raw == before);
	near_vec(l.hooks[tug].position, {10.05, 0.2, 0});
	near_vec(l.hooks[glider].position, {0, -0.1, 0});
	near_vec(l.hooks[tug].velocity, {-0.1, 0, 0});
	near_vec(l.hooks[glider].velocity, {-0.03, 0, 0});
	const auto &t = l.loads[tug], &g = l.loads[glider];
	near_vec({-t[1], t[0], t[2]}, {-g[1], g[0], -g[2]});
	near(t[5], 0.2*t[1]);
	near(g[5], 0.1*g[1]);
	CHECK(t[5] > 0.0 && g[5] > 0.0);
	double previous = 0;
	for (int r : {1, 2, 4, 8}) {
		f.refinement = r;
		Pair pair(f);
		CHECK(pair.reset(raw, 1));
		const Ledger start = ledger(f, pair.frame(), sample(f, pair.frame()));
		double loss = 0, residual = 0;
		for (int n = 0; n <= 20*r; ++n) {
			if (n) CHECK(pair.step({1, 0}) == Result::Committed);
			const auto frame = pair.frame();
			const auto line = sample(f, frame);
			CHECK(line.tension > 0.0);
			const Ledger now = ledger(f, frame, line);
			near_vec(now.linear, start.linear, 1e-8);
			near_vec(now.angular, start.angular, 1e-8);
			const int weight = (n == 0 || n == 20*r) ? 1 : (n%2 ? 4 : 2);
			loss += weight * f.dt()/3 * f.damping * line.rate * line.rate;
			residual = now.energy + loss - start.energy;
		}
		std::cout << "SC-07 subdivisions " << r << " energy residual (J) " << residual << "\n";
		CHECK(std::abs(residual) < 1e-7);
		if (previous) CHECK(std::abs(residual) < std::abs(previous)/8);
		previous = residual;
	}
}

static bool same(Frame a, Frame b) {
	return a.bodies == b.bodies && a.generation == b.generation && a.tick == b.tick &&
		a.sequence == b.sequence && a.released_at == b.released_at && a.departed_energy == b.departed_energy;
}

struct Reject {
	Phase phase;
	int actor;
	bool valid(Phase p, int i, const R *) const { return i != actor || phase != p; }
	bool publish(Frame) const { CHECK(false); return false; }
};

struct WriterFault : Checks {
	Pair &pair;
	bool publish(Frame copy) const {
		CHECK(same(copy, pair.frame()));
		copy.bodies[0] = NAN;
		CHECK(pair.step({1, 7}) == Result::Held);
		CHECK(!pair.restore(pair.checkpoint()) && !pair.reset(stretched(), 2));
		return false;
	}
};

static void rejection_and_replay() {
	Fixture f{};
	Pair pair(f);
	CHECK(pair.reset(stretched(), 1));
	CHECK(pair.step({1, 0}) == Result::Committed);
	const auto before = pair.frame();
	const auto checkpoint = pair.checkpoint();
	const Input request{1, 7};
	CHECK(pair.step(request) == Result::Committed);
	const auto committed = pair.frame();
	for (int actor : {tug, glider}) {
		for (auto phase : {Phase::Sample, Phase::K1, Phase::K2, Phase::K3, Phase::K4, Phase::Endpoint}) {
			CHECK(pair.restore(checkpoint));
			CHECK(pair.step(request, Reject{phase, actor}) == Result::Rejected);
			CHECK(same(before, pair.frame()));
			CHECK(pair.step(request) == Result::Held);
			CHECK(pair.restore(checkpoint));
			CHECK(pair.step(request) == Result::Committed);
			CHECK(same(committed, pair.frame()));
		}
	}
	CHECK(pair.restore(checkpoint));
	CHECK(pair.step(request, WriterFault{{}, pair}) == Result::AcceptedFault);
	CHECK(same(committed, pair.frame()));
	CHECK(pair.step(request) == Result::Held);
	const auto released = pair.checkpoint();
	for (const Input bad : {Input{2, 7}, Input{1, 6}, Input{1, 7.5}, Input{1, NAN}, Input{1, 0x1p53}}) {
		CHECK(pair.restore(released));
		CHECK(pair.step(bad) == Result::Rejected && same(committed, pair.frame()));
	}
	CHECK(pair.restore(released));
	CHECK(pair.step(request) == Result::Committed);
	CHECK(pair.frame().released_at == before.tick && pair.frame().sequence == 7);
	Pair other(f);
	CHECK(other.reset(stretched(), 1) && !other.restore(checkpoint));
	for (int offset : {0, 13}) {
		State invalid = stretched(), derivative;
		Line line;
		for (double x : {0.0, 1e-15, std::numeric_limits<double>::quiet_NaN()}) {
			invalid[offset+6] = x;
			CHECK(!evaluate(f, invalid.data(), true, line, derivative.data()));
			CHECK(!pair.reset(invalid, 2));
		}
	}
	CHECK(pair.reset(stretched(), 2));
	CHECK(!pair.restore(checkpoint));
	f.damping = 1e6;
	CHECK(!admissible(f));
	f = Fixture{};
	f.actors[glider].mass = 0.0001;
	CHECK(!admissible(f));
	f = Fixture{};
	f.stiffness = 1e9;
	CHECK(!admissible(f));
	f = offset_hooks();
	f.actors[tug].inertia[2] = 0;
	CHECK(!admissible(f));
	f = offset_hooks();
	f.actors[tug].hook[0] = NAN;
	CHECK(!admissible(f));
}

static void write_tape(const char *path) {
	std::ofstream file(path);
	file << std::setprecision(17);
	for (int fixture : {0, 1, 2}) {
		const Fixture f = fixture == 2 ? offset_hooks() : Fixture{};
		Pair pair(f);
		CHECK(pair.reset(fixture == 2 ? rotating() : stretched(), 1));
		for (int n = 0; n < 48; ++n) {
			const Input command{1, fixture && n >= 16 ? 1.0 : 0.0};
			const auto before = pair.frame();
			Line l;
			State derivative;
			CHECK(evaluate(f, before.bodies.data(), command.release_sequence == 0, l, derivative.data()));
			CHECK(pair.step(command) == Result::Committed);
			file << fixture << ',' << n << ',' << command.release_sequence;
			for (const auto &loads : l.loads) for (R x : loads) file << ',' << x;
			for (R x : derivative) file << ',' << x;
			for (R x : pair.frame().bodies) file << ',' << x;
			file << ',' << pair.frame().sequence << ',' << pair.frame().released_at << ',' << pair.frame().departed_energy;
			file << '\n';
		}
	}
	file.close();
	CHECK(file.good());
}

int main(int argc, char **argv) {
	oscillator();
	branches();
	engagement();
	rotating_hooks();
	rejection_and_replay();
	if (argc == 2) write_tape(argv[1]);
	std::cout << "PASS " << layout << " native synthetic pair\n";
}
