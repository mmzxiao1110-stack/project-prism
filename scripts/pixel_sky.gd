class_name PixelSky
extends ColorRect
## Full-screen animated background (shaders/pixel_sky.gdshader), using the
## colour presets from the Tesella background pack.

const PRESETS := {
	"aquarium": {"ground": "#1B1A21", "panel": "#2B2932", "you": "#7CC7BF", "special": "#B4A3EE"},
	"dream": {"ground": "#0F0C29", "panel": "#231C5A", "you": "#5EA0C1", "special": "#C1C15E"},
	"farewell": {"ground": "#170D30", "panel": "#3A2470", "you": "#B25EC1", "special": "#C1C15E"},
	"summit": {"ground": "#1D0E17", "panel": "#4A1F2C", "you": "#C18A5E", "special": "#C1C15E"},
	"forest": {"ground": "#0A1A14", "panel": "#1F4030", "you": "#6DC15E", "special": "#C1C15E"},
	"snow": {"ground": "#B9C4E4", "panel": "#E8ECF8", "you": "#5E63C1", "special": "#C18A5E"},
	"mono": {"ground": "#0C0C0E", "panel": "#2A2A30", "you": "#BBBBBB", "special": "#C1C15E"},
	# Solid colours: every layer the same, so the background is one flat colour.
	"black": {"ground": "#323238", "panel": "#323238", "you": "#323238", "special": "#323238", "solid": true},      # the black block
	"teleport": {"ground": "#321652", "panel": "#321652", "you": "#321652", "special": "#321652", "solid": true},   # the teleport block
	"dark": {"ground": "#15141C", "panel": "#15141C", "you": "#15141C", "special": "#15141C", "solid": true},       # dark grey
}
const PRESET_ORDER := ["aquarium", "dream", "farewell", "summit", "forest", "snow", "mono", "black", "teleport", "dark"]

var preset := "aquarium"
static var last_seed := 7.0          # the background's seed and preset: the
static var last_preset := "aquarium"  # transition's sky copies them exactly
var overlay := false                  # the transition's copy (doesn't set them)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/pixel_sky.gdshader")
	var sd := last_seed if overlay else randf_range(1.0, 99.0)
	mat.set_shader_parameter("seed", sd)
	if not overlay:
		last_seed = sd
	material = mat
	get_viewport().size_changed.connect(_on_resized)
	_on_resized()
	set_preset(preset)


func set_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	preset = name
	var p: Dictionary = PRESETS[name]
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
