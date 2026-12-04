# Lab: hard levels

Made by `prism_sim back` (backwards search for long, tangled solutions),
then checked with the real rules by `tools/prism_lab/verify_folder.gd`:
exactly one solution, the stored solution is that solution, and every piece
is essential (taking any piece away changes or breaks the solution).

"Moves" counts pushes and E presses; walking is free.

| Level | Board | Pieces | Moves | E | What it leans on |
| --- | --- | ---: | ---: | ---: | --- |
| 01 Tangle | 6x5 | 14 | 26 | 6 | Pistons move holds, sticky retraction, making bedrock, pushing a piston by its head, E only from the right spot |
| 02 Switchyard | 6x5 | 14 | 18 | 8 | Eight E presses; E only from the right spot; pistons move holds; sticky retraction |
| 03 Null and Void | 6x5 | 15 | 21 | 2 | Moving null and power blocks, powering groups on/off, pushes that fire pistons, taking a hold's block away |
| 04 Long Way Round | 8x5 | 18 | 20 | 1 | One E press after a long setup: moving null and power blocks, pushes that fire pistons, sticky retraction |
| 05 Quarry | 8x5 | 15 | 20 | 0 | No pistons: grey levers, grey coming away from holds, moving the power block to switch holds off |
| 06 Rockfall | 6x6 | 13 | 19 | 0 | No pistons: grey levers, pushing black blocks, moving null and power blocks to switch holds off |

Caveat: the solver assumes pistons finish moving before your next move.
