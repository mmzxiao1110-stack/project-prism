class_name Sfx
extends Node
## Sound effects, repurposed from Tesella Zero-G, snappy version (assets/sfx).
## The combo sounds (combo 1-7, combo-end jingles) are left out, and the
## all-clear (reaching the prism) is the original Tesella one.
##
## major/ is every sound in A major; minor/ has the musical ones again in a
## minor key. Farewell (the sad map) plays the minor versions; everything
## else plays major.
##
## What plays when:
##   walk                         01-move
##   redo (editor)                02-rotate-right
##   undo                         03-rotate-left
##   bump into something          04-rotate-180
##   piston retracts              05-hold
##   push something               06-soft-drop-land
##   piston extends               07-hard-drop
##   a push turns holds on        10/11/12/13 clear single..quad (1, 2, 3, 4+ holds)
##   ...4+ holds twice in a row   14-clear-quad-back-to-back
##   E that turns no holds on     15-spin-no-lines
##   E that turns holds on        16/17/18 spin single..triple (1, 2, 3+ holds)
##   reach the prism              30-all-clear
##   level finished (game)        (nothing: the prism's sound is the last)
##   screen transitions           05-hold           (the piston's click)
##   a won level pops back to its start  63-pop
##   restart, popping on a kill   41-top-out
##   a piece burns on a kill block 41-top-out (the same pop as a Nano)
##   a piston shoves the player   42-danger-alarm
##   a black wall becomes bedrock 43-garbage-incoming-1
##   a bedrock wall comes loose   44-garbage-incoming-6
##   one hold lets go             45-garbage-land-1
##   several holds let go         46-garbage-land-8
##   a piston moves the prism     47-key-preview
##   menus: move, pick, switch on 60-click
##   menus: back, switch off      64-click-low
##   leave play / the level       51-forfeit

const NAMES := [
	"01-move", "02-rotate-right", "03-rotate-left", "04-rotate-180", "05-hold",
	"06-soft-drop-land", "07-hard-drop", "10-clear-single", "11-clear-double",
	"12-clear-triple", "13-clear-quad", "14-clear-quad-back-to-back",
	"15-spin-no-lines", "16-spin-single", "17-spin-double", "18-spin-triple",
	"30-all-clear", "41-top-out",
	"42-danger-alarm", "43-garbage-incoming-1", "44-garbage-incoming-6",
	"45-garbage-land-1", "46-garbage-land-8", "47-key-preview", "50-menu-pick",
	"51-forfeit", "61-solve", "63-pop", "60-click", "64-click-low",
]
## Per-sound volume (dB), measured with ffmpeg volumedetect so every sound
## plays at about the same loudness (mean -38 dB), and no peak goes above
## -14 dB. Sounds already quieter than that are left as they are (0 dB), so
## nothing gets louder; the loud ones come down a lot.
const VOLUME := {
	"01-move": 0.0,
	"02-rotate-right": 0.0,
	"03-rotate-left": 0.0,
	"04-rotate-180": 0.0,
	"05-hold": 0.0,
	"06-soft-drop-land": -9.3,
	"07-hard-drop": -11.0,
	"10-clear-single": -7.0,
	"11-clear-double": -9.7,
	"12-clear-triple": -10.6,
	"13-clear-quad": -12.4,
	"14-clear-quad-back-to-back": -12.2,
	"15-spin-no-lines": 0.0,
	"16-spin-single": -7.1,
	"17-spin-double": -12.4,
	"18-spin-triple": -11.9,
	"30-all-clear": -17.1,
	"41-top-out": -10.7,
	"42-danger-alarm": -6.5,
	"43-garbage-incoming-1": -4.1,
	"44-garbage-incoming-6": -5.8,
	"45-garbage-land-1": -11.1,
	"46-garbage-land-8": -10.7,
	"47-key-preview": -12.2,
	"50-menu-pick": -1.4,
	"51-forfeit": -13.1,
	"61-solve": -12.0,
	"63-pop": -10.0,
	"60-click": -6.0,
	"64-click-low": -6.0,
}

static var minor := false  # play the minor-key versions where there are some
static var _node: Sfx
static var _players := {}  # "major/01-move" -> AudioStreamPlayer
static var _last_quad := false
const BUS := "Sfx"   # the sound effects' own bus, so they have their own volume (Settings)


