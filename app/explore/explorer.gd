## XPL-05: standalone exploration bench: the in-app "Explore This Model" screen on its own.
## Run:  godot --path app res://explore/explorer.tscn [-- --pack=res://data/exploration/gp123-wj71.json]
## Without --pack it opens the Mega Stick airframe and the GP123 engine.
extends Node

const ExplorerScreen := preload("res://explore/explorer_screen.gd")
const DEFAULT_SOURCES := [
	{label = "Airframe", path = "res://data/exploration/mega-stick.json"},
	{label = "Engine · GP123 + WJ-71", path = "res://data/exploration/gp123-wj71.json"},
]

var screen: CanvasLayer


func _ready() -> void:
	var sources: Array = DEFAULT_SOURCES.duplicate(true)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pack="):
			sources = [{label = "Pack", path = argument.trim_prefix("--pack=")}]
	screen = ExplorerScreen.new(sources, "Exploration bench")
	screen.close_requested.connect(get_tree().quit)
	add_child(screen)
