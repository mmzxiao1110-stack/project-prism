class_name Sfx
extends Node
## Sound effects, repurposed from Tesella Zero-G (assets/sfx).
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
##   piston chain, round 2..8     21..27 combo 1..7 (one note higher each round)
##   reach the prism              30-all-clear
##   chain of 3-4 / 5-6 / 7+      31/32/33 combo-end small / medium / big
##   level finished (game)        40-finish-40-lines
##   restart                      41-top-out
##   a piston shoves the player   42-danger-alarm
##   a black wall becomes bedrock 43-garbage-incoming-1
##   a bedrock wall comes loose   44-garbage-incoming-6
##   one hold lets go             45-garbage-land-1
##   several holds let go         46-garbage-land-8
##   a piston moves the prism     47-key-preview
##   buttons and menus            50-menu-pick
##   leave play / the level       51-forfeit

const NAMES := [
	"01-move", "02-rotate-right", "03-rotate-left", "04-rotate-180", "05-hold",
	"06-soft-drop-land", "07-hard-drop", "10-clear-single", "11-clear-double",
	"12-clear-triple", "13-clear-quad", "14-clear-quad-back-to-back",
	"15-spin-no-lines", "16-spin-single", "17-spin-double", "18-spin-triple",
	"21-combo-1", "22-combo-2", "23-combo-3", "24-combo-4", "25-combo-5",
	"26-combo-6", "27-combo-7", "30-all-clear", "31-combo-end-small",
	"32-combo-end-medium", "33-combo-end-big", "40-finish-40-lines", "41-top-out",
	"42-danger-alarm", "43-garbage-incoming-1", "44-garbage-incoming-6",
	"45-garbage-land-1", "46-garbage-land-8", "47-key-preview", "50-menu-pick",
	"51-forfeit",
]
## Per-sound volume (dB), so frequent sounds sit under the rest.
const VOLUME := {"01-move": -10.0, "06-soft-drop-land": -4.0, "05-hold": -6.0, "07-hard-drop": -6.0, "50-menu-pick": -8.0}

static var minor := false  # play the minor-key versions where there are some
static var _node: Sfx
static var _players := {}  # "major/01-move" -> AudioStreamPlayer
static var _chain := 0     # piston rounds since the last settle
static var _last_quad := false


static func _get_node() -> Sfx:
	if _node != null and is_instance_valid(_node):
		return _node
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_node = Sfx.new()
	_node.name = "Sfx"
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
			_node.add_child(p)
			_players["%s/%s" % [key, n]] = p
	return _node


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
	var rock := 0
	var prism := -1
	var heads := 0
	for i in s.hold_map.size():
		if s.hold_on(i):
			holds[i] = true
		if s.is_immovable(i):
			rock += 1
		if s.hold_map[i] == LevelState.PRISM:
			prism = i
		if s.head_map[i] != LevelState.EMPTY:
			heads += 1
	return {"holds": holds, "rock": rock, "prism": prism, "heads": heads, "player": s.player}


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


static func _common(m0: Dictionary, m1: Dictionary, ch: Vector2i) -> void:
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
	_chain = 0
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
	_common(m0, m1, ch)


## After a piston round that changed something.
static func after_round(m0: Dictionary, s: LevelState) -> void:
	var m1 := measure(s)
	_chain += 1
	if m1["heads"] > m0["heads"]:
		play("07-hard-drop")
	if m1["heads"] < m0["heads"]:
		play("05-hold")
	if _chain >= 2:
		play("2%d-combo-%d" % [min(_chain - 1, 7), min(_chain - 1, 7)])
	if m1["prism"] != m0["prism"]:
		play("47-key-preview")
	if m1["player"] != m0["player"]:
		play("42-danger-alarm")
	_common(m0, m1, _holds_changed(m0, m1))
	if s.is_won() and m0["player"] != m1["player"] or s.is_won() and m0["prism"] != m1["prism"]:
		play("30-all-clear")


## The pistons have come to rest: a long chain gets a little jingle.
static func settled() -> void:
	if _chain >= 7:
		play("33-combo-end-big")
	elif _chain >= 5:
		play("32-combo-end-medium")
	elif _chain >= 3:
		play("31-combo-end-small")
	_chain = 0


static func reset() -> void:
	_chain = 0
	_last_quad = false


func _exit_tree() -> void:
	# Stop and let go of the players when the game closes, so nothing leaks at exit.
	for p in get_children():
		(p as AudioStreamPlayer).stop()
	_players.clear()
	_node = null
