class_name PixelSky
extends ColorRect
## Full-screen animated background (shaders/pixel_sky.gdshader), using the
## colour presets from the Tesella background pack.

const PRESETS := {
	"aquarium": {"ground": "#1B1A21", "panel": "#2B2932", "you": "#7CC7BF", "special": "#B4A3EE"},
	"dream": {"ground": "#0F0C29", "panel": "#231C5A", "you": "#5EA0C1", "special": "#C1C15E"},
	"farewell": {"ground": "#170D30", "panel": "#3A2470", "you": "#B25EC1", "special": "#C1C15E"},
	"summit": {"ground": "#1D0E17", "panel": "#4A1F2C", "you": "#C18A5E", "special": "#C1C15E"},
	"together": {"ground": "#1C1608", "panel": "#4A3B18", "you": "#D9A441", "special": "#7CC7BF"},
	"abyss": {"ground": "#020E14", "panel": "#0B3640", "you": "#2FA8B5", "special": "#E0564A"},
	"haven": {"ground": "#1C0C10", "panel": "#55272F", "you": "#E8927C", "special": "#9AD1C0"},
	"forest": {"ground": "#0A1A14", "panel": "#1F4030", "you": "#6DC15E", "special": "#C1C15E"},
	"mono": {"ground": "#0C0C0E", "panel": "#2A2A30", "you": "#BBBBBB", "special": "#C1C15E"},
	# Solid colours: every layer the same, so the background is one flat colour.
	"black": {"ground": "#323238", "panel": "#323238", "you": "#323238", "special": "#323238", "solid": true},      # the black block
	"dark": {"ground": "#15141C", "panel": "#15141C", "you": "#15141C", "special": "#15141C", "solid": true},       # dark grey
}
const PRESET_ORDER := ["aquarium", "dream", "farewell", "summit", "together", "abyss", "haven", "forest", "mono", "black", "dark"]
const FALLBACK := "dark"   # for removed presets (snow, teleport) in old files

var preset := "aquarium"
static var last_seed := 7.0          # the background's seed and preset: the
static var last_preset := "aquarium"  # transition's sky copies them exactly
static var plain := false             # the background toggle: off is flat dark grey (see flat)
static var last_flat := 0.0           # the background's flat: the transition's sky copies it
var overlay := false                  # the transition's copy (doesn't set them)
## How much of the sky is covered by flat dark grey (0..1): the game fades
## it, so with the background off the sky still shows on a map's start and
## end pages.
var flat := 0.0:
	set(v):
		flat = v
		if not overlay:
			last_flat = v
		if _flat_rect:
			_flat_rect.color.a = v
			_flat_rect.visible = v > 0.001
var _flat_rect: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/pixel_sky.gdshader")
	var sd := last_seed if overlay else randf_range(1.0, 99.0)
	mat.set_shader_parameter("seed", sd)
	if not overlay:
		last_seed = sd
	material = mat
	# The flat grey layer (the transition's copy goes grey through its colours
	# instead, in set_preset: a layer would cover the screen before the wave).
	if not overlay:
		_flat_rect = ColorRect.new()
		_flat_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flat_rect.color = Color(PRESETS[FALLBACK]["ground"], flat)
		_flat_rect.visible = flat > 0.001
		_flat_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_flat_rect)
	get_viewport().size_changed.connect(_on_resized)
	_on_resized()
	set_preset(preset)


func set_preset(name: String) -> void:
	if not PRESETS.has(name):
		name = FALLBACK
	preset = name
	# the transition's copy is flat grey while the background mostly is
	var p: Dictionary = PRESETS[FALLBACK if overlay and last_flat > 0.5 else name]
	var mat := material as ShaderMaterial
	for key in ["ground", "panel", "you", "special"]:
		mat.set_shader_parameter(key, Color(p[key]))
	mat.set_shader_parameter("solid", bool(p.get("solid", false)))
	if not overlay:
		last_preset = name


## Always cover the whole screen.
func _on_resized() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	(material as ShaderMaterial).set_shader_parameter("rect_size", size)
