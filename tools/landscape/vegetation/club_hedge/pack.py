"""Pack the baked clumps and the original twig mesh/leaf photographs for Godot."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path

from PIL import Image, ImageOps

root = Path(__file__).resolve().parents[4]
default_source = root / 'references/scenery/club-field-hedgerow'
default_output = root / 'app/assets/landscape/vegetation/club_hedge'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('renders', type=Path)
parser.add_argument('--source', type=Path, default=default_source)
parser.add_argument('--output', type=Path, default=default_output)
args = parser.parse_args()
out = args.output
out.mkdir(parents=True, exist_ok=True)
foliage = args.source / 'landscapelab/Natural/Plants/Foliage'
manifest = json.loads((root / 'docs/plans/club-field-hedgerow/sources.json').read_text())
inputs = ['tevy/hazel-shrub/lod1.glb'] + ['landscapelab/Natural/Plants/Foliage/' + p for p in
    ('Meshes/Shrub/medium.obj', 'Meshes/Shrub/group.obj', 'Textures/ilex-twig-01.png', 'Textures/prunus-twig-01.png')]
expected = {r['path']:r['sha256'] for r in manifest['upstream_files']}
for path in inputs:
    if hashlib.sha256((args.source / path).read_bytes()).hexdigest() != expected[path]:
        raise ValueError(f'Source mismatch: {path}')

atlas = Image.new('RGBA', (1024, 1024))
for variant in range(4):
    views = [Image.open(args.renders/f'{variant}-{side}.png').convert('RGBA') for side in ('front','back','top')]
    bboxes = [view.getchannel('A').point(lambda x: 255 if x >= 100 else 0).getbbox() for view in views[:2]]
    crop = (0, min(b[1] for b in bboxes), views[0].width, max(b[3] for b in bboxes))
    for i, view in enumerate(views):
        if i < 2:
            view = view.crop(crop)
        if i == 1:
            view = ImageOps.mirror(view)
        tile = view.resize((504,152), Image.Resampling.LANCZOS)
        x = (variant % 2)*512 + 4
        y = (3*(variant//2)+i)*160 + 4
        atlas.paste(tile,(x,y))
        # Duplicate edge texels to protect isolated clumps in the first mip levels.
        atlas.paste(tile.crop((0,0,1,152)).resize((4,152)),(x-4,y))
        atlas.paste(tile.crop((503,0,504,152)).resize((4,152)),(x+504,y))
atlas.save(out/'hedge_clumps.png', optimize=True)
shutil.copyfile(foliage/'Meshes/Shrub/medium.obj', out/'twig_cluster.obj')
for species, photo in [('holly','ilex-twig-01'),('prunus','prunus-twig-01')]:
    with Image.open(foliage/f'Textures/{photo}.png') as image:
        rgba = image.convert('RGBA')
        rgba.thumbnail((512,512), Image.Resampling.LANCZOS)
        rgba.save(out/f'{species}.png', optimize=True)
