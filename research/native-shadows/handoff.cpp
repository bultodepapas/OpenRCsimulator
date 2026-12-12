// VQ-04b-S11 / VQ-RT-E4. Synthetic CPU oracle for one admitted RT domain.
// The expected census comes from the full scene, never from the successfully built subset.
#include <algorithm>
#include <array>
#include <compare>
#include <cstdint>
#include <iostream>
#include <stdexcept>
#include <vector>

namespace {
using Id = std::uint64_t;
struct Stamp {
    Id device, epoch, scene, operation, frame, view, light, domain, pattern;
    Id world, installation, run, branch, tick, kind, slotGeneration;
    bool operator==(const Stamp&) const = default;
};
// Compact tokens stand for immutable provenance in this synthetic test.
// The actual binding is resolved from the submitted instance and range.
struct Binding {
    Id generation, topology, range, positionRevision, effectiveMask;
    auto operator<=>(const Binding&) const = default;
};
struct Surface {
    Id owner, part, primitive, pose, coverage;
    Binding binding;
    auto operator<=>(const Surface&) const = default;
};
struct Receipt {
    Stamp key;
    std::vector<Surface> ready;
    unsigned pending = 0, dropped = 0;
    bool ordered = false; // GPU producer dependency established for this frame
};

bool complete(const Stamp& current, std::vector<Surface> wanted, Receipt built) {
    if (current != built.key || !built.ordered || built.pending || built.dropped) return false;
    if (wanted.empty() || !current.world || !current.installation || !current.slotGeneration) return false;
    for (auto& s : wanted)
        if (!s.owner || !s.part || !s.primitive || !s.binding.generation ||
            !s.binding.topology || !s.binding.range || !s.binding.positionRevision ||
            !s.binding.effectiveMask) return false;
    std::sort(wanted.begin(), wanted.end());
    std::sort(built.ready.begin(), built.ready.end());
    // A repeated logical primitive is invalid even with a different pose or material revision.
    const auto same_id = [](Surface x, Surface y) {
        return x.owner == y.owner && x.part == y.part && x.primitive == y.primitive;
    };
    if (std::adjacent_find(wanted.begin(), wanted.end(), same_id) != wanted.end()) return false;
    return wanted == built.ready;
}

void require(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}
void exercise() {
    const Stamp now{4, 8, 9, 12, 80, 1, 3, 17, 6, 5, 3, 1, 2, 56, 2, 9};
    const Surface body{1, 1, 1, 2, 1, {4,3,1,5,1}}, hinge{1, 2, 1, 4, 1, {9,7,2,8,1}},
        roof{2, 1, 1, 1, 1, {5,6,1,1,1}};
    const std::vector<Surface> expected{body, hinge, roof};
    const Receipt full{now, {roof, hinge, body}, 0, 0, true};
    require(complete(now, expected, full), "draw order changed result");
    require(!complete(now, {}, Receipt{now, {},0,0,true}), "empty domain");
    require(!complete(now, expected, Receipt{now, {roof},0,0,true}), "field only");
    require(!complete(now, expected, Receipt{now, {body, body, roof},0,0,true}), "same count missing hinge");
    auto bad = full;
    ++bad.ready[1].pose;
    require(!complete(now, expected, bad), "stale hinge pose");
    bad = full;
    ++bad.ready[1].coverage;
    require(!complete(now, expected, bad), "stale coverage");
    bad = full;
    bad.ready.push_back(hinge);
    ++bad.ready.back().pose;
    require(!complete(now, bad.ready, bad), "duplicate logical primitive");
    for (auto field : {&Stamp::device, &Stamp::epoch, &Stamp::scene,
                       &Stamp::operation, &Stamp::frame, &Stamp::view,
                       &Stamp::light, &Stamp::domain, &Stamp::pattern, &Stamp::world,
                       &Stamp::installation, &Stamp::run, &Stamp::branch,
                       &Stamp::tick, &Stamp::kind, &Stamp::slotGeneration}) {
        bad = full;
        ++(bad.key.*field);
        require(!complete(now, expected, bad), "wrong consumer");
    }
    bad = full;
    bad.pending = 1;
    require(!complete(now, expected, bad), "rebuild after activation");
    bad = full;
    bad.dropped = 1;
    require(!complete(now, expected, bad), "dropped instance");
    bad = full;
    bad.ordered = false;
    require(!complete(now, expected, bad), "missing dependency");

    require(!complete(now,expected,Receipt{now,expected}),"implicit order");
    bad=full;
    bad.ready[0].owner=0;
    require(!complete(now,bad.ready,bad),"zero owner");
    for(auto field : {&Binding::generation,&Binding::topology,&Binding::range}) {
        bad=full;
        --(bad.ready[1].binding.*field);
        require(!complete(now,expected,bad),"fresh header stale range");
    }
    bad=full;
    // Same topology and instance pose. The bound geometry predates flex.
    --bad.ready[1].binding.positionRevision;
    require(!complete(now,expected,bad),"stale flex stream");
    bad=full;
    bad.ready[1].binding.effectiveMask=2;
    require(!complete(now,expected,bad),"wrong effective mask");
    bad.ready[1].binding.effectiveMask=0;
    require(!complete(now,bad.ready,bad),"zero effective mask");
    bad=full;
    std::swap(bad.ready[1].binding,bad.ready[2].binding);
    require(!complete(now,expected,bad),"swapped ranges");
    auto multiple=expected;
    multiple.push_back({1,1,2,2,1,{4,3,2,5,1}});
    require(complete(now,multiple,Receipt{now,multiple,0,0,true}),"multiple surfaces");
    require(!complete(now,multiple,full),"missing second surface");
    auto returned=now; // A -> B -> A, same logical IDs, old completion
    returned.slotGeneration+=2;
    require(!complete(returned,expected,full),"reused slot");

    // One opaque surface per visible item. Preserve exact membership at the legacy cap.
    for (unsigned size : std::array{4095u, 4096u, 4097u}) {
        std::vector<Surface> required;
        for (unsigned i = 1; i <= size; ++i) required.push_back({i, 1, 1, 1, 1, {1,1,1,1,1}});
        auto actual = required;
        actual.resize(std::min(4096u, size));
        // Suppress the dropped counter on purpose. Cardinality must still catch a lost item.
        require(complete(now, required, Receipt{now, actual,0,0,true}) == (size != 4097u), "batch boundary");
    }
}
} // namespace

int main() {
    try {
        exercise();
        std::cout << "PASS receiver and caster handoff\n";
    } catch (const std::exception& e) {
        std::cerr << "FAIL " << e.what() << '\n';
        return 1;
    }
}
