## Keep the Android-only descriptor out of the editor's extension list.
@tool
extends EditorPlugin

class KernelExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "openrc_kernel_probe"

	func _export_begin(features: PackedStringArray, debug: bool, _path: String, _flags: int) -> void:
		if debug or not features.has("android") or not features.has("arm64"):
			push_error("Expected an Android ARM64 release template")
			return
		add_shared_object("res://native/libopenrc_native_kernel.android.arm64.so", ["arm64"], "")
		add_file("res://openrc_native_kernel.gdextension", FileAccess.get_file_as_bytes("res://native/descriptor"), false)


var exporter := KernelExport.new()


func _enter_tree() -> void:
	add_export_plugin(exporter)


func _exit_tree() -> void:
	remove_export_plugin(exporter)
