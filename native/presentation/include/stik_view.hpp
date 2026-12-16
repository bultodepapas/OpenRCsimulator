#pragma once
#include <string_view>

namespace shadows::stik {
// A complete choice for one paused submission. Never carried into a
// subsequent frame, even if the transport discards this one.
enum class ViewEdit : char { Default, Wide='w', High='h', WideHigh='b' };

constexpr std::string_view name(ViewEdit edit) {
    switch (edit) {
    case ViewEdit::Wide: return "wide";
    case ViewEdit::High: return "high";
    case ViewEdit::WideHigh: return "wide-high";
    default: return {};
    }
}
} // namespace shadows::stik
