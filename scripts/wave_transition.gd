class_name WaveTransition
extends CanvasLayer
## Every screen change: the background's own sky (same colours, same pixels,
## same animation) floods up over the whole screen in wavy pools, as if the UI
## sank into the sea; `then` runs once it's covered, and the sea draws back
## to let the new screen surface. It lives on the scene tree's root, so it
## keeps playing across a scene change (editor <-> game).
##   WaveTransition.play(get_tree(), func(): change_screen())

const IN_MS := 260.0
const HOLD_MS := 60.0
const OUT_MS := 320.0
const SOUND := preload("res://assets/sfx/wave.ogg")

static var busy := false

var _sky: PixelSky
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
	_sky = PixelSky.new()
	_sky.overlay = true
	_sky.preset = PixelSky.last_preset
	_sky.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing gets clicked while it plays
	add_child(_sky)
	_cover(0.0)
	var snd := AudioStreamPlayer.new()
	snd.stream = SOUND
	snd.volume_db = -18.0   # levelled with the sound effects (see Sfx.VOLUME)
	snd.pitch_scale = 1.5   # a quicker splash for the quicker tide
	add_child(snd)
	snd.play()


func _cover(v: float) -> void:
	(_sky.material as ShaderMaterial).set_shader_parameter("cover", v)


static func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)   # smoothstep: eases in and out


func _process(delta: float) -> void:
	# Its own clock, capped per frame: a slow frame (the next screen loading
	# underneath) slows the tide instead of making it jump.
	_clock += minf(delta * 1000.0, 20.0)
	if _clock < IN_MS:
		_cover(_ease(_clock / IN_MS))
	elif _clock < IN_MS + HOLD_MS:
		_cover(1.0)
	else:
		_cover(1.0 - _ease(clampf((_clock - IN_MS - HOLD_MS) / OUT_MS, 0.0, 1.0)))
	if not _middled and _clock >= IN_MS:
		_middled = true
		if _then.is_valid():
			_then.call()
	if _clock > IN_MS + HOLD_MS + OUT_MS:
		busy = false
		queue_free()
