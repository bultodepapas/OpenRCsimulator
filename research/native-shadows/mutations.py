"""Source-level negative controls. Only writes temporary copies."""
from pathlib import Path
import os
import json
import math
import subprocess
import argparse
from concurrent.futures import ThreadPoolExecutor
import tempfile

CASES = [
    ("all-linear", "const double t = double(i) / count;", "lambda = 0; const double t = double(i) / count;"),
    ("snap-to-origin", "pitch*std::round(center/pitch)", "0.0"),
    ("nearest-even", "std::round(center/pitch)", "std::nearbyint(center/pitch)"),
    ("wrong-kernel", "kernel{1.,3.,4.,3.,1.}", "kernel{2.,2.,4.,2.,2.}"),
    ("phase-reversed", "double t=j/256.;", "double t=1.-j/256.;"),
    ("wrong-roof", "const double u=s*x-c*(y-h);", "if(y==16) y=0;\n        const double u=s*x-c*(y-h);"),
    ("no-gradient", "depth-(c/s)*(sample-u)-1e-10", "depth-1e-10"),
    ("overbias", "depth-(c/s)*(sample-u)-1e-10", "depth-(c/s)*(sample-u)-1e-3"),
    ("square-cloud", "energy*transmission*std::lerp", "energy*transmission*transmission*std::lerp"),
    ("square-fade", "std::lerp(1.,visible,weight)", "std::lerp(1.,visible,weight*weight)"),
    ("hard-only", "std::lerp(1.,visible,weight)", "std::lerp(1.,std::round(visible),weight)"),
    ("wrong-radius", "std::tan(rad(.53)*.5)", "std::tan(rad(.53))"),
]

# Check the expected diagnostic, not just a failure exit code.
EXPECTED = {
    "all-linear": "interior split",
    "snap-to-origin": "ties away from zero",
    "nearest-even": "ties away from zero",
    "wrong-kernel": "kernel impulse",
    "phase-reversed": "PASS",  # same set of phases, harmless iteration order
    "wrong-roof": "tile vs ray outside quantization band",
    "no-gradient": "horizontal plane correction",
    "overbias": "bias lost close contact",
    "square-cloud": "lit and occluded",
    "square-fade": "fractional visibility",
    "hard-only": "fractional visibility",
    "wrong-radius": "angular diameter",
}

# Frozen receipt for the original 29b5e52 source. Only used to reproduce
# the weaknesses of that version. The current suite always uses EXPECTED.
ORIGINAL = dict(EXPECTED)
ORIGINAL["snap-to-origin"] = "filter support"
for escaped in ("all-linear", "nearest-even", "wrong-kernel", "overbias",
                "square-fade", "hard-only"):
    ORIGINAL[escaped] = "PASS"


def check_strip(output):
    """Compare the clean C++ results to all five frozen M17 rows."""
    vectors = json.loads(Path(__file__).with_name("math-vectors.json").read_text(encoding="utf-8"))
    if vectors["schema"] != "openrc.shadow.math.v1":
        raise ValueError("Unknown math schema")
    case, = (row for row in vectors["cases"] if row["id"] == "M17")
    if case["input"] != dict(diameter_deg=0.53, beam_m=100, strip_half_width_m=0.01,
                            crop_m=[-0.1, 0.1], spacing_m=0.0001, samples=[16, 32, 36, 37, 64]):
        raise ValueError("M17 fixture changed")
    lines = [s.split() for s in output.splitlines() if s.startswith("M17 ")]
    expected = case["expected"]["MAE_max_miss_count"]
    if len(lines) != 5 or len(expected) != 5 or case["abs_tol"] != 1e-9:
        raise ValueError("Missing or unexpected M17 data")
    for row, n, (mean, peak, lost) in zip(lines, case["input"]["samples"], expected):
        _, count, a, b, miss = row
        if (int(count) != n or int(miss) != lost or
                not all(math.isfinite(x) and math.isfinite(y) and abs(x-y) <= case["abs_tol"]
                        for x, y in ((float(a), mean), (float(b), peak)))):
            raise ValueError(f"M17 mismatch at {n} rays")
    print("M17 five frozen profiles matched")


