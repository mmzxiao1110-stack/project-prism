class_name Music
extends Node
## Background music. Every time you enter or leave a level a new song starts,
## always from its beginning; when a song runs out, the next one starts. Songs
## come from a shuffled bag (like a Tetris 7-bag): all five play once, in
## random order, before any plays again, and a new bag never opens with the
## song that just ended.
##
## Each plays at half speed at its own pitch, in a big reverb.
##
## Everything fades: a new song fades in slowly, the old one fades out under
## it, a song fades out over its last seconds, and the very first song of a
## session swells up from silence.
##
## The files are loudness-matched (about -20 LUFS) so no song jumps out.
## It lives on the scene tree's root (like Sfx), so it keeps playing across a
## scene change.

const DIR := "res://assets/music/"
const SONGS := ["butterfly", "lullaby", "water-light", "wave-effect", "white-space"]
const VOLUME_DB := -6.0     # under the sound effects
const FADE_IN := 3.0        # seconds: a new song coming in
const FIRST_FADE_IN := 5.0  # the session's first song, up from silence
const FADE_OUT := 2.0       # the old song, when you enter or leave a level
const END_FADE := 4.0       # a song fades out over its last 4 s (of the song) as the next comes in
## Every song plays at half speed at its own pitch, in a big reverb.
const PITCH := 0.5          # the player: half speed (and an octave down) ...
const PITCH_BACK := 2.0     # ... and the bus shifts it back up: same pitch, half speed
const BUS := "Music"

static var _node: Music

var _bag: Array = []
var _last := ""
var _cur: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


static func _get_node() -> Music:
	if _node != null and is_instance_valid(_node):
		return _node
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_node = Music.new()
	_node.name = "Music"
	_node._rng.randomize()
	_make_bus()
	tree.root.add_child.call_deferred(_node)
	return _node


## The music's own bus: a pitch shift (undoing the slow-down's drop) and a
## large, wet reverb, into the master.
static func _make_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	var ps := AudioEffectPitchShift.new()
	ps.pitch_scale = PITCH_BACK
	ps.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
	ps.oversampling = 4
	AudioServer.add_bus_effect(i, ps)
	var r := AudioEffectReverb.new()
	r.room_size = 0.85
	r.damping = 0.4
	r.spread = 1.0
	r.wet = 0.45
	r.dry = 0.85
	AudioServer.add_bus_effect(i, r)


## Start the music if nothing is playing yet (the game opening).
static func begin() -> void:
	var m := _get_node()
	if m and m._cur == null:
		m._start(m._next_song(), FIRST_FADE_IN, FADE_OUT)


## Entering or leaving a level: the next song from the bag, from its start.
static func shuffle() -> void:
	var m := _get_node()
	if m:
		m._start(m._next_song(), FADE_IN, FADE_OUT)


func _next_song() -> String:
	if _bag.is_empty():
		_bag = SONGS.duplicate()
		for i in range(_bag.size() - 1, 0, -1):   # Fisher-Yates
			var j := _rng.randi_range(0, i)
			var t = _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = t
		if _bag.size() > 1 and _bag[0] == _last:
			_bag.push_back(_bag.pop_front())
	_last = _bag.pop_front()
	return _last


func _start(song: String, fade_in: float, fade_old: float) -> void:
	var stream: AudioStream = load(DIR + song + ".ogg")
	if stream == null:
		return
	if _cur:
		_fade_out(_cur, fade_old)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = PITCH
	p.bus = BUS
	p.volume_linear = 0.0
	_cur = p
	if is_inside_tree():
		_play_in(p, fade_in)
	else:
		(func(): _play_in(p, fade_in)).call_deferred()


func _play_in(p: AudioStreamPlayer, fade_in: float) -> void:
	add_child(p)
	p.play(0.0)   # always from the top
	var t := create_tween()
	t.tween_property(p, "volume_linear", db_to_linear(VOLUME_DB), fade_in) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _fade_out(p: AudioStreamPlayer, time: float) -> void:
	var t := create_tween()
	t.tween_property(p, "volume_linear", 0.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(p.queue_free)


func _process(_delta: float) -> void:
	# Near the end of the song: fade it out and bring the next one in.
	if _cur and _cur.is_inside_tree() and _cur.playing \
			and _cur.stream.get_length() - _cur.get_playback_position() <= END_FADE:
		_start(_next_song(), END_FADE, END_FADE)
