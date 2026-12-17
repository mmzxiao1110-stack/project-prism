# The computer (levels/machines/computer.json)

A 4-bit computer with no pistons, built from Relays, Index blocks, Blinkers,
power blocks and nulls. Load it in the editor (free roam) and press **E** once
per step, waiting until the lights stop changing (at most 47 rounds: about
0.1 s with Rounds on Max, under 0.5 s at 10x, about 5 s at 1x). To let it run by itself, set
Rounds to 10x and the Timer to 1x: 50 rounds between E presses, 2 steps a second.

- **Program memory (ROM)**: the big grid on the right. 8 instructions, each with
  two lines: one used when ACC != 0 and one when ACC == 0. A line says
  `ACC += X ; PC = N`.
- **Address decoder**: the left part of the big grid. It lights the line for the
  current PC and the zero flag.
- **PC**: the three flip-flops on top (PC bits 0, 1, 2 from left to right).
- **ACC**: the row of four bits at the bottom (bits 0..3 from left to right; the
  long bar under each bit is lit when it is 1). The bar along the very bottom
  is lit when ACC != 0.

The demo program counts 9 down to 0, then goes 4, 8, 12, 0, and starts again.

## Changing the program

Edit `DEMO` in `computer.py` (`pc: (X, N, X_when_zero, N_when_zero)`), then run

    GODOT=/path/to/godot python3 export.py   # writes levels/machines/computer.json
    GODOT=/path/to/godot python3 t_cpu.py    # runs it in the engine against a model

`prim.py`, `t_dff.py`, `t_rom.py` and `t_acc2.py` check the gates, the
flip-flop, the decoder + ROM and the accumulator on their own.

# The video player (levels/machines/video.json)

Same parts, used as a tiny video player: every E shows the next frame of a
16-frame, 8 x 8 animation (an apple rolls in, hops, and rolls out).

- **Frame counter**: the four bits on top count E presses (0..15).
- **Frame memory**: the big grid. The decoder on its left lights the row of the
  current frame; each of the 64 columns is one pixel.
- **Screen**: bottom left. Each pixel column drops into a channel above its
  screen row and lights one 7 x 7 pixel through a Relay.

A frame takes about 90 rounds to draw (the frame's row has to pass 64 Relays).
With Rounds on Max that's about half a second a frame (most of it is drawing
the 320 x 204 board). Edit `APPLE` / `frames()` in `video.py` to change the animation,
then `export.py`; `t_video.py` checks every frame in the engine.

# Tic-tac-toe (levels/machines/tictactoe.json)

You play X against a machine that can't be beaten: its moves come from a
full minimax search of the game (`ttt_rom.py`), burned into a ROM with one
row per board you can reach (500 rows). The best you can do is a draw.

- **The screen** is the black frame top right: the 3 x 3 board, a box
  around the square you're on, YOUR TURN while it's your move, and
  DRAW or I WIN when the game ends. Only lamps are inside it; every lamp
  is fed by a relay outside the frame, and all the logic is off screen.
  The camera doesn't follow you, so zoom in on the screen and play.
- **Choose a square** by standing in the 3 x 3 pen (off screen, left).
  Every square but the centre has a Switch in the wall beside it; the
  centre is "no Switch on". The walls are locked, so you can't push out.
- **Press E** to put your X there. E on a taken square, or while the
  machine is thinking (YOUR TURN is dark), does nothing.
- The machine answers with its O. There's no reset: reload the level to
  play again.

Play it with Rounds on **Max**: every move goes through the ROM, which takes
600 to 1800 rounds (over a minute at 1x). After the level loads, the machine
waits about 1500 rounds before it listens to the ROM (a delay line
across the top), because the ROM's outputs flicker until they settle. E takes 44
rounds to arrive, so don't step off a square right after pressing E.

`python3 ttt.py export` rebuilds the level (`ttt.py` lays out the machine,
`router.py` wires it). `python3 t_ttt.py 1 <seed>` plays a random game
in the engine and checks every board against the minimax.
