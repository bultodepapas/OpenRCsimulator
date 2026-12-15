#include "sha256.hpp"
#ifdef __APPLE__
#include <CommonCrypto/CommonDigest.h>
#elif defined(_WIN32)
#include <windows.h>
#include <bcrypt.h>
#else
#include <openssl/evp.h>
#endif

#include <limits>
#include <stdexcept>

namespace shadows {
namespace {
void require(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

} // namespace

Digest digest(std::span<const std::uint8_t> bytes) {
    Digest result;
#ifdef __APPLE__
    require(bytes.size() <= std::numeric_limits<CC_LONG>::max() &&
            CC_SHA256(bytes.data(), static_cast<CC_LONG>(bytes.size()), result.data()), "SHA-256 failed");
#elif defined(_WIN32)
    BCRYPT_ALG_HANDLE algorithm = nullptr;
    require(bytes.size() <= std::numeric_limits<ULONG>::max() &&
            BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, 0) == 0, "SHA-256 unavailable");
    // CNG declares the input buffer mutable even for its one-shot hash.
    const auto status = BCryptHash(algorithm, nullptr, 0, const_cast<PUCHAR>(bytes.data()),
                                   static_cast<ULONG>(bytes.size()), result.data(), static_cast<ULONG>(result.size()));
    const auto closed = BCryptCloseAlgorithmProvider(algorithm, 0);
    require(status == 0 && closed == 0, "SHA-256 failed");
#else
    unsigned length = 0;
    require(EVP_Digest(bytes.data(), bytes.size(), result.data(), &length,
                       EVP_sha256(), nullptr) == 1 && length == result.size(), "SHA-256 failed");
#endif
    return result;
}

std::string sha256(std::span<const std::uint8_t> bytes) {
    std::string hex;
    for (auto byte : digest(bytes)) {
        constexpr char digits[] = "0123456789abcdef";
        hex += digits[byte >> 4];
        hex += digits[byte & 15];
    }
    return hex;
}
} // namespace shadows
