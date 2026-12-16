#include "airborne.hpp"
#include "stik_view.hpp"
#include "incidents.hpp"
#include "contact.hpp"
#include <memory>

#include <bit>
#include <charconv>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <string_view>
#include <type_traits>

#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
#include "live.hpp"
#include "recording.hpp"
#endif

namespace {
using stik::Transfer;
using shadows::stik::ViewEdit;
template<class T>
bool number(std::istream &row, T &out) {
	std::string token;
	if (!(row >> token)) return false;
	if constexpr (std::is_floating_point_v<T>) {
		std::istringstream value(token);
		value.imbue(std::locale::classic());
		return (value >> out) && value.eof() && std::isfinite(out);
	} else {
		auto end = token.data() + token.size();
		const auto result = std::from_chars(token.data(), end, out);
		return result.ec == std::errc{} && result.ptr == end;
	}
}

bool end(std::istream &row) {
	row >> std::ws;
	return row.eof();
}

struct Stream {
	const bool runway, soft, club;
	stik::Airborne owner;
	std::unique_ptr<stik::Incidents> incidents;
	Stream(bool flat, stik::Launch launch, bool flexible, bool band)
		: runway(flat), soft(flexible), club(launch==stik::Launch::club), owner(flat, launch, flexible, band) {}
	uint64_t sequence = 0, run = 1, branch = 1, operation = 1;

	bool live = false, telemetry_ok = true, view = false, replay = false;
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
	stik::Timeline timing;
#endif
	uint64_t pilot_id = 0;
	stik::Inputs held{};
	bool keyboard = false;
	Transfer policy = Transfer::withdraw;
	bool struck_in_branch = false;
	bool window_input = false;
	unsigned held_keys = 0;
	stik::Inputs sticks{};

	void center() {
		sticks = {0.,0.,0.,owner.snapshot().inputs[3]};
		held_keys = 0;
	}
	double phase = 0, saved_phase = 0;
	std::array<double,3> spin{}, saved_spin{};
	std::string partial, pending_strike, deferred;
	bool deferredSample = false;
	// Visual updates never commit a solver operation. Keep the original
	// endpoint so a skipped release (even the first) needs no predecessor.
	struct ReleaseClock {
		unsigned frame{}, slots{};
	} saved_release;
	struct Aftermath {
		uint64_t input{};
		ReleaseClock clock;
		std::string header, key, endpoint;
	} aftermath;

	bool advancing() const {
		return aftermath.input && aftermath.clock.frame < shadows::impact::lastMotionFrame &&
			!owner.is_paused();
	}

	void send_visual(uint64_t id, ViewEdit edit = ViewEdit::Default, bool moving = false) {
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
		// Wreck motion, restore and paused redraw can publish the same
		// physics operation. Preserve each visual time before coalescing.
		if (timing.enabled)
			timing.mark(id, run, branch, operation, owner.snapshot().tick, false, false, aftermath.clock.frame);
#endif
		std::string suffix;
		if (edit!=ViewEdit::Default) suffix = std::string(":")+char(edit);
		send(aftermath.header+std::to_string(id)+aftermath.key+
			std::to_string(aftermath.clock.frame)+suffix+aftermath.endpoint, false, moving);
	}

	bool visual_slot() {
		static_assert(240%shadows::impact::visualHz==0);
		if (!advancing()) return false;
		const auto id = aftermath.input;
		const bool due = ++aftermath.clock.slots==240/shadows::impact::visualHz;
		// Replay also needs the half-frame if a checkpoint intervenes.
		if (incidents) incidents->outcome(id,nullptr,"visual",due ? "present" : "wait");
		if (due) {
			aftermath.clock.slots = 0;
			++aftermath.clock.frame;
			send_visual(id, ViewEdit::Default, true);
		}
		return true;
	}

	// In clocked view mode even stderr can be a stalled pipe. Retain only the
	// last four refusals and report them after the session clock stops.
	std::array<std::string,4> refusals;
	size_t refused = 0;

