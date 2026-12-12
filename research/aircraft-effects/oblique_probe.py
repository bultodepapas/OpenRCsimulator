"""E1 neutral Corsair, both outer tips. Run python3 -B research/aircraft-effects/oblique_probe.py.

Test point correspondences and synthetic foreground depths in a pinhole camera.
Vertices include hidden surfaces and duplicates. No rasterization or GPU results.
"""

from hashlib import sha256

import numpy as np

from lens_probe import DIGEST, FOCAL_PX, GLB, control, primitive

RADIUS = 0.134  # metres, with the optical center as origin


def require(condition, message):
    if not np.all(condition):
        raise ValueError(message)


def divide(h):
    require(h[:, 2] > 0, "nonpositive homogeneous denominator")
    return h[:, :2] / h[:, 2:]


def usable(h, size, depth=np.inf):
    # Linear camera depth in metres. Keep a half-texel margin for a point lookup.
    xy, w = h[:, :2], h[:, 2]
    inside = ((xy >= 0.5*w[:, None]) & (xy <= (size - 0.5)*w[:, None])).all(1)
    return (w > 0.05) & inside & (depth >= w)


def inner(q):
    r = np.linalg.norm(q, axis=1, keepdims=True)
    require((1 <= r) & (r < 2), "tip echo left the negative branch")
    return q * (control(r) / r)


def strip(plane, center, cosine):
    # Level horizon. Recover 361 clockwise screen bearings on the physical r=2
    # ring. Undo X foreshortening and the head-on half-turn to construct each ray.
    theta = np.radians(np.arange(361))
    rays = np.column_stack((np.cos(theta)/cosine, np.sin(theta)))
    q = -2*rays / np.linalg.norm(rays, axis=1, keepdims=True)
    x, y = (divide(np.column_stack((q, np.ones(len(q)))) @ plane.T) - center).T
    screen = np.unwrap(np.arctan2(y, x))
    local = np.unwrap(np.arctan2(-q[:, 1], -q[:, 0]))
    require(abs(screen - theta) < 1e-10, "horizon changed phase or direction")
    drift = np.degrees(abs(local - theta)).max()
    require(7.60 < drift < 7.62, "local angle control changed")
    print(f"Horizon | 1 clockwise screen turn | local angle peak drift {drift:.3f} deg")


def view(tips, yaw, distance, offset=(0, 0), height=1080):
    # Positive yaw puts the eye on the +X side. Screen right is -X head-on.
    s, c = np.sin(np.radians(yaw)), np.cos(np.radians(yaw))
    f = FOCAL_PX * height / 1080
    size = np.array([height * 16/9, height])
    center = size/2 + offset
    forward = np.array([-s, 0, c])
    eye = -distance * forward
    camera = np.vstack((f*np.array([[-c, 0, -s], [0, -1, 0]]) + np.outer(center, forward), forward))
    # Columns Hx, Hy, H0. The endpoint secants B and center derivative J differ at yaw.
    plane = camera @ np.column_stack((RADIUS*np.eye(3)[:, :2], -eye))
    axes = plane[:2, :2] - np.outer(center, plane[2, :2])
    b = axes / (distance + plane[2, :2])
    j = axes / distance
    minor = [np.linalg.svd(m, compute_uv=False)[-1] for m in (b, j)]
    require(abs(minor[1] - f*RADIUS*c/distance) < 1e-10, "incorrect center derivative")

    # Reference: intersect eye-to-tip rays with Z=0. Invert the original signed
    # curve analytically and project the corresponding *destination* in 3D.
    rays = tips - eye
    target = rays @ camera.T
    require(usable(target, size), "reference tip outside viewport")
    scale = -eye[2] / rays[:, 2:]
    u = (eye[:2] + scale*rays[:, :2]) / RADIUS
    length = np.linalg.norm(u, axis=1, keepdims=True)
    k = length / 4.8
    q = -u/length * (np.hypot(k, 4) - k)/2
    destination = (np.column_stack((q*RADIUS, np.zeros(len(q)))) - eye) @ camera.T
    require(usable(destination, size), "reference echo outside viewport")
    pixels = divide(destination)

    # Test both lookups at the same pixels. Identity alone would hide B's error.
    affine = center + inner((pixels - center) @ np.linalg.inv(b).T) @ b.T
    local = divide(np.column_stack((pixels, np.ones(len(q)))) @ np.linalg.inv(plane).T)
    source = np.column_stack((inner(local), np.ones(len(q)))) @ plane.T
    actual = divide(target)
    error = [np.linalg.norm(result - actual, axis=1).max() for result in (affine, divide(source))]
    require(error[1] < 1e-8, "physical lookup missed a tip")
    require(abs(source[:, 2] - scale[:, 0]*target[:, 2]) < 1e-10, "wrong source plane depth")
    require(usable(source, size, target[:, 2]), "rejected an unobstructed tip")
    pole = source[:, 2] - 0.05
    require(~usable(source, size, pole), "accepted foreground 50 mm nearer than the source plane")
    print(f"{yaw:4} {distance:5.2f} {height:5} {minor[0]:7.3f} {minor[1]:7.3f} {error[0]:9.3f} {error[1]:9.3f}")

    if yaw == 40 and distance == 3:
        near = tips[:, 0] > 0
        wrong_tip = target[:, 2] < destination[:, 2]
        wrong_pole = pole >= destination[:, 2]
        require((wrong_tip == near) & (wrong_pole == ~near), "depth controls changed")
        print(f"Destination depth would reject {wrong_tip.sum()} near-tip vertices "
              f"and admit foreground on {wrong_pole.sum()} far-tip rays")
        edge = np.array([[14.4, 0, 1]]) @ plane.T
        limit = 14.4*abs(b[0, 0])
        reach = center[0] - actual[near, 0]
        require(reach > limit, "affine crop no longer clips every near-tip vertex")
        require(~usable(edge, size), "accepted an out-of-frame source")
        print(f"Horizontal reach (px) | affine {limit:.3f} | near tip {reach.min():.3f}..{reach.max():.3f} "
              f"| +14.4 physical {center[0] - divide(edge)[0, 0]:.3f} (outside)")
        strip(plane, center, c)
    return minor, error[0]


def main():
    require(sha256(GLB.read_bytes()).hexdigest() == DIGEST, "Midnight GLB digest mismatch")
    parts = []
    for side in ("left", "right"):
        points, _ = primitive(f"wing_{side}_fixed", "paint_wing_tip")
        # The left material also occurs much farther inboard.
        parts.append(points[np.abs(points[:, 0]) >= 1.30])
    require([len(p) for p in parts] == [2025, 2437], "outer tip selection changed")
    tips = np.vstack(parts) + [0, 0, 0.365]
    print(" yaw     m     H   B_min   J_min  max affine/full error (px)")
    _, front = view(tips, 0, 4.8)
    _, shifted = view(tips, 20, 3.7, (-123.25, 72.125))
    plus, _ = view(tips, 40, 3.7)
    minus, _ = view(tips, -40, 3.7)
    require(plus[0] >= 32 > minus[0] and min(plus[1], minus[1]) >= 32, "tier control changed")
    _, resized = view(tips, 20, 3.7, (-123.25, 72.125), 1440)
    require(front < 1e-8 and shifted > 20 and abs(resized/shifted - 4/3) < 1e-10, "affine controls changed")
    view(tips, 40, 3.0)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        raise SystemExit(f"oblique_probe: {error}") from error
