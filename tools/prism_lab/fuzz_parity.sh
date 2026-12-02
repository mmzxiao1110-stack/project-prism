#!/usr/bin/env bash
# Checks that prism_lab's rules match the game's rules exactly: builds random
# levels, plays random keys through both, and compares the board after every key.
#   tools/prism_lab/fuzz_parity.sh <godot-binary> [cases]
set -euo pipefail
GODOT=${1:?path to the Godot 4.7 binary}
CASES=${2:-300}
HERE=$(cd "$(dirname "$0")" && pwd)
PROJECT=$(cd "$HERE/../.." && pwd)
WORK=$(mktemp -d)
g++ -O2 -std=c++17 -o "$WORK/prism_lab" "$HERE/prism_lab.cpp"
for i in $(seq 1 "$CASES"); do
	w=$((4 + i % 5)); h=$((3 + (i * 7) % 6))
	"$WORK/prism_lab" random "$WORK/case_$i.json" "$i" "$w" "$h"
	python3 -c "import random; random.seed($i); print(''.join(random.choice('UDLRRLUDEE') for _ in range(120)))" > "$WORK/case_$i.keys"
	"$WORK/prism_lab" replay "$WORK/case_$i.json" "$(cat "$WORK/case_$i.keys")" > "$WORK/case_$i.lab.txt"
done
"$GODOT" --headless --path "$PROJECT" --script res://tools/prism_lab/replay.gd -- "$WORK" > /dev/null 2>&1
fail=0
for i in $(seq 1 "$CASES"); do
	if ! cmp -s "$WORK/case_$i.lab.txt" "$WORK/case_$i.godot.txt"; then
		echo "MISMATCH in case $i (files in $WORK)"; fail=1
	fi
done
[ $fail -eq 0 ] && echo "All $CASES cases match ($(( CASES * 121 )) board states compared)." && rm -rf "$WORK"
exit $fail
