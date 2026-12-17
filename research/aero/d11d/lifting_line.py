"""D11d independent reference (pure Python 3, no dependencies). Run: python3 research/aero/d11d/lifting_line.py

Discrete Prandtl lifting line and Weissinger (one chordwise panel) for equal-span strips; prints the known answers
that app/tests/test_strip_induced.gd checks the GDScript map against, a refinement table for the AR 5 rectangular
Ugly Stik wing, and the Stik calibration (section slope a0 so the 3-per-side wing carries CLa minus the tail share).
FWU-38 step 2 appends the antisymmetric section slope a0_A and the blended map for the Stik and one tapered wing.
Written independently of app/physics/aircraft_data.gd; it matches the knowledge base VLM
(docs/research/roadmap-investigations/02-aerodynamics-rc-scale.md, T2).
"""
import math


def solve(A, b):  # Gaussian elimination, partial pivot
    n = len(b); M = [row[:] + [b[i]] for i, row in enumerate(A)]
    for c in range(n):
        p = max(range(c, n), key=lambda r: abs(M[r][c])); M[c], M[p] = M[p], M[c]
        for r in range(c + 1, n):
            f = M[r][c] / M[c][c]
            for k in range(c, n + 1): M[r][k] -= f * M[c][k]
    x = [0.0] * n
    for r in range(n - 1, -1, -1):
        x[r] = (M[r][n] - sum(M[r][k] * x[k] for k in range(r + 1, n))) / M[r][r]
    return x

def strips(b, chord_at, n_side, equal_area=True):
    """Edges (a,b), centroid y, chord, width for 2*n_side strips (left tip -> right tip)."""
    half = b / 2
    # equal-span edges are fine for refinement; equal-area for a taper (rectangular: identical)
    edges = [half * k / n_side for k in range(n_side + 1)]
    right = [(edges[k], edges[k + 1]) for k in range(n_side)]
    out = []
    for (a, e) in reversed(right):
        out.append((-e, -a))
    out += right
    res = []
    for (a, e) in out:
        y = 0.5 * (a + e); c = chord_at(abs(y)); res.append(dict(a=a, b=e, y=y, c=c, w=e - a))
    return res

def K_matrix(st):
    n = len(st); K = [[0.0] * n for _ in range(n)]
    for i, si in enumerate(st):
        for j, sj in enumerate(st):
            # downwash/V at control point i from unit-Cl strip j: Gamma_j = 0.5 V c_j Cl_j; semi-infinite legs
            K[i][j] = sj['c'] / (8 * math.pi) * (1 / (si['y'] - sj['a']) - 1 / (si['y'] - sj['b']))
    return K

def responses(st, a0, S, b):
    n = len(st); K = K_matrix(st)
    A = [[(1.0 if i == j else 0.0) + a0 * K[i][j] for j in range(n)] for i in range(n)]
    # symmetric unit alpha
    cl = [a0 * x for x in solve(A, [1.0] * n)]
    CLa = sum(s['c'] * s['w'] * c for s, c in zip(st, cl)) / S
    # antisymmetric: alpha_i = 2 y_i/b per unit p_hat
    cl2 = [a0 * x for x in solve(A, [2 * s['y'] / b for s in st])]
    Clp = -sum(s['c'] * s['w'] * c * s['y'] for s, c in zip(st, cl2)) / (S * b)
    return CLa, Clp, K

b = 1.524; c = 0.3048; S = b * c; AR = b * b / S
print("AR %.3f" % AR)
# Sign check: uniform lift must induce positive (downward) induced angle everywhere.
st = strips(b, lambda y: c, 3); K = K_matrix(st)
print("sign check alpha_ind per unit Cl (all > 0):", [round(sum(row), 4) for row in K])
# Elliptic known answer (chord ~ sqrt(1-(2y/b)^2)) with many strips.
ce = lambda y: (4 * S / (math.pi * b)) * math.sqrt(max(1e-12, 1 - (2 * y / b) ** 2))
st = strips(b, ce, 200); CLa_e, _, _ = responses(st, 2 * math.pi, sum(s['c'] * s['w'] for s in st), b)
print("elliptic, 400 strips: CLa %.4f vs theory %.4f" % (CLa_e, 2 * math.pi / (1 + 2 / AR)))
print("AR 5 rectangular, a0 = 2pi, refinement (per side): n  CLa  Clp   [strip theory Clp = -a0/6 * (1-1/(4n^2))... ]")
for n in [3, 5, 10, 20, 40, 80]:
    st = strips(b, lambda y: c, n); CLa, Clp, _ = responses(st, 2 * math.pi, S, b)
    print("  %3d  %.4f  %.4f" % (n, CLa, Clp))

