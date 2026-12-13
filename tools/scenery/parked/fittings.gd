## Pack opaque hardware into a shared draw. RGB is sRGB and UV stores the
## two finish values consumed by club_stik_hardware.gdshader.
extends RefCounted

const Stock := preload("res://scenery/parked_aircraft.gd")
const SHADER := preload("res://scenery/club_stik_hardware.gdshader")

static func arrays_for(arrays: Array, mat: BaseMaterial3D) -> Array:
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var color := mat.albedo_color
	var metallic := mat.metallic
	var roughness := mat.roughness
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(color)
	# Low samples the small engine maps at bake time. The other tiers retain them.
	if mat.albedo_texture and not mat.resource_name.begins_with("classic-covering-gap"):
		var image := Stock._small_mip(mat.albedo_texture, 64)
		if image and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
			for i in count:
				var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
				colors[i] *= image.get_pixel(posmod(int(uv.x * image.get_width()), image.get_width()),
					posmod(int(uv.y * image.get_height()), image.get_height()))
		metallic *= Stock._mean_channel(mat.metallic_texture, mat.metallic_texture_channel)
		roughness *= Stock._mean_channel(mat.roughness_texture, mat.roughness_texture_channel)
	var finish := PackedVector2Array()
	finish.resize(count)
	finish.fill(Vector2(metallic, roughness))
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	out[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_TEX_UV] = finish
	out[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
	return out
