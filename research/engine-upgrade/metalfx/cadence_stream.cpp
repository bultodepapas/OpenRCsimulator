// DT-MAC-12b. A deterministic CPU workload for the actual patched scheduler.
// No SDK, renderer, presentation or hardware timing. Build via cadence_stream.py.
#include "drivers/metal/openrc_mfx_present_state.h"
#include <algorithm>
#include <cassert>
#ifdef NDEBUG
#error "Enable assertions to execute and validate scheduler operations."
#endif
#include <cstdint>
#include <iostream>
#include <memory>
#include <string>

using namespace OpenRCMetalPresent;

struct Scenario {
    const char *name;
    double hz;
    int64_t thirds_us;
    bool wobble = false;
    int skip_tick = -1;
    int new_epoch_at = -1;
    int no_proof_at = -1;
    bool skip_drawable = false;
};

static void run(Scenario scene, int intervals = 18000) {
    const double p = 1.0 / scene.hz;
    // Prior SDK history is warm. The scheduler still starts unprimed.
    Scheduler scheduler;
    Retired retired;
    int images[3] = {};
    int source = 0, reals = 0, generated = 0, pairs = 0, outstanding = 0;
    int lost_endpoint = 0, last_midpoint = -1, max_run = 0, streak = 0;
    int fallback = 0, missing_real_ids = 0, last_real = 0;
    int64_t previous_stamp = 0;
    double previous_target = 0;
    auto stamp = [&](int i) -> int64_t {
        const int offset = scene.wobble && i % 2 ? 80 : 0;
        return (int64_t(i) * scene.thirds_us) / 3 + offset;
    };
    // Source time and callback time advance independently. The first job arrives 1 ms
    // before the first callback. Each job has 2 ms of modeled conversion time.
    for (int tick = 0; tick < intervals * 3 + 20; ++tick) {
        const double now = 1.0 + tick * p;
        const double target = now + 0.003;
        while (source <= intervals && 0.999 + stamp(source) / 1e6 <= now) {
            const auto usec = stamp(source);
            const double ready = 0.999 + usec / 1e6;
            const double dt = float(double(usec - previous_stamp) / 1e6);
            Job job;
            job.generation = scheduler.current_generation();
            job.frame = source + 1;
            job.reserved_at = ready - 0.002;
            job.fallback = &images[0];
            job.output_lease = std::make_shared<int>(source);
            if (source > 0) {
                job.epoch = (scene.new_epoch_at >= 0 && source >= scene.new_epoch_at) ? 2 : 1;
                job.serial = job.frame;
                job.generated = &images[1];
                job.paired_real = &images[2];
                job.proof = std::make_shared<Proof>(source, job.frame, job.epoch, job.serial);
                job.proof->encode_result = 1;
                job.proof->sdk_completion = source == scene.no_proof_at ? 0 : 1;
                job.proof->warm_count = job.epoch == 2 ? unsigned(source - scene.new_epoch_at + 1) : 5;
                job.real_interval = dt;
                job.generated_deadline = job.reserved_at + std::min(0.1, std::max(0.01, dt));
                job.real_deadline = job.reserved_at + std::min(0.2, std::max(0.025, dt * 2));
            }
            assert(scheduler.submit(job, ready, retired));
            retired.clear();
            previous_stamp = usec;
            ++source;
        }
        // A missing drawable returns before the existing bridge samples its target.
        if (tick == scene.skip_tick && scene.skip_drawable) continue;
        const double period = previous_target ? target - previous_target : 0.0;
        previous_target = target;
        // An unresolved prior submission returns after the bridge samples its target.
        if (tick == scene.skip_tick) continue;
        auto choice = scheduler.choose(now, now + 0.002, target, period, true, retired);
        retired.clear();
        if (choice.kind == Kind::NONE) continue;
        assert(scheduler.commit(choice, now, retired));
        retired.clear();
        const int id = int(choice.frame);
        if (choice.kind == Kind::GENERATED) {
            assert(!outstanding && choice.texture == &images[1] && id == last_real + 1);
            assert(id - 1 != scene.no_proof_at);
            assert(choice.proof && choice.proof->sdk_completion == 1 && choice.proof->warm_count >= 5);
            outstanding = id;
            last_midpoint = tick;
            ++generated;
            continue;
        }
        assert(id > last_real);
        missing_real_ids += id - last_real - 1;
        last_real = id;
        ++reals;
        if (choice.texture == &images[2]) {
            assert(outstanding == id && tick == last_midpoint + 1);
            ++pairs;
            max_run = std::max(max_run, ++streak);
        } else {
            assert(choice.texture == &images[0]);
            if (id != 1) ++fallback;
            if (outstanding) ++lost_endpoint;
            streak = 0;
        }
        outstanding = 0;
        if (id == intervals + 1) break;
    }
    assert(!outstanding && last_real == intervals + 1);
    assert(pairs + lost_endpoint == generated && pairs + fallback + missing_real_ids == intervals);
    std::cout << scene.name << ',' << reals << ',' << pairs << ',' << fallback << ','
              << missing_real_ids << ',' << lost_endpoint << ',' << max_run << ','
              << scheduler.blocked_source_epoch() << '\n';
}

int main() {
    constexpr int64_t sixty = 50000; // 50,000 thirds of one microsecond
    constexpr double ntsc = 120000.0 / 1001.0;
    std::cout << "scenario,real_choices,complete_pairs,real_only,omitted_real,broken_pairs,longest,blocked_epoch\n";
    run({"rational_60", 120, sixty});
    run({"integer_cap_60", 120, 49998});
    run({"integer_cap_long", 120, 49998}, 36000);
    run({"aligned_fractional", ntsc, 50050});
    run({"mismatch_fractional", ntsc, sixty});
    run({"mismatch_144", 144, sixty});
    run({"alternating_80us", 120, sixty, true});
    // A 17 ms interval lies inside the 120 Hz band. Use this value for the
    // fault cases so the quantization boundary cannot mask recovery behavior.
    run({"inside_band", 120, 51000});
    run({"busy_endpoint", 120, 51000, false, 3});
    run({"no_drawable_endpoint", 120, 51000, false, 3, -1, -1, true});
    run({"restart_epoch", 120, 51000, false, 3, 61});
    run({"unproved_source", 120, 51000, false, -1, -1, 1});
}
