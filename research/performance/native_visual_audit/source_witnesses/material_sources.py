"""Source-only diagnostics for the flightline bevel and airfield Empodium. Run at repo root."""
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

root = Path("app/assets/landscape")
flower = root / "airfield_detail/flower_empodium"
scene_path = flower / "flower_empodium_1k.gltf"
scene = json.loads(scene_path.read_bytes())
buffer_path = flower / scene["buffers"][0]["uri"]
buffer = buffer_path.read_bytes()


def accessor(index):
    entry = scene["accessors"][index]
    view = scene["bufferViews"][entry["bufferView"]]
    components = {"VEC3": 3, "VEC2": 2, "SCALAR": 1}[entry["type"]]
    dtype = np.dtype({5123: "<u2", 5125: "<u4", 5126: "<f4"}[entry["componentType"]])
    return np.ndarray((entry["count"], components), dtype=dtype, buffer=buffer,
                      offset=entry.get("byteOffset", 0) + view.get("byteOffset", 0),
                      strides=(view.get("byteStride", dtype.itemsize * components), dtype.itemsize))


density = []
for mesh_index in (0, 1):
    prim = scene["meshes"][mesh_index]["primitives"][0]
    idx = accessor(prim["indices"]).reshape(-1, 3)
    faces = accessor(prim["attributes"]["POSITION"]).astype(float)[idx]
    coords = accessor(prim["attributes"]["TEXCOORD_0"]).astype(float)[idx]
    edges = faces[:, 1:] - faces[:, :1]
    uv_edges = coords[:, 1:] - coords[:, :1]
    assert (np.linalg.det(edges @ edges.transpose(0, 2, 1)) > 1e-16).all()
    jacobian = np.linalg.pinv(edges) @ uv_edges * 1024
    texels_per_source_m = np.linalg.svd(jacobian, compute_uv=False)[:, 0]
    for depth in (2, 15):
        world_m_per_px = 2 * depth * np.tan(np.deg2rad(25)) / 1080
        ratio = texels_per_source_m / 1.78 * world_m_per_px
        density.append({"mesh": mesh_index, "depth_m": depth, "triangles": len(idx),
                        "triangle_count_rho_above_one": int((ratio > 1).sum()),
                        "min_median_max_texels_per_px": np.quantile(ratio, [0, .5, 1]).tolist()})

mask = flower / "textures/flower_empodium_alpha_1k.jpg"
albedo = flower / "textures/flower_empodium_diff_1k.jpg"
packed = root / "vegetation/models/realistic_understory_2026/textures/flower_empodium_a_base_color_alpha_1k.png"
alpha = np.array(Image.open(mask).convert("L"))
color = np.array(Image.open(albedo).convert("RGB"))
alternate = np.array(Image.open(packed).convert("RGBA"))
levels = {}
for level in range(11):
    step = 2**level
    avg = alpha.reshape(1024 // step, step, 1024 // step, step).mean((1, 3))
    levels[level] = float((avg >= .38 * 255).mean())

normal_path = root / "flightline/Metal038_1K-JPG_NormalGL.jpg"
normal = np.array([1., 0, -1]) / np.sqrt(2)
axis = np.array([1., 0, 0])
bitangent = np.cross(normal, axis)
bitangent /= np.linalg.norm(bitangent)
projected = np.cross(bitangent, normal)
inputs = (scene_path, buffer_path, mask, albedo, packed, normal_path,
          Path("app/render/flightline_barrier.gdshader"), Path("app/render/flightline_barrier_detail.gd"),
          Path("app/scenery/airfield_detail.gd"), Path("app/scenery/airfield_flower.gdshader"),
          Path(str(mask)+".import"), Path(str(albedo)+".import"))
print(json.dumps({"type": "Source-only analysis of shipped geometry, textures and sidecars. No frame or native-import observation.",
    "inputs_sha256": {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs},
    "flightline": {"dot_raw_axis_vs_bevel_normal": float(axis @ normal),
                   "dot_reframed_axis_vs_bevel_normal": float(projected @ normal),
                   "stock_metal038_normal_jpeg_channel_extrema": Image.open(normal_path).getextrema()},
    "airfield_flower": {"maximal_scale_upper_bound": 1.78, "vertical_fov_deg": 50, "height_px": 1080,
        "density_assumptions": "Largest singular value of 1024px UV derivative with respect to local 3D metres for each original triangle, scaled to face-on orthographic sample at the named depth (no occlusion/LOD or actual rasterization).",
        "density": density, "whole_level_box_average_coverage_cutoff_0p38": levels,
        "packed_alternative_mip0_source_rgb_differences": int(np.count_nonzero(color != alternate[:, :, :3])),
        "packed_alternative_mip0_texels_with_different_cutoff": int(np.sum((alpha >= .38*255) != (alternate[:, :, 3] >= .38*255))),
        "limits": "Ordinary box filtering gives discrete whole-atlas cell coverage; it does not model native coverage preservation, bilinear sampling, screen geometry, or rendered temporal loss."}}, indent=2))
