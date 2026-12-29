// X-PERC-9.2. Godot owns the OpenXR instance, session and play space.
// The bridge owns just one VIEW space and never drives the frame loop.
#define XR_NO_PROTOTYPES
#include <openxr/openxr.h>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>

namespace {
using namespace godot;

class OpenRCSessionExit : public RefCounted {
	GDCLASS(OpenRCSessionExit, RefCounted)

	Variant owner;
	XrSession session = XR_NULL_HANDLE;
	XrSpace view = XR_NULL_HANDLE;
	XrSpace last_base = XR_NULL_HANDLE;
	XrTime last_time = 0;
	int64_t last_flags = 0;
	PFN_xrLocateSpace locate = nullptr;
	PFN_xrDestroySpace destroy = nullptr;

	Object *api() {
		if (owner.get_type() == Variant::NIL && ClassDB::can_instantiate("OpenXRAPIExtension")) {
			owner = ClassDB::instantiate("OpenXRAPIExtension");
		}
		return owner;
	}

	// Never accept a function address or session handle from scripts.
	template <class Function>
	static Function resolve(Object *xr, const char *name) {
		const uint64_t address = xr->call("get_instance_proc_addr", name);
		return reinterpret_cast<Function>(address);
	}

	static XrSession current_session(Object *xr) {
		if (!xr || !bool(xr->call("is_running"))) return XR_NULL_HANDLE;
		const uint64_t handle = xr->call("get_session");
		return reinterpret_cast<XrSession>(handle);
	}

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("request_exit"), &OpenRCSessionExit::request_exit);
		ClassDB::bind_method(D_METHOD("tracking_flags"), &OpenRCSessionExit::tracking_flags);
		ClassDB::bind_method(D_METHOD("close_tracking"), &OpenRCSessionExit::close_tracking);
	}

public:
	// Main thread only. A single display update can include multiple physics
	// ticks and menu events. Sample once for that time and reference space.
	int64_t tracking_flags() {
		Object *xr = api();
		const XrSession active = current_session(xr);
		if (!active) return XR_ERROR_SESSION_NOT_RUNNING;
		if (session && session != active) return XR_ERROR_HANDLE_INVALID;
		const XrTime time = xr->call("get_predicted_display_time");
		const uint64_t base_handle = xr->call("get_play_space");
		const auto base = reinterpret_cast<XrSpace>(base_handle);
		if (!time || !base) return 0;
		if (!view) {
			auto create = resolve<PFN_xrCreateReferenceSpace>(xr, "xrCreateReferenceSpace");
			locate = resolve<PFN_xrLocateSpace>(xr, "xrLocateSpace");
			destroy = resolve<PFN_xrDestroySpace>(xr, "xrDestroySpace");
			if (!create || !locate || !destroy) return XR_ERROR_FUNCTION_UNSUPPORTED;
			XrReferenceSpaceCreateInfo info{};
			info.type = XR_TYPE_REFERENCE_SPACE_CREATE_INFO;
			info.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_VIEW;
			info.poseInReferenceSpace.orientation.w = 1.0f;
			XrSpace space = XR_NULL_HANDLE;
			const XrResult result = create(active, &info, &space);
			if (XR_FAILED(result)) return result;
			session = active;
			view = space;
			if (result != XR_SUCCESS) return 0;
		}
		if (time != last_time || base != last_base) {
			XrSpaceLocation location{};
			location.type = XR_TYPE_SPACE_LOCATION;
			const XrResult result = locate(view, base, time, &location);
			last_time = time;
			last_base = base;
			last_flags = result == XR_SUCCESS ? int64_t(location.locationFlags) : (XR_FAILED(result) ? result : 0);
		}
		return last_flags;
	}

	void close_tracking() {
		if (view && session == current_session(api())) destroy(view);
		view = last_base = XR_NULL_HANDLE;
		session = XR_NULL_HANDLE;
		last_time = 0;
		last_flags = 0;
	}

	int64_t request_exit() {
		Object *xr = api();
		const XrSession active = current_session(xr);
		if (!active) return XR_ERROR_SESSION_NOT_RUNNING;
		auto request = resolve<PFN_xrRequestExitSession>(xr, "xrRequestExitSession");
		return request ? request(active) : XR_ERROR_FUNCTION_UNSUPPORTED;
	}
};

void initialize(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) ClassDB::register_class<OpenRCSessionExit>();
}
void terminate(ModuleInitializationLevel) {}
} // namespace

extern "C" GDExtensionBool GDE_EXPORT openrc_vr_exit_init(
		GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *initialization) {
	godot::GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(initialize);
	init.register_terminator(terminate);
	init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
