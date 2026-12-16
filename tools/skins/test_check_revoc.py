from pathlib import Path
import tempfile
import unittest

from PIL import Image, PngImagePlugin

from check_revoc import verify


class TextureTests(unittest.TestCase):
    def test_lossless_recompression_only(self):
        with tempfile.TemporaryDirectory() as scratch:
            path = Path(scratch) / "atlas.png"
            source = Image.new("RGB", (32, 16), (10, 20, 30))
            source.save(path, compress_level=0)
            original = path.read_bytes()
            verify(path, source)
            source.save(path, compress_level=9)
            self.assertNotEqual(original, path.read_bytes())
            verify(path, source)
            changed = source.copy()
            changed.putpixel((31, 15), (10, 20, 31))
            for image in (changed, source.convert("RGBA"), source.crop((0, 0, 31, 16))):
                image.save(path)
                with self.assertRaises(ValueError):
                    verify(path, source)
            info = PngImagePlugin.PngInfo()
            info.add_text("unexpected", "metadata")
            source.save(path, pnginfo=info)
            with self.assertRaises(ValueError):
                verify(path, source)
            path.write_bytes(original[:40])
            with self.assertRaises((OSError, ValueError, SyntaxError)):
                verify(path, source)


if __name__ == "__main__":
    unittest.main()
