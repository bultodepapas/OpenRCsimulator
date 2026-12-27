// MP-PUB-00b. The pinned source build exports this constructor in addition
// to the normal quiche C ABI. Only the original bottle fixture uses defaults.
#pragma once
#include <quiche.h>

#ifdef OPENRC_BOTTLE_TRIAL
inline quiche_config *openrc_quiche_config_new(uint32_t version) {
    return quiche_config_new(version);
}
#else
extern "C" quiche_config *openrc_quiche_config_new(uint32_t version);
#endif
