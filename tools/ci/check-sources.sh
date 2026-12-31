#!/usr/bin/env bash
# CI and the local source phase share this exact generator roster.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
python3 assets/aircraft/ugly-stik-60/compile_geometry.py --check
python3 assets/aircraft/extra-300s-60/compile_geometry.py --check
python3 assets/aircraft/extra-300s-60/compile_appearance.py --check
python3 assets/aircraft/avanti-s-a200/compile_geometry.py --check
python3 assets/aircraft/p51d-mustang-120/build_geometry.py --check
python3 assets/aircraft/p51d-mustang-120/compile_geometry.py --check
python3 research/extra-300/ex14/ground_effect_vlm.py --check
python3 research/extra-300/ex05/derive_physics.py --check
python3 research/extra-300/ex05/test_physics_invariants.py
python3 research/f4u-corsair/F4U-07/test_physics_invariants.py
python3 research/crash-economics/test_vehicle_costs.py
python3 research/p51/p51-05/derive_physics.py --check
python3 research/big-gasser/fit_ground_effect.py --check
python3 research/big-gasser/build_aircraft.py --check
python3 research/timber/tt01/manifest.py --check
python3 assets/aircraft/turbo-lumber-evolution/build_geometry.py --check
python3 assets/aircraft/turbo-lumber-evolution/compile_geometry.py --check
python3 research/timber/tt07/derive_physics.py --check
python3 research/propulsion/stik-6s/build_aircraft.py --check
python3 research/propulsion/stik-6s/build_costing_entry.py --check
python3 research/skywalker-x8/X8-00/manifest.py --check
python3 research/skywalker-x8/X8-02/install_assets.py --check
python3 research/skywalker-x8/X8-02/compile_model.py --check
python3 research/skywalker-x8/X8-06/derive_physics.py --check
# These need only numpy and files in the repository, about ten seconds in all. The Sendero is absent on purpose: its
# generator reads a Blender export that is not in Git and needs the meshoptimizer package, which CI does not install.
python3 research/a10-thunderbolt/build_aircraft.py --check
python3 assets/aircraft/impulso-xl/physics/build_aircraft.py --check
python3 research/extra-300-electric/build_aircraft.py --check
python3 research/extra-300-electric/build_wheel_profile.py --check
python3 research/extra-300-electric/build_costing_entry.py --check
python3 research/mega-stick/build_aircraft.py --check
python3 research/mega-stick/build_costing_entry.py --check
python3 research/mega-stick/build_visual.py --check
python3 research/heron-110/build_aircraft.py --check
python3 research/glider-soaring/build_trainer.py --check
python3 research/glider-soaring/build_minuet.py --check
python3 research/rc-airship/build_data.py --check
python3 research/drone-racing/openrc-fpv5-x1/derive.py --check
python3 research/glow-engines/stik_witness.py --check
