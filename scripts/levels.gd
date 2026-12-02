class_name Levels
extends RefCounted
## Level data. Each level is drawn as rows of characters:
##   .  floor            P  player start      -  void (not part of the board)
##   #  OFF block        y g b  yellow / green / blue block
##   O  OFF hold         Y G B  yellow / green / blue hold      W  wild hold
## "goal" lists the colours the non-OFF blocks must end up as, e.g. "bb" means
## exactly two blue blocks and no other coloured blocks (OFF blocks don't count).

const LEVELS: Array[Dictionary] = [
	{
		"name": "First Light",
		"goal": "ggg",
		"hint": "Press E to shift every block one colour:  off > yellow > green > blue > off",
		"rows": [
			".......",
			".#.#.#.",
			".......",
			"...P...",
			".......",
		],
	},
	{
		"name": "Hold Tight",
		"goal": "bb",
		"hint": "Coloured blocks can be pushed. A block touching a HOLD takes its colour and stops cycling.",
		"rows": [
			"........",
			"..y.....",
			"....B...",
			".P...g..",
			"........",
		],
	},
	{
		"name": "Chain Reaction",
		"goal": "bbb",
		"hint": "Holds work through chains: blocks touching a held block are held too. Pushed away, a block keeps its colour until the next E.",
		"rows": [
			"---------",
			"-.......-",
			"-.y...g.-",
			"-...#...-",
			"-.......-",
			"-...P...-",
			"----B----",
		],
	},
	{
		"name": "Reinforced",
		"goal": "bbb",
		"hint": "OFF blocks are solid. Walls are OFF blocks held by an OFF hold - and anything touching them turns OFF too.",
		"rows": [
			"------O------",
			"-###########-",
			"-#.........#-",
			"-#..yy.....#-",
			"-#....###..#-",
			"-#....#O#..#-",
			"-#....###..#-",
			"-#..yy..P..#-",
			"-#.........#-",
			"-###########-",
		],
	},
	{
		"name": "Prism",
		"goal": "ygb",
		"hint": "A WILD hold freezes a block at whatever colour it had when it arrived.",
		"rows": [
			"---------",
			"-...W...-",
			"-.y...y.-",
			"-...O...-",
			"-.y...y.-",
			"-...B...-",
			"-...P...-",
			"---------",
		],
	},
]


static func count() -> int:
	return LEVELS.size()


static func make_state(index: int) -> LevelState:
	var data: Dictionary = LEVELS[index]
	return LevelState.from_rows(PackedStringArray(data["rows"]), data["goal"])
