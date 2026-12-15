// Stall presentation while a real pilot channel continues polling.
#include "../../apps/shadow_lab/pilot.hpp"
#include <sstream>

using namespace shadows::lab;
using namespace std::chrono_literals;

int main(int argc,char** argv) try {
    if (argc!=2) return 2;
    Pilot pilot;
    pilot.start(std::string("--pilot=")+argv[1]);
    std::string input;
    auto receive = [&](int timeout) {
        char bytes[8192];
#ifdef _WIN32
        const int n=readPoses(pilot.input(),bytes,sizeof(bytes),timeout);
#else
        pollfd fd{pilot.input(),POLLIN,0};
        if (poll(&fd,1,timeout)!=1) return false;
        const auto n=read(pilot.input(),bytes,sizeof(bytes));
        if (n<0) throw std::runtime_error("pilot read failed");
#endif
        if (n>0) input.append(bytes,n);
        return n>0;
    };
    if (!receive(3000) || !input.starts_with("STIKS1 0 ")) throw std::runtime_error("missing initial pose");
    pilot.key(Pilot::Start,true);
    if (receive(60)) throw std::runtime_error("active before first image");
    pilot.arm();
    pilot.key(Pilot::Start,true);
    pilot.key(Pilot::Right,true);
    pilot.beginFrame();
    const auto start=std::chrono::steady_clock::now();
    while (std::chrono::steady_clock::now()-start<650ms) {
        pilot.pollWindow();
        receive(10);
    }
    if (input.find("STIKS1 3 ")==std::string::npos) throw std::runtime_error("missing held input");
    // No output or implicit resume after the 350 ms display limit.
    pilot.key(Pilot::Start,true);
    if (receive(70)) throw std::runtime_error("continued without display");
    pilot.arm();
    if (receive(70)) throw std::runtime_error("stale input resumed");
    pilot.key(Pilot::Start,true);
    if (!receive(500) || input.find("STIKS1 6 ")==std::string::npos)
        throw std::runtime_error("missing fresh resume after pause");
    pilot.key(Pilot::Quit,true);
    while (receive(500)) {}
    pilot.finish();
    std::cout << "PASS held display stopped samples and required a fresh key\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
