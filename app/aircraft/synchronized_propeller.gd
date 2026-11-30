extends Node3D
## Presentation-only followers. Each rotor keeps its own shaft mount and center.
## Native transform notifications avoid a second clock or an idle process callback.
@export var follower_paths: Array[NodePath] = []


func _init() -> void:
	set_notify_local_transform(true)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_LOCAL_TRANSFORM_CHANGED, NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_ENTER_TREE]:
		sync_followers()


func sync_followers() -> void:
	for path: NodePath in follower_paths:
		var follower := get_node_or_null(path) as Node3D
		if follower != null and follower != self:
			follower.basis = basis
			follower.visible = visible
