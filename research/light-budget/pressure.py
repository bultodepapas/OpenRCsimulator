"""Offline LB fixtures for OpenRC. Python 3.10+, standard library, no engine or GPU."""
from collections import Counter
from dataclasses import dataclass, replace
from itertools import permutations
from random import Random


def check(condition, why):
    if not condition:
        raise ValueError(why)


@dataclass(frozen=True)
class Group:
    uid: str
    role: int
    minimum: int
    size: int = 1
    kind: str = "spot"
    meshes: tuple[str, ...] = ("ground",)
    views: tuple[str, ...] = ("pilot",)
    # A synthetic, quantized within-class score. Higher is better.
    score: int = 0
    enabled: bool = True

    def demand(self):
        scopes = ["world"] + ["mesh/" + x for x in self.meshes] + ["view/" + x for x in self.views]
        check(len(scopes) == len(set(scopes)), "duplicate scope")
        return Counter({(scope, self.kind): self.size for scope in scopes})


def limits(world=12, mesh=8, view=32):
    result = {}
    for kind in ("omni", "spot"):
        result["world", kind] = world
        for name in ("ground", "hangar"):
            result["mesh/" + name, kind] = mesh
        for name in ("pilot", "inset"):
            result["view/" + name, kind] = view
    return result


def select(groups, caps, level=5, fixed=()):
    """Single-world atomic groups. All members of a group touch the same scopes here."""
    check(type(level) is int and 1 <= level <= 5, "invalid tier")
    check(all(type(n) is int and n >= 0 for n in caps.values()), "invalid capacity")
    groups, fixed = tuple(groups), tuple(fixed)
    check(len({g.uid for g in groups + fixed}) == len(groups) + len(fixed), "duplicate source")
    for g in groups + fixed:
        check(g.uid and type(g.size) is int and g.size > 0, "invalid size")
        check(1 <= g.role <= g.minimum <= 5 and g.views and g.meshes, "bad fixture")
    used, granted, denied = Counter(), [], {}

    def offer(g, pinned):
        demand = g.demand()
        blocked = [k for k, n in demand.items() if k not in caps or used[k] + n > caps[k]]
        if blocked:
            if pinned:
                raise ValueError("legacy pressure exceeds envelope")
            denied[g.uid] = sorted(blocked)
        else:
            used.update(demand)
            if not pinned:
                granted.append(g.uid)

    for g in fixed:
        offer(g, True)  # Already engine-visible, even when nominal energy is zero.
    for g in sorted(groups, key=lambda x: (x.role, -x.score, x.uid)):
        if not g.enabled or g.minimum > level:
            denied[g.uid] = "inactive" if not g.enabled else "tier"
        else:
            offer(g, False)
    check(all(n <= caps[k] for k, n in used.items()), "overflow")
    return tuple(granted), denied, used


LAND = Group("landing", 1, 1, 2, score=100)
TIPS = Group("navigation", 1, 2, 2, score=80)
STAKE = Group("threshold", 1, 2, 2, score=60)
FIELD = tuple(Group(f"field{i}", 2, 2, score=10) for i in range(5))
TOY = Group("toy", 3, 3)
PAINT = Group("strip", 4, 4)
EDGE = Group("edge", 2, 2, kind="omni")


def legacy():
    """Simplified scalar control for valid requests already in Legacy rank order."""
    def spend(tier, owners):
        steady = effects = {"low": 0, "standard": 2, "high": 4}[tier]
        flash_free = tier != "low"
        out = []
        for fitted, request, anchors, strobe in owners:
            wanted = min(request, 4 if fitted else 2)
            spill, vfx = min(wanted, steady), min(anchors, 2, effects)
            steady -= spill
            effects -= vfx
            bonus = int(tier == "standard" and spill == 2 and wanted > spill)
            out.append((spill + bonus, vfx, strobe and flash_free))
            if strobe:
                flash_free = False
        return out

    kit, stock = (True, 4, 4, True), (False, 1, 1, True)
    check(spend("low", [kit]) == [(0, 0, False)], "low")
    check(spend("standard", [kit, stock]) == [(3, 2, True), (0, 0, False)], "supplement")
    check(spend("standard", [stock, kit]) == [(1, 1, True), (1, 1, False)], "no supplement")
    check(spend("high", [kit, stock]) == [(4, 2, True), (0, 1, False)], "separate pools")
    print("legacy scalar controls passed")


