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
}
const PRESET_ORDER := ["aquarium", "dream", "farewell", "summit", "forest", "snow", "mono"]

var preset := "aquarium"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/pixel_sky.gdshader")
	mat.set_shader_parameter("seed", randf_range(1.0, 99.0))
	material = mat
	get_viewport().size_changed.connect(_on_resized)
	_on_resized()
	set_preset(preset)


func set_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	preset = name
	var p: Dictionary = PRESETS[name]
	for key in p:
		(material as ShaderMaterial).set_shader_parameter(key, Color(p[key]))


## Always cover the whole screen.
func _on_resized() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	(material as ShaderMaterial).set_shader_parameter("rect_size", size)
