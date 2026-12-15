# The computer (levels/machines/computer.json)

A 4-bit computer with no pistons, built from Relays, Index blocks, Blinkers,
power blocks and nulls. Load it in the editor (free roam) and press **E** once
per step, waiting until the lights stop changing (at most 47 rounds: under
0.5 s with Rounds at 10x, about 5 s at 1x). To let it run by itself, set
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
