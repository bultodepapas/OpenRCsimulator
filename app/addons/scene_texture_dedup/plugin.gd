# Registers the importer step that keeps one copy of each embedded scene texture. Only the editor runs it (imports
# and exports are editor work); the scripts never ship (export presets exclude addons/*).
@tool
extends EditorPlugin

var _importer := preload("res://addons/scene_texture_dedup/post_import.gd").new()


func _enter_tree() -> void:
	add_scene_post_import_plugin(_importer)


func _exit_tree() -> void:
	remove_scene_post_import_plugin(_importer)
