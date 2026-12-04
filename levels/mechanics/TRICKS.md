# Trick catalogue

Found by the aha miner (`prism_sim mine` + `tools/prism_lab/tricks.gd`) using only
red/blue/grey/black blocks, power and null blocks, the 4 holds and pistons
(no gauges or diodes). It mined ~108,000 small levels with exactly one
solution and every piece essential, replayed each with the real rules and
tagged what the solution relies on.

How many mined levels used each trick (a level usually uses several):

| Trick | Levels | Example |
| --- | ---: | --- |
| Push a piston around like a block | 76,355 | |
| Move a power block | 42,575 | |
| Power a group on / off by moving blocks | 30,967 | 05 Power Line |
| Push black blocks | 29,477 | |
| Switch a hold off (take its block away) | 22,625 | 08 Let It Fall |
| Move a null block | 18,040 | |
| E flips colours | 14,291 | |
| E fires (or stops) a piston | 14,142 | 07 Flip Switch |
| A push fires a piston | 12,213 | 06 Trigger |
| Sticky retraction pulls something back | 9,351 | 11 Undertow |
| Grey lever: grey drags what it sticks to | 6,093 | 01 Grey Lever |
| Grey comes away from a hold | 5,415 | 02 Let Go |
| Make a bedrock wall | 4,477 | 03 Bedrock |
| A piston moves a hold | 4,315 | 12 Moving House |
| Push a piston by its head | 2,911 | 15 Head First |
| E only works from the right spot | 2,399 | 10 Stand Here |
| A piston pushes the prism | 2,138 | 13 Carried |
| A piston shoves the player | 854 | 14 Shoved |
| A null block freezes a group on E | 582 | 09 Still |
| Free a bedrock wall | 257 | 04 Loose Stone |
| Chain reaction (pistons set off pistons) | 0 | none yet |

Notes:

- Without pistons, holds and colours do nothing in the current rules, so E,
  power and null blocks only matter in levels with pistons. Levels without
  pistons are about pushing, grey levers and bedrock.
- Levels whose pistons never settle (clocks) are rejected: their outcome
  depends on timing, so "one solution" can't be checked.
- Chain reactions didn't turn up in small boards. They need room for a
  piston to move something into another piston's station.
