"""Design trials 03, 08, 09, 13. Synthetic inputs, SI units, positive NED yaw.
Run python3 -B research/aircraft-effects/concept_probe.py from the repository root.
"""
from math import atan2, cos, degrees, floor, radians, sin

import numpy as np


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unit(v):
    n = np.linalg.norm(v)
    if not np.isfinite(n) or n < 1e-10:
        raise ValueError("unusable vector")
    return v/n


def midnight():
    # Fixed distant direction through a transparent patch. Only the aperture rolls.
    landmark = unit(np.array([10., 2., -1.]))
    lateral = []
    for angle in range(361):
        s, c = sin(radians(angle)), cos(radians(angle))
        roll = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
        local = roll.T @ landmark
        lateral.append(local[1])
        recovered = roll @ local
        require(np.linalg.norm(recovered-landmark) < 1e-12, "03 rolling ridge")
    require(lateral[0] > 0 > lateral[180], "03 landmark did not swap panels")
    # Circular interpolation between two panoramas, twelve hours ahead.
    for hour, wanted in [(0, 1), (6, .5), (12, 0), (18, .5), (24, 1)]:
        other = (hour+12) % 24
        day = .5-.5*cos(other*np.pi/12)
        require(abs(day-wanted) < 1e-12, "03 midnight seam")
    print("03 | 361 roll angles, one fixed world ray, five time samples")


def passenger():
    def forward(yaw):
        return np.array([cos(radians(yaw)), sin(radians(yaw))])

    def turn(a, b):
        u, v = forward(a), forward(b)
        return degrees(atan2(u[0]*v[1]-u[1]*v[0], u@v))

    # Right side socket on a synthetic level 90 degree release. No camera input.
    body_to_ned = np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1]])
    origin = np.array([22., 0., -6.])
    pilot = np.array([0., 0., -1.7])
    socket = np.array([0.4, 0.45, 0.05])
    ray = body_to_ned.T @ (pilot-origin)
    require(np.allclose(ray, [0, 22, 4.3]), "08 datum or pilot eye")
    gaze = unit(ray-socket)
    world_eye = origin+body_to_ned@socket
    require(np.linalg.norm(world_eye+21.968727773815214*(body_to_ned@gaze)-pilot) < 1e-10,
            "08 socket misses pilot")
    reverse = body_to_ned @ np.diag([-1, -1, 1])
    back = reverse.T @ (pilot-origin)
    require(gaze[1] > 0 and back[2] == ray[2] and unit(back-socket)[1] < 0, "08 back of eye")
    for offset in ([0., 0., 0.], [15., -20., 5.]):
        local = body_to_ned.T @ ((pilot+offset)-(origin+offset))
        require(np.linalg.norm(unit(local-socket)-gaze) < 1e-12, "08 changed reference origin")
    require(np.allclose([turn(359, 1), turn(1, 359), turn(90, 90)], [2, -2, 0]), "08 yaw seam")
    print(f"08 | direction before socket {ray}, gaze {np.round(gaze, 5)}, turn +2/-2 degrees")


def chord():
    target = 60*196/3

    def band(cents):
        return target * np.exp2(np.array([-cents, cents])/1200.)

    lo, hi = band(5)
    off_lo, off_hi = band(10)
    dwell = 0
    locked = False

    def step(rpm):
        nonlocal dwell, locked
        if not off_lo <= rpm <= off_hi:
            dwell, locked = 0, False
        elif not locked:
            dwell = dwell+1 if lo <= rpm <= hi else 0
            locked = dwell >= 48
        return locked

    for edge in (lo, hi):
        require(not any(step(edge) for _ in range(47)), "09 early moth")
        require(not step(3940), "09 dwell leak")
        require(not any(step(edge) for _ in range(47)) and step(edge), "09 missing lock")
        require(step(off_lo) and step(off_hi) and not step(off_hi+0.01), "09 release")
    for off in (float("nan"), off_lo-.01, 0.):
        require(not any(step(target) for _ in range(47)) and step(target), "09 relock")
        require(not step(off), "09 missing evidence")
    t = np.arange(240)/240
    require(np.allclose(np.cos(2*np.pi*196*t), np.cos(2*np.pi*44*t)), "09 alias control")
    print(f"09 | lock {lo:.3f}..{hi:.3f}, hold {off_lo:.3f}..{off_hi:.3f} rpm")


def accordion():
    # Plane yaw only. Sign noise on alternate poses exercises shortest-sign interpolation.
    def pose(t, rate):
        angle = radians(t*rate/240)/2
        return np.array([cos(angle), sin(angle)])  # scalar, z

    def read(history, t):
        lo = floor(t)
        a, b = history[lo], history[lo+1]
        if a@b < 0:
            b = -b
        return unit(a + (b-a)*(t-lo))

    def slice_yaw(history, fraction, i):
        t = -1+fraction-36*i/180
        q = read(history, t) if t < 0 else history[0]
        return atan2(2*q[0]*q[1], q[0]**2-q[1]**2)

    for rate in (90, -90, 0):
        history = {t: pose(t, rate)*(-1 if t % 2 else 1) for t in range(-37, 1)}
        for fraction in (0, .125, .5, .999999, 1):
            for i in range(181):
                yaw = slice_yaw(history, fraction, i)
                reference = radians(rate)*((fraction-1)/240 - .15*i/180)
                require(abs(yaw-reference) < 1e-8, "13 shortest path or delay")
            nose = slice_yaw(history, fraction, 0)
            offsets = [-800*sin(slice_yaw(history, fraction, i)-nose) for i in (0, 90, 180)]
            require(np.allclose(offsets, np.sign(rate)*np.array([0, 94.030, 186.756]),
                                rtol=0, atol=.001), "13 marker offsets")
    # At the apex of an S-turn, both halves retain the smooth orientation history.
    history = {t: pose(-(t+18)**2/36, 90) for t in range(-37, 1)}
    samples = [slice_yaw(history, 1, i) for i in range(181)]
    require(np.argmax(samples) == 90 and samples[89] < samples[90] > samples[91]
            and abs(samples[0]-samples[-1]) < 1e-10, "13 missing turn reversal")
    delta = 90*36/240
    displacement = 800*sin(radians(delta))
    require(abs(displacement-186.756) < 0.001, "13 tail offset")
    print(f"13 | 181 slices, delay {delta} degrees, lateral {displacement:.3f} mm,"
          f" translation avoided {20*36/240:.1f} m")


if __name__ == "__main__":
    midnight()
    passenger()
    chord()
    accordion()
