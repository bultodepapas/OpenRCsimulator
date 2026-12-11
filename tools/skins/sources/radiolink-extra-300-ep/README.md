# Radiolink T16D: Extra 300 EP sponsor livery source

`radiolink_logo.webp` is the official Radiolink header logo, preserved byte for
byte: 500 × 79 RGBA, SHA-256
`b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d`, downloaded on
2026-12-11 from <https://radiolink.com.cn/icon/radiolink_logo.webp>. It is the same
file as `site/assets/brands/radiolink/radiolink_logo.webp`; exact URL and hash are
also in `sources.json`.

[`build_extra300ep_radiolink.py`](../../build_extra300ep_radiolink.py) bakes it
into the four stock covering atlases of the Extra 300 EP. The artwork is only
scaled and projected, with its original aspect on the aircraft: no ink is
cropped, recoloured, redrawn or filled. The charcoal wordmark and red arc sit on
white film on both rear flanks, on both upper wing panels and on white plates
under both wings. The red (`#e62227`) and charcoal (`#322d2d`) of the livery are
sampled from the logo's own opaque pixels; the white, arcs, tip caps, keylines and
"T16D" lettering (bundled Noto Sans CJK JP, SIL OFL 1.1) are original artwork.
The source stays outside runtime assets; only the baked covering ships.

## Permission

Radiolink is a trademark of its owner, which retains all rights; the logo is not
covered by the repository's code license. The project owner decided on
2026-12-11 to publish this sponsor livery with the logo. Radiolink's position and
the pending written confirmation are recorded in
[site/BRANDS.md](../../../../site/BRANDS.md#radiolink). Remove the livery if
Radiolink asks.
