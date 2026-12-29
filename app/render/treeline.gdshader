shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://render/tree_identity.gdshaderinc"
#include "res://render/tree_wind.gdshaderinc"

global uniform float sim_clock;
global uniform vec3 wind_vec;
uniform bool wind_enabled = true; // capture ablation switch; cards follow the session wind (global wind_vec, ShaderClock)

// Landscape improvement phases 0/1/3 (docs/research/landscape-improvement-2026-10-07, report 02):
// - one crown normal per pixel: an ellipsoid facing the eye with its long axis along world up, written in fragment() (after
//   Godot's back-face flip), so the three crossed cards agree and the half-lit/half-dark seam disappears;
// - soft fill (BACKLIGHT, a sky lean of the normal, a bounded underside) and trunk-base contact darkening;
// - leaves and bark graded toward measured reflectance (linear space), with modest foliage-only patch and tree variation.
uniform float leaf_roughness : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Data mask baked from the source glTF material IDs; intentionally no source_color hint.
uniform sampler2D foliage_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 frame_sizes = vec3(1.125001);
// Stable slots contain downloaded oak, beech and pine, matching the detailed models.
// L8a-R3 beech fractions come from the 2026-11-09 source-material foliage-mask bake.
const vec3 CROWN_CENTRE = vec3(0.612061, 0.559326, 0.704346);
const vec3 CROWN_HALF_W = vec3(0.416383, 0.324097, 0.187867);
const vec3 CROWN_HALF_H = vec3(0.366, 0.426, 0.289);
uniform float up_bias = 0.5;
uniform float underside = -0.5;
// L8a-R5: neutral direct-light coefficient; the renderer applies leaf albedo once.
uniform float backlight : hint_range(0.0, 1.0) = 0.25;
uniform float base_dark = 0.65;
uniform float leaf_saturation = 0.95;
uniform float leaf_gain = 1.0;
uniform float bark_gain = 1.0;
// SC-26: the beech atlas is a cold mint beside the detailed trees and hedges; linear grade by species.
const vec3 LEAF_GRADE[3] = vec3[](vec3(0.92, 0.95, 0.82), vec3(0.96, 0.84, 0.62), vec3(1.0));
// A crown seen from above shows its own shade, which one normal per card cannot.
uniform float seen_from_above = 0.62;

varying vec3 crown_offset;
varying vec3 to_eye;
varying vec3 up_view;
varying float height_frac;
varying float far_tree;
varying vec3 foliage_tint;