	long line_limit() const { return view ? 512 : 1600; }

	void send(const std::string &line, bool strike = false, bool sample = false) {
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
		if (live) {
			if (strike) {
				// The last intact pose is obsolete. Keep this full replacement
				// ahead of any later pose or terminal hold in the same branch.
				deferred.clear();
				pending_strike = line;
			} else {
				deferred = line;
				deferredSample = sample;
			}
			stik::flush_live(*this);
			return;
		}
#else
		(void)strike;
#endif
		std::cout << line << std::flush;
	}

	void receipt(uint64_t id, bool accepted, bool publish, const char *reason = "invalid",
			const char *kind = "initialize", const std::string *request = nullptr, bool pending = false) {
		const auto action = std::string_view(kind);
		if (publish && (action=="reset" || action=="restore")) struck_in_branch = false;
		if (publish && action=="strike") struck_in_branch = true;
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
		if (timing.enabled && publish)
			timing.mark(id, run, branch, operation, owner.snapshot().tick, false, std::string_view(kind) == "step");
#endif
		if (incidents) {
			if (publish) incidents->observe(id,run,branch,operation,kind,owner.snapshot());
			const char *source = action=="initialize" ? "initialize" : action=="strike" ? "strike" : "held";
			incidents->outcome(id,request,source,!accepted ? reason : publish ? "commit" : "accepted",pending);
		}
		std::ostringstream row;
		row << std::setprecision(17);
		if (view && publish) {
			aftermath = {};
			if (std::string_view(kind) == "reset" || std::string_view(kind) == "restore")
				pending_strike.clear();
			const auto state = owner.snapshot();
			const bool band = !owner.weather_digest().empty();
			const bool transfer = policy!=Transfer::withdraw && state.guard!=stik::Step::accepted;
			const bool articulated = transfer && policy==Transfer::articulated;
			const bool displayed = articulated || (transfer && policy==Transfer::crossing);
			const bool breakup = displayed || (transfer && policy==Transfer::breakup);
			const bool resume_pose = policy==Transfer::articulated && action=="restore" && !transfer;
			const char *header = resume_pose ? (band ? "STIKW2" : club ? "STIKL2" : soft ? "STIKS2" : "STIKG2") :
				articulated ? (band ? "STIKDC" : soft ? "STIKDB" : "STIKDA") :
				displayed ? (band ? "STIKD9" : soft ? "STIKD8" : "STIKD7") :
				breakup ? (band ? "STIKD6" : soft ? "STIKD5" : "STIKD4") :
				transfer ? (band ? "STIKX3" : soft ? "STIKX2" : "STIKX1") :
				state.guard != stik::Step::accepted ? (band ? "STIKH3" : soft ? "STIKH2" : "STIKH1") :
				band ? "STIKW1" : club ? "STIKL1" : soft ? "STIKS1" : runway ? "STIKG1" : "STIKA1";
			row << header << ' ' << id << ' ' << run << ' ' << branch << ' ' << operation << ' '
				<< state.tick << ' ' << kind;
			if (!transfer && state.guard != stik::Step::accepted) {
				const auto &s = state.body;
				row << (state.guard == stik::Step::gear_limit ? " gear_limit " : " hull_contact ")
					<< state.point << ' ' << std::sqrt(s[3]*s[3]+s[4]*s[4]+s[5]*s[5])
					<< ' ' << (s[2]-state.previous[2])/(1.0/240);
				if (soft) row << ' ' << state.strike_tick;
				row << '\n';
				send(row.str());
				return;
			}
			// A single atomic POSIX write must fit even a 512-byte pipe.
			// Keep the identity readable and encode the 23 or 25 runway scalars
			// as fixed-width, most-significant-digit-first binary64 words.
			std::array<double,shadows::impact::classifiedWords(true)> values;
			size_t count = 0;
			const bool packed = !transfer && (live || replay) && runway;
			if (packed) row << " @" << std::hex << std::setfill('0');
			auto scalar = [&](double value) {
				if (transfer) values.at(count++) = value;
				else if (packed) row << std::setw(16) << std::bit_cast<uint64_t>(value);
				else row << ' ' << value;
			};
			for (int index : {0,1,2,6,7,8,9}) scalar(state.body[index]);
			stik::contact::Report hit;
			if (breakup) hit = stik::contact::describe(state,owner.installed());
			if (displayed) {
				for (double value : hit.display.position) scalar(value);
				for (double value : hit.display.attitude) scalar(value);
				scalar(hit.display.fraction);
			} else {
				for (double angle : owner.angles()) scalar(angle);
				scalar(state.inputs[3]);
				scalar(owner.steering());
			}
			scalar(phase);
			if (!articulated) for (double value : owner.model_cg()) scalar(value);
			if (runway) {
				if (!displayed) for (double value : spin) scalar(value);
				if (!articulated) for (double value : state.travel) scalar(value);
				if (band) for (double value : owner.north_wind()) scalar(value);
				if (transfer) {
					for (int index : {3,4,5,10,11,12}) scalar(state.body[index]);
					scalar((state.body[2]-state.previous[2])/(1.0/240));
					// Restoring a checkpoint installs its census at cursor zero.
					const unsigned fragments = state.strike_tick ? 1 : 3;
					const unsigned cursor = action=="restore" ? 0 : std::popcount(fragments)+struck_in_branch;
					if (breakup) {
						hit.cursor = cursor;
						scalar(hit.north);
						scalar(hit.east);
						scalar(hit.massKg);
						scalar(hit.normalJ);
						auto payload = shadows::impact::pack({values.data(),count});
						std::string installation;
						if (articulated) {
							const auto angles = owner.angles();
							const shadows::impact::Articulation pose{
								float(angles[0]),float(angles[1]),float(angles[2]),float(angles[3]),
								float(state.inputs[3]),float(owner.steering()),
								float(spin[0]),float(spin[1]),float(spin[2]),
								float(state.travel[0]),float(state.travel[1]),float(state.travel[2])};
							payload = shadows::impact::packValues<float>(pose)+payload;
							installation = shadows::impact::pack(owner.model_cg());
						}
						std::ostringstream endpoint;
						endpoint << ' ' << hit.code() << ' ' << std::hex << state.strike_tick
							<< " @" << payload;
						if (displayed) endpoint << ' ' << shadows::impact::displayTag(header[5],run,branch,
							operation,state.tick,kind[0],hit.code(),state.strike_tick,installation+payload);
						endpoint << '\n';
						std::ostringstream key;
						key << ' ' << run << ' ' << branch
							<< ' ' << operation << ' ' << state.tick << ' ' << kind[0];
						const auto clock = action=="restore" ? saved_release : ReleaseClock{};
						aftermath = {id,clock,std::string("STIKV")+header[5]+" ",key.str(),endpoint.str()};
						if (clock.frame) {
							send_visual(id);
							return;
						}
						row << endpoint.str();
						send(row.str());
						return;
					} else {
						row << (state.guard==stik::Step::gear_limit ? " gear_limit " : " hull_contact ")
							<< state.point << ' ' << fragments << ' ' << cursor;
					}
					row << " @" << shadows::impact::pack({values.data(),count});
				}
				if (soft) row << std::dec << ' ' << state.strike_tick;
				if (band && !id) row << ' ' << owner.weather_digest() << " 0 240";
			}
			row << '\n';
			send(row.str(), action=="strike", action=="step" && !transfer);
			return;
		}
		row << id << (accepted ? " accepted " : " refused ") << run << ' ' << branch << ' ' << operation;
		if (!accepted) row << ' ' << reason;
		if (publish) {
			const auto state = owner.snapshot();
			row << (std::string_view(kind) == "strike" ? " strike " : " pose ") << state.tick;
			auto emit = [&row](const auto &values) {
				for (auto value : values) row << ' ' << value;
			};
			emit(state.inputs);
			emit(state.previous);
			emit(state.body);
			emit(state.aux);
			emit(state.wheels);
			emit(state.loads);
			emit(owner.angles());
		}
		row << '\n';
		if (view && live) {
			if (!accepted) {
				refusals[refused++ % refusals.size()] = row.str();
			}
		} else if (view) std::cerr << row.str();
		else send(row.str());
	}

