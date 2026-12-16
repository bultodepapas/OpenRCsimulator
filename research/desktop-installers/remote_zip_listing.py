"""DT-INS-00: list a release ZIP's members without downloading it.

Reads the ZIP directory over HTTP range requests and prints each member's
stored and uncompressed size. Standard library only.

    python3 -I remote_zip_listing.py <release-asset-url> [rows]
"""
import io, sys, urllib.request, zipfile
class Remote(io.RawIOBase):
    def __init__(self, url):
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req) as r:
            self.url = r.geturl(); self.size = int(r.headers["Content-Length"])
        self.pos = 0
    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos
    def seek(self, off, whence=0):
        self.pos = off if whence == 0 else self.pos + off if whence == 1 else self.size + off
        return self.pos
    def read(self, n=-1):
        if n < 0: n = self.size - self.pos
        if n == 0 or self.pos >= self.size: return b""
        end = min(self.pos + n, self.size) - 1
        req = urllib.request.Request(self.url, headers={"Range": f"bytes={self.pos}-{end}", "User-Agent": "curl/8"})
        with urllib.request.urlopen(req) as r: data = r.read()
        self.pos += len(data); return data
    def readinto(self, b):
        d = self.read(len(b)); b[:len(d)] = d; return len(d)
if __name__ == "__main__":
    f = io.BufferedReader(Remote(sys.argv[1]), buffer_size=1 << 20)
    z = zipfile.ZipFile(f)
    infos = sorted(z.infolist(), key=lambda i: -i.file_size)
    tu = sum(i.file_size for i in infos); tc = sum(i.compress_size for i in infos)
    print(f"members {len(infos)}  uncompressed {tu:,}  compressed {tc:,}  ratio {tc/tu:.3f}")
    for i in infos[:int(sys.argv[2]) if len(sys.argv) > 2 else 12]:
        print(f"{i.file_size:>14,} {i.compress_size:>14,} {i.compress_size/max(i.file_size,1):.3f} {i.filename}")