void vertex() {
    // INSTANCE_CUSTOM encodes each translation (N/E) in four exact bytes.
    vec2 ne = tree_position(INSTANCE_CUSTOM);
    far_tree = step(600.0, length(ne));
    vec3 identity = tree_identity(ne);
    int species = int(identity.x);
    float ratio = frame_sizes[species] / frame_sizes.x;
    VERTEX.xz *= ratio;
    VERTEX.y = (VERTEX.y - 0.5) * ratio + 0.5;
    height_frac = VERTEX.y; // 0 at the base, about 1 at the top (before the height scale)
    float c = cos(identity.z);
    float s = sin(identity.z);
    mat2 spin = mat2(vec2(c, -s), vec2(s, c));
    VERTEX.xz = spin * VERTEX.xz;
    NORMAL.xz = spin * NORMAL.xz;
    VERTEX *= identity.y;
    vec3 crown = vec3(0.0, CROWN_CENTRE[species] * identity.y, 0.0);
    if (wind_enabled && dot(wind_vec.xz, wind_vec.xz) > 0.0) {
        // Tree instances have rotation-only/translation transforms. Convert world
        // air velocity (where it goes TO) once; identity yaw is already applied.
        vec3 local_wind = transpose(mat3(MODEL_MATRIX)) * vec3(wind_vec.x, 0.0, wind_vec.z);
        uint phase_hash = tree_hash(ne);
        VERTEX = tree_bend(VERTEX, local_wind.xz, identity.y, phase_hash, sim_clock);
        crown = tree_bend(crown, local_wind.xz, identity.y, phase_hash, sim_clock);
    }
    // Project all three cards into the same plane through this crown. A camera
    // pan or roll at a fixed eye must leave the light on the same branches.
    vec3 crown_view = (MODELVIEW_MATRIX * vec4(crown, 1.0)).xyz;
    to_eye = -crown_view / max(length(crown_view), 0.001);
    up_view = VIEW_MATRIX[1].xyz;
    float elevation = dot(up_view, to_eye);
    vec3 offset = mat3(MODELVIEW_MATRIX) * (VERTEX - crown);
    crown_offset = (offset - to_eye * dot(offset, to_eye)) / (CROWN_HALF_W[species] * identity.y);
    // Projected up shrinks to zero overhead, leaving a circular crown without
    // a singular choice of azimuth. At eye level use the atlas height exactly.
    vec3 vertical = up_view - elevation * to_eye;
    crown_offset += vertical * dot(crown_offset, vertical) * (CROWN_HALF_W[species] / CROWN_HALF_H[species] - 1.0);
    // Per-tree tint remains small; a broader continuous value field keeps nearby trees in a patch coherent.
    // MODEL_MATRIX translation is absolute rendered N/E, so the tint stays fixed in world space.
    vec2 world_ne = vec2(-MODEL_MATRIX[3].z, MODEL_MATRIX[3].x);
    float patch_value = tree_patch_noise(world_ne);
    uint h2 = (tree_hash(ne) * 25173u + 13849u) % 65521u;
    float individual_value = float(h2 % 997u) / 996.0 * 2.0 - 1.0;
    float foliage_gain = 1.0 + patch_value * 0.035 + individual_value * 0.020;
    foliage_tint = foliage_gain * vec3(1.0 + patch_value * 0.010,
                                      1.0,
                                      1.0 - patch_value * 0.015);
    foliage_tint *= LEAF_GRADE[species] * mix(1.0, seen_from_above, smoothstep(0.08, 0.55, elevation));
    // The template carries CommonTree_1 UVs including its half-texel inset.
    UV += species == 1 ? vec2(0.5, 0.0) : (species == 2 ? vec2(0.0, 0.5) : vec2(0.0));
}

void fragment() {
    vec4 tex = texture(atlas, UV);
    vec3 c = tex.rgb;
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    // Material identity comes from the source-derived mask. Color variation only reaches foliage;
    // trunks keep their source bark grade even when their trees share a tinted forest patch.
    float foliage = texture(foliage_mask, UV).r;
    vec3 bark = c * bark_gain; // retain the downloaded bark texture's actual hue
    vec3 leaves = mix(vec3(luma), c, leaf_saturation) * leaf_gain;
    vec3 graded = mix(bark, leaves, foliage);
    ALBEDO = graded * mix(vec3(1.0), foliage_tint, foliage) * mix(base_dark, 1.0, smoothstep(0.0, 0.25, height_frac));
    // GLES3 has no alpha-to-coverage here. Recover some leaf coverage as the
    // atlas mip averages thin silhouettes; L6b near trees remain unchanged.
    float texel_footprint = max(fwidth(UV).x, fwidth(UV).y) * float(textureSize(atlas, 0).x);
    float mip_level = max(log2(max(texel_footprint, 1.0)), 0.0);
    float alpha_scale = 1.0 + 0.06 * mip_level * far_tree;
    ALPHA = min(tex.a * alpha_scale, 1.0);
    ALPHA_SCISSOR_THRESHOLD = 0.5;
    vec3 q = crown_offset / max(1.0, length(crown_offset));
    vec3 vertical = up_view - dot(up_view, to_eye) * to_eye;
    q += vertical * max(0.0, underside - dot(q, vertical));
    NORMAL = normalize(q + to_eye * sqrt(max(0.0, 1.0 - dot(q, q))) + up_bias * up_view);
    // Source material IDs keep opaque trunks/branches out of the leaf-light path.
    BACKLIGHT = vec3(backlight) * foliage;
    ROUGHNESS = mix(1.0, leaf_roughness, foliage);
    METALLIC = 0.0;
}