	void fly(uint64_t id, const stik::Inputs &command, unsigned keys = 0, const std::string *request = nullptr) {
		auto candidate = sticks;
		const auto axes = keyboard ? owner.keyboard().sample(keys,candidate) : command;
		const auto before = owner.snapshot().wheels;
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
		if (timing.enabled) timing.before_step = timing.now_ns();
#endif
		auto refuse = [&](const char *reason) { receipt(id, false, false, reason, "step", request); };
		switch (owner.step(axes, [this,id] {
			++operation;
			receipt(id, true, true, "", "strike");
		})) {
			case stik::Step::accepted: {
				sticks = candidate;
				held_keys = keys;
				held = axes;
				pilot_id = id;
				++operation;
				// The stopping step commits before the guard refuses further input.
				// Main freezes the propeller on this step. Wheel observations still
				// integrate accepted speeds through contact, even on a stalled pipe.
				const auto state = owner.snapshot();
				if (policy!=Transfer::articulated || state.guard==stik::Step::accepted)
					phase = std::fmod(phase + 2*std::numbers::pi*(state.aux[0]/60.0)*(1.0/240),
						2*std::numbers::pi);
				if (runway) for (size_t i = 0; i < spin.size(); ++i)
					spin[i] = std::fmod(spin[i] - .5*(before[i]+state.wheels[i])*(1.0/240)/owner.radius(i),
						2*std::numbers::pi);
				receipt(id, true, true, "", "step", request);
				return;
			}
			case stik::Step::invalid_input: refuse("invalid"); return;
			case stik::Step::held: refuse("paused"); break;
			case stik::Step::low_altitude: refuse("low_altitude"); break;
			case stik::Step::hull_contact: refuse("hull_contact"); break;
			case stik::Step::gear_limit: refuse("gear_limit"); break;
			case stik::Step::fault: refuse("fault"); break;
		}
		pilot_id = 0;
	}

