extends RefCounted
## Developer diagnostic for exits that never finish (`--quit_trace`, parsed in main.gd). Off by default: every call
## returns at once. Once enabled it prints one stdout line per event:
##   quit_trace t_ms=<engine ms> dt_ms=<ms since the previous line> owner=<who> phase=<what>
## After the first mark (normally the quit request) it also reports, as each node leaves the tree, every scripted
## node that has its own teardown (_exit_tree or _notification) and any node whose removal took 20 ms or more
## (phase=exited; owner=<script file>:<node name>). SceneTree exits children before parents, so the last
## line names the latest finished owner; the PipelineCacheGate autoload exits after the vehicle scene and its
## predelete line is the last script-visible point before engine cleanup.

const SLOW_MS := 20

static var enabled := false
static var _quitting := false
static var _last_ms := -1
static var _watched: WeakRef = null


## Turns tracing on and follows node removals in `tree` once quitting has been marked.
static func enable(tree: SceneTree) -> void:
	enabled = true
	if tree != null and (_watched == null or _watched.get_ref() != tree):
		tree.node_removed.connect(_on_node_removed)
		_watched = weakref(tree)


static func mark(owner: String, phase: String) -> void:
	if not enabled:
		return
	_quitting = true
	_print(owner, phase)


static func _print(owner: String, phase: String) -> void:
	var now := Time.get_ticks_msec()
	var dt := now - _last_ms if _last_ms >= 0 else 0
	_last_ms = now
	print("quit_trace t_ms=%d dt_ms=%d owner=%s phase=%s" % [now, dt, owner, phase])


static func _on_node_removed(node: Node) -> void:
	if not enabled or not _quitting:
		return
	var script: Script = node.get_script()
	var owns_teardown := script != null and (node.has_method(&"_exit_tree") or node.has_method(&"_notification"))
	var slow := _last_ms >= 0 and Time.get_ticks_msec() - _last_ms >= SLOW_MS
	if owns_teardown or slow:
		var where := script.resource_path.get_file() if script != null else node.get_class()
		_print("%s:%s" % [where, node.name], "exited")
