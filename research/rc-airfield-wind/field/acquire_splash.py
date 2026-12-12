#!/usr/bin/env python3
"""Fetch two pinned SPLASH v2 daily members using HTTP range requests.

The published ZIP is 18.6 GB. This reader retrieves only the ZIP directory and
selected compressed members. It verifies the published member CRC and recorded
SHA-256. No data is written inside the repository unless the caller chooses it.
"""
from __future__ import annotations

import argparse
import hashlib
import io
from pathlib import Path
from urllib.request import Request, urlopen
import zipfile

URL = "https://zenodo.org/api/records/10313895/files/ASFS-30_Level2_SPLASH2021-2023.zip/content"
ARCHIVE_BYTES = 18579942554
MEMBERS = {
    "sledwind10hz.asfs30.level2.0.20220615.000000.nc": "1f931ae8232996e4f9658869df16b602efe10051739778ae28e48eb381218bb5",
    "sledwind10hz.asfs30.level2.0.20220625.000000.nc": "6b44c676c5ef47f2489df592d7cfe7a16a0c69642f0de39d480bb0ef0afca22d",
}


class RangeReader(io.RawIOBase):
    def __init__(self, url: str, length: int):
        self.url = url
        self.length = length
        self.pos = 0

    def seekable(self) -> bool:
        return True

    def readable(self) -> bool:
        return True

    def tell(self) -> int:
        return self.pos

    def seek(self, offset: int, whence: int = 0) -> int:
        position = offset if whence == 0 else self.pos + offset if whence == 1 else self.length + offset
        if position < 0:
            raise ValueError("negative seek")
        self.pos = position
        return self.pos

    def readinto(self, target: bytearray) -> int:
        data = self.read(len(target))
        target[:len(data)] = data
        return len(data)

    def read(self, size: int = -1) -> bytes:
        if self.pos >= self.length or size == 0:
            return b""
        if size < 0:
            size = self.length - self.pos
        end = min(self.length - 1, self.pos + size - 1)
        request = Request(self.url, headers={"Range": f"bytes={self.pos}-{end}"})
        with urlopen(request, timeout=120) as response:
            expected = f"bytes {self.pos}-{end}/{self.length}"
            if response.status != 206 or response.headers.get("Content-Range") != expected:
                raise OSError("server did not honor the requested byte range")
            data = response.read()
        if len(data) != end - self.pos + 1:
            raise OSError("short HTTP range response")
        self.pos += len(data)
        return data


def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def acquire(destination: Path) -> None:
    destination.mkdir(parents=True, exist_ok=True)
    # Buffer the frequent small reads made by zipfile; each network read is 8 MiB.
    with zipfile.ZipFile(io.BufferedReader(RangeReader(URL, ARCHIVE_BYTES), buffer_size=8 * 1024 * 1024)) as archive:
        for name, expected in MEMBERS.items():
            target = destination / name
            if target.exists():
                if digest(target) != expected:
                    raise ValueError(f"existing file has the wrong SHA-256: {target}")
                print(f"already verified: {target}", flush=True)
                continue
            temp = target.with_name(target.name + ".part")
            print(f"retrieving {name}", flush=True)
            try:
                with archive.open(name) as source, temp.open("wb") as output:
                    while chunk := source.read(1024 * 1024):
                        output.write(chunk)
                if digest(temp) != expected:
                    raise ValueError(f"SHA-256 mismatch: {name}")
                temp.replace(target)
            finally:
                temp.unlink(missing_ok=True)
            print(f"verified {target}", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    acquire(parser.parse_args().destination)


if __name__ == "__main__":
    main()