	bool consume(const std::string &line, bool recorded_pending = false) {
		std::istringstream row(line);
		uint64_t id = 0;
		std::string kind;
		bool accepted = false;
		bool publish = false;
		const char *reason = "invalid";
		const bool valid = number(row,id) && id==sequence+1 && id>0 && row>>kind;
		ViewEdit edit = ViewEdit::Default;
		bool redraw = valid && kind=="redraw" && view;
		if (redraw && !end(row)) {
			std::string option;
			redraw = false;
			if ((row >> option) && end(row)) {
				for (auto choice : {ViewEdit::Wide,ViewEdit::High,ViewEdit::WideHigh})
					if (option==name(choice)) { edit = choice; redraw = true; }
			}
		}
		if (recorded_pending && (!replay || !redraw)) return false;
		bool pending = false;
		if (valid) {
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
			if (timing.enabled) timing.mark(id, run, branch, operation, owner.snapshot().tick, true);
#endif
			sequence = id;
			if (keyboard && kind == "keys") {
				unsigned keys = 0;
				if (number(row, keys) && keys <= 255 && end(row)) {
					fly(id, {}, keys, &line);
					return true;
				}
			} else if (!keyboard && kind == "step") {
				stik::Inputs axes{};
				if (number(row, axes[0]) && number(row, axes[1]) && number(row, axes[2]) &&
						number(row, axes[3]) && end(row)) {
					fly(id, axes, 0, &line);
					return true;
				}
			} else if (redraw) {
				// An incomplete handoff must never be replaced by a reference
				// to the very pose the reader has yet to receive.
				pending = recorded_pending || !partial.empty() || !deferred.empty() || !pending_strike.empty();
				if (owner.can_redraw(policy!=Transfer::withdraw) && !pending && telemetry_ok) {
					std::ostringstream display;
					display << (edit==ViewEdit::Default ? "STIKR1 " : "STIKR2 ") << id << ' ' << run
						<< ' ' << branch << ' ' << operation << ' ' << owner.snapshot().tick;
					if (edit!=ViewEdit::Default) display << ' ' << char(edit);
					display << '\n';
					if (incidents) incidents->outcome(id,&line,"command","redraw");
					// A replay consumer may have missed the last visual update.
					if (aftermath.clock.frame) send_visual(id,edit);
					else send(display.str());
					return true;
				}
				reason = "redraw_unavailable";
			} else if (kind == "save" && end(row)) {
				owner.save();
				saved_release = aftermath.clock;
				saved_phase = phase;
				saved_spin = spin;
				accepted = true;
			} else if ((kind == "pause" || kind == "resume") && end(row)) {
				owner.pause(kind == "pause");
				if (kind=="resume" && aftermath.input) aftermath.input = id;
				accepted = true;
			} else if (kind == "restore" && end(row)) {
				publish = accepted = owner.restore();
				if (accepted) {
					++branch;
					center(); // FlightSession.hand_control_to_pilot keeps recorded throttle.
				}
			} else if (kind == "reset" && end(row)) {
				owner.reset();
				center();
				++run;
				branch = 1;
				publish = accepted = true;
			}
		}
		if (accepted && (publish || kind == "pause")) pilot_id = 0;
		// A pause makes the latest sample the required base for a redraw.
		// Let the next slot flush it even if a previous pose is still queued.
		if (accepted && kind=="pause") deferredSample = false;
		if (publish) {
			++operation;
			const bool resume_pose = kind=="restore" && policy==Transfer::articulated;
			phase = resume_pose ? saved_phase : 0;
			spin = resume_pose ? saved_spin : std::array<double,3>{};
		}
		receipt(id, accepted, publish, reason, kind.c_str(), &line, pending);
		return true;
	}
};
} // namespace

