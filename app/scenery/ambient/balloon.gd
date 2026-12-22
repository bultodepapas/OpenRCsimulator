## SC-BAL. One primary-camera mesh, one opaque material. The native host owns the
## pose, representation, skin and burner. Assets are loaded only for an enabled slot.
extends Node3D

const Exposure := preload("res://render/world/exposure.gd")
const ASSET_DIR := "res://data/scenery/balloon/"
const LEVELS := ["far", "mid", "close"]
const SKINS := ["boyaca", "sol", "lago", "cafe", "paramo", "fiesta"]
const FABRIC := """
shader_type spatial;
render_mode cull_disabled;
#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
uniform sampler2D panels : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 swing;
uniform float glow;
uniform float flame;
uniform float coverage = 1.0;
varying vec3 local_position;
varying float burner_spill;

vec3 cloth_linear(vec3 color) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return color * (color * (0.305306011 * color + 0.682171111) + 0.012522878);
#else
	return color;
#endif
}


void vertex() {
	local_position = VERTEX;
	burner_spill = 0.0;
	if (UV.y < -1.5) {
		// Extend the hot column through the open throat at full pressure.
		float jet_height = max(0.0, VERTEX.y + 11.41);
		VERTEX.y += jet_height * (1.62 * flame - 1.0);
		VERTEX.x += sign(VERTEX.x) * jet_height * (1.0 - flame) * 0.14;
	} else if (UV.y < -0.5 && glow > 0.0) {
		// Direct return from the nearer jet on the coil, rail and padded rim.
		vec3 ray = vec3(sign(VERTEX.x) * 0.22, -10.86, 0.0) - VERTEX;
		float r2 = max(dot(ray, ray), 0.04);
		burner_spill = smoothstep(-12.75, -12.46, VERTEX.y)
				* max(0.0, dot(NORMAL, ray * inversesqrt(r2))) / (1.0 + r2);
	}
	if (UV.y < -0.5) {
		// Hold the load-tape ends at the mouth. Below the burner frame the
		// floor, wicker, flame and cylinder covers all share the same pivot.
		float weight = smoothstep(0.0, 2.92, -8.756 - VERTEX.y);
		vec2 s = sin(weight * swing);
		vec2 c = cos(weight * swing);
		mat3 rot_x = mat3(vec3(1.,0.,0.), vec3(0.,c.x,s.x), vec3(0.,-s.x,c.x));
		mat3 rot_z = mat3(vec3(c.y,s.y,0.), vec3(-s.y,c.y,0.), vec3(0.,0.,1.));
		vec3 pivot = vec3(0., -8.756, 0.);
		VERTEX = pivot + rot_z * rot_x * (VERTEX - pivot);
		NORMAL = rot_z * rot_x * NORMAL;
	}
}

void fragment() {
	if (coverage < 1.0 && coverage <= fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	ROUGHNESS = 0.94;
	if (UV.y >= -0.5) {
		vec4 cloth = texture(panels, vec2(UV.x, clamp(UV.y, 0.004, 0.996)));
		ALBEDO = cloth.rgb;
		if (glow > 0.0) {
			// Backlit dye preserves the livery. More nearly direct light leaks
			// through the first row above the opaque heat-resistant skirt.
			vec3 dye = sqrt(max(cloth_linear(cloth.rgb), vec3(0.0)));
			vec3 radiance = dye * vec3(2.6, 1.45, 0.79);
			float throat = 1.0 - smoothstep(0.07, 0.33, UV.y);
			radiance = mix(radiance, vec3(2.6, 1.58, 0.82), 0.24 * throat);
			EMISSION = encode_lit_for_engine(radiance * cloth.a * glow / max(1.0, world_exposure));
		}
	} else if (UV.y < -1.5) {
		if (flame <= 0.001) { discard; }
		ALBEDO = vec3(0.0);
		float height = smoothstep(-11.43, -9.48, local_position.y);
		vec3 jet = mix(vec3(0.34, 0.92, 2.1), vec3(2.20, 0.91, 0.24), height);
		if (COLOR.b > COLOR.r) { jet = vec3(0.53, 1.62, 3.75); }
		// The glowing gas is optically thinner at the sides of the column.
		float thickness = mix(0.24, 1.0, abs(dot(NORMAL, VIEW)));
		EMISSION = encode_lit_for_engine(jet * thickness * flame / max(1.0, world_exposure));
	} else {
		// Hardware colour is linear in the glTF. Wicker ribbing tapers out
		// across a pixel footprint before the repeating pattern can alias.
		ALBEDO = COLOR.rgb;
		float basket_wall = step(-13.54, local_position.y) * step(local_position.y, -12.49);
		float course = local_position.y * 105.0;
		float resolved = 1.0 - smoothstep(0.4, 2.2, fwidth(course));
		ALBEDO *= 1.0 - 0.12 * basket_wall * resolved * (0.5 + 0.5 * cos(course));
		if (glow > 0.0) {
			EMISSION = encode_lit_for_engine(COLOR.rgb * vec3(1.24, 0.54, 0.21) * burner_spill
					* glow / max(1.0, world_exposure));
		}
	}
}
"""

