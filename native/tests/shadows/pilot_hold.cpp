// Stall presentation while a real pilot channel continues polling.
#include "../../apps/shadow_lab/pilot.hpp"
#include <sstream>

using namespace shadows::lab;
using namespace std::chrono_literals;

int main(int argc,char** argv) try {
    if (argc<2 || argc>4) return 2;
    const std::string_view option = argc>2 ? argv[2] : "";
    const bool articulated = option=="--articulated-trace";
    const bool crossing = option=="--crossing-trace";
    const bool breakup = option=="--breakup-trace";
    const bool impact = option=="--impact" || (argc==4 && (option=="--impact-trace" || breakup || crossing || articulated));
    if (argc!=2 && !impact) return 2;
    Pilot pilot;
    const auto mode = impact ? "--pilot-east"+std::string(option.substr(1))+"=" : "--pilot=";
    pilot.start(mode+argv[1],argc==4 ? argv[3] : "");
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
    if (!receive(3000) || !input.starts_with(impact ? "STIKW1 0 " : "STIKS1 0 "))
        throw std::runtime_error("missing initial pose");
    if (impact) {
        pilot.arm();
        pilot.key(Pilot::Restore,true); // No checkpoint.
        pilot.key(Pilot::Start,true);
        pilot.key(Pilot::Save,true); // No checkpoint edits while flying.
        pilot.key(Pilot::Up,true);
        auto awaitLine = [&](std::string_view header) {
            const auto deadline = std::chrono::steady_clock::now()+5s;
            while (std::chrono::steady_clock::now()<deadline) {
                pilot.pollWindow();
                receive(10);
                const auto found = input.find(header);
                if (found!=input.npos && input.find('\n',found)!=input.npos) return;
            }
            throw std::runtime_error("missing pilot impact or recovery");
        };
        awaitLine(articulated ? "\nSTIKDC 3 1 1 " : crossing ? "\nSTIKD9 3 1 1 " : breakup ? "\nSTIKD6 3 1 1 " : "\nSTIKX3 3 1 1 ");
        if (articulated) {
            awaitLine("\nSTIKVC 3 1 1 ");
            pilot.key(Pilot::Pause,true);
            pilot.key(Pilot::Save,true);
            pilot.key(Pilot::Standard,true);
            awaitLine("\nSTIKVC 6 1 1 ");
            pilot.key(Pilot::Reset,true);
            awaitLine("\nSTIKW1 7 2 1 ");
            pilot.key(Pilot::Restore,true);
            awaitLine("\nSTIKVC 8 2 2 ");
            pilot.key(Pilot::Standard,true);
            awaitLine("\nSTIKVC 9 2 2 ");
            pilot.key(Pilot::Reset,true);
            awaitLine("\nSTIKW1 10 3 1 ");
        } else {
            pilot.key(Pilot::Reset,true);
            awaitLine("\nSTIKW1 4 2 1 ");
        }
        pilot.key(Pilot::Quit,true);
        while (receive(500)) {}
        pilot.finish();
        if (argc==4) std::cout << input;
        std::cout << "PASS keyboard flight through wreck transfer and reset\n";
        return 0;
    }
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
