// MP-PUB-01c. Offline codec. The separate room build adds an opt-in client.
// Only the main thread touches Godot values. The shared schema owns wire bytes.
#include "lifecycle.hpp"
#include <quiche.h>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>

#include <algorithm>
#ifdef OPENRC_CLUB_TRIAL
#include "club_client.hpp"
#include "invitation.hpp"
#endif

namespace {
using namespace godot;
namespace mp = openrc::mp;

constexpr const char *surface_names[] = {"aileron_right", "aileron_left", "elevator", "rudder"};

class OpenRCFlightCodec : public RefCounted {
    GDCLASS(OpenRCFlightCodec, RefCounted)

    // Only the offline viewer fixture uses this fixed roster and generation.
    mp::Lifecycle viewer_{{2, 1, 1, mp::Direction::downstream, 31, 100, 12}, 1};

public:
    static Dictionary pose_row(const mp::Pose &p) {
        Dictionary row;
        row["subject"] = p.subject;
        row["epoch"] = p.epoch;
        row["sequence"] = p.sequence;
        row["capture_ms"] = p.capture_ms;
        row["tick"] = p.tick;
        row["tier"] = p.tier;
        PackedFloat64Array position, attitude;
        for (double v : p.position_m) position.push_back(v);
        for (double v : p.attitude) attitude.push_back(v);
        row["position"] = position;
        row["attitude"] = attitude;
        if (p.prop_rpm) row["rpm"] = *p.prop_rpm;
        Dictionary surfaces;
        for (size_t j = 0; j < p.surface_deg.size(); ++j)
            if (p.surface_deg[j]) surfaces[surface_names[j]] = *p.surface_deg[j];
        row["surfaces"] = surfaces;
        return row;
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("replay_control", "packet", "now"), &OpenRCFlightCodec::replay_control);
        ClassDB::bind_method(D_METHOD("replay_motion", "packet", "now"), &OpenRCFlightCodec::replay_motion);
        ClassDB::bind_method(D_METHOD("transport_version"), &OpenRCFlightCodec::transport_version);
        ClassDB::bind_method(D_METHOD("encode_pose", "header", "values", "limit"), &OpenRCFlightCodec::encode_pose);
        ClassDB::bind_method(D_METHOD("decode_group", "packet", "limit"), &OpenRCFlightCodec::decode_group);
    }

public:
    String transport_version() const { return String(quiche_version()); }

    Dictionary replay_control(const PackedByteArray &packet, int64_t now) {
        Dictionary result;
        if (now < 0 || now >= mp::room_lifetime_ms) return result;
        auto event = mp::decode_control(mp::Direction::downstream, packet.ptr(), size_t(packet.size()));
        if (!event) return result;
        auto accepted = viewer_.apply(2, *event, uint32_t(now));
        if (!accepted || !accepted->changed) return result;
        if (viewer_.last()) result = pose_row(*viewer_.last());
        constexpr const char *states[] = {"removed", "held", "active", "crashed"};
        result["status"] = states[size_t(viewer_.status())];
        result["revision"] = event->id;
        return result;
    }

    Dictionary replay_motion(const PackedByteArray &packet, int64_t now) {
        Dictionary result;
        if (now < 0 || now >= mp::room_lifetime_ms || packet.size() != 64) return result;
        auto group = mp::decode(packet.ptr(), size_t(packet.size()), 64);
        if (!group || !viewer_.motion(2, *group, 0, uint32_t(now))) return result;
        result = pose_row(*viewer_.last());
        result["status"] = "active";
        result["group"] = group->number;
        return result;
    }

    // Header: room (all 64 bits), group, subject, epoch, sequence, room ms, tick.
    // Full-rate piston/electric trial: NED, wxyz, RPM, right/left/elevator/rudder.
    PackedByteArray encode_pose(const PackedInt64Array &header, const PackedFloat64Array &values,
                                int64_t limit) const {
        PackedByteArray result;
        if (header.size() != 7 || values.size() != 12 || limit < 64) return result;
        for (int i = 1; i < 7; ++i)
            if (header[i] < 0 || header[i] > UINT32_MAX) return result;
        mp::Group group{mp::Direction::upstream, uint64_t(header[0]), uint32_t(header[1]), 1};
        group.records[0] = {uint32_t(header[2]), uint32_t(header[3]), uint32_t(header[4]),
                            uint32_t(header[5]), uint32_t(header[6]), {values[0], values[1], values[2]},
                            {values[3], values[4], values[5], values[6]}, values[7],
                            {values[8], values[9], values[10], values[11]}};
        auto packet = mp::encode(group, size_t(limit));
        if (packet && result.resize(int64_t(packet->size)) == 0)
            std::copy_n(packet->bytes.data(), packet->size, result.ptrw());
        return result;
    }

    // Diagnostic decode only. A live receiver must apply the authenticated
    // seat's PoseGate on the worker before publishing any records to the view.
    Dictionary decode_group(const PackedByteArray &packet, int64_t limit) const {
        Dictionary result;
        if (limit < 64 || packet.size() < 64 || packet.size() > int64_t(mp::max_payload)) return result;
        auto group = mp::decode(packet.ptr(), size_t(packet.size()), size_t(limit));
        if (!group) return result;
        Array rows;
        for (size_t i = 0; i < group->count; ++i) rows.push_back(pose_row(group->records[i]));
        result["room"] = group->room;
        result["group"] = group->number;
        result["direction"] = int(group->direction);
        result["rows"] = rows;
        return result;
    }
};

#ifdef OPENRC_CLUB_TRIAL
#include "club_binding.inc"
#endif

void initialize(ModuleInitializationLevel level) {
    if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
    ClassDB::register_class<OpenRCFlightCodec>();
#ifdef OPENRC_CLUB_TRIAL
    ClassDB::register_class<OpenRCClubClient>();
#endif
}
void terminate(ModuleInitializationLevel) {}
} // namespace

extern "C" GDExtensionBool GDE_EXPORT openrc_flight_codec_init(
        GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
        GDExtensionInitialization *initialization) {
    godot::GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
    init.register_initializer(initialize);
    init.register_terminator(terminate);
    init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
