# Radiolink T16D: Extra 300 EP sponsor livery source

Both files are official Radiolink logos, preserved byte for byte and downloaded on
2026-12-11 (exact URLs and hashes also in `sources.json`). They are the same files
as `site/assets/brands/radiolink/`.

- `radiolink_logo.webp`: header logo, charcoal wordmark and red arc on
  transparency, 500 × 79 RGBA, SHA-256
  `b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d`, from
  <https://radiolink.com.cn/icon/radiolink_logo.webp>.
- `radiolink-logo600.jpg`: square logo, white wordmark and red arc on black,
  600 × 600, SHA-256
  `94767feb27ac607aba7dbfea43e3e9649fc4ce1229968a783853c8f9a0af85b0`, from
  <https://radiolink.com.cn/icon/logo600.jpg>.

[`build_extra300ep_radiolink.py`](../../build_extra300ep_radiolink.py) bakes them
into the four stock covering atlases of the Extra 300 EP. The header logo sits on
white film on both rear flanks and both upper wings. The square logo, with only its empty black margin
trimmed, sits under both wings: each pixel's brightest channel is its coverage, so
white and red stay as drawn and the black field becomes the charcoal underside.
Both are only scaled and projected with their original aspect: no ink is cropped,
recoloured, redrawn or filled. The livery's red (`#e62227`) and charcoal
(`#322d2d`) are sampled from the header logo's opaque pixels; the wedge, diagonal
bands, separators and "T16D" lettering (bundled Noto Sans CJK JP,
SIL OFL 1.1) are original artwork. The sources stay outside runtime assets; only
the baked covering ships.

## Permission

Radiolink is a trademark of its owner, which retains all rights; the logo is not
covered by the repository's code license. The project owner decided on
2026-12-11 to publish this sponsor livery with the logo. Radiolink's position and
the pending written confirmation are recorded in
[site/BRANDS.md](../../../../site/BRANDS.md#radiolink). Remove the livery if
Radiolink asks.
