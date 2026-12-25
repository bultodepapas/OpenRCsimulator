"""Write the stages of the glow-Stik thrust trial (2026-12-25) for flight_test.gd --data.

Each stage gets its own installation file in APP/data/glow (untracked) and one aircraft file in OUT.
    today      the installations of commit 746594b3d (symmetric section, maker-rated engines)
    section    today's engines, cambered blade section
    proposed   section + the first proposal (55AX = 46AX curve by displacement, 61FX = muffler-installed profile)
    measured   section + the calibrated curves (55AX to its own rpm reading, 61FX to its own dynamometer test)
    lowidle    measured + the idle stop closed until the 55AX idles at the 1,800 rpm O.S. read on its APC 12x7 (not adopted)
"""
import argparse
import json
from pathlib import Path

import build_installations as build
import build_profiles as profiles

GLOW = build.ROOT / "app/data/glow"
TRIAL_55 = "trial_55ax_displacement"
STAGES = {
    "today": ("os_max_55ax_candidate", "os_max_61fx_candidate"),
    "section": ("os_max_55ax_candidate", "os_max_61fx_candidate"),
    "proposed": (TRIAL_55, "os_max_61fx_installed_candidate"),
    "measured": ("os_max_55ax_measured_candidate", "os_max_61fx_measured_candidate"),
    "lowidle": ("os_max_55ax_measured_candidate", "os_max_61fx_measured_candidate"),
}
LOW_IDLE_OPENING = 0.0064  # static 1,796 rpm on the 55AX with its 12x7 and 1,981 rpm on the 61FX with its 12x6


def low_idle_settings(two, profile_file, original=build.throttle_settings):
    settings = original(two, profile_file)
    settings["idle_opening"]["value"] = LOW_IDLE_OPENING
    return settings


def write_stages(out):
    """Returns {stage/tag: aircraft path}."""
    # The first proposal scales the 46AX curve by displacement; it exists only for this comparison.
    proposal = profiles.measured("os_max_55ax_measured_candidate", 8.93 / 7.45)
    proposal["id"] = TRIAL_55
    (GLOW / (TRIAL_55 + ".json")).write_text(json.dumps(proposal, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    build.CARBURETTOR_PROFILE[TRIAL_55] = "os_max_55ax_candidate"
    out.mkdir(parents=True, exist_ok=True)
    made = {}
    for stage, (ax, fx) in STAGES.items():
        for tag, fx61, diameter, pitch in (("55ax_2t", False, 12, 7), ("61fx_2t", True, 12, 6)):
            suffix = "_trial_" + stage
            build.throttle_settings = low_idle_settings if stage == "lowidle" else low_idle_settings.__defaults__[0]
            section = None if stage == "today" else build.apc_sport_section(diameter)
            install = build.installation(True, diameter, pitch, fx61=fx61, section=section,
                                         profile_id=fx if fx61 else ax)
            build.write_generated_json(GLOW / f"stik_{tag}{suffix}.json", install)
            made[f"{stage}/{tag}"] = out / f"{stage}_{tag}.json"
            build.write_generated_json(made[f"{stage}/{tag}"], build.aircraft(True, install, suffix, fx61=fx61))
    return made


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    for name, path in write_stages(parser.parse_args().out).items():
        print(name, path)
