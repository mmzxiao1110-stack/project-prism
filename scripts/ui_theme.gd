class_name UITheme
extends RefCounted
## The editor's look. Colours follow the Tesella palette used by the
## background (aquarium preset): dark panels, aqua accent, violet highlight
## and warm cream text.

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


static func box(bg: Color, radius := 10, border := Color.TRANSPARENT, border_w := 0, pad := Vector4(14, 8, 14, 8)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	s.anti_aliasing = true
	return s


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
