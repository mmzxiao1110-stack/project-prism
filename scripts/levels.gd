class_name Levels
extends RefCounted
## Level data. Every level is a 16 x 10 grid that fills the screen; the screen
## edge is the border. Each row is a string of characters:
##   .  floor            P  player start
##   #  OFF block        y g b  yellow / green / blue block
##   O  OFF hold         Y G B  yellow / green / blue hold      W  wild hold
##   -  void (not part of the board)
## "goal" is the chain of colours to build: blocks side by side, reading left
## to right along a row, or top to bottom down a column.
## "solution" is a known solution (U D L R = move, E = interact). It is
## replayed by tools/solve_levels.gd to check the level still works.

const LEVELS: Array[Dictionary] = [
	{
		"name": "First Light",
		"goal": "ggg",
		"hint": "Build the GOAL chain: blocks side by side in a row (or a column). E shifts every block:  off > yellow > green > blue.",
		"solution": "EELLLLLUUUUUURRRURDRRRRRDDLLLLUULD",
		"rows": [
			"................",
			"................",
			"...#............",
			"................",
			"..........#.....",
			"................",
			"......#.........",
			"................",
			".......P........",
			"................",
		],
	},
	{
		"name": "Hold Tight",
		"goal": "bb",
		"hint": "Holds never change. Blocks lined up in a straight row starting next to a hold take its colour.",
		"solution": "ELLLLURRRDRURRRRUUUULLULDDD",
		"rows": [
			"................",
			"................",
			"................",
			"..........g.....",
			"................",
			".......B........",
			"................",
			"....y...........",
			".......P........",
			"................",
		],
	},
	{
		"name": "Rook",
		"goal": "gbg",
		"hint": "Holds reach like a rook: straight lines only, never round corners. Pushed out of a line, a block keeps its colour until the next E.",
		"solution": "EUULLLLUUUURRRDRRRRRRULLDLLLLDDRDRUUU",
		"rows": [
			"................",
			"................",
			"................",
			"....y......y....",
			"................",
			".......B........",
			"................",
			".......y........",
			"................",
			".......P........",
		],
	},
	{
		"name": "Doorway",
		"goal": "by",
		"hint": "Walls are OFF blocks lined up with an OFF hold. A block lined up with the end of a wall becomes part of it.",
		"solution": "LLLLUURRRRDRRRRRULLDLLUDRRULDLUUUURUULRDDLURULLLL",
		"rows": [
			"................",
			"...B............",
			"................",
			"................",
			"###O###...###O##",
			"................",
			"................",
			"....y......y....",
			"................",
			".......P........",
		],
	},
	{
		"name": "Prism",
		"goal": "ygb",
		"hint": "A WILD hold freezes the blocks in its lines at whatever colour they had when they arrived.",
		"solution": "RRRRRUUULLLLLLLLDLLLUUERRRDLDLLUEDRRUL",
		"rows": [
			"................",
			"................",
			"..W.............",
			"................",
			"................",
			"......y..y..y...",
			"................",
			"................",
			"........P.......",
			"................",
		],
	},
]


static func count() -> int:
	return LEVELS.size()


static func make_state(index: int) -> LevelState:
	var data: Dictionary = LEVELS[index]
	return LevelState.from_rows(PackedStringArray(data["rows"]), data["goal"])