# --- Weissinger (one chordwise panel): bound vortex at c/4, control point at 3c/4, planar, unswept ---
def seg(p, p1, p2):
    """z-velocity at planar point p from a unit vortex segment p1->p2 (all z = 0)."""
    r1 = (p[0] - p1[0], p[1] - p1[1]); r2 = (p[0] - p2[0], p[1] - p2[1]); r0 = (p2[0] - p1[0], p2[1] - p1[1])
    cz = r1[0] * r2[1] - r1[1] * r2[0]
    if abs(cz) < 1e-14: return 0.0
    n1 = math.hypot(*r1); n2 = math.hypot(*r2)
    dot = r0[0] * (r1[0] / n1 - r2[0] / n2) + r0[1] * (r1[1] / n1 - r2[1] / n2)
    return dot / (4 * math.pi) * (1.0 / cz)  # (r1 x r2)_z / |r1 x r2|^2 * dot

def K_weissinger(st, far=1e5):
    n = len(st); K = [[0.0] * n for _ in range(n)]
    for i, si in enumerate(st):
        p = (si['c'] / 2.0, si['y'])  # x aft from the c/4 line: control point at 3c/4
        for j, sj in enumerate(st):
            A = (0.0, sj['a']); B = (0.0, sj['b'])
            w = seg(p, (far, sj['a']), A) + seg(p, A, B) + seg(p, B, (far, sj['b']))  # unit Gamma
            # per unit Cl_j: Gamma = 0.5 V c Cl; induced angle = -w/V (sign fixed below by the uniform-lift check)
            K[i][j] = -w * 0.5 * sj['c']
        K[i][i] -= 1.0 / (2.0 * math.pi)  # remove the 2-D self term: a0 carries it
    return K

def responses_w(st, a0, S, b):
    n = len(st); K = K_weissinger(st)
    A = [[(1.0 if i == j else 0.0) + a0 * K[i][j] for j in range(n)] for i in range(n)]
    cl = [a0 * x for x in solve(A, [1.0] * n)]
    CLa = sum(s['c'] * s['w'] * c for s, c in zip(st, cl)) / S
    cl2 = [a0 * x for x in solve(A, [2 * s['y'] / b for s in st])]
    Clp = -sum(s['c'] * s['w'] * c * s['y'] for s, c in zip(st, cl2)) / (S * b)
    return CLa, Clp

st = strips(b, lambda y: c, 3)
print("Weissinger sign check (row sums of K + self term, all > 0):", [round(sum(r) + 1 / (2 * math.pi), 4) for r in K_weissinger(st)])
print("AR 5 rectangular Weissinger, a0 = 2pi: n  CLa  Clp   (knowledge base VLM: 6/10/16 strips 4.32/4.17/4.08, -0.481/-0.449/-0.427 -> -0.40)")
for n in [3, 5, 8, 10, 20, 40, 80]:
    CLa, Clp = responses_w(strips(b, lambda y: c, n), 2 * math.pi, S, b)
    print("  %3d  %.4f  %.4f" % (n, CLa, Clp))

# Stik calibration cross-check: a0 so the 3-per-side Weissinger wing gives CLa - tail share.
target = 4.58 - 0.0956 / 0.4645148 * 1.75
st = strips(b, lambda y: c, 3)
lo, hi = 0.1, 50.0
for _ in range(80):
    a0 = 0.5 * (lo + hi)
    if responses_w(st, a0, S, b)[0] < target: lo = a0
    else: hi = a0
a0 = 0.5 * (lo + hi)
CLa, Clp = responses_w(st, a0, S, b)
n = len(st); K = K_weissinger(st)
A = [[(1.0 if i == j else 0.0) + a0 * K[i][j] for j in range(n)] for i in range(n)]
E0 = solve(A, [1.0 if i == 0 else 0.0 for i in range(n)])  # first column of E
print("python Stik: a0 %.6f wing CLa %.4f wing Clp %.4f  E[:,0] %s" % (a0, CLa, Clp, [round(x, 6) for x in E0]))

print("Elliptic wing, a0 = 2pi, 200 strips/side: AR  Weissinger  Prandtl  Helmbold")
for AR_e in [5, 10, 20, 50]:
    b_e = 1.0; S_e = b_e * b_e / AR_e
    ce2 = lambda y, S_e=S_e, b_e=b_e: (4 * S_e / (math.pi * b_e)) * math.sqrt(max(1e-12, 1 - (2 * y / b_e) ** 2))
    st = strips(b_e, ce2, 200); S_num = sum(s['c'] * s['w'] for s in st)
    CLw, _ = responses_w(st, 2 * math.pi, S_num, b_e)
    print("  %3d  %.4f  %.4f  %.4f" % (AR_e, CLw, 2 * math.pi / (1 + 2 / AR_e), 2 * math.pi * AR_e / (2 + math.sqrt(AR_e ** 2 + 4))))

