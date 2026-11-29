## Original 5x7 OpenRC instrument glyphs on 12x18 cells. Each row is a five-bit mask.
## The single texture atlas serves both character profiles. A one-pixel border remains
## readable against sky and terrain. No firmware font asset is required.
extends RefCounted

const CELL := Vector2i(12, 18)
const COLUMNS := 16
const ROWS := 6
const MASKS := {
	"0": [14,17,19,21,25,17,14], "1": [4,12,4,4,4,4,14],
	"2": [14,17,1,2,4,8,31], "3": [30,1,1,14,1,1,30],
	"4": [2,6,10,18,31,2,2], "5": [31,16,16,30,1,1,30],
	"6": [6,8,16,30,17,17,14], "7": [31,1,2,4,8,8,8],
	"8": [14,17,17,14,17,17,14], "9": [14,17,17,15,1,2,12],
	"A": [14,17,17,31,17,17,17], "B": [30,17,17,30,17,17,30],
	"C": [15,16,16,16,16,16,15], "D": [28,18,17,17,17,18,28],
	"E": [31,16,16,30,16,16,31], "F": [31,16,16,30,16,16,16],
	"G": [15,16,16,23,17,17,15], "H": [17,17,17,31,17,17,17],
	"I": [14,4,4,4,4,4,14], "K": [17,18,20,24,20,18,17],
	"L": [16,16,16,16,16,16,31], "M": [17,27,21,21,17,17,17],
	"N": [17,25,25,21,19,19,17], "O": [14,17,17,17,17,17,14],
	"P": [30,17,17,30,16,16,16], "R": [30,17,17,30,20,18,17],
	"S": [15,16,16,14,1,1,30], "T": [31,4,4,4,4,4,4],
	"U": [17,17,17,17,17,17,14], "V": [17,17,17,17,10,10,4],
	"W": [17,17,17,21,21,27,17], "+": [0,4,4,31,4,4,0],
	".": [0,0,0,0,0,6,6], ":": [0,6,6,0,6,6,0],
	"/": [1,2,2,4,8,8,16], "%": [24,25,2,4,8,19,3],
	"-": [0,0,0,31,0,0,0], "?": [14,17,1,2,4,0,4]
}


static func region(code: int) -> Rect2i:
	var slot := code - 32
	return Rect2i(Vector2i(slot % COLUMNS, floori(float(slot) / COLUMNS)) * CELL, CELL)


static func create_atlas() -> ImageTexture:
	var image := Image.create_empty(COLUMNS * CELL.x, ROWS * CELL.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for glyph: String in MASKS:
		var origin := region(glyph.unicode_at(0)).position + Vector2i(1, 2)
		var masks: Array = MASKS[glyph]
		# All outlines go down first so an adjacent stroke never covers a white pixel.
		for outline: bool in [true, false]:
			for row: int in 7:
				for column: int in 5:
					if (int(masks[row]) & (1 << (4 - column))) == 0:
						continue
					var pixels := Rect2i(origin + Vector2i(column, row) * 2, Vector2i(2, 2))
					if outline:
						image.fill_rect(pixels.grow(1), Color(0.0, 0.0, 0.0, 0.9))
					else:
						image.fill_rect(pixels, Color.WHITE)
	return ImageTexture.create_from_image(image)
