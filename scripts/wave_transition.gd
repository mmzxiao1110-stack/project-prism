class_name WaveTransition
extends CanvasLayer
## Tesella's pixel wave (shaders/wave_transition.gdshader), used for every
## screen change: the tide rolls in, `then` runs when the screen is covered,
## and it rolls away. It lives on the scene tree's root, so it keeps playing
## across a scene change (editor <-> game).
##   WaveTransition.play(get_tree(), func(): change_screen())

const IN_MS := 1000.0
const HOLD_MS := 260.0
const OUT_MS := 1100.0
const SOUND := preload("res://assets/sfx/wave.ogg")

static var busy := false

var _rect: ColorRect
var _mat: ShaderMaterial
var _clock := 0.0
var _then: Callable
var _middled := false


static func play(tree: SceneTree, then: Callable) -> void:
	if busy:
		return
	busy = true
	var w := WaveTransition.new()
	w._then = then
	tree.root.add_child(w)


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing gets clicked while it plays
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/wave_transition.gdshader")
	_rect.material = _mat
	add_child(_rect)
	var snd := AudioStreamPlayer.new()
	snd.stream = SOUND
	snd.volume_db = -15.0   # levelled with the sound effects (see Sfx.VOLUME)
	add_child(snd)
	snd.play()
	_fit()


func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	_rect.position = Vector2.ZERO
	_rect.size = vp
	_mat.set_shader_parameter("rect_size", vp)
	_mat.set_shader_parameter("pixel", clampf(round(vp.y / 360.0), 2.0, 4.0))


func _process(delta: float) -> void:
	# Its own clock, capped per frame: a slow frame (the next screen loading
	# underneath) slows the tide instead of making it jump.
	_clock += minf(delta * 1000.0, 34.0)
	_fit()
	if not _middled and _clock >= IN_MS:
		_middled = true
		if _then.is_valid():
			_then.call()
	_mat.set_shader_parameter("el", _clock)
	if _clock > IN_MS + HOLD_MS + OUT_MS:
		busy = false
		queue_free()
