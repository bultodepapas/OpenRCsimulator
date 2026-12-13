"""Q43. Exhaust four-tap visibility masks and count idealized group reads."""
from itertools import product

ALL = 0b1111
MIX = range(5)  # quarter units for both the split blend and fade


def require(ok, reason):
    if not ok:
        raise RuntimeError(reason)


def control(actor, near, far, blend, fade, weights):
    # Per-tap reference. Divide by 16 * sum(weights) to normalize.
    total = 0
    for j, w in enumerate(weights):
        a, n, r = ((mask >> j) & 1 for mask in (actor, near, far))
        world = (4 - blend) * n + blend * r
        total += w * a * ((4 - fade) * world + 4 * fade)
    return total


def classify(near, far, blend, fade, active):
    # Pre-eliminate unused layers before crediting any branch.
    use_near = fade < 4 and blend < 4
    use_far = fade < 4 and blend > 0
    lit = (near if use_near else 0) | (far if use_far else 0)
    return int(use_near) + int(use_far), fade == 0 and not (active & lit)


def mask_sum(mask, weights):
    return sum(w for j, w in enumerate(weights) if mask & (1 << j))


def check_all():
    count = 0
    for weights in ((1, 1, 1, 1), (1, 0, 2, 3)):
        active = sum(1 << j for j, w in enumerate(weights) if w)
        for a, n, r in product(range(16), repeat=3):
            A = mask_sum(a, weights)
            N = mask_sum(a & n, weights)
            R = mask_sum(a & r, weights)
            for blend, fade in product(MIX, repeat=2):
                layers, world_dark = classify(n, r, blend, fade, active)
                require(layers == (0 if fade == 4 else 1 + int(0 < blend < 4)), "layers")
                joined = 4*fade*A + (4-fade)*((4-blend)*N + blend*R)
                actor_first = 0 if not (a & active) else joined
                world_first = 0 if world_dark else joined
                ref = control(a, n, r, blend, fade, weights)
                require(ref == actor_first == world_first, (a, n, r, blend, fade, weights))
                count += 1
    require(count == 204800, "case count")
    return count


def group(masks, blend=2, fade=0):
    # Synthetic 32-lane cohort. Four point taps per owner, all active.
    # No saving unless every lane can take the same skip.
    decisions = [classify(n, r, blend, fade, ALL) for _, n, r in masks]
    world = 4 * sum(layers for layers, _ in decisions)
    actor = 4 * len(masks)
    a_dark = all(a == 0 for a, _, _ in masks)
    w_dark = all(dark for _, dark in decisions)
    return actor + world, actor + (0 if a_dark else world), world + (0 if w_dark else actor)


def main():
    print("exact cases", check_all())
    dark_a = (0, ALL, ALL)
    dark_w = (ALL, 0, 0)
    for name, lanes, fade, expected in (
        ("actor interior", [dark_a]*32, 0, (384, 128, 384)),
        ("field interior", [dark_w]*32, 0, (384, 384, 256)),
        ("field fading", [dark_w]*32, 2, (384, 384, 384)),
        ("full fade", [dark_w]*32, 4, (128, 128, 128)),
        ("one edge lane", [dark_a]*31 + [(1, ALL, ALL)], 0, (384, 384, 384)),
        ("one lit field lane", [dark_w]*31 + [(ALL, 1, 0)], 0, (384, 384, 384)),
        ("disjoint lit taps", [(3, 12, 12)]*32, 0, (384, 384, 384)),
    ):
        reads = group(lanes, fade=fade)
        require(reads == expected, name)
        print(name, *reads)
    require(group([(ALL, 0, ALL)]*32, blend=0) == (256, 256, 128), "near only")
    require(group([(ALL, ALL, 0)]*32, blend=4) == (256, 256, 128), "far only")
    require(control(ALL, 0, 0, 2, 2, (1,)*4) == 32, "field fade witness")
    require(control(3, 12, 12, 2, 0, (1,)*4) == 0, "independent means witness")
    print("PASS idealized reads, no timing")


if __name__ == "__main__":
    main()
