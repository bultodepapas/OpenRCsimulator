// Preserve indexed source attributes and leaf cards. Simplify the wood surface only.
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const dependency = path.resolve(process.argv[2], "node_modules/meshoptimizer");
if (JSON.parse(fs.readFileSync(path.join(dependency, "package.json"))).version !== "1.0.1") {
    throw Error("Expected meshoptimizer 1.0.1");
}
const { MeshoptSimplifier } = await import(pathToFileURL(path.join(dependency, "meshopt_simplifier.js")));
await MeshoptSimplifier.ready;
const mesh = JSON.parse(fs.readFileSync(0, "utf8"));
const indices = Uint32Array.from(mesh.indices.flat());
const [output] = MeshoptSimplifier.simplifyWithAttributes(
    indices, Float32Array.from(mesh.positions.flat()), 3,
    Float32Array.from(mesh.normals.flat()), 3, [0.05, 0.05, 0.05], null,
    3 * Math.floor(indices.length / 15), 0.04, ["Permissive"]
);
process.stdout.write(JSON.stringify(Array.from(output)));
