"""SC-HUM-15 posing: stance, arms and hands of the field people, solved on the joints a person has.

generate_people.py calls this after it has loaded a CC0 base pose. MPFB's default rig splits the upper arm, forearm,
thigh and shin into two bones each. A chain IK bends those splits too, which curves the limbs like rubber, so every
limb is solved here as two rigid segments with one hinge, and only the twist is shared between the split bones.

Frame: the rig's armature space in metres; the person faces -Y, their left is +X, up is +Z.
"""
import json
import math

from mathutils import Matrix, Quaternion, Vector

UP, FRONT = Vector((0.0, 0.0, 1.0)), Vector((0.0, -1.0, 0.0))
SIDES = (('L', 1.0), ('R', -1.0))


def frame(first, second):
    """Rotation matrix whose X axis is `first` and whose Y axis leans to `second`."""
    x = Vector(first).normalized()
    y = Vector(second)
    y = (y - x * y.dot(x)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def turn(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 3, axis)


def twist_about(rotation, axis):
    """The part of `rotation` (3x3) that turns about `axis`, in radians within +-pi."""
    q = rotation.to_quaternion()
    angle = 2.0 * math.atan2(Vector((q.x, q.y, q.z)).dot(axis.normalized()), q.w)
    return (angle + math.pi) % (2.0 * math.pi) - math.pi


class Body:
    """Forward kinematics of the rig without Blender's dependency graph: thousands of finger fits take a second."""

    def __init__(self, rig):
        self.rig = rig
        self.rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
        self.parent = {b.name: b.parent.name if b.parent else None for b in rig.data.bones}
        self.tail = {b.name: b.matrix_local.inverted() @ b.tail_local for b in rig.data.bones}
        self.order = [b.name for b in rig.data.bones]  # Blender lists parents first
        self.children = {name: [c for c in self.order if self.parent[c] == name] for name in self.order}
        self.link = {name: (self.rest[p].inverted() @ self.rest[name]) if (p := self.parent[name]) else self.rest[name].copy()
                     for name in self.order}
        self.basis = {name: rig.pose.bones[name].matrix_basis.copy() for name in self.order}
        self.pose = {}
        for name in self.order:
            self._place(name)

    def _place(self, name):
        parent = self.parent[name]
        base = self.pose[parent] @ self.link[name] if parent else self.link[name]
        self.pose[name] = base @ self.basis[name]

    def refresh(self, name):
        self._place(name)
        for child in self.children[name]:
            self.refresh(child)

    def head(self, name):
        return self.pose[name].translation.copy()

    def end(self, name):
        return self.pose[name] @ self.tail[name]

    def rest_head(self, name):
        return self.rest[name].translation.copy()

    def orient(self, name, turned):
        """Turn a bone by `turned` (3x3, armature space) away from its rest orientation, whatever its parent does."""
        parent = self.parent[name]
        base = self.pose[parent] @ self.link[name] if parent else self.link[name]
        self.basis[name] = (base.to_3x3().inverted() @ turned @ self.rest[name].to_3x3()).to_4x4()
        self.refresh(name)

    def turned(self, name):
        """How far a posed bone is turned from rest (3x3, armature space)."""
        return self.pose[name].to_3x3() @ self.rest[name].to_3x3().inverted()

    def set_local(self, name, rotation):
        self.basis[name] = rotation.to_matrix().to_4x4()
        self.refresh(name)

    def write(self):
        """Hand the solved pose to Blender."""
        for name in self.order:
            bone = self.rig.pose.bones[name]
            bone.rotation_mode = 'QUATERNION'
            bone.matrix_basis = self.basis[name]


# --- Limbs -------------------------------------------------------------------------------------------------------
def two_bones(root, target, upper, lower, pole):
    """Middle joint of a two-segment limb that reaches `target`, bent toward `pole` (a direction)."""
    reach = target - root
    distance = min(reach.length, (upper + lower) * 0.9995)
    along = reach.normalized()
    side = (pole - along * pole.dot(along)).normalized()
    a = (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
    middle = root + along * a + side * math.sqrt(max(0.0, upper * upper - a * a))
    return middle, root + along * distance


def solve_limb(body, bones, target, pole, end_turn, share=(0.5, 0.15, 0.65)):
    """bones = (upper 1, upper 2, lower 1, lower 2, end). `end_turn` is the turn of the hand or foot from rest.
    `share`: how much of the shoulder's twist the first bone takes, and of the forearm's twist its two bones."""
    u1, u2, l1, l2, end = bones
    r0, r1, r2 = body.rest_head(u1), body.rest_head(l1), body.rest_head(end)
    root = body.head(u1)
    middle, tip = two_bones(root, target, (r1 - r0).length, (r2 - r1).length, pole)
    hinge0 = (r1 - r0).cross(r2 - r1)
    hinge = (middle - root).cross(tip - middle)
    if hinge.length < 1e-5:
        hinge = (tip - root).cross(-pole)
    upper = frame(middle - root, hinge) @ frame(r1 - r0, hinge0).transposed()
    lower = frame(tip - middle, hinge) @ frame(r2 - r1, hinge0).transposed()
    axis = (middle - root).normalized()
    held = twist_about(upper @ body.turned(body.parent[u1]).inverted(), axis)
    body.orient(u1, Matrix.Rotation(-held * (1.0 - share[0]), 3, axis) @ upper)
    body.orient(u2, upper)
    axis = (tip - middle).normalized()
    twist = twist_about(end_turn @ lower.inverted(), axis)
    body.orient(l1, Matrix.Rotation(twist * share[1], 3, axis) @ lower)
    body.orient(l2, Matrix.Rotation(twist * share[2], 3, axis) @ lower)
    body.orient(end, end_turn)
    bend = math.degrees(math.acos(max(-1.0, min(1.0, (middle - root).normalized().dot(axis)))))
    return {'bend': round(bend, 1), 'twist': round(math.degrees(twist), 1), 'short_mm': round((target - tip).length * 1000, 1),
            'middle': [round(c, 3) for c in middle]}


ARM = ('upperarm01', 'upperarm02', 'lowerarm01', 'lowerarm02', 'wrist')
LEG = ('upperleg01', 'upperleg02', 'lowerleg01', 'lowerleg02', 'foot')


def limb(names, side):
    return tuple(name + '.' + side for name in names)


def hand_turn(body, side, forward, index_side):
    """Turn that points the hand (wrist to middle knuckle) along `forward`, with the index finger toward `index_side`."""
    wrist = body.rest_head('wrist.' + side)
    knuckles = [body.rest_head('finger%d-1.%s' % (f, side)) for f in (2, 3, 5)]
    return frame(forward, index_side) @ frame(knuckles[1] - wrist, knuckles[0] - knuckles[2]).transposed()


def wrist_bend(body, side):
    """Angle between the forearm and the hand: a relaxed wrist stays below about 30 degrees."""
    fore = body.head('wrist.' + side) - body.head('lowerarm01.' + side)
    hand = body.head('finger3-1.' + side) - body.head('wrist.' + side)
    return round(math.degrees(fore.angle(hand)), 1)


def reach(body, side, wrist, pole, forward, index_side, shoulder=(0.0, 0.0)):
    """One arm: hand at `wrist` turned as asked. `shoulder` = (lift, forward) of the collar bone in degrees."""
    sign = 1.0 if side == 'L' else -1.0
    chest = body.turned('spine01')
    collar = chest @ turn('Y', -sign * shoulder[0]) @ turn('Z', -sign * shoulder[1])
    body.orient('clavicle.' + side, collar)
    body.orient('shoulder01.' + side, collar)
    report = solve_limb(body, limb(ARM, side), Vector(wrist), Vector(pole), hand_turn(body, side, forward, index_side))
    report['wrist'] = wrist_bend(body, side)
    return report


# --- Stance ------------------------------------------------------------------------------------------------------
def stand(body, spec):
    """Weight on one leg, as people stand: the hips shift over it and drop on the free side, the free knee gives, the
    spine curves back so that the head stays over the feet, and the feet turn out.

    spec: weight 'L' or 'R'; width between the ankles; ahead = how far the free foot is in front; toes = turn-out of
    the standing and the free foot; shift, drop, pelvis_yaw, chest_yaw, lean, slouch; head = (yaw, pitch, tilt)."""
    side = spec.get('weight', 'L')
    sign = 1.0 if side == 'L' else -1.0
    free = 'R' if side == 'L' else 'L'
    width, ahead = spec.get('width', 0.23), spec.get('ahead', 0.06)
    toes = spec.get('toes', (9.0, 20.0))
    ankle = body.rest_head('foot.' + side).z
    feet = {side: Vector((sign * width * 0.5, 0.02, ankle)), free: Vector((-sign * width * 0.5, 0.02 - ahead, ankle))}
    foot_yaw = {side: sign * toes[0], free: -sign * toes[1]}
    # Hips: +Y roll lowers the +X side.
    pelvis = turn('Z', spec.get('pelvis_yaw', 0.0)) @ turn('Y', -sign * spec.get('drop', 4.0))
    body.orient('root', pelvis)
    hip = 'upperleg01.' + side
    knee_give = spec.get('stand_knee', 5.0)
    thigh = (body.rest_head('lowerleg01.' + side) - body.rest_head(hip)).length
    shin = (body.rest_head('foot.' + side) - body.rest_head('lowerleg01.' + side)).length
    leg = math.sqrt(thigh ** 2 + shin ** 2 + 2 * thigh * shin * math.cos(math.radians(knee_give)))
    # The standing hip comes nearly over its ankle; the height follows from the almost straight leg.
    over = Vector((sign * (width * 0.5 + spec.get('hip_out', 0.012)), 0.045, 0.0))
    foot = feet[side]
    flat = math.hypot(over.x - foot.x, over.y - foot.y)
    over.z = foot.z + math.sqrt(leg * leg - flat * flat)
    body.basis['root'].translation = body.link['root'].to_3x3().inverted() @ (over - body.head(hip))  # orient() cleared it
    body.refresh('root')
    report = {}
    for s in (side, free):
        out = 1.0 if s == 'L' else -1.0
        body.orient('pelvis.' + s, pelvis)
        yaw = turn('Z', foot_yaw[s])
        knee = yaw @ Vector((0.0, -1.0, 0.0)) + Vector((out * 0.05, 0.0, 0.0))
        report['leg_' + s] = solve_limb(body, limb(LEG, s), feet[s], knee, yaw, share=(0.4, 0.3, 0.6))
    # Spine: each vertebra group takes its part of the way from the tilted pelvis to the counter-tilted chest.
    chest = turn('Z', spec.get('chest_yaw', 0.0)) @ turn('Y', sign * spec.get('counter', 2.5)) @ turn('X', spec.get('lean', 0.0))
    start, stop = pelvis.to_quaternion(), chest.to_quaternion()
    slouch = spec.get('slouch', 3.0)
    for name, part, curl in (('spine05', 0.15, 0.0), ('spine04', 0.35, 0.0), ('spine03', 0.6, 0.0), ('spine02', 0.85, 0.35), ('spine01', 1.0, 1.0)):
        body.orient(name, start.slerp(stop, part).to_matrix() @ turn('X', slouch * curl))
    look(body, spec.get('head', (0.0, 0.0, 0.0)), spec.get('neck_ahead', 5.0))
    return report


def look(body, head, ahead=5.0):
    """Head turned (yaw to their left, pitch down, tilt) in degrees from level; the neck carries half of it."""
    yaw, pitch, tilt = head
    level = turn('Z', yaw) @ turn('X', pitch) @ turn('Y', tilt)
    start, stop = body.turned('spine01').to_quaternion(), level.to_quaternion()
    for name, part in (('neck01', 0.2), ('neck02', 0.4), ('neck03', 0.65)):
        body.orient(name, start.slerp(stop, part).to_matrix() @ turn('X', ahead))
    body.orient('head', level)


# --- Hands -------------------------------------------------------------------------------------------------------
# Flesh around a finger bone, metres: knuckle, middle joint, tip (index to little scale with the hand).
FLESH = (0.0095, 0.0082, 0.0070)


def flex(side, spread, degrees):
    """MPFB fingers flex about local Z (+ left, - right); local X spreads them."""
    sign = 1.0 if side == 'L' else -1.0
    return Quaternion((1.0, 0.0, 0.0), math.radians(spread)) @ Quaternion((0.0, 0.0, 1.0), math.radians(sign * degrees))


def set_finger(body, side, finger, values):
    """values = (spread, knuckle, middle, tip) in degrees."""
    body.basis['finger%d-2.%s' % (finger, side)] = flex(side, 0.0, values[2]).to_matrix().to_4x4()
    body.basis['finger%d-3.%s' % (finger, side)] = flex(side, 0.0, values[3]).to_matrix().to_4x4()
    body.set_local('finger%d-1.%s' % (finger, side), flex(side, values[0], values[1]))


def curl(body, side, amount, thumb=(-15.0, 8.0, 10.0, 12.0)):
    """Loose fingers: each a little more bent than the one before, from the index to the little finger."""
    for finger, extra in ((2, 0.0), (3, 5.0), (4, 9.0), (5, 13.0)):
        spread = {2: -3.0, 3: -1.0, 4: 1.0, 5: 4.0}[finger]
        set_finger(body, side, finger, (spread, amount + extra, amount * 1.35 + extra, amount * 0.7 + extra * 0.5))
    set_finger(body, side, 1, thumb)


def descend(cost, start, steps, rounds=60):
    """Coordinate descent with shrinking steps: enough for four joint angles, and repeatable."""
    best, value = list(start), cost(start)
    steps = list(steps)
    for _ in range(rounds):
        moved = False
        for i in range(len(best)):
            for way in (1.0, -1.0):
                trial = list(best)
                trial[i] += way * steps[i]
                v = cost(trial)
                if v < value - 1e-9:
                    best, value, moved = trial, v, True
                    break
        if not moved:
            steps = [s * 0.5 for s in steps]
            if max(steps) < 0.4:
                break
    return best, value


def depth_outside(tree, point):
    """Signed distance to a closed surface: positive outside."""
    near, normal, _index, gap = tree.find_nearest(point)
    if near is None:
        return 1.0
    return gap if (point - near).dot(normal) >= 0.0 else -gap


def finger_points(body, side, finger):
    for joint in (1, 2, 3):
        name = 'finger%d-%d.%s' % (finger, joint, side)
        head, end = body.head(name), body.end(name)
        for along in (0.35, 0.7, 1.0):
            radius = FLESH[joint - 1] + (FLESH[min(2, joint)] - FLESH[joint - 1]) * along
            yield head.lerp(end, along), radius * (0.85 if finger == 5 else 1.0)


def grip_finger(body, side, finger, tree, target, start):
    """Wrap one finger around a surface: the pad reaches `target`, no part sinks in, and the joints bend together
    the way a tendon pulls them."""
    def cost(v):
        spread, knuckle, middle, tip = v
        set_finger(body, side, finger, v)
        pad = body.end('finger%d-3.%s' % (finger, side))
        total = ((pad - target).length * 100.0) ** 2 * 0.6
        for point, radius in finger_points(body, side, finger):
            gap = depth_outside(tree, point) - radius
            total += (gap * 1000.0) ** 2 * (2.0 if gap < 0.0 else 0.012)
        total += ((tip - 0.62 * middle) / 14.0) ** 2 + (spread / 7.0) ** 2
        for angle, low, high in ((knuckle, -5.0, 88.0), (middle, 6.0, 100.0), (tip, 2.0, 62.0)):
            total += max(0.0, low - angle, angle - high) ** 2
        return total
    best, value = min((descend(cost, s, (6.0, 12.0, 12.0, 10.0)) for s in start), key=lambda r: r[1])
    cost(best)
    return [round(v, 1) for v in best], round(min(depth_outside(tree, p) - r for p, r in finger_points(body, side, finger)) * 1000, 1)


def thumb_pad(body, side):
    """The skin point that touches the stick: 60 % along the last bone, on the side the thumb bends to."""
    name = 'finger1-3.' + side
    head, end = body.head(name), body.end(name)
    along = (end - head).normalized()
    z = body.pose[name].to_3x3().col[2] * (1.0 if side == 'L' else -1.0)
    return head.lerp(end, 0.62) + z.cross(along).normalized() * 0.0075


def place_thumb(body, side, tree, target, start):
    """The thumb pad on the stick. Its root swings and turns; the two outer joints only bend."""
    rest = [body.basis['finger1-%d.%s' % (j, side)].copy() for j in (1, 2, 3)]
    def apply(v):
        spread, bend, roll, middle, tip = v
        sign = 1.0 if side == 'L' else -1.0
        body.basis['finger1-2.' + side] = flex(side, 0.0, middle).to_matrix().to_4x4()
        body.basis['finger1-3.' + side] = flex(side, 0.0, tip).to_matrix().to_4x4()
        body.set_local('finger1-1.' + side, flex(side, spread, bend) @ Quaternion((0.0, 1.0, 0.0), math.radians(sign * roll)))
    def cost(v):
        apply(v)
        total = ((thumb_pad(body, side) - target).length * 1000.0) ** 2 * 0.5
        for joint in (1, 2, 3):
            name = 'finger1-%d.%s' % (joint, side)
            head, end = body.head(name), body.end(name)
            for along in (0.5, 1.0):
                gap = depth_outside(tree, head.lerp(end, along)) - (0.010, 0.0090, 0.0065)[joint - 1]
                if gap < 0.0:
                    total += (gap * 1000.0) ** 2 * 1.5
        spread, bend, roll, middle, tip = v
        total += (spread / 25.0) ** 2 + (bend / 25.0) ** 2 + (roll / 22.0) ** 2 + ((middle - 18.0) / 14.0) ** 2 + ((tip - 22.0) / 14.0) ** 2
        for angle, low, high in ((middle, -4.0, 52.0), (tip, -8.0, 65.0), (abs(spread), 0.0, 48.0), (abs(bend), 0.0, 45.0), (abs(roll), 0.0, 45.0)):
            total += max(0.0, low - angle, angle - high) ** 2
        return total
    best, _ = min((descend(cost, s, (10.0, 10.0, 10.0, 10.0, 10.0), 90) for s in start), key=lambda r: r[1])
    apply(best)
    return [round(v, 1) for v in best], round((thumb_pad(body, side) - target).length * 1000, 1)


# --- Pilot -------------------------------------------------------------------------------------------------------
# Points in the transmitter's own frame, right half, metres from the middle of the two sticks (X right, -Y out of the
# face toward the pilot, +Z up the case). The palm lies on the case's side, the last three fingers wrap onto the ridged
# grips behind and the index finger lies high on the back, near the shoulder wheels, as thumb pilots hold it.
HAND = {
    'wrist': (0.1115, -0.036, -0.083),
    'forward': (-0.05, 0.72, 0.69),
    'index_side': (0.0, -0.69, 0.72),
    'tips': {2: (0.058, 0.064, 0.022), 3: (0.056, 0.066, 0.000), 4: (0.056, 0.066, -0.019), 5: (0.062, 0.064, -0.037)},
    'thumb': (0.050, -0.048, 0.0),
}


def hold_transmitter(body, radio_frame, tree, spec, scale=1.0):
    """Both arms and hands on a transmitter that already hangs at its place."""
    report = {}
    spin = radio_frame.to_3x3().normalized()
    lead = spec.get('thumbs', ((0.0, 0.0), (0.0, 0.0)))
    for side, sign in SIDES:
        def at(p):  # the pilot faces the radio: their left hand holds its -X side
            return radio_frame @ Vector((-sign * p[0], p[1], p[2])) / scale
        def way(p):
            return spin @ Vector((-sign * p[0], p[1], p[2]))
        elbow = spec.get('elbow_out', 0.30)
        arm = reach(body, side, at(HAND['wrist']), Vector((sign * elbow, 0.55, -0.8)), way(HAND['forward']), way(HAND['index_side']),
                    shoulder=(spec.get('shoulder_lift', -4.0), spec.get('shoulder_ahead', 6.0)))
        for finger in (2, 3, 4, 5):
            arm['f%d' % finger] = grip_finger(body, side, finger, tree, at(HAND['tips'][finger]),
                                              ((0.0, 30.0, 35.0, 20.0), (0.0, 60.0, 50.0, 30.0), (0.0, 15.0, 65.0, 35.0)))
        stick = lead[0 if side == 'L' else 1]
        thumb = Vector(HAND['thumb']) + Vector((stick[0] * -sign, 0.0, stick[1]))
        arm['thumb'] = place_thumb(body, side, tree, at(thumb),
                                   ((-10.0, 0.0, 0.0, 15.0, 20.0), (-30.0, 15.0, 10.0, 20.0, 20.0), (15.0, -15.0, 0.0, 20.0, 25.0),
                                    (-25.0, -20.0, -10.0, 25.0, 25.0), (0.0, 25.0, 15.0, 25.0, 25.0)))
        report[side] = arm
    return report


def show(name, report):
    print(name + '=' + json.dumps(report, sort_keys=True))
