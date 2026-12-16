"""DT-INS-00: inventory a Godot 4 PCK (pack format 2 to 4).

Prints payload by file type, exact duplicate files (by the directory's MD5),
the largest groups and the largest files. Standard library only.

    python3 -I pck_inventory.py <file.pck>
"""
import struct, sys, collections, hashlib, os
path = sys.argv[1]
f = open(path, "rb")
def u32(): return struct.unpack("<I", f.read(4))[0]
def u64(): return struct.unpack("<Q", f.read(8))[0]
assert f.read(4) == b"GDPC"
ver = u32(); eng = (u32(), u32(), u32()); flags = u32(); base = u64()
dir_off = u64() if ver >= 3 else None
f.read(16 * 4)
if dir_off is not None: f.seek(dir_off)
n = u32()
print(f"pack v{ver} engine {eng} flags {flags} file_base {base} dir_off {dir_off} files {n}")
files = []
for _ in range(n):
    sl = u32(); p = f.read(sl).rstrip(b"\0").decode("utf-8", "replace")
    ofs = u64(); size = u64(); md5 = f.read(16); fl = u32()
    files.append((p, ofs, size, md5, fl))
total = sum(x[2] for x in files)
print(f"payload {total:,} bytes in {len(files)} files; pck size {os.path.getsize(path):,}")
def kind(p):
    b = p.rsplit("/", 1)[-1]
    for k in (".s3tc.ctex", ".bptc.ctex", ".etc2.ctex", ".astc.ctex"):
        if b.endswith(k): return k
    return "." + b.rsplit(".", 1)[-1] if "." in b else "(none)"
by = collections.Counter(); cnt = collections.Counter()
for p, o, s, m, fl in files: by[kind(p)] += s; cnt[kind(p)] += 1
print("-- by type")
for k, s in by.most_common(14): print(f"{s/1e6:9.1f} MB {cnt[k]:5d}  {k}")
seen = {}; dup = 0; dupn = 0
for p, o, s, m, fl in files:
    if m in seen and seen[m][2] == s and s > 0: dup += s; dupn += 1
    else: seen[m] = (p, o, s)
print(f"-- exact duplicate files: {dupn} files, {dup/1e6:.1f} MB")
print("-- by top directory (imported files grouped by source name prefix)")
grp = collections.Counter()
for p, o, s, m, fl in files:
    name = p.rsplit("/", 1)[-1]
    grp[name.split(".")[0].split("-")[0][:14] if "/.godot/imported/" in p or p.startswith(".godot/") else "/".join(p.replace("res://", "").split("/")[:3])] += s
for k, s in grp.most_common(18): print(f"{s/1e6:9.1f} MB  {k}")
print("-- largest files")
for p, o, s, m, fl in sorted(files, key=lambda x: -x[2])[:12]: print(f"{s/1e6:9.1f} MB  {p[-90:]}")