def pressure():
    plain = (LAND, STAKE) + FIELD
    check(sum(g.size for g in plain) == 9, "source demand")
    permitted, rejected, used = select(plain, limits())
    check(permitted == ("landing", "threshold", "field0", "field1", "field2", "field3"),
          "shared mesh priority")
    check(rejected == {"field4": [("mesh/ground", "spot")]}, "specific denial")
    check(used["world", "spot"] == 8, "no extra room from world cap")
    # A proof of non-overlap changes the receiver count, not world or view accounting.
    separate = plain[:-1] + (replace(plain[-1], meshes=("hangar",)),)
    check(len(select(separate, limits())[0]) == len(plain), "independent receiver")
    print("9 claimed spots: shared mesh 8 admitted, split receiver 9 admitted")
    shelters = tuple(Group(f"work{i}", 3, 3) for i in range(4))
    granted, denied, usage = select(plain + shelters, limits())
    check(granted == permitted and usage["world", "spot"] == 8, "shelter pressure")
    check(set(denied) == {"field4", "work0", "work1", "work2", "work3"}, "shelter denials")
    for count in (4, 5, 6):
        extras = tuple(Group(f"f{i}", 2, 2) for i in range(count))
        take, skip, _ = select((LAND, STAKE) + extras, limits())
        check(take[:2] == ("landing", "threshold") and len(skip) == count - 4, "field sweep")
    print("4/5/6 field sweep and four shelter spots passed")
    busy = plain + (TIPS, TOY, PAINT)
    rng = Random(20261212)
    for level, cap, expected in zip(range(1, 6), (2, 4, 6, 8, 12), (2, 4, 6, 8, 8)):
        result = select(busy, limits(world=cap), level)
        check(result[2]["world", "spot"] == expected, "tier pressure")
        for _ in range(100):
            check(result == select(rng.sample(busy, len(busy)), limits(world=cap), level),
                  "unstable input order")
        print("tier", level, "spots", expected, "groups", ",".join(result[0]))
    check(select((LAND, STAKE), limits(world=3))[0] == ("landing",), "no half stake")
    check(select((LAND,), limits(world=1))[0] == (), "no half landing")
    check(select((replace(LAND, size=1),), limits(world=1))[0] == ("landing",), "single mount")
    check(select((replace(LAND, enabled=False),), limits())[0] == (), "no forced power")
    check(select((TOY, PAINT), limits(), level=2)[0] == (), "tier floor")
    multi = replace(LAND, views=("pilot", "inset"))
    granted, denied, used = select((multi, EDGE, TOY), limits(view=2))
    check(granted == ("landing", "edge") and denied == {"toy": [("view/pilot", "spot")]},
          "main view alone blocks the toy")
    check(used["view/pilot", "spot"] == 2, "pilot charge")
    check(used["world", "spot"] == used["view/inset", "spot"] == 2, "one world charge")
    check(used["world", "omni"] == 1 and used["view/inset", "omni"] == 0, "typed cost")
    both = replace(TOY, meshes=("ground", "hangar"))
    check(select((both,), limits(mesh=1), fixed=(FIELD[0],))[0] == (), "one blocked receiver")
    inactive = replace(FIELD[0], enabled=False)
    check(select((TOY,), limits(mesh=1), fixed=(inactive,))[0] == (), "unconfirmed unpair")
    check(select((TOY, inactive), limits(mesh=1))[0] == ("toy",), "confirmed unpair")
    for change in (lambda: select((LAND,), limits(), fixed=(LAND,)),
                   lambda: select((), limits(mesh=1), fixed=(LAND,))):
        try:
            change()
        except ValueError:
            continue
        raise ValueError("invalid migration accepted")
    check(select((Group("future", 3, 3, kind="area"),), limits())[0] == (), "unknown cap")
    # The best scoring remaining sources can all hit a saturated receiver.
    hangar = replace(TOY, meshes=("hangar",))
    candidates = (LAND, STAKE, FIELD[0], hangar)
    for order in permutations(candidates):
        check(select(order, limits(world=3, mesh=2))[0] == ("landing", "toy"), "scan past losers")
    print("500 shuffles + 24 saturated-prefix permutations passed")


def publication():
    # Abstract the decrease pass. A callback removes B while a ranked snapshot still holds B.
    def decrease(guarded, reuse):
        live = {"A": (1, 2), "B": (2, 2)}
        for uid, (nonce, _) in tuple(live.items()):
            if guarded and live.get(uid, (None,))[0] != nonce:
                continue
            live[uid] = nonce, 0
            if uid == "A":
                del live["B"]
                if reuse:
                    live["B"] = 3, 0
        return live

    for reuse in (False, True):
        check(decrease(False, reuse)["B"] == (2, 0), "negative control")
        check(decrease(True, reuse).get("B") == ((3, 0) if reuse else None), "stale write")
    # A scalar-only comparison would skip this swap and leave both obsolete bindings.
    old = {("kit", "strip", "omni"), ("field", "stake", "spot")}
    new = {("kit", "strip", "spot"), ("field", "edge", "omni")}
    check(len(old) == len(new) and not old & new, "full replacement")
    live = old.copy()
    check(max(Counter(v[2] for v in old | new).values()) == 2, "grant-first negative control")
    for retired in sorted(old - new):
        live.remove(retired)
    for born in sorted(new - old):
        live.add(born)
        check(max(Counter(v[2] for v in live).values()) <= 1, "transient overflow")
    check(live == new, "wrong final grants")
    print("unguarded snapshot resurrects B; membership + registration nonce reject both stale writes")


def exposure_and_auto():
    # Synthetic linear contributions at two points. No Godot exposure or color conversion.
    terms = {"west": (4, 1), "east": (1, 3)}
    def meter(active, ground_weight):
        return sum(terms[k][0] + ground_weight * terms[k][1] for k in active)
    check(meter(terms, 0.5) == 7 and meter(["west"], 0.5) == 4.5, "two-point update")
    check(meter([], 0.5) == 0 and meter(["west"], 0.0) == 4, "dark and no ground")
    stale = terms["west"][0] + 0.5 * sum(pair[1] for pair in terms.values())
    check(stale == 6 and stale != meter(["west"], 0.5), "stale ground control")

    def evidence_ready(gpu, cpu, intervals, known, clean):
        return min(gpu, cpu, intervals) >= 300 and known and clean

    good = (300, 300, 300, True, True)
    check(evidence_ready(*good), "complete channels")
    for i in range(len(good)):
        sample = list(good)
        sample[i] = 299 if i < 3 else False
        check(not evidence_ready(*sample), "sparse or mismatched evidence")
    print("synthetic exposure term 7 -> 4.5 (stale center 6); five promotion vetoes passed")


if __name__ == "__main__":
    legacy()
    pressure()
    publication()
    exposure_and_auto()
