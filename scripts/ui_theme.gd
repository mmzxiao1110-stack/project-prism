class_name UITheme
extends RefCounted
## The editor's look: pixel-art panels and buttons (square pixels, stepped
## corners), the Silkscreen pixel font, and the Tesella palette (dark panels,
## aqua accent, violet highlight, warm cream text).

const BG := Color("1b1a21")
const PANEL := Color(0.106, 0.102, 0.129, 0.90)
const RAISED := Color("2b2932")
const RAISED_HOVER := Color("37343f")
const BORDER := Color("3d3a48")
const ACCENT := Color("7cc7bf")
const ACCENT_DARK := Color("4e9a92")
const SPECIAL := Color("b4a3ee")
const DANGER := Color("e88fb4")
const TEXT := Color("f2e8d2")
const MUTED := Color("9b95a8")
const FAINT := Color("6b6678")


## One UI "art pixel" is this many screen pixels (Silkscreen at 16 px also
## draws 2 px pixels), so panels and text share one pixel grid.
const UI_PX := 2
static var _box_cache := {}


## A pixel-art panel: square pixels, stepped corners, a crisp border. `radius`
## and `border_w` are in screen pixels and get snapped to whole art pixels.
## Optional `square` = [top_left, top_right, bottom_right, bottom_left] corners
## to draw square instead of rounded.
static func box(bg: Color, radius := 10, border := Color.TRANSPARENT, border_w := 0, pad := Vector4(14, 8, 14, 8),
		square: Array = [false, false, false, false]) -> StyleBoxTexture:
	var r := clampi(roundi(radius / float(UI_PX) / 2.0), 0, 6)   # corner size in art pixels
	var bw := 0 if border_w <= 0 or border.a <= 0.0 else maxi(1, roundi(border_w / float(UI_PX)))
	var key := "%s|%d|%s|%d|%s" % [bg.to_html(), r, border.to_html(), bw, str(square)]
	var tex: ImageTexture = _box_cache.get(key)
	if tex == null:
		tex = _pixel_box(bg, r, border, bw, square)
		_box_cache[key] = tex
	var s := StyleBoxTexture.new()
	s.texture = tex
	var m := float((maxi(r, bw) + 1) * UI_PX)
	s.texture_margin_left = m
	s.texture_margin_top = m
	s.texture_margin_right = m
	s.texture_margin_bottom = m
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


