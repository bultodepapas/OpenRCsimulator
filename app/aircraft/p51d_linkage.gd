# The P-51D's pushrods, servo arms and rudder cables (CARF 1:4.3 manual, pages 17 to 22). Each link is solved from the angle its
# hinge already has, in the hinge's own plane, so rod and arm keep their lengths. Presentation only: no simulation value is written.
extends RefCounted

const KEY := "p51_linkage"
const RIGHT := Vector3.RIGHT


## One pushrod. The parts are drawn at neutral in the hinge's frame; `pin` is the horn's pin, `arm` the servo arm's pin and
## `servo` the servo's shaft. `arm_node` is null where the servo is hidden inside the wing.
static func rod(hinge: Node3D, rod_node: Node3D, pin: Vector3, arm: Vector3, servo: Vector3, arm_node: Node3D = null) -> Dictionary:
	pin.x = 0.0
	arm.x = 0.0
	servo.x = 0.0
	var crank := arm - servo
	var reach := pin - servo
	return {hinge = hinge, rod = rod_node, arm_node = arm_node, pin = pin, servo = servo, radius = crank.length(), length = arm.distance_to(pin),
		side = signf(reach.cross(crank).x), rod_angle = _angle(arm - pin), arm_angle = _angle(crank), last = 0.0}


## A rudder cable from its exit in the tail cone (the cable's own origin) to a post on the rudder.
static func cable(hinge: Node3D, cable_node: Node3D, post: Vector3) -> Dictionary:
	var origin := cable_node.position
	return {hinge = hinge, cable = cable_node, post = post, rest = post - origin, last = 0.0}


## Moves the links whose hinge has turned since the last call.
static func apply(airplane: Dictionary) -> void:
	for link: Dictionary in airplane.get(KEY, []):
		var turn: Vector3 = (link.hinge as Node3D).rotation
		var angle := turn.y if link.has("cable") else turn.x
		if angle == float(link.last): continue
		link.last = angle
		if link.has("cable"): _stretch(link, angle)
		else: _pose(link, angle)


static func _pose(link: Dictionary, angle: float) -> void:
	var pin: Vector3 = (link.pin as Vector3).rotated(RIGHT, angle)
	var servo: Vector3 = link.servo
	var reach := pin - servo
	var distance := reach.length()
	var radius: float = link.radius
	var length: float = link.length
	# The arm's pin lies on both circles; beyond the servo's reach the arm stays in line with the rod.
	var cosine := clampf((radius * radius + distance * distance - length * length) / (2.0 * radius * distance), -1.0, 1.0)
	var crank := (reach * (radius / distance)).rotated(RIGHT, float(link.side) * acos(cosine))
	var rod_node: Node3D = link.rod
	rod_node.position = Vector3(rod_node.position.x, pin.y, pin.z)
	rod_node.rotation.x = _angle(servo + crank - pin) - float(link.rod_angle)
	if link.arm_node != null: (link.arm_node as Node3D).rotation.x = _angle(crank) - float(link.arm_angle)


static func _stretch(link: Dictionary, angle: float) -> void:
	var node: Node3D = link.cable
	var rest: Vector3 = link.rest
	var now := (link.post as Vector3).rotated(Vector3.UP, angle) - node.position
	node.basis = Basis(Quaternion(rest.normalized(), now.normalized())) * _along(rest.normalized(), now.length() / rest.length())


# Scale by `ratio` along the unit vector `u`.
static func _along(u: Vector3, ratio: float) -> Basis:
	var k := ratio - 1.0
	return Basis(RIGHT + u * (k * u.x), Vector3.UP + u * (k * u.y), Vector3.BACK + u * (k * u.z))


# Angle about +X of a direction in the hinge's plane.
static func _angle(v: Vector3) -> float:
	return atan2(-v.y, v.z)
