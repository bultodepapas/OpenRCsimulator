"""Exact manufactured impact at a translated body datum. Run with Python's standard library."""

import json
from fractions import Fraction


def row(*entries):
    return [Fraction(str(value)) for value in entries]


def dot(left, right):
    return sum(a * b for a, b in zip(left, right))


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def skew(v):
    x, y, z = v
    return [[0, -z, y], [z, 0, -x], [-y, x, 0]]


def add(a, b):
    return [x + y for x, y in zip(a, b)]


def solve(matrix, vector):
    """Exact elimination for the fixed positive definite fixture matrices."""
    augmented = [list(coefficients) + [rhs] for coefficients, rhs in zip(matrix, vector)]
    for i in range(len(vector)):
        pivot = augmented[i][i]
        augmented[i] = [entry / pivot for entry in augmented[i]]
        for k in range(len(vector)):
            if k != i:
                factor = augmented[k][i]
                augmented[k] = [x - factor * y for x, y in zip(augmented[k], augmented[i])]
    return [equation[-1] for equation in augmented]


def energy(matrix, velocity):
    return sum(dot(coefficients, velocity) * speed for coefficients, speed in zip(matrix, velocity)) / 2


def fixture():
    mass = Fraction(1)
    cg = row(0.04, -0.03, 0.02)
    point = row(0.10, 0.04, -0.02)
    spin = [1, -1, -1, 1]
    shaft_inertia = row(0.000006, 0.000007, 0.0000075, 0.0000065)
    free_inertia = [row(0.002, 0.0002, 0.0001), row(0.0002, 0.003, -0.0002), row(0.0001, -0.0002, 0.004)]
    initial_shafts = row(-0.1, 800, -600, 0)
    impulse = row(0, 0.02, 0)
    restitution = Fraction(1, 5)
    skew_cg = skew(cg)

    # Spatial locked inertia is taken about the translated origin. At the CG
    # the z-z entry equals the free inertia entry plus all polar inertias.
    matrix = [[Fraction(0)] * 10 for _ in range(10)]
    for i in range(3):
        matrix[i][i] = mass
        for k in range(3):
            matrix[i][k + 3] = -mass * skew_cg[i][k]
            matrix[i + 3][k] = mass * skew_cg[i][k]
            shift = mass * (int(i == k) * dot(cg, cg) - cg[i] * cg[k])
            matrix[i + 3][k + 3] = free_inertia[i][k] + shift
    matrix[5][5] += sum(shaft_inertia)
    for i, inertia in enumerate(shaft_inertia):
        matrix[6 + i][6 + i] = inertia
        matrix[5][6 + i] = matrix[6 + i][5] = -spin[i] * inertia

    moment_at_origin = cross(point, impulse)
    arm = [p - c for p, c in zip(point, cg)]
    moment_at_cg = cross(arm, impulse)
    wrench = impulse + moment_at_origin + [Fraction(0)] * 4
    delta = solve(matrix, wrench)
    assert [dot(coefficients, delta) for coefficients in matrix] == wrench
    assert delta[3:6] == solve(free_inertia, moment_at_cg)
    assert add(delta[:3], cross(delta[3:6], cg)) == [j / mass for j in impulse]
    assert moment_at_origin == add(moment_at_cg, cross(cg, impulse))
    assert all(delta[6 + i] == spin[i] * delta[5] for i in range(4))

    delta_normal = add(delta[:3], cross(delta[3:6], point))[1]
    normal_before = -delta_normal / (1 + restitution)
    normal_after = normal_before + delta_normal
    before = row(0, normal_before, 0, 0, 0, 0) + initial_shafts
    after = add(before, delta)
    delta_energy = energy(matrix, after) - energy(matrix, before)
    assert normal_after == -restitution * normal_before
    assert delta_energy == impulse[1] * (normal_before + normal_after) / 2
    assert delta_energy == -Fraction(10447, 29652500)
    assert before[6] < 0 < after[6] and before[9] == 0 < after[9]

    values = {
        "datum_angular_impulse_N_m_s": moment_at_origin, "cg_angular_impulse_N_m_s": moment_at_cg,
        "delta_omega_rad_s": delta[3:6], "shafts_after_rad_s": after[6:],
        "normal_before_after_m_s": [normal_before, normal_after], "delta_K_J": [delta_energy],
    }
    return {name: [str(value) for value in entries] for name, entries in values.items()}


if __name__ == "__main__":
    print(json.dumps(fixture(), sort_keys=True))