static func _get_node() -> Sfx:
	if _node != null and is_instance_valid(_node):
		return _node
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_node = Sfx.new()
	_node.name = "Sfx"
	make_bus()
	_players.clear()
	tree.root.add_child.call_deferred(_node)
	for key in ["major", "minor"]:
		for n in NAMES:
			var path := "res://assets/sfx/%s/%s.ogg" % [key, n]
			if not ResourceLoader.exists(path):
				continue
			var p := AudioStreamPlayer.new()
			p.stream = load(path)
			p.max_polyphony = 4
			p.volume_db = VOLUME.get(n, 0.0)
			p.bus = BUS
			_node.add_child(p)
			_players["%s/%s" % [key, n]] = p
	return _node


## The sound effects' bus, into the master (made once).
static func make_bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	return i


static func play(sound: String) -> void:
	if _get_node() == null:
		return
	var p: AudioStreamPlayer = _players.get("minor/" + sound) if minor else null
	if p == null:
		p = _players.get("major/" + sound)
	if p == null:
		return
	if p.is_inside_tree():
		p.play()
	else:
		p.play.call_deferred()


# ------------------------------------------------------------------ the board

## What the sounds care about, read off a board before something happens.
static func measure(s: LevelState) -> Dictionary:
	var holds := {}
	var prism := -1
	for i in s.hold_cells():   # only cells with a hold: big boards have few
		if s.hold_on(i):
			holds[i] = true
		if s.hold_map[i] == LevelState.PRISM:
			prism = i
	var rock := s._bedrock.count(1)
	var heads := s.head_map.size() - s.head_map.count(LevelState.EMPTY)
	return {"holds": holds, "rock": rock, "prism": prism, "heads": heads, "player": s.players.duplicate(), "dead": s.dead}


static func _holds_changed(m0: Dictionary, m1: Dictionary) -> Vector2i:
	var on := 0
	var off := 0
	for h in m1["holds"]:
		if not m0["holds"].has(h):
			on += 1
	for h in m0["holds"]:
		if not m1["holds"].has(h):
			off += 1
	return Vector2i(on, off)


static func _common(m0: Dictionary, m1: Dictionary, ch: Vector2i, s: LevelState = null) -> void:
	if s != null:
		if not s.popped_cells.is_empty() or not s.burned_cells.is_empty() or (s.dead and not bool(m0.get("dead", false))):
			play("41-top-out")         # a Nano popped, or a kill block destroyed something: the same pop
	if ch.y > 0 and ch.x == 0:
		play("45-garbage-land-1" if ch.y == 1 else "46-garbage-land-8")
	if m1["rock"] > m0["rock"]:
		play("43-garbage-incoming-1")
	elif m1["rock"] < m0["rock"]:
		play("44-garbage-incoming-6")


## After the player walks, pushes or presses E. `kind` is "walk", "push" or "E".
static func after_action(kind: String, m0: Dictionary, s: LevelState) -> void:
	var m1 := measure(s)
	var ch := _holds_changed(m0, m1)
	if s.is_won():
		play("30-all-clear")
		return
	match kind:
		"walk":
			play("01-move")
		"push":
			play("06-soft-drop-land")
			if ch.x > 0:
				var quad := ch.x >= 4
				play(["10-clear-single", "11-clear-double", "12-clear-triple"][ch.x - 1] if not quad
					else ("14-clear-quad-back-to-back" if _last_quad else "13-clear-quad"))
				_last_quad = quad
		"E":
			if ch.x == 0:
				play("15-spin-no-lines")
			else:
				play(["16-spin-single", "17-spin-double", "18-spin-triple"][min(ch.x, 3) - 1])
	_common(m0, m1, ch, s)


## After a piston round that changed something.
static func after_round(m0: Dictionary, s: LevelState) -> void:
	var m1 := measure(s)
	if m1["heads"] > m0["heads"]:
		play("07-hard-drop")
	if m1["heads"] < m0["heads"]:
		play("05-hold")
	if m1["prism"] != m0["prism"]:
		play("47-key-preview")
	if m1["player"] != m0["player"]:
		play("42-danger-alarm")
	_common(m0, m1, _holds_changed(m0, m1), s)
	if s.is_won() and m0["player"] != m1["player"] or s.is_won() and m0["prism"] != m1["prism"]:
		play("30-all-clear")


static func reset() -> void:
	_last_quad = false


func _exit_tree() -> void:
	# Stop and let go of the players when the game closes, so nothing leaks at exit.
	for p in get_children():
		(p as AudioStreamPlayer).stop()
	_players.clear()
	_node = null
