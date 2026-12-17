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

# Bad Apple!! (levels/machines/badapple.json)

The same video player, grown to a 32 x 24 Lamp screen: every E shows the next
of 32 frames from the opening of Bad Apple!! (source frame 40 on, every 8th,
boxed down and cut to black / white: `badapple_frames.txt`). The frames come
from the `bad-apple-console` npm package's frame data.

- A 5-bit counter per ROM bank picks the frame. The ROM is split into 16 banks
  of 48 columns (each with its own counter and decoder) so a frame's row only
  passes 48 Relays: about 90 rounds a frame instead of 420.
- Banks sit left and right of the screen; the top 12 rows are fed from banks
  above, the bottom 12 from mirrored banks below. Each screen row has a gutter
  of 16 wires (one per pixel, a staircase so nothing crosses) that ends in a
  Relay holding the pixel's power block, which lights a 39 x 23 Lamp.

`badapple.py` builds it, `ba_export.py` writes the level, `t_badapple.py`
checks every frame (and the wrap back to frame 0) in the engine.

## Game of Life 10x10 without Relays (levels/machines/life10.json)

Built by `life10_sw.py` from the same routed cell as the Relay version: every
Relay is a Switch, and every wire a Switch or Index reads has a null touching
it, so pressing E never swaps its colour (only the clocks' red blocks swap).
Switches pass a signal along a whole chain in the same round, so each E is one
full generation in a single round (the Relay build took about 38 rounds),
and about 0.15 s of computing per E on the test machine (the Relay build: 0.47 s). No
pistons were needed: nothing in the cell depends on a delay.
