#include "handoff.hpp"

#include <iostream>
#include <stdexcept>
#include <string>

using namespace shadows::session;
namespace {
void check(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

void replay(Id installation, unsigned count) {
    Handoff handoff;
    const Snapshot* prior = nullptr;
    Id lastPose = 0;
    for (unsigned i=0; i<count; ++i) {
        Key k{};
        unsigned kind{};
        bool publish{};
        Id pose{};
        check(bool(std::cin >> kind >> k.run >> k.branch >> k.tick >> k.operation >> publish >> pose),
              "missing operation");
        k.installation = installation;
        constexpr std::array kinds{Kind::initialize,Kind::step,Kind::intervention,Kind::restore,Kind::reset};
        k.kind = kinds.at(kind);
        const bool checkpoint = k.kind==Kind::initialize || k.kind==Kind::restore || k.kind==Kind::reset;
        auto result = checkpoint ? handoff.checkpoint(publish,k,{1,0}) : handoff.commit(publish,k,{});
        if (!publish) {
            check(result==Result::refused && prior && handoff.current(prior->stamp) &&
                  !handoff.acquire() && prior->display.pose==pose && pose==lastPose,
                  "refused operation changed the display");
            continue;
        }
        // Only pose equivalence is observed. Camera and light are fixed test IDs.
        check(result==Result::accepted && handoff.present(k,{pose,1,1,0,0,false}),"accepted pose lost");
        const auto* frame=handoff.acquire();
        check(frame && frame->accepted==k && frame->display.pose==pose &&
              handoff.update(frame->stamp)==(checkpoint ? Update::rebuild : Update::contiguous) &&
              handoff.queued(frame->stamp),"wrong display sequence");
        if (prior) {
            const auto stale=prior->stamp;
            check(!handoff.current(stale) && prior->display.pose==lastPose,"stale pose overwritten");
            auto done=handoff.release(stale);
            check(done.retired && !done.retry && !handoff.release(stale).retired &&
                  handoff.current(frame->stamp),"stale completion");
        }
        prior=frame;
        lastPose=pose;
    }
    check(prior && handoff.release(prior->stamp).retired && !handoff.skipped(),"incomplete trace");
}
} // namespace

int main() {
    try {
        replay(1,9);
        replay(2,6);
        std::string extra;
        check(!(std::cin >> extra) && std::cin.eof(),"extra operation");
        std::cout << "Compared 15 session decisions and 10 publications\n";
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}