static func _pixel_box(bg: Color, r: int, border: Color, bw: int, square: Array) -> ImageTexture:
	var c := maxi(r, bw) + 1
	var n := c * 2 + 1        # art pixels: two corners plus one stretchable middle
	var inside := func(x: int, y: int) -> bool:
		if x < 0 or y < 0 or x >= n or y >= n:
			return false
		# Which corner is this pixel in (if any), and is that corner rounded?
		var cx := -1
		var cy := -1
		var which := -1
		if x < r and y < r:
			cx = r - 1 - x; cy = r - 1 - y; which = 0
		elif x >= n - r and y < r:
			cx = x - (n - r); cy = r - 1 - y; which = 1
		elif x >= n - r and y >= n - r:
			cx = x - (n - r); cy = y - (n - r); which = 2
		elif x < r and y >= n - r:
			cx = r - 1 - x; cy = y - (n - r); which = 3
		if which == -1 or square[which]:
			return true
		# Stepped quarter circle of radius r.
		var dx := cx + 0.5
		var dy := cy + 0.5
		return dx * dx + dy * dy <= float(r * r) + 0.5
	var img := Image.create(n * UI_PX, n * UI_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			if not inside.call(x, y):
				continue
			var col := bg
			if bw > 0:
				for k in range(1, bw + 1):
					if not inside.call(x - k, y) or not inside.call(x + k, y) or not inside.call(x, y - k) or not inside.call(x, y + k):
						col = border
						break
			img.fill_rect(Rect2i(x * UI_PX, y * UI_PX, UI_PX, UI_PX), col)
	return ImageTexture.create_from_image(img)


## A pixel-art image drawn from rows of characters: each char is one art pixel,
## looked up in `palette` ("." and " " are clear).
static func pixel_icon(rows: Array, palette: Dictionary, px := UI_PX) -> ImageTexture:
	var h := rows.size()
	var w := 0
	for row in rows:
		w = maxi(w, str(row).length())
	var img := Image.create(w * px, h * px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var row := str(rows[y])
		for x in row.length():
			var ch := row[x]
			if palette.has(ch):
				img.fill_rect(Rect2i(x * px, y * px, px, px), palette[ch])
	return ImageTexture.create_from_image(img)


## Silkscreen (assets/fonts, SIL Open Font License), drawn crisp: no smoothing,
## so it stays pixel-sharp like the art.
static func font() -> FontFile:
	var f: FontFile = load("res://assets/fonts/Silkscreen-Regular.ttf")
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return f


## Silkscreen is drawn on an 8px grid, so text is only crisp at multiples of
## 8. Every font size in the editor goes through this.
static func px(size: int) -> int:
	return maxi(8, 8 * roundi(size / 8.0))


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 16
	t.set_color("font_color", "Label", TEXT)

	# Buttons
	t.set_stylebox("normal", "Button", box(RAISED, 9, BORDER, 1))
	t.set_stylebox("hover", "Button", box(RAISED_HOVER, 9, Color(ACCENT, 0.55), 1))
	t.set_stylebox("pressed", "Button", box(ACCENT, 9, ACCENT, 1))
	t.set_stylebox("hover_pressed", "Button", box(ACCENT.lightened(0.1), 9, ACCENT, 1))
	t.set_stylebox("disabled", "Button", box(Color(RAISED, 0.5), 9, Color(BORDER, 0.5), 1))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", BG)
	t.set_color("font_hover_pressed_color", "Button", BG)
	t.set_color("font_disabled_color", "Button", FAINT)
	t.set_color("icon_pressed_color", "Button", Color.WHITE)
	t.set_color("icon_hover_pressed_color", "Button", Color.WHITE)
	t.set_font_size("font_size", "Button", 16)

	# Text input
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.25), 8, BORDER, 1, Vector4(12, 6, 12, 6)))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0.35), 8, ACCENT, 2, Vector4(12, 6, 12, 6)))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_font_size("font_size", "LineEdit", 16)

	# Dropdowns and menus
	t.set_stylebox("panel", "PopupMenu", box(RAISED, 10, BORDER, 1, Vector4(6, 6, 6, 6)))
	t.set_stylebox("hover", "PopupMenu", box(Color(ACCENT, 0.25), 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)

	# Toggle switches
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", Color.WHITE)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_color("font_hover_pressed_color", "CheckButton", Color.WHITE)
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(s, "CheckButton", StyleBoxEmpty.new())
	var sw_off := [
		"..oooooooooo..",
		".obbbbbbbbbbo.",
		"obkkbbbbbbbbbo",
		"obkkkbbbbbbbbo",
		"obkkkbbbbbbbbo",
		"obkkbbbbbbbbbo",
		".obbbbbbbbbbo.",
		"..oooooooooo..",
	]
	var sw_on := [
		"..oooooooooo..",
		".oaaaaaaaaaao.",
		"oaaaaaaaaawwao",
		"oaaaaaaaawwwao",
		"oaaaaaaaawwwao",
		"oaaaaaaaaawwao",
		".oaaaaaaaaaao.",
		"..oooooooooo..",
	]
	var pal := {"o": BORDER, "b": RAISED, "k": MUTED, "a": ACCENT_DARK, "w": TEXT}
	t.set_icon("unchecked", "CheckButton", pixel_icon(sw_off, pal, 3))
	t.set_icon("checked", "CheckButton", pixel_icon(sw_on, pal, 3))
	t.set_icon("unchecked_mirrored", "CheckButton", pixel_icon(sw_off, pal, 3))
	t.set_icon("checked_mirrored", "CheckButton", pixel_icon(sw_on, pal, 3))
	var pal_dim := {"o": Color(BORDER, 0.5), "b": Color(RAISED, 0.5), "k": Color(MUTED, 0.5), "a": Color(ACCENT_DARK, 0.5), "w": Color(TEXT, 0.5)}
	t.set_icon("unchecked_disabled", "CheckButton", pixel_icon(sw_off, pal_dim, 3))
	t.set_icon("checked_disabled", "CheckButton", pixel_icon(sw_on, pal_dim, 3))

	# Dropdown arrow
	t.set_icon("arrow", "OptionButton", pixel_icon(["ttttt", ".ttt.", "..t.."], {"t": TEXT}, 3))

	# Tooltips
	t.set_stylebox("panel", "TooltipPanel", box(Color("15141a"), 8, BORDER, 1, Vector4(10, 6, 10, 6)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 16)

	# Scrollbars
	var grab := box(Color(MUTED, 0.35), 4, Color.TRANSPARENT, 0, Vector4(4, 4, 4, 4))
	t.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0.15), 4, Color.TRANSPARENT, 0, Vector4(4, 4, 4, 4)))
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(ACCENT, 0.6), 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, 4))
	return t