# --- FWU-38 step 2 (appended; every table above is unchanged) ---------------------------------------------------------
# Antisymmetric section slope a0_A: the 3-per-side map's roll damping must equal the same Weissinger map converged at 48
# equal-area strips per side, whose own a0 is refitted to the same lift target. Stored map E' = E(a0)·P_S + (a0_A/a0)·
# E(a0_A)·P_A with the mirror projectors P_S = (I + J)/2, P_A = (I - J)/2. Full 2n systems, bisection, explicit
# projector products: independent of AircraftData's half-system Newton solve and its element-wise blend.
def strips_equal_area(b, root, tip, n_side):
    """2*n_side equal-area strips (left tip -> right tip) of a straight-tapered wing; c = chord at the area centroid."""
    h = b / 2; s = (tip - root) / h
    A = lambda y: root * y + s * y * y / 2          # area from the root
    Q = lambda y: root * y * y / 2 + s * y ** 3 / 3  # first moment from the root
    half = A(h); right = [0.0]
    for k in range(1, n_side + 1):
        T = half * k / n_side
        right.append(h if k == n_side else (T / root if s == 0 else (math.sqrt(root * root + 2 * s * T) - root) / s))
    out = []
    for k in range(n_side):
        a, e = right[k], right[k + 1]
        yc = (Q(e) - Q(a)) / (A(e) - A(a))
        out.append(dict(a=a, b=e, y=yc, c=root + s * yc, w=e - a, area=A(e) - A(a)))
    left = [dict(a=-r['b'], b=-r['a'], y=-r['y'], c=r['c'], w=r['w'], area=r['area']) for r in reversed(out)]
    return left + out

def inverse(A):
    n = len(A); cols = [solve(A, [1.0 if i == j else 0.0 for i in range(n)]) for j in range(n)]
    return [[cols[j][i] for j in range(n)] for i in range(n)]

def matmul(A, B):
    return [[sum(A[i][k] * B[k][j] for k in range(len(B))) for j in range(len(B[0]))] for i in range(len(A))]

def lift_and_roll(st, a0, S, b):
    n = len(st); K = K_weissinger(st)
    A = [[(1.0 if i == j else 0.0) + a0 * K[i][j] for j in range(n)] for i in range(n)]
    cl = [a0 * x for x in solve(A, [1.0] * n)]
    cl2 = [a0 * x for x in solve(A, [2 * s['y'] / b for s in st])]
    CLa = sum(s['area'] * c for s, c in zip(st, cl)) / S
    Clp = -sum(s['area'] * c * s['y'] for s, c in zip(st, cl2)) / (S * b)
    return CLa, Clp

def bisect(f, target, lo=0.1, hi=50.0, iterations=60):  # f increasing in a0
    for _ in range(iterations):
        mid = 0.5 * (lo + hi)
        if f(mid) < target: lo = mid
        else: hi = mid
    return 0.5 * (lo + hi)

def antisymmetric_case(label, st3, st48, S, b, target):
    a0 = bisect(lambda a: lift_and_roll(st3, a, S, b)[0], target)
    a48 = bisect(lambda a: lift_and_roll(st48, a, S, b)[0], target)
    clp48 = lift_and_roll(st48, a48, S, b)[1]
    clp3 = lift_and_roll(st3, a0, S, b)[1]
    aA = bisect(lambda a: -lift_and_roll(st3, a, S, b)[1], -clp48)
    n = len(st3); K = K_weissinger(st3)
    E = lambda a: inverse([[(1.0 if i == j else 0.0) + a * K[i][j] for j in range(n)] for i in range(n)])
    J = [[1.0 if j == n - 1 - i else 0.0 for j in range(n)] for i in range(n)]
    PS = [[0.5 * ((i == j) + J[i][j]) for j in range(n)] for i in range(n)]
    PA = [[0.5 * ((i == j) - J[i][j]) for j in range(n)] for i in range(n)]
    Es, Ea = matmul(E(a0), PS), matmul(E(aA), PA)
    Ep = [[Es[i][j] + aA / a0 * Ea[i][j] for j in range(n)] for i in range(n)]
    roll = lambda M, ang: -sum(st3[i]['area'] * a0 * sum(M[i][k] * ang[k] for k in range(n)) * st3[i]['y'] for i in range(n)) / (S * b)
    clp_blend = roll(Ep, [2 * s['y'] / b for s in st3])
    right = [1.0 if s['y'] > 0 else 0.0 for s in st3]
    factor = roll(Ep, right) / roll(E(a0), right)
    print("%s: a0 %.6f Clp3 %.6f | 48/side a0 %.6f Clp %.6f | a0_A %.6f blended Clp3 %.6f right-only roll factor %.6f E'[:,0] %s"
          % (label, a0, clp3, a48, clp48, aA, clp_blend, factor, [round(Ep[i][0], 6) for i in range(n)]))

print("FWU-38 step 2, antisymmetric slope (3 per side fitted to 48 per side, each a0 refitted to the target):")
st3 = strips(b, lambda y: c, 3); st48 = strips(b, lambda y: c, 48)
for s in st3 + st48: s['area'] = s['c'] * s['w']
antisymmetric_case("  Stik", st3, st48, S, b, target)
antisymmetric_case("  tapered b 1.8 m, chords 0.44/0.23 m, target 4.1", strips_equal_area(1.8, 0.44, 0.23, 3),
                   strips_equal_area(1.8, 0.44, 0.23, 48), 1.8 * (0.44 + 0.23) / 2, 1.8, 4.1)