var _draw: MeshInstance3D
var _meshes: Array[Mesh] = []
var _material: ShaderMaterial
var _skin := -1
var _lod := 0
var _detail_limit: int
var _asset_prefix: String


func _init(detail_limit: int = 3, detailed := false) -> void:
	_asset_prefix = "detailed_" if detailed else ""
	_detail_limit = clampi(detail_limit, 1, LEVELS.size())


func configure(primary_layer: int) -> void:
	hide()
	if is_instance_valid(_draw):
		_draw.layers = primary_layer
		return
	Exposure.register()
	var shader := Shader.new()
	shader.code = FABRIC
	_material = ShaderMaterial.new()
	_material.shader = shader
	for level in _detail_limit:
		var packed := load(ASSET_DIR + _asset_prefix + LEVELS[level] + ".glb") as PackedScene
		if packed == null:
			_meshes.clear()
			return
		var source := packed.instantiate()
		var instance := source as MeshInstance3D
		if instance == null:
			var children := source.find_children("*", "MeshInstance3D", true, false)
			if children.size() == 1:
				instance = children[0] as MeshInstance3D
		if instance == null or instance.mesh == null:
			source.free()
			_meshes.clear()
			return
		_meshes.append(instance.mesh)
		source.free()
	_draw = MeshInstance3D.new()
	_draw.name = "EnvelopeAndRig"
	_draw.layers = primary_layer
	_draw.material_override = _material
	_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_draw.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_draw.extra_cull_margin = 0.50
	add_child(_draw)


## A late first sighting otherwise creates the fabric pipelines during flight.
## Prepare only the enabled solo slot. Native packets still own visibility and LOD.
func prepare_draw(sun: DirectionalLight3D, seed_value: int, skin_override: int) -> SubViewport:
	if _draw == null or not is_inside_tree() or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	# Hint for the solo director (ambient_balloon.hpp). publish always checks the actual packet.
	var skin := skin_override if skin_override >= 0 else seed_value % SKINS.size()
	if skin < 0 or skin >= SKINS.size() or not _bind_skin(skin):
		return null
	_draw.mesh = _meshes[0]
	_lod = 1
	return preload("res://scenery/ambient/layers.gd").prepare_draw(self, _draw, sun)


func _bind_skin(skin: int) -> bool:
	if _skin == skin:
		return true
	var texture := load(ASSET_DIR + _asset_prefix + SKINS[skin] + ".png") as Texture2D
	if texture == null:
		return false
	_material.set_shader_parameter("panels", texture)
	_skin = skin
	return true


func publish(pose_xyz: Vector3, swing: Vector2, glow: float, flame: float,
		coverage: float, skin: int, lod: int) -> void:
	if _draw == null or lod < 1 or lod > _meshes.size() or skin < 0 or skin >= SKINS.size() \
			or not pose_xyz.is_finite() or not swing.is_finite() or not is_finite(glow) \
			or not is_finite(flame) or not is_finite(coverage) or coverage <= 0.0:
		hide()
		return
	if not _bind_skin(skin):
		hide()
		return
	if _lod != lod:
		_draw.mesh = _meshes[lod - 1]
		_lod = lod
	position = pose_xyz
	_material.set_shader_parameter("swing", swing)
	_material.set_shader_parameter("glow", clampf(glow, 0.0, 1.0))
	_material.set_shader_parameter("flame", clampf(flame, 0.0, 1.0))
	_material.set_shader_parameter("coverage", clampf(coverage, 0.0, 1.0))
	show()
