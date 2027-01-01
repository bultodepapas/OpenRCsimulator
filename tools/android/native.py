"""Android shared object checks. ARM64 by default, x86_64 only on explicit request."""
import hashlib
import struct
import zipfile


# Elf64_Ehdr and Elf64_Phdr. Read only the program table before hashing the
# member so even a large Godot library never needs a temporary extracted copy.
ELF_HEADER = struct.Struct("<16sHHIQQQIHHHHHH")
PROGRAM_HEADER = struct.Struct("<IIQQQQQQ")
ET_DYN = 3
EM_AARCH64 = 183
EM_X86_64 = 62
PT_LOAD = 1
PT_GNU_RELRO = 0x6474E552
PAGE_SIZE = 16 * 1024


def inspect_library(archive, entry, abi="arm64-v8a"):
    with archive.open(entry) as stream:
        return inspect_elf(stream, entry.file_size, entry.filename, abi)


def inspect_elf(stream, size, name, abi="arm64-v8a"):
    """Apply the same ELF checks before and after packaging."""
    def check(condition, message):
        if not condition:
            raise ValueError(f"{name}: {message}")

    header = stream.read(ELF_HEADER.size)
    check(len(header) == ELF_HEADER.size, "truncated ELF header")
    ident, kind, machine, version, _, offset, _, _, ehsize, stride, count, *_ = ELF_HEADER.unpack(header)
    machine_id, label = {"arm64-v8a": (EM_AARCH64, "ARM64"), "x86_64": (EM_X86_64, "x86_64")}[abi]
    check(ident.startswith(b"\x7fELF\x02\x01\x01") and version == 1
          and kind == ET_DYN and machine == machine_id, f"expected {label} little-endian ELF shared object")
    check(ehsize == ELF_HEADER.size and offset >= ehsize and stride == PROGRAM_HEADER.size
          and 0 < count < 0xffff and offset + stride * count <= size, "invalid ELF program table")
    stream.seek(offset)
    loads, relro = [], []
    for _ in range(count):
        record = stream.read(stride)
        check(len(record) == stride, "truncated ELF program table")
        segment, _, start, address, _, file_size, memory_size, alignment = PROGRAM_HEADER.unpack(record)
        if segment not in (PT_LOAD, PT_GNU_RELRO):
            continue
        end = address + memory_size
        check(start + file_size <= size and file_size <= memory_size and end < 2**64,
              "invalid ELF segment bounds")
        if segment == PT_LOAD:
            check(alignment >= PAGE_SIZE and alignment & (alignment - 1) == 0
                  and (address - start) % alignment == 0, "invalid 16 KB PT_LOAD alignment")
            loads.append((address, end, alignment))
        else:
            relro.append((address, end))
    check(loads, "missing ELF PT_LOAD")
    # A partial last page is safe when no data follows in the same mapping.
    for start, end in relro:
        check(any(lo <= start and end <= hi and (end % PAGE_SIZE == 0 or end == hi)
                  for lo, hi, _ in loads), "invalid 16 KB GNU_RELRO end")
    stream.seek(0)
    digest = hashlib.file_digest(stream, "sha256").hexdigest()
    return {"bytes": size, "sha256": digest, "load_segments": len(loads),
            "min_alignment": min(alignment for _, _, alignment in loads)}


def inventory(archive, bundle, abi="arm64-v8a"):
    prefix = ("base/" if bundle else "") + f"lib/{abi}/"
    libraries = {}
    for entry in archive.infolist():
        if not entry.filename.endswith(".so"):
            continue
        name = entry.filename.removeprefix(prefix)
        if name == entry.filename or "/" in name or name in libraries:
            raise ValueError(f"unexpected Android ABI or library path: {entry.filename}")
        if not bundle and entry.compress_type != zipfile.ZIP_STORED:
            raise ValueError(f"compressed APK library: {name}")
        libraries[name] = inspect_library(archive, entry, abi)
    if "libgodot_android.so" not in libraries:
        raise ValueError(f"missing {abi} engine")
    return libraries