int main(int argc, char **argv) {
	const std::string_view profile = argc > 1 ? argv[1] : "";
	const bool band = profile == "--final-east" || profile == "--final-west";
	const bool club = profile == "--club";
	// The long trace is emitted only after clock shutdown. Avoid a write
	// and flush for each scalar of a multi-minute solver history.
	if (club) {
		std::ios::sync_with_stdio(false);
		std::cerr << std::nounitbuf;
	}
	const bool soft = club || band || profile == "--soft" || profile == "--soft-east" || profile == "--soft-west";
	const auto launch = club ? stik::Launch::club :
		profile == "--runway-east" || profile == "--soft-east" || profile == "--final-east" ?
		stik::Launch::east : profile == "--runway-west" || profile == "--soft-west" || profile == "--final-west" ?
		stik::Launch::west : stik::Launch::north;
	const bool runway = soft || profile == "--runway" || launch != stik::Launch::north;
	if (runway) { --argc; ++argv; }
	Stream session(runway, launch, soft, band);
	if (argc > 1 && std::string_view(argv[1]) == "--keyboard") {
		--argc;
		++argv;
		session.keyboard = true;
		session.center();
	}
	const std::string_view option = argc>1 ? argv[1] : "";
	if (option=="--impact" || option=="--breakup" || option=="--crossing" || option=="--articulated") {
		if (!runway || argc<3) return 2;
		session.policy = option=="--impact" ? Transfer::impact :
			option=="--breakup" ? Transfer::breakup :
			option=="--crossing" ? Transfer::crossing : Transfer::articulated;
		--argc;
		++argv;
	}
	const char *recording = nullptr;
	const bool journal_only = argc>1 && std::string_view(argv[1])=="--journal-only";
	const bool audit = argc>1 && std::string_view(argv[1])=="--incidents";
	if (journal_only || (argc>1 && std::string_view(argv[1])=="--journal")) {
		if (!runway || argc!=4) return 2;
		const std::string_view mode = argv[3];
		if (journal_only && mode!="--pilot-view") return 2;
		if (mode!="--timed-view" && !(session.keyboard && mode=="--pilot-view")) return 2;
		recording = argv[2];
		argc -= 2;
		argv += 2;
	} else if (audit) {
		if (!runway || argc!=3 || std::string_view(argv[2])=="--live") return 2;
		--argc;
		++argv;
	}
	if (recording || audit) {
		try {
			session.incidents = std::make_unique<stik::Incidents>(session.policy,
				session.keyboard,profile,session.owner.weather_digest());
		} catch (const std::exception &error) {
			std::cerr << "cannot initialize Stik history: " << error.what() << '\n';
			return 1;
		}
	}
	if (band && !journal_only)
		std::cerr << "profile=" << profile << " weather_v3=" << session.owner.weather_digest() << " epoch_s=0\n";
	if (argc > 2) return 2;
	const std::string_view mode = argc == 2 ? argv[1] : "";
	if (session.policy!=Transfer::withdraw && (mode.empty() || mode=="--live")) return 2;
	session.replay = mode == "--replay-view";
	if (session.replay && !session.incidents) return 2;
	session.view = mode == "--view" || mode == "--live-view" || session.replay;
	if (argc == 2 && mode != "--view" && !session.replay) {
#if defined(__unix__) || defined(__APPLE__) || defined(_WIN32)
		session.window_input = session.keyboard && mode == "--pilot-view";
		if (session.window_input) session.view = true;
		if (mode == "--live" || mode == "--live-view" || mode == "--timed-view" || session.window_input) {
			if (mode == "--timed-view" || (session.window_input && session.incidents && !journal_only)) {
				session.view = true;
				session.timing.start(stik::Incidents::decision_limit(profile));
			}
			session.live = true;
			stik::Recording recorder;
			if (recording && !recorder.start(recording,*session.incidents)) {
				std::cerr << "cannot create Stik journal\n";
				return 1;
			}
			int status = stik::live_loop(session);
			if (!recorder.finish()) {
				std::cerr << "incomplete Stik journal\n";
				return 1;
			}
			// A pilot journal alone must not depend on draining an inherited
			// diagnostics pipe. Keep the same history limits and failure status.
			if (journal_only) return session.incidents->complete(std::cerr) ? status : 1;
			if (!session.incidents && session.refused > session.refusals.size())
				std::cerr << "incomplete Stik refusal diagnostics\n";
			for (size_t i = 0; i < session.refusals.size(); ++i)
				std::cerr << session.refusals[(session.refused+i) % session.refusals.size()];
			if (session.timing.enabled && !session.timing.report(std::cerr)) return 1;
			if (!status && session.incidents && !session.incidents->report(std::cerr)) return 1;
			return status;
		}
#endif
		return 2;
	}
	session.receipt(0, true, true);
	for (std::string line; std::getline(std::cin, line);) {
		if (!line.empty() && line.back()=='\r') line.pop_back();
		// Replay only the adapter's decisions. The owner must regenerate
		// strikes, terminal guards, accepted keys and every resulting pose.
		if (!session.replay) session.consume(line);
		else if (line=="V") {
			if (!session.visual_slot()) return 2;
		} else if (line=="H" && session.pilot_id)
			session.fly(session.pilot_id, session.held, session.held_keys);
		else if ((line.starts_with("C") || line.starts_with("B")) && line.size()<=257) {
			if (!session.consume(line.substr(1),line[0]=='B')) return 2;
		} else return 2;
		if (!std::cout) return 1;
	}
	if (std::cin.bad() || !std::cout) return 1;
	return session.incidents && !session.incidents->report(std::cerr) ? 1 : 0;
}