def run(source, verify_strip=False):
    compiler = os.environ.get("CXX", "g++")
    with tempfile.TemporaryDirectory() as out:
        cpp = Path(out) / "test.cpp"
        exe = Path(out) / ("test.exe" if os.name == "nt" else "test")
        cpp.write_text(source, encoding="utf-8")
        subprocess.run([compiler, "-std=c++20", "-O1", "-DNDEBUG", "-ffp-contract=off",
                        str(cpp), "-o", str(exe)], check=True, timeout=90)
        result = subprocess.run([str(exe)], capture_output=True, text=True, timeout=15)
        if result.returncode == 0 and result.stdout.splitlines()[-1].startswith("PASS "):
            if verify_strip:
                check_strip(result.stdout)
            return "PASS"
        if result.returncode == 1 and result.stderr.startswith("FAIL "):
            return result.stderr[5:].strip()
        raise RuntimeError(result)


EXTRA = {
    "footprint.cpp": [
        ("change-area", "128,512,3.,3.", "128,1024,3.,3.", "equal texel budgets"),
        ("ground-cosine", "std::sin(elevation * rad)", "std::cos(elevation * rad)", "ground pitch"),
        ("drop-column", "i < phases;", "i < phases-1;", "phase count"),
        ("narrow-ribbon", ".120, .020, 0", ".120, .010, 0", "ribbon projection"),
        ("wide-wire", ".005, .180, 0", ".010, .180, 0", "transverse projection"),
        ("wire-rotation", ".005, .180, 45", ".005, .180, 0", "diagonal projection"),
        ("mirror-wire", "s = std::sin(shape.angle", "s = -std::sin(shape.angle", "diagonal projection"),
        ("freeze-turn", ".5*rad*turn", "0.*rad*turn", "compound motion"),
        ("elevation-only", "a-b, 2*std::sqrt", "a-b, (delta==0.?0.:2.)*std::sqrt", "azimuth invalidation"),
    ],
    "chords.cpp": [
        ("cap-diameter", ".265*pi/180.", ".53*pi/180.", "M17 reference"),
        ("row-origin", "start+(j+.5)*step", "start+j*step", "parallel strip missed"),
        ("slope-weight", "x/(s*std::sqrt(s+x*x))", "x/std::sqrt(s+x*x)", "perpendicular strip"),
        ("miss-event", "split ? std::asin(lo/k)", "split ? lo/k", "strip edge events"),
        ("shift-parallel", "y < lo || y > hi", "y < lo || y > hi+.000001", "parallel sweep"),
        ("miss-edge", "std::min(b,hi)", "std::min(b,hi+.01*lo+.000001)", "perpendicular sweep"),
        ("varying-offset", "std::asin(hi/k)", "std::asin(hi/k)+offset*1e-8", "event sweep"),
    ],
    "grazing.cpp": [
        ("drop-shading-horizon", "horizon, -std::tan(shade) / k", "horizon, -1.", "partial shading horizon"),
        ("shade-only", "lo, horizon, -std::tan(shade)", "lo, -1., -std::tan(shade)", "opaque back light"),
        ("reject-tangent", "if (lo >= hi)", "if (beta <= 0. || lo >= hi)", "grazing half cap"),
        ("mirror-rim", "c*(d - y)", "c*(y - d)", "grazing half cap"),
        ("incline-flip", "analytic(-1,-t,b,b)", "analytic(t,1,b,b)", "inclined strip orientation"),
    ],
    "tiles.cpp": [
        ("ignore-phase", "+phase;", ";", "quarter texel"),
        ("truncate-phase", "q.dy*q.phaseY)+3", "q.dy*q.phaseY)", "round phase outward"),
        ("depth-equality", "q.z+span<=all.low", "q.z+span<all.low", "equality is lit"),
        ("ignore-slope", "q.z-span>all.high", "q.z>all.high", "signed slope"),
        ("old-summary", "m.built != m.revision || ", "", "stale summary"),
        ("count-empty", "all.high<clear && ", "", "empty beyond far"),
        ("miss-neighbor", "i<=(q.x+q.r)/width", "i<=q.x/width", "empty beyond far"),
        ("skip-interior", "table[y/width*blocks+x/width].add", "if (x%8!=3 || y%8!=3) table[y/width*blocks+x/width].add", "interior wire"),
        ("flat-upper", "q.z+span<=all.low", "q.z<=all.low", "upper y slope"),
        ("no-y-slope", "+std::abs(q.dy)", "", "upper y slope"),
        ("blocked-equality", "q.z-span>all.high", "q.z-span>=all.high", "lower y equality"),
        ("skip-middle-world", "fade<4 && blend>0", "fade<4 && blend>1", "incorrect overlap or fade"),
    ],
    "stik.cpp": [
        ("stik-side", "side > 0 ? right : left", "side > 0 ? left : right", "opposite leg moved"),
        ("stik-rigid", "20. ? 1. : shape(t)", "20. ? 1. : 1.", "main clamp moved"),
        ("stik-affine", "20. ? 1. : shape(t)", "20. ? 1. : t", "main midpoint"),
        ("stik-sleeve", "length <= 20.", "length <= 0.", "main rigid hardware"),
        ("stik-spring", "spring-(9+1)*2*.6", "spring-9*2*.6", "spring travel"),
        ("stik-frame", "x*std::sin(yaw)", "-x*std::sin(yaw)", "steering frame"),
        ("stik-uncapped", "pi*pi*15.*15./(4.*length)", "100.", "spring mount excess"),
        ("stik-excess", "lift = slide+excess", "lift = slide", "slider lift"),
    ],
    "adversarial.cpp": [
        ("block-restore", "if(sealed.epoch<=current.epoch)", "if(leased[0] || sealed.epoch<=current.epoch)",
         "restore while leased"),
        ("clear-busy", "if(!leased[i]) slots[i]={};", "slots[i]={};", "restore clobbered lease"),
        ("release-reused", "s.epoch!=token.epoch || s.sequence!=token.sequence", "false",
         "duplicate old release"),
        ("lost-journal", "event={id,part};", "if(id==1) event={id,part};", "retained payloads"),
        ("frozen-slots", "slots[current.sequence%slots.size()]=current;", "if(current.sequence<=3) slots[current.sequence%slots.size()]=current;", "stale held snapshot"),
        ("axis-jump", "return {1.-w.x*k,w.x,-w.z*k};", "const Vec u{1.-w.x*k,w.x,-w.z*k}; return w.z<0 ? cross(w,u) : u;", "signed light frame"),
        ("silence-gap", "if(e.id!=i || result.count==2)", "if(result.count==2)", "gap disguised as replay"),
        ("overwrite-lease", "if(leased[0] && leased[1])", "if(false)", "leased overwrite"),
        ("skip-held-retry", "if(pending) publish();", "pending=false;", "held retry"),
        ("overwrite-damage", "current.broken|=part;", "current.broken=part;", "checkpoint lost damage"),
        ("overflow-credit", "current.cursor-acknowledged<=2", "current.cursor-acknowledged<=3", "overflow called reliable"),
        ("stale-epoch", "s.epoch==current.epoch && ", "", "old epoch delivery"),
        ("count-repeats", "if(displayed>last)", "if(true)", "repeated presents counted"),
        ("count-adjacent", "if(displayed>last)", "if(displayed!=last)", "nonadjacent repeat"),
        ("halve-unique", "unique.observe(tick);", "unique.observe(tick/2);", "unique render count"),
        ("one-slot", "slots[current.sequence%slots.size()]", "slots[1]", "snapshot ring"),
        ("held-erasure", "++current.sequence;", "if (++current.sequence==4) current.broken=0;", "held ownership"),
        ("future-ack", "acknowledged<=current.cursor && ", "", "boundary replay"),
        ("old-ack", "epoch==current.epoch && acknowledged", "acknowledged", "stale acknowledgement"),
        ("no-latch", "if(fault) return false;", "", "fault not latched"),
    ],
    "reference.cpp": [
        ("kernel-tail", "kernel{1.,3.,4.,3.,1.}", "kernel{1.,3.,4.,2.,2.}", "kernel impulse"),
        ("half-linear", "const double t = double(i) / count;", "if (lambda==.5) lambda=0;\n    const double t = double(i) / count;", "half blend"),
        ("inclusive-last", "i>=0 && i<n", "i>=0 && i<=n", "last address"),
        ("closed-reserve", "double reserve=1./16.", "double reserve=0.", "strict reserve"),
        ("hard-zero-reach", "double reach=.5;", "double reach=0.;", "hard fetch outside crop"),
        ("flat-cull-depth", "z+std::abs(slope)*reach", "z", "slope reach"),
    ],
    "hybrid.cpp": [
        ("empty-central", "return std::max(10., second ? 2. : 0.);", "return second ? 0. : 0.;", "central depth value"),
        ("fade-inclusive", "const double standby=visibility(actor==clear ? 255u : 0u,field==clear ? 255u : 0u,fade);", "const double standby=inclusive<clear ? fade : 1.;", "standby lost actor"),
        ("biased-midpoint", "if (n%2) x[n/2]=0.;", "if (n%2) x[n/2]=-2e-13;", "closed strip ties"),
        ("open-strips", "std::abs(a-u)<=100.", "std::abs(a-u)<100.", "closed strip ties"),
        ("rt-without-backend", "!g.backend || ", "", "wrong shadow route"),
        ("rt-with-stale-pose", "!g.matchingPose || ", "", "wrong shadow route"),
        ("rt-without-field", "if (d.fieldProvenClear)", "if (true)", "wrong shadow route"),
        ("inclusive-map", "if (!d.splitWorld)", "if (false)", "wrong shadow route"),
        ("soft-no-backup", "if (!d.splitWorld)", "if (hard && !d.splitWorld)", "wrong shadow route"),
        ("partial-actor", " || !d.completeActor", "", "wrong shadow route"),
        ("unasked-field-rt", "request == Request::UnionLab && d.completeUnion", "d.completeUnion",
         "wrong shadow route"),
        ("ignore-pending", "b.reserve, b.pending, b.scratch", "b.reserve, b.scratch", "one byte over"),
        ("skip-second-strip", "second && std::abs(sx*2)", "false && std::abs(sx*2)",
         "hidden angular blocker"),
        ("fade-actor", "if (!(actor & bit)) continue;", "if (!(actor & bit)) { sum += f; continue; }",
         "incorrect owner fade"),
    ],
    "intake.cpp": [
        ("drop-quad", "if (!indexed) out.indices.clear();", "if (!indexed || mesh.size()==1) out.indices.clear();", "single index order"),
        ("ban-single", "return triangle_list(flatten(mesh)) ?", "return mesh.size()>1 && triangle_list(flatten(mesh)) ?", "single surface admission"),
        ("empty-indexed", "if (s.indexed == s.indices.empty()) return false;", "if (false) return false;", "contradictory draw type"),
        ("door-spike", "return -85.*(e <= .5 ? smooth(0., .2, e) : 1.-smooth(.8, 1., e));", "return e==.5 ? -85. : 0.;", "door intermediate"),
        ("frozen-pivot", "97.6*rad", "0.*rad", "right wheel bottom disagrees with the authored path"),
        ("skip-compression", "center.y+compression+.6", "center.y+.6", "extension-only cache missed"),
        ("aggregate-only", " || !std::all_of(mesh.begin(), mesh.end(), triangle_list)",
         "", "invalid local triangle list admitted"),
        ("unsafe-removal", "mesh.empty() ? Result::remove : Result::reject",
         "Result::remove", "ambiguous removal"),
    ],
    "handoff.cpp": [
        ("ignore-flex", "return wanted == built.ready;", "for(auto& s:built.ready) for(auto& w:wanted) if(same_id(s,w)) s.binding.positionRevision=w.binding.positionRevision;\n    return wanted == built.ready;", "stale flex stream"),
        ("ignore-query-mask", "return wanted == built.ready;", "for(auto& s:built.ready) for(auto& w:wanted) if(same_id(s,w)) s.binding.effectiveMask=w.binding.effectiveMask;\n    return wanted == built.ready;", "wrong effective mask"),
        ("assume-ordered", "bool ordered = false;", "bool ordered = true;", "implicit order"),
        ("allow-zero-owner", "!s.owner || ", "", "zero owner"),
        ("stamp-only", "return wanted == built.ready;", "for(auto& s:built.ready) for(auto& w:wanted) if (same_id(s,w)) s.binding=w.binding;\n    return wanted == built.ready;", "fresh header stale range"),
        ("wrong-consumer", "current != built.key || ", "", "wrong consumer"),
        ("nonempty-tlas", "return wanted == built.ready;", "return !built.ready.empty();", "field only"),
        ("count-only", "return wanted == built.ready;", "return wanted.size() == built.ready.size();",
         "same count missing hinge"),
        ("stale-rebuild", " || built.pending", "", "rebuild after activation"),
        ("dropped-item", " || built.dropped", "", "dropped instance"),
        ("unfenced-build", " || !built.ordered", "", "missing dependency"),
    ],
    "receivers.cpp": [
        ("water-reverse", "x / wavelength - time / period", "x / wavelength + time / period", "moving crest"),
        ("water-triple", "x / wavelength - time / period", "x / wavelength - 3*time / period", "moving crest"),
        ("omit-joint", "const bool line=i%32==0 || j%32==0;", "const bool line=i%32==0 || j%32==0; if(!line) continue;", "joint phase census"),
        ("round-wire", ".004*std::sin(2*pi/5)", ".004", "wire section"),
        ("center-pixel", "sum+=without[i].visibility-with[i].visibility;", "sum+=without[1].visibility-with[1].visibility;", "mixed sample delta"),
        ("replace-hit", "with[i].surface!=without[i].surface", "false", "primary surface changed"),
        ("bad-offset", "return 0.004 + 0.002 * camera_m + 0.002;", "return camera_m<10 ? -1. : 1000.;", "probe offset value"),
        ("mean-plane", "return (vertex(-half, 6, t) + vertex(half, 6, t)) / 2;",
         "return 0.0;", "edge interpolation"),
        ("smooth-crest", "return (vertex(-half, 6, t) + vertex(half, 6, t)) / 2;",
         "return vertex(0, 6, t);", "edge interpolation"),
        ("linear-fade", "u * u * (3 - 2 * u)", "u", "shore fade evaluated after interpolation"),
        ("diagonal-only", "std::hypot(2.0, 1.0, 1.0)", "one_diagonal", "affine corner excluded"),
        ("eye-offset", "reference_offset = 1e-6", "reference_offset = probe_offset(distance_m)",
         "thin blocker skipped"),
        ("radians", "elevation_degrees * pi / 180", "elevation_degrees", "wrong low sun section"),
    ],
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--original", type=Path, help="check a copy of the 29b5e52 reference")
    args = parser.parse_args()
    source = args.original or Path(__file__).with_name("reference.cpp")
    expected = ORIGINAL if args.original else EXPECTED
    sources = {source.name: source.read_text(encoding="utf-8")}
    jobs = [(source.name, *row, expected[row[0]]) for row in CASES]
    if not args.original:
        for filename, cases in EXTRA.items():
            sources[filename] = source.with_name(filename).read_text(encoding="utf-8")
            jobs.extend((filename, *row) for row in cases)
    for filename, base in sources.items():
        if run(base, not args.original and filename == "hybrid.cpp") != "PASS":
            raise RuntimeError(f"Clean {filename} failed")

    def test(row):
        filename, name, old, new, wanted = row
        base = sources[filename]
        if base.count(old) != 1:
            raise RuntimeError(f"Update mutation anchor for {name}")
        return name, run(base.replace(old, new)), wanted

    failures = 0
    with ThreadPoolExecutor(max_workers=3) as pool:
        for name, outcome, wanted in pool.map(test, jobs):
            matched = outcome == wanted
            print(name, outcome, "OK" if matched else "UNEXPECTED", flush=True)
            failures += int(not matched)
    if failures:
        raise SystemExit(f"{failures} unexpected results")
    if args.original:
        print("REPRODUCED original: 5 rejected faults, 6 escaped faults, 1 harmless control")
    else:
        rejected = sum(row[-1] != "PASS" for row in jobs)
        print(f"PASS clean sources, {rejected} rejected faults, {len(jobs) - rejected} harmless control")


if __name__ == "__main__":
    main()
