// X-PERC-9.2. Godot owns the OpenXR instance and xrEndSession. Only ask
// the current runtime to transition to STOPPING, using its own dispatch.
#define XR_NO_PROTOTYPES
#include <openxr/openxr.h>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>

namespace {
using namespace godot;

class OpenRCSessionExit : public RefCounted {
	GDCLASS(OpenRCSessionExit, RefCounted)

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("request_exit"), &OpenRCSessionExit::request_exit);
	}

public:
	// Never accept a function address or a session handle from scripts.
	int64_t request_exit() const {
		if (!ClassDB::can_instantiate("OpenXRAPIExtension")) return XR_ERROR_FUNCTION_UNSUPPORTED;
		Variant owner = ClassDB::instantiate("OpenXRAPIExtension");
		Object *api = owner;
		if (!api || !bool(api->call("is_running"))) return XR_ERROR_SESSION_NOT_RUNNING;
		const uint64_t session = api->call("get_session");
		if (!session) return XR_ERROR_HANDLE_INVALID;
		const uint64_t address = api->call("get_instance_proc_addr", "xrRequestExitSession");
		if (!address) return XR_ERROR_FUNCTION_UNSUPPORTED;
		const auto request = reinterpret_cast<PFN_xrRequestExitSession>(address);
		return request(reinterpret_cast<XrSession>(session));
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
