// X-PERC-9.2 Linux test fixture. One private Monado instance, no installation.
// Apply loss at the OpenXR boundary, so both the engine and the pilot see
// the same flags. Do not change any pose, orientation, controller or timing.
#define XR_NO_PROTOTYPES
#include <openxr/openxr.h>
#include <openxr/openxr_loader_negotiation.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <unordered_set>

namespace {
constexpr char name[] = "XR_APILAYER_OPENRC_position_test";
PFN_xrGetInstanceProcAddr next_get;
PFN_xrCreateReferenceSpace next_create;
PFN_xrDestroySpace next_destroy;
PFN_xrLocateSpace next_locate;
const char *control;
std::mutex space_lock;
std::unordered_set<XrSpace> views;

XrResult XRAPI_CALL create_space(XrSession session, const XrReferenceSpaceCreateInfo *info, XrSpace *space) {
	const XrResult result = next_create(session, info, space);
	if (XR_SUCCEEDED(result) && info->referenceSpaceType == XR_REFERENCE_SPACE_TYPE_VIEW) {
		std::lock_guard<std::mutex> lock(space_lock);
		views.insert(*space);
	}
	return result;
}

XrResult XRAPI_CALL destroy_space(XrSpace space) {
	{
		std::lock_guard<std::mutex> lock(space_lock);
		views.erase(space);
	}
	return next_destroy(space);
}

XrResult XRAPI_CALL locate_space(XrSpace space, XrSpace base, XrTime time, XrSpaceLocation *location) {
	const XrResult result = next_locate(space, base, time, location);
	if (result != XR_SUCCESS) return result;
	{
		std::lock_guard<std::mutex> lock(space_lock);
		if (!views.count(space)) return result;
	}
	if (auto file = std::fopen(control, "rb")) {
		const int mode = std::fgetc(file);
		std::fclose(file);
		if (mode == 'I' || mode == 'L') {
			location->locationFlags &= ~XR_SPACE_LOCATION_POSITION_TRACKED_BIT;
			// A tracked position cannot remain tracked when it becomes invalid.
			if (mode == 'L') location->locationFlags &= ~XR_SPACE_LOCATION_POSITION_VALID_BIT;
		}
	}
	return result;
}

XrResult XRAPI_CALL get_proc(XrInstance instance, const char *proc, PFN_xrVoidFunction *out) {
	const XrResult result = next_get(instance, proc, out);
	if (result != XR_SUCCESS) return result;
	if (!std::strcmp(proc, "xrCreateReferenceSpace")) *out = reinterpret_cast<PFN_xrVoidFunction>(create_space);
	if (!std::strcmp(proc, "xrDestroySpace")) *out = reinterpret_cast<PFN_xrVoidFunction>(destroy_space);
	if (!std::strcmp(proc, "xrLocateSpace")) *out = reinterpret_cast<PFN_xrVoidFunction>(locate_space);
	if (!std::strcmp(proc, "xrGetInstanceProcAddr")) *out = reinterpret_cast<PFN_xrVoidFunction>(get_proc);
	return result;
}

XrResult XRAPI_CALL create_layer(const XrInstanceCreateInfo *info, const XrApiLayerCreateInfo *layer, XrInstance *out) {
	if (!layer || layer->structType != XR_LOADER_INTERFACE_STRUCT_API_LAYER_CREATE_INFO ||
			layer->structSize < sizeof(*layer) || !layer->nextInfo) return XR_ERROR_INITIALIZATION_FAILED;
	const auto &next = *layer->nextInfo;
	if (next.structType != XR_LOADER_INTERFACE_STRUCT_API_LAYER_NEXT_INFO || next.structSize < sizeof(next) ||
			std::strcmp(next.layerName, name) || !next.nextGetInstanceProcAddr || !next.nextCreateApiLayerInstance) {
		return XR_ERROR_INITIALIZATION_FAILED;
	}
	control = std::getenv("OPENRC_VR_POSITION_TEST");
	if (!control || !*control) return XR_ERROR_INITIALIZATION_FAILED;
	auto forward = *layer;
	forward.nextInfo = next.next;
	next_get = next.nextGetInstanceProcAddr;
	const XrResult result = next.nextCreateApiLayerInstance(info, &forward, out);
	if (result != XR_SUCCESS) return result;
	// All three are required core 1.0 entry points.
	PFN_xrVoidFunction proc = nullptr;
	if (XR_FAILED(next_get(*out, "xrCreateReferenceSpace", &proc))) return XR_ERROR_INITIALIZATION_FAILED;
	next_create = reinterpret_cast<PFN_xrCreateReferenceSpace>(proc);
	if (XR_FAILED(next_get(*out, "xrDestroySpace", &proc))) return XR_ERROR_INITIALIZATION_FAILED;
	next_destroy = reinterpret_cast<PFN_xrDestroySpace>(proc);
	if (XR_FAILED(next_get(*out, "xrLocateSpace", &proc))) return XR_ERROR_INITIALIZATION_FAILED;
	next_locate = reinterpret_cast<PFN_xrLocateSpace>(proc);
	std::fprintf(stderr, "VR_LAYER position test active\n");
	return XR_SUCCESS;
}
} // namespace

extern "C" __attribute__((visibility("default"))) XRAPI_ATTR XrResult XRAPI_CALL xrNegotiateLoaderApiLayerInterface(
		const XrNegotiateLoaderInfo *loader, const char *layer_name, XrNegotiateApiLayerRequest *request) {
	if (!loader || !layer_name || std::strcmp(layer_name, name) || !request ||
			loader->structType != XR_LOADER_INTERFACE_STRUCT_LOADER_INFO || loader->structSize != sizeof(*loader) ||
			loader->structVersion != XR_LOADER_INFO_STRUCT_VERSION ||
			request->structType != XR_LOADER_INTERFACE_STRUCT_API_LAYER_REQUEST || request->structSize != sizeof(*request) ||
			request->structVersion != XR_API_LAYER_INFO_STRUCT_VERSION ||
			loader->minInterfaceVersion > XR_CURRENT_LOADER_API_LAYER_VERSION ||
			loader->maxInterfaceVersion < XR_CURRENT_LOADER_API_LAYER_VERSION) return XR_ERROR_INITIALIZATION_FAILED;
	request->layerInterfaceVersion = XR_CURRENT_LOADER_API_LAYER_VERSION;
	request->layerApiVersion = XR_CURRENT_API_VERSION;
	request->getInstanceProcAddr = get_proc;
	request->createApiLayerInstance = create_layer;
	return XR_SUCCESS;
}
