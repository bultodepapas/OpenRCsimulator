// Expand the original mesh and embedded images for Blender's glTF importer.
import fs from 'node:fs';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
import {execFileSync} from 'node:child_process';
const [source, workDir] = process.argv.slice(2);
const work = path.resolve(workDir);
const deps = path.join(work, 'node_modules');
const {MeshoptDecoder} = await import(pathToFileURL(path.join(deps, 'meshoptimizer/meshopt_decoder.mjs')));
await MeshoptDecoder.ready;
const input = fs.readFileSync(source);
const jsonEnd = 20 + input.readUInt32LE(12);
const gltf = JSON.parse(input.subarray(20, jsonEnd));
const bin = input.subarray(jsonEnd + 8);
const expanded = Buffer.alloc(gltf.buffers[1].byteLength);
for (const view of gltf.bufferViews) {
    const ext = view.extensions?.EXT_meshopt_compression;
    if (!ext) continue;
    const start = ext.byteOffset ?? 0;
    MeshoptDecoder.decodeGltfBuffer(expanded.subarray(view.byteOffset ?? 0), ext.count, ext.byteStride,
        bin.subarray(start, start + ext.byteLength), ext.mode, ext.filter);
    delete view.extensions.EXT_meshopt_compression;
}
fs.writeFileSync(path.join(work, 'source.bin'), bin);
fs.writeFileSync(path.join(work, 'decoded.bin'), expanded);
gltf.buffers = [{uri: 'source.bin', byteLength: bin.length}, {uri: 'decoded.bin', byteLength: expanded.length}];
for (const [i, image] of gltf.images.entries()) {
    const view = gltf.bufferViews[image.bufferView];
    const offset = view.byteOffset ?? 0;
    const name = 'image' + i;
    fs.writeFileSync(path.join(work, name + '.ktx2'), bin.subarray(offset, offset + view.byteLength));
    execFileSync(path.join(deps, 'basis_universal/bin/basisu'),
        ['-unpack', name + '.ktx2', '-no_ktx', '-format_only', '6'], {cwd: work, stdio: 'ignore'});
    const rgba = name + '_unpacked_rgba_BC7_RGBA_0_0000.png';
    image.uri = fs.existsSync(path.join(work, rgba)) ? rgba : name + '_unpacked_rgb_BC7_RGBA_0_0_0000.png';
    if (!fs.existsSync(path.join(work, image.uri))) throw Error('missing transcode ' + image.uri);
    delete image.bufferView;
    image.mimeType = 'image/png';
}
for (const texture of gltf.textures) {
    texture.source = texture.extensions.KHR_texture_basisu.source;
    delete texture.extensions;
}
for (const key of ['extensionsUsed', 'extensionsRequired'])
    gltf[key] = gltf[key].filter(e => !['EXT_meshopt_compression', 'KHR_texture_basisu'].includes(e));
fs.writeFileSync(path.join(work, 'hazel.gltf'), JSON.stringify(gltf));
