// The Club flight owns the aircraft and its pose. Fit one light-space layer
// to its live world-aligned bounds, with uploads relative to the aircraft.
#include "cascades.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <stdexcept>

using namespace godot;

class OpenRCShadowCore final : public RefCounted {
    GDCLASS(OpenRCShadowCore, RefCounted)

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("fit_aircraft", "sun", "origin", "bounds", "pixels"),
                             &OpenRCShadowCore::fit_aircraft);
    }

public:
    PackedVector4Array fit_aircraft(Vector3 sun, Vector3 origin, AABB bounds, int pixels) const {
        using namespace shadows::core;
        if (pixels < 16 || !bounds.is_finite() || bounds.size.x < 0 || bounds.size.y < 0 || bounds.size.z < 0) return {};
        const Vector3 centre = bounds.get_center();
        const Vector3 half = bounds.size * 0.5 + Vector3(0.01, 0.01, 0.01);
        const double near = 0.01;
        const double far = near + 2.0 * half.z;
        // Orthographic frustum corners enclose every caster as well as the
        // self receivers. The runway may lie beyond the last depth sample.
        const Lens lens{-half.x, half.x, -half.y, half.y, near, far, true};
        const shadows::Point eye{double(origin.x) + centre.x, double(origin.y) + centre.y,
                                 double(origin.z) + centre.z - half.z - near};
        const Camera camera{eye, {1,0,0}, {0,1,0}, {0,0,1}};
        const Request request{1, 0, far, far, {unsigned(pixels), 0.01, 1, 1}};
        try {
            const auto layers = fit(lens, camera, {sun.x, sun.y, sun.z}, request, {});
            const auto layer = pack(layers, 0, {origin.x, origin.y, origin.z}, {});
            PackedVector4Array rows;
            for (const auto &r : {layer.u, layer.v, layer.z})
                rows.push_back(Vector4(r[0], r[1], r[2], r[3]));
            return rows;
        } catch (const std::invalid_argument &) {
            return {}; // Let the flight retain its planar cue for this frame.
        }
    }
};

extern "C" GDExtensionBool GDE_EXPORT openrc_shadow_core_init(
        GDExtensionInterfaceGetProcAddress address, GDExtensionClassLibraryPtr library,
        GDExtensionInitialization *initialization) {
    GDExtensionBinding::InitObject init(address, library, initialization);
    init.register_initializer([](ModuleInitializationLevel level) {
        if (level == MODULE_INITIALIZATION_LEVEL_SCENE)
            ClassDB::register_class<OpenRCShadowCore>();
    });
    init.register_terminator([](ModuleInitializationLevel) {});
    init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