## A button background in the blocks' tile pattern (like the power block): a
## dark outline, a bright 1-pixel frame with a lit top-left corner, a flat
## middle, and the 4 corner pixels cut. `px` screen pixels per pixel.
static func tile_box(outline: Color, frame: Color, inner: Color, light: Color, lighter: Color,
		px := 4, pad := Vector4(18, 10, 18, 10)) -> StyleBoxTexture:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		for x in 12:
			var c := inner
			if x in [0, 11] or y in [0, 11]:
				c = outline
			elif x in [1, 10] or y in [1, 10]:
				c = frame
			img.set_pixel(x, y, c)
	img.set_pixel(1, 1, lighter)
	img.set_pixel(2, 1, light)
	img.set_pixel(1, 2, light)
	for p in [Vector2i(0, 0), Vector2i(11, 0), Vector2i(0, 11), Vector2i(11, 11)]:
		img.set_pixelv(p, Color(0, 0, 0, 0))
	img.resize(12 * px, 12 * px, Image.INTERPOLATE_NEAREST)
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		sb.set_texture_margin(side, 3 * px)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


## The menu button styles, coloured like the black block: normal, hover /
## focus, pressed.
## The same tile in green: Play buttons.
static func green_tile(state: String, pad := Vector4(18, 10, 18, 10)) -> StyleBoxTexture:
	match state:
		"hover":
			return tile_box(Color8(14, 40, 22), Color8(78, 178, 104), Color8(52, 136, 76), Color8(112, 212, 136), Color8(150, 236, 170), 4, pad)
		"pressed":
			return tile_box(Color8(8, 24, 13), Color8(40, 112, 62), Color8(28, 84, 46), Color8(60, 140, 84), Color8(82, 164, 104), 4, pad)
	return tile_box(Color8(10, 32, 17), Color8(60, 152, 86), Color8(40, 114, 62), Color8(92, 188, 116), Color8(126, 214, 148), 4, pad)


static func grey_tile(state: String, pad := Vector4(18, 10, 18, 10)) -> StyleBoxTexture:
	match state:
		"hover":
			return tile_box(Color8(30, 30, 36), Color8(104, 104, 114), Color8(70, 70, 78), Color8(132, 132, 142), Color8(160, 160, 170), 4, pad)
		"pressed":
			return tile_box(Color8(14, 14, 18), Color8(58, 58, 66), Color8(36, 36, 42), Color8(82, 82, 90), Color8(104, 104, 112), 4, pad)
	return tile_box(Color8(22, 22, 26), Color8(76, 76, 84), Color8(50, 50, 56), Color8(104, 104, 112), Color8(132, 132, 140), 4, pad)
