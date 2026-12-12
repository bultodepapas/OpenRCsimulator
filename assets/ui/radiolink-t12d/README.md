# RadioLink T12D faceplate

[front-original.jpg](front-original.jpg) is the frontal T12D image embedded in the manufacturer's English instruction manual, page 1. Page 8 identifies the separate left power and right RF indicators and the other controls. Copyright RadioLink Electronic Limited. Retrieved 2026-12-12. The project owner confirmed permission for this simulator's transmitter faceplates. [Manufacturer manual and labeled front view](https://radiolink.com.cn/download/974fc9a0e3021f56419b629698cfe6ed.pdf#page=8)

To recover the original JPEG from the linked PDF, run `pdfimages -f 1 -l 1 -j manual.pdf cover` and use `cover-009.jpg`. The extracted JPEG is 795 × 826 pixels with SHA-256 `a84dca0e8fd5d1a88befbcd2efe7ccd2ad8cf0bef67d011e6f26aca09e9800b2`. The source PDF has SHA-256 `420ed5a0a3a2074d0f5d04801c8852875518a17ce161f20b8b9927a7f532fba5`.

From the repository root, install `tools/ui/requirements.txt` and run `python tools/ui/build_transmitter_overlays.py` to reproduce the cropped shell, picker thumbnail and separate stick cap. The builder replaces the photographed readings and cleans the well behind the deflected left stick. [Faceplate builder](../../../tools/ui/build_transmitter_overlays.py)
