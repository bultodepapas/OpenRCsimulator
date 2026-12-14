#include "re-spirv.h"

#include <fstream>
#include <iterator>

int main(int argc, char **argv) {
    if (argc != 4) return 1;
    std::ifstream input(argv[1], std::ios::binary);
    std::vector<char> bytes(std::istreambuf_iterator<char>{input}, {});
    respv::Shader shader;
    if (bytes.empty() || !shader.parse(bytes.data(), bytes.size(), false)) return 2;
    for (uint32_t enabled : {0u, 1u}) {
        respv::SpecConstant option(0, {enabled});
        std::vector<uint8_t> result;
        if (!respv::Optimizer::run(shader, &option, 1, result) || result.empty()) return 3;
        std::ofstream output(argv[2 + enabled], std::ios::binary);
        output.write(reinterpret_cast<const char *>(result.data()), result.size());
        output.close();
        if (!output) return 4;
    }
}
