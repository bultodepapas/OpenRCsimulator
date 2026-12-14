#!/usr/bin/env bash
# Compile against a disposable, already patched Godot source tree.
set -euo pipefail
cd "$(dirname "$0")"
vendor="${1:?Pass the absolute path to the Godot tree}/thirdparty"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
glslangValidator -V -Os extract.comp -o "$scratch/input.spv"
"${CXX:-c++}" -std=c++17 -I"$vendor/re-spirv" -I"$vendor/spirv-headers/include" \
    specialize.cpp "$vendor/re-spirv/re-spirv.cpp" -o "$scratch/specialize"
cd "$scratch"
spirv-val --target-env vulkan1.0 input.spv
./specialize input.spv off.spv on.spv
for arm in off on; do
    spirv-val --target-env vulkan1.0 "$arm.spv"
    spirv-dis "$arm.spv" -o "$arm.asm"
    grep -q 'OpStore ' "$arm.asm"
    if grep -Eq 'OpSpecConstant|OpBranchConditional' "$arm.asm"; then
        echo "Unresolved specialization in $arm" >&2
        exit 1
    fi
done
for op in OpVectorTimesScalar OpBitwiseAnd OpVectorExtractDynamic; do
    grep -q "$op " on.asm
    if grep -q "$op " off.asm; then
        echo "Retained $op while disabled" >&2
        exit 1
    fi
done
