class_name Music
extends Node
## Background music. Each place has its song: the main menu its own, each map
## its own. On the menu and the maps a song plays slowly (half speed, its own
## pitch); in a level the same song plays at full speed (twice as fast), from
## the same point in it, so entering a level speeds the music up and leaving
## slows it back down without a seam. The two speeds are separate files
## (<song>.ogg slow, <song>-fast.ogg fast: the original recording, encoded
## straight from its .wav, not sped back up), so the switch is a short
## crossfade between them at matching positions.
##
## A new song fades in as the old one fades out. Songs loop. The files are
## loudness-matched (about -20 LUFS). It lives on the scene tree's root (like
## Sfx), so it keeps playing across a scene change. Its own bus ("Music", no
## effects) has its own volume (the Music slider in Settings). The menu plays
## its song at full speed.

const DIR := "res://assets/music/"
## The main menu's song: TESERRA MAIN MENU.
const MENU_SONG := "teserra-menu"
static func menu_song() -> String:
	return MENU_SONG
## Every song a map can have (the map editor's Music button goes through them).
const SONGS := ["water-light", "lullaby", "butterfly", "white-space", "wave-effect", "teserra", "teserra-menu"]
## Each map's song, by map id, unless the map picks its own ("music" in its
## file). A map not listed gets the menu's.
const MAP_SONGS := {
	"aquarium": "water-light",
	"dream": "lullaby",
	"forest": "butterfly",
	"mono": "white-space",
	"farewell": "wave-effect",
	"summit": "teserra",
	"together": "teserra-menu",
	"abyss": "white-space",
	"haven": "butterfly",
}
const VOLUME_DB := -6.0     # under the sound effects
const FADE_IN := 2.5        # seconds: a new song coming in
const FIRST_FADE_IN := 4.0  # the session's first song, up from silence
const FADE_OUT := 2.0       # the old song going
const SPEED_FADE := 0.7     # slow <-> fast: a quick crossfade at the same point
const BUS := "Music"

static var _node: Music

var _song := ""
var _fast := false
var _cur: AudioStreamPlayer
var _streams := {}   # file name -> AudioStream (looping)


static func _get_node() -> Music:
	if _node != null and is_instance_valid(_node):
		return _node
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_node = Music.new()
	_node.name = "Music"
	make_bus()
	tree.root.add_child.call_deferred(_node)
	return _node


## The music's own bus, into the master (made once). No effects: the music
## plays as it is.
static func make_bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i >= 0:
		while AudioServer.get_bus_effect_count(i) > 0:
			AudioServer.remove_bus_effect(i, 0)
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	return i


## The song for a map (its file's "music", else by its id).
static func song_for_map(map_id: String, map := {}) -> String:
	var own := str(map.get("music", ""))
	if own in SONGS:
		return own
	return MAP_SONGS.get(map_id, menu_song())


## Play `song`, slowly (menu, map) or fast (in a level). The same song at the
## other speed carries on from the same point; another song starts from the top.
static func play(song: String, fast: bool) -> void:
	var m := _get_node()
	if m:
		m._play(song, fast)


## Fade the music out (the editor plays none). The next play() starts its
## song fresh.
static func stop() -> void:
	var m := _get_node()
	if m and m._cur and is_instance_valid(m._cur):
		m._fade_out(m._cur, FADE_OUT)
	if m:
		m._cur = null
		m._song = ""


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		var s = load(DIR + file + ".ogg")
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_streams[file] = s
	return _streams[file]


func _play(song: String, fast: bool) -> void:
	if song == _song and fast == _fast and _cur != null:
		return
	var stream := _stream(song + ("-fast" if fast else ""))
	if stream == null:
		return
	var from := 0.0
	var fade_in := FADE_IN if _cur else FIRST_FADE_IN
	var fade_old := FADE_OUT
	if song == _song and _cur != null and is_instance_valid(_cur) and _cur.playing:
		# the same music at the other speed: the matching point in the other file
		var old_len := _cur.stream.get_length()
		var new_len := stream.get_length()
		if old_len > 0.0:
			from = fmod(_position(_cur) * new_len / old_len, new_len)
		fade_in = SPEED_FADE
		fade_old = SPEED_FADE
	if _cur and is_instance_valid(_cur):
		_fade_out(_cur, fade_old)
	_song = song
	_fast = fast
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = BUS
	p.volume_linear = 0.0
	_cur = p
	if is_inside_tree():
		_play_in(p, fade_in, from)
	else:
		(func(): _play_in(p, fade_in, from)).call_deferred()


## Where a song is, in seconds. Counted from when it started rather than asked
## of the player: on the web, get_playback_position() lags behind (about a
## second), so switching speed there jumped back.
func _position(p: AudioStreamPlayer) -> float:
	if not p.has_meta("t0"):
		return p.get_playback_position()
	var len := p.stream.get_length()
	var t: float = float(p.get_meta("from")) + (Time.get_ticks_usec() - int(p.get_meta("t0"))) / 1000000.0
	return fmod(t, len) if len > 0.0 else t


func _play_in(p: AudioStreamPlayer, fade_in: float, from: float) -> void:
	add_child(p)
	p.play(from)
	p.set_meta("t0", Time.get_ticks_usec())
	p.set_meta("from", from)
	var t := create_tween()
	t.tween_property(p, "volume_linear", db_to_linear(VOLUME_DB), fade_in) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _fade_out(p: AudioStreamPlayer, time: float) -> void:
	var t := create_tween()
	t.tween_property(p, "volume_linear", 0.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(p.queue_free)
