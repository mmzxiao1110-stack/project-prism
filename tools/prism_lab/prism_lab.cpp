// Prism Lab: a fast simulator, optimal solver and puzzle generator for
// Project Prism. The rules mirror scripts/level_state.gd exactly (the fuzz
// test in tools/prism_lab/fuzz_parity.sh checks this against the real game).
//
// Build:   g++ -O2 -std=c++17 -o prism_lab prism_lab.cpp
// Modes:
//   prism_lab solve <level.json> [max_states]
//       Optimal solution (fewest pushes + colour shifts) and keystrokes.
//   prism_lab replay <level.json> <keys>
//       Prints the board after every key (used by the parity fuzz test).
//   prism_lab random <out.json> <seed> [w h]
//       Writes a random small level (for fuzz testing).
//   prism_lab generate <out.json> <seed> <seconds> [w h colors]
//       Searches for the hardest level it can find (simulated annealing on
//       the optimal solution) and keeps <out.json> updated with the best one
//       so far, including its solution and stats.
//   prism_lab improve <in.json> <out.json> <seed> <seconds> [max_states]
//       Keeps refining an existing level the same way.

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <random>
#include <sstream>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;

// ---------------------------------------------------------------- encoding
// One byte per cell. Low 4 bits: 0 empty, 1..7 block of colour 0..6, 8..14
// hold of colour 0..6, 15 wild hold. High 4 bits (blocks only): 0 = free,
// d+1 = held by the hold in direction d (holding is sticky, so the solver has
// to remember who holds what).
static const int WILD = 100;
static inline bool is_block(uint8_t v) { v &= 15; return v >= 1 && v <= 7; }
static inline bool is_hold(uint8_t v) { return (v & 15) >= 8; }
static inline int block_color(uint8_t v) { return (v & 15) - 1; }
static inline int hold_color(uint8_t v) { v &= 15; return v == 15 ? WILD : v - 8; }
static inline int lock_dir(uint8_t v) { return (v & 15) ? (v >> 4) - 1 : -1; }
// Pistons use a low nibble of 0: (8 + dir) << 4 is a piston based on this cell,
// (4 + dir) << 4 is the extended head of a piston (its base is one cell back).
static inline bool is_piston(uint8_t v) { return (v & 15) == 0 && (v >> 4) >= 8; }
static inline bool is_head(uint8_t v) { return (v & 15) == 0 && (v >> 4) >= 4 && (v >> 4) < 8; }
static inline int piston_dir(uint8_t v) { return (v >> 4) - 8; }
static inline int head_dir(uint8_t v) { return (v >> 4) - 4; }
static inline uint8_t make_piston(int d) { return (uint8_t)((8 + d) << 4); }
static inline uint8_t make_head(int d) { return (uint8_t)((4 + d) << 4); }
static const int PLAYER = -2;
// Wild holds take any colour but never grey; grey holds only take grey blocks.
static inline bool hold_takes(int hold, int block) { return hold == WILD ? block != 0 : hold == block; }
static inline uint8_t make_block(int c) { return (uint8_t)(c + 1); }
static inline uint8_t make_hold(int c) { return c == WILD ? 15 : (uint8_t)(c + 8); }

static const int DX[4] = {1, -1, 0, 0};  // RIGHT, LEFT, DOWN, UP (same order as the game)
static const int DY[4] = {0, 0, 1, -1};
static const char KEY[4] = {'R', 'L', 'D', 'U'};

struct Level {
	int w = 10, h = 10, colors = 3;
	int player = -1;            // cell index or -1
	vector<int> goal;
	vector<uint8_t> cells;
	string name = "Untitled";
};

// ------------------------------------------------------------------- rules
struct Rules {
	int w, h, n, colors;
	vector<int> goal;
	Rules(const Level& L) : w(L.w), h(L.h), n(L.w * L.h), colors(L.colors), goal(L.goal) {}

	inline int nbr(int c, int d) const {
		int x = c % w + DX[d], y = c / w + DY[d];
		if (x < 0 || y < 0 || x >= w || y >= h) return -1;
		return y * w + x;
	}

	// Sticky rook-line holds (same two steps as LevelState.update_locks):
	// 1. keep blocks still in an unbroken line held from the same direction;
	// 2. rays from every hold, one cell per round, claim free blocks of the
	//    hold's colour (any colour for wild) and stop at anything else.
	void update_locks(vector<uint8_t>& s, vector<int>* lock_out = nullptr) const {
		static thread_local vector<int> keep, claimed, lock, ray_pos, ray_dir, ray_col;
		keep.assign(n, -1);
		claimed.assign(n, -1);
		lock.assign(n, -1);
		for (int c = 0; c < n; c++) {
			if (!is_block(s[c]) || lock_dir(s[c]) < 0) continue;
			int d = lock_dir(s[c]);
			// Every block back to the hold must still be held from this side
			// and still be the hold's colour (any colour for wild).
			for (int m = nbr(c, d); m != -1; m = nbr(m, d)) {
				if (is_hold(s[m])) {
					int hc = hold_color(s[m]);
					bool ok = true;
						for (int k = c; k != m; k = nbr(k, d))
							if (!hold_takes(hc, block_color(s[k]))) { ok = false; break; }
					if (ok) keep[c] = d;
					break;
				}
				if (!is_block(s[m]) || lock_dir(s[m]) != d) break;
			}
		}
		ray_pos.clear();
		ray_dir.clear();
		ray_col.clear();
		for (int h = 0; h < n; h++)
			if (is_hold(s[h]))
				for (int d = 0; d < 4; d++) { ray_pos.push_back(nbr(h, d)); ray_dir.push_back(d); ray_col.push_back(hold_color(s[h])); }
		int alive = (int)ray_pos.size();
		while (alive > 0) {
			for (size_t r = 0; r < ray_pos.size(); r++) {
				int c = ray_pos[r];
				if (c == -2) continue;  // finished
				int back = ray_dir[r] ^ 1;
				bool go = false;
				if (c != -1 && is_block(s[c])) {
					if (keep[c] != -1) go = keep[c] == back;
					else if (claimed[c] == -1 && hold_takes(ray_col[r], block_color(s[c]))) {
						claimed[c] = back;
						go = true;
					}
				}
				if (go) ray_pos[r] = nbr(c, ray_dir[r]);
				else { ray_pos[r] = -2; alive--; }
			}
		}
		for (int c = 0; c < n; c++) {
			if (!is_block(s[c])) continue;
			int d = keep[c] != -1 ? keep[c] : claimed[c];
			if (d < 0) { s[c] &= 15; continue; }
			int m = nbr(c, d);
			while (!is_hold(s[m])) m = nbr(m, d);
			lock[c] = hold_color(s[m]);
			s[c] = (uint8_t)(make_block(block_color(s[c])) | ((d + 1) << 4));
		}
		if (lock_out) *lock_out = lock;
	}

	// The cell standing for the piece on cell c (a head maps to its piston).
	int anchor(const vector<uint8_t>& s, int c) const {
		if (is_head(s[c])) return nbr(c, head_dir(s[c]) ^ 1);
		return s[c] ? c : -1;
	}
	bool extended(const vector<uint8_t>& s, int base) const {
		int d = piston_dir(s[base]);
		int h = nbr(base, d);
		return h != -1 && is_head(s[h]) && head_dir(s[h]) == d;
	}

	// Same as LevelState._push_group: every piece that moves if `start` is
	// pushed in direction d (PLAYER stands for the player). Empty if blocked.
	bool push_group(const vector<uint8_t>& s, int start, int d, int p, bool push_player, vector<int>& group) const {
		group.clear();
		group.push_back(start == PLAYER ? PLAYER : anchor(s, start));
		for (size_t k = 0; k < group.size(); k++) {
			int a = group[k];
			int cells[2], nc = 0;
			if (a == PLAYER) cells[nc++] = p;
			else {
				if (immovable(s, a)) return false;  // grey blocks chained to a grey hold
				cells[nc++] = a;
				if (is_piston(s[a]) && extended(s, a)) cells[nc++] = nbr(a, piston_dir(s[a]));
			}
			for (int i = 0; i < nc; i++) {
				int nx = nbr(cells[i], d);
				if (nx == -1) return false;
				int other = (push_player && nx == p) ? PLAYER : anchor(s, nx);
				if (other != -1 && other != a && find(group.begin(), group.end(), other) == group.end())
					group.push_back(other);
			}
		}
		return true;
	}

	mutable vector<char> moved_into;  // cells something moved onto during this tick

	void move_group(vector<uint8_t>& s, const vector<int>& group, int d, int& p) const {
		struct Item { int a; uint8_t v; int head; };
		static thread_local vector<Item> saved;
		saved.clear();
		bool moves_player = false;
		for (int a : group) {
			if (a == PLAYER) { moves_player = true; continue; }
			int head = (is_piston(s[a]) && extended(s, a)) ? nbr(a, piston_dir(s[a])) : -1;
			saved.push_back({a, s[a], head});
			s[a] = 0;
			if (head != -1) s[head] = 0;
		}
		for (const Item& it : saved) {
			if ((int)moved_into.size() == n) moved_into[nbr(it.a, d)] = 1;
			s[nbr(it.a, d)] = it.v;
			if (it.head != -1) s[nbr(it.head, d)] = make_head(piston_dir(it.v));
		}
		if (moves_player) p = nbr(p, d);
	}

	bool hold_is_holding(const vector<uint8_t>& s, int h) const {
		if (!is_hold(s[h])) return false;
		for (int d = 0; d < 4; d++) {
			int m = nbr(h, d);
			if (m != -1 && is_block(s[m]) && lock_dir(s[m]) == (d ^ 1)) return true;
		}
		return false;
	}

	// Grey blocks can be pushed around, until a grey hold chains them.
	bool immovable(const vector<uint8_t>& s, int a) const {
		return is_block(s[a]) && block_color(s[a]) == 0 && lock_dir(s[a]) >= 0;
	}

	int piece_cells(const vector<uint8_t>& s, int a, int out[2]) const {
		out[0] = a;
		if (is_piston(s[a]) && extended(s, a)) { out[1] = nbr(a, piston_dir(s[a])); return 2; }
		return 1;
	}

	// Same as LevelState._cluster: everything connected to `start`, leaving out
	// the piston on `skip`. False if any piece in it can't move.
	bool cluster(const vector<uint8_t>& s, int start, int skip, vector<int>& group) const {
		group.clear();
		group.push_back(anchor(s, start));
		for (size_t k = 0; k < group.size(); k++) {
			int a = group[k];
			if (immovable(s, a)) return false;
			int cells[2];
			int nc = piece_cells(s, a, cells);
			for (int i = 0; i < nc; i++)
				for (int d = 0; d < 4; d++) {
					int nb = nbr(cells[i], d);
					if (nb == -1) continue;
					int o = anchor(s, nb);
					if (o != -1 && o != skip && find(group.begin(), group.end(), o) == group.end()) group.push_back(o);
				}
		}
		return true;
	}

	// Same as LevelState._cluster_can_move.
	bool cluster_can_move(const vector<uint8_t>& s, vector<int>& group, int d, int skip, int vacated, bool push_player, int p) const {
		size_t count = group.size();
		for (size_t k = 0; k < count; k++) {
			int a = group[k];
			if (a == PLAYER) continue;
			int cells[2];
			int nc = piece_cells(s, a, cells);
			for (int i = 0; i < nc; i++) {
				int to = nbr(cells[i], d);
				if (to == -1) return false;
				if (to == vacated) continue;
				if (to == p) {
					if (!push_player) return false;
					int pto = nbr(p, d);
					if (pto == -1) return false;
					int po = anchor(s, pto);
					if (po != -1 && find(group.begin(), group.end(), po) == group.end()) return false;
					if (find(group.begin(), group.end(), PLAYER) == group.end()) group.push_back(PLAYER);
					continue;
				}
				int o = anchor(s, to);
				if (o != -1 && (o == skip || find(group.begin(), group.end(), o) == group.end())) return false;
			}
		}
		return true;
	}

	// Same as LevelState._tick_pistons: every piston decides from the state
	// before the tick, then they move in reading order; a piston that was
	// pushed away or that something moved onto this tick skips its turn.
	bool tick_pistons(vector<uint8_t>& s, int& p) const {
		bool changed = false;
		static thread_local vector<int> bases, wants, group;
		bases.clear();
		wants.clear();
		for (int c = 0; c < n; c++) {
			if (!is_piston(s[c])) continue;
			int back = nbr(c, piston_dir(s[c]) ^ 1);
			bases.push_back(c);
			wants.push_back(back != -1 && hold_is_holding(s, back));
		}
		if (bases.empty()) return false;
		moved_into.assign(n, 0);
		for (size_t k = 0; k < bases.size(); k++) {
			int base = bases[k];
			if (!is_piston(s[base]) || moved_into[base]) continue;
			int d = piston_dir(s[base]);
			bool ext = extended(s, base);
			if (wants[k] && !ext) {
				int front = nbr(base, d);
				if (front == -1) continue;
				if (front == p) {
						if (!push_group(s, PLAYER, d, p, true, group)) continue;
						if (find(group.begin(), group.end(), base) != group.end()) continue;
						move_group(s, group, d, p);
					} else if (s[front]) {
						if (!cluster(s, front, base, group) || !cluster_can_move(s, group, d, base, -1, true, p)) continue;
						move_group(s, group, d, p);
					}
				s[front] = make_head(d);
				changed = true;
			} else if (ext && !wants[k]) {
				int head = nbr(base, d);
					s[head] = 0;
					int stuck = nbr(head, d);
					// Sticky: the cluster touching the head comes back with it.
					if (stuck != -1 && s[stuck] && cluster(s, stuck, base, group) &&
						cluster_can_move(s, group, d ^ 1, base, head, false, p))
						move_group(s, group, d ^ 1, p);
				changed = true;
			}
		}
		moved_into.clear();
		return changed;
	}

	// Same as LevelState.settle: rounds until nothing changes, in one action.
	void settle(vector<uint8_t>& s, int& p) const {
		for (int round = 0; round < 64; round++) {
			bool changed = tick_pistons(s, p);
			update_locks(s);
			if (!changed) return;
		}
	}

	// Player at `p` steps in direction d. Returns false if nothing can move.
	bool move(vector<uint8_t>& s, int& p, int d) const {
		int t = nbr(p, d);
		if (t == -1) return false;
		if (s[t]) {
			static thread_local vector<int> group;
			if (!push_group(s, t, d, p, false, group)) return false;
			move_group(s, group, d, p);
		}
		p = t;
		update_locks(s);
		settle(s, p);
		return true;
	}

	// One tick: every block cycles, holds update, then the pistons react.
	void interact(vector<uint8_t>& s, int& p) const {
		static thread_local vector<int> lock;
		update_locks(s, &lock);
		for (int c = 0; c < n; c++) {
			if (is_block(s[c])) {
				int col = block_color(s[c]);
				if (col != 0) s[c] = (uint8_t)((s[c] & 0xF0) | make_block(col % colors + 1));  // grey never changes
			}
		}
		update_locks(s);
		settle(s, p);
	}

	bool won(const vector<uint8_t>& s) const {
		int g = (int)goal.size();
		if (g == 0) return false;
		for (int dir = 0; dir < 2; dir++) {
			int dx = dir == 0 ? 1 : 0, dy = dir == 0 ? 0 : 1;
			for (int y = 0; y < h; y++)
				for (int x = 0; x < w; x++) {
					int k = 0;
					for (; k < g; k++) {
						int xx = x + dx * k, yy = y + dy * k;
						if (xx >= w || yy >= h) break;
						uint8_t v = s[yy * w + xx];
						if (!is_block(v) || block_color(v) != goal[k]) break;
					}
					if (k == g) return true;
				}
		}
		return false;
	}

	// Cells the player can walk to without pushing anything. Returns the
	// smallest such cell, which stands for the whole region in the solver.
	int region(const vector<uint8_t>& s, int p, vector<char>& in) const {
		in.assign(n, 0);
		static thread_local vector<int> q;
		q.clear();
		q.push_back(p);
		in[p] = 1;
		int lo = p;
		for (size_t i = 0; i < q.size(); i++)
			for (int d = 0; d < 4; d++) {
				int m = nbr(q[i], d);
				if (m != -1 && !in[m] && s[m] == 0) { in[m] = 1; q.push_back(m); if (m < lo) lo = m; }
			}
		return lo;
	}

	// Shortest walk from a to b over empty cells (keys).
	string walk(const vector<uint8_t>& s, int a, int b) const {
		vector<int> prev(n, -2), how(n, -1);
		vector<int> q = {a};
		prev[a] = -1;
		for (size_t i = 0; i < q.size() && prev[b] == -2; i++)
			for (int d = 0; d < 4; d++) {
				int m = nbr(q[i], d);
				if (m != -1 && prev[m] == -2 && s[m] == 0) { prev[m] = q[i]; how[m] = d; q.push_back(m); }
			}
		string out;
		for (int c = b; prev[c] != -1; c = prev[c]) out += KEY[how[c]];
		reverse(out.begin(), out.end());
		return out;
	}
};

// ----------------------------------------------------------------- solving
static inline uint64_t hash_state(const vector<uint8_t>& s, int rep) {
	uint64_t h = 1469598103934665603ULL ^ (uint64_t)rep * 0x9E3779B97F4A7C15ULL;
	for (uint8_t v : s) { h ^= v; h *= 1099511628211ULL; }
	h ^= h >> 31; h *= 0x7fb5d329728ea185ULL; h ^= h >> 27;
	return h;
}

// Open-addressing set of 64-bit state hashes (much faster than unordered_set).
struct HashSet {
	vector<uint64_t> t;
	size_t count = 0, mask = 0;
	explicit HashSet(size_t cap) {
		size_t sz = 1024;
		while (sz < cap * 2) sz <<= 1;
		t.assign(sz, 0);
		mask = sz - 1;
	}
	bool insert(uint64_t h) {  // false if already present
		if (h == 0) h = 1;
		if ((count + 1) * 2 > t.size()) grow();
		for (size_t i = h & mask;; i = (i + 1) & mask) {
			if (t[i] == h) return false;
			if (t[i] == 0) { t[i] = h; count++; return true; }
		}
	}
	void grow() {
		vector<uint64_t> old;
		old.swap(t);
		t.assign(old.size() * 2, 0);
		mask = t.size() - 1;
		count = 0;
		for (uint64_t h : old) if (h) insert(h);
	}
};

struct SolveResult {
	bool solved = false;
	bool capped = false;
	int actions = 0;        // pushes + colour shifts in the optimal solution
	int shifts = 0;         // colour shifts (E) in it
	int hold_pushes = 0;    // pushes that moved a hold
	int pieces = 0;         // movable pieces: free blocks and holds that have room to move
	int segments = 0;       // distinct decisions: a run of pushes on the same thing in the same direction, or a run of shifts, counts once
	long states = 0;
	string keys;            // full keystroke solution
};

struct Node {
	int rep;       // smallest reachable player cell (stands for the whole region)
	int parent;
	int stand;     // -1 for E, else the cell the player pushed from
	int dir;
};

// Plain breadth-first search over keystrokes with the player's exact position.
// Used for levels with pistons, because a piston can shove the player, so
// standing anywhere in the same open area is no longer equivalent.
SolveResult solve_exact(const Rules& R, const vector<uint8_t>& s0, int p0, long max_states) {
	SolveResult res;
	struct XNode { int p, parent; char key; };
	vector<XNode> nodes;
	vector<uint8_t> pool;
	HashSet seen(min<long>(max_states, 200000));
	nodes.push_back({p0, -1, 0});
	pool.insert(pool.end(), s0.begin(), s0.end());
	seen.insert(hash_state(s0, p0));
	int goal_node = R.won(s0) ? 0 : -1;
	vector<uint8_t> cur(R.n), ns(R.n);
	const char* KEYS = "RLDUE";
	for (size_t i = 0; i < nodes.size() && goal_node == -1; i++) {
		if ((long)nodes.size() >= max_states) { res.capped = true; break; }
		copy(pool.begin() + i * R.n, pool.begin() + (i + 1) * R.n, cur.begin());
		for (int a = 0; a < 5; a++) {
			ns = cur;
			int p = nodes[i].p;
			if (a == 4) R.interact(ns, p);
			else if (!R.move(ns, p, a)) continue;
			if (!seen.insert(hash_state(ns, p))) continue;
			nodes.push_back({p, (int)i, KEYS[a]});
			pool.insert(pool.end(), ns.begin(), ns.end());
			if (R.won(ns)) { goal_node = (int)nodes.size() - 1; break; }
		}
	}
	res.states = (long)nodes.size();
	if (goal_node == -1) return res;
	res.solved = true;
	for (int k = goal_node; k > 0; k = nodes[k].parent) res.keys += nodes[k].key;
	reverse(res.keys.begin(), res.keys.end());
	res.actions = res.segments = (int)res.keys.size();
	res.shifts = (int)count(res.keys.begin(), res.keys.end(), 'E');
	return res;
}

SolveResult solve(const Level& L, long max_states, bool want_keys) {
	Rules R(L);
	SolveResult res;
	vector<uint8_t> s0 = L.cells;
	if (L.player < 0) return res;
	int p_start = L.player;
	R.update_locks(s0);
	R.settle(s0, p_start);
	for (uint8_t v : s0)
		if (is_piston(v)) return solve_exact(R, s0, p_start, max_states);
	{
		vector<int> lock;
		vector<uint8_t> tmp = s0;
		R.update_locks(tmp, &lock);
		for (int c = 0; c < R.n; c++) {
			if (is_block(s0[c]) && lock[c] == -1) res.pieces++;
			if (is_hold(s0[c])) {
				bool boxed = true;
				for (int d = 0; d < 4; d++) {
					int m = R.nbr(c, d);
					if (m != -1 && !(is_block(s0[m]) && lock[m] == 0)) boxed = false;
				}
				if (!boxed) res.pieces++;
			}
		}
	}
	vector<char> in, region;
	int rep0 = R.region(s0, L.player, in);
	vector<Node> nodes;
	vector<uint8_t> pool;  // every node's board, n bytes each
	nodes.reserve(min<long>(max_states, 200000));
	pool.reserve(min<long>(max_states, 200000) * R.n);
	auto add = [&](const vector<uint8_t>& b, int rep_, int parent, int stand, int dir) {
		nodes.push_back({rep_, parent, stand, dir});
		pool.insert(pool.end(), b.begin(), b.end());
	};
	HashSet seen(min<long>(max_states, 200000));
	add(s0, rep0, -1, -1, 0);
	seen.insert(hash_state(s0, rep0));
	int goal_node = -1;
	if (R.won(s0)) goal_node = 0;
	vector<uint8_t> cur(R.n), ns(R.n);
	for (size_t i = 0; i < nodes.size() && goal_node == -1; i++) {
		if ((long)nodes.size() >= max_states) { res.capped = true; break; }
		copy(pool.begin() + i * R.n, pool.begin() + (i + 1) * R.n, cur.begin());
		int rep = nodes[i].rep;
		R.region(cur, rep, region);
		// Colour shift (the player doesn't move, so the region stays the same).
		ns = cur;
		{ int pp = rep; R.interact(ns, pp); }
		if (seen.insert(hash_state(ns, rep))) {
			add(ns, rep, (int)i, -1, 0);
			if (R.won(ns)) goal_node = (int)nodes.size() - 1;
		}
		// Pushes.
		for (int c = 0; c < R.n && goal_node == -1; c++) {
			if (cur[c] == 0) continue;
			for (int d = 0; d < 4; d++) {
				int stand = R.nbr(c, d ^ 1);  // opposite side (dirs come in pairs)
				if (stand == -1 || !region[stand]) continue;
				ns = cur;
				int p = stand;
				if (!R.move(ns, p, d)) continue;
				int nrep = R.region(ns, p, in);
				if (!seen.insert(hash_state(ns, nrep))) continue;
				add(ns, nrep, (int)i, stand, d);
				if (R.won(ns)) { goal_node = (int)nodes.size() - 1; break; }
			}
		}
	}
	res.states = (long)nodes.size();
	if (goal_node == -1) return res;
	res.solved = true;
	vector<int> path;
	for (int k = goal_node; k > 0; k = nodes[k].parent) path.push_back(k);
	reverse(path.begin(), path.end());
	res.actions = (int)path.size();
	// Rebuild keystrokes by replaying from the real start position.
	vector<uint8_t> s = s0;
	int p = p_start;
	int last_kind = -2, last_dir = -1, last_end = -1;
	for (int k : path) {
		const Node& nd = nodes[k];
		if (nd.stand == -1) {
			if (last_kind != -1) res.segments++;
			last_kind = -1;
		} else {
			bool continues = last_kind == 1 && nd.dir == last_dir && nd.stand == last_end;
			if (!continues) res.segments++;
			last_kind = 1;
			last_dir = nd.dir;
			last_end = R.nbr(nd.stand, nd.dir);
		}
		if (nd.stand == -1) {
			R.interact(s, p);
			res.shifts++;
			if (want_keys) res.keys += 'E';
		} else {
			if (want_keys) res.keys += R.walk(s, p, nd.stand);
			p = nd.stand;
			int target = R.nbr(p, nd.dir);
			if (is_hold(s[target])) res.hold_pushes++;
			R.move(s, p, nd.dir);
			if (want_keys) res.keys += KEY[nd.dir];
		}
	}
	return res;
}

// ------------------------------------------------------------- level files
static vector<int> ints_after(const string& text, const string& key) {
	vector<int> out;
	size_t k = text.find("\"" + key + "\"");
	if (k == string::npos) return out;
	size_t i = text.find(':', k) + 1;
	while (i < text.size() && isspace((unsigned char)text[i])) i++;
	if (text[i] != '[') {
		out.push_back(atoi(text.c_str() + i));
		return out;
	}
	int depth = 0;
	for (; i < text.size(); i++) {
		char ch = text[i];
		if (ch == '[') depth++;
		else if (ch == ']') { if (--depth == 0) break; }
		else if (ch == '-' || isdigit((unsigned char)ch)) {
			char* end;
			out.push_back((int)strtol(text.c_str() + i, &end, 10));
			i = end - text.c_str() - 1;
		}
	}
	return out;
}

Level load_level(const string& path) {
	ifstream f(path);
	stringstream ss;
	ss << f.rdbuf();
	string t = ss.str();
	Level L;
	L.w = ints_after(t, "width")[0];
	L.h = ints_after(t, "height")[0];
	L.colors = ints_after(t, "colors")[0];
	vector<int> p = ints_after(t, "player");
	L.player = (p.size() == 2 && p[0] >= 0) ? p[1] * L.w + p[0] : -1;
	L.goal = ints_after(t, "goal");
	vector<int> b = ints_after(t, "blocks"), h = ints_after(t, "holds"), pi = ints_after(t, "pistons");
	L.cells.assign(L.w * L.h, 0);
	for (int i = 0; i < L.w * L.h; i++) {
		if (b[i] >= 0) L.cells[i] = make_block(b[i]);
		else if (h[i] >= 0) L.cells[i] = make_hold(h[i]);
		else if (i < (int)pi.size() && pi[i] >= 0) L.cells[i] = make_piston(pi[i]);
	}
	size_t k = t.find("\"name\"");
	if (k != string::npos) {
		size_t a = t.find('"', t.find(':', k) + 1), e = t.find('"', a + 1);
		L.name = t.substr(a + 1, e - a - 1);
	}
	return L;
}

string level_json(const Level& L, const SolveResult* r) {
	ostringstream o;
	o << "{\n\t\"name\": \"" << L.name << "\",\n";
	o << "\t\"width\": " << L.w << ",\n\t\"height\": " << L.h << ",\n\t\"colors\": " << L.colors << ",\n";
	o << "\t\"player\": [" << (L.player < 0 ? -1 : L.player % L.w) << ", " << (L.player < 0 ? -1 : L.player / L.w) << "],\n";
	o << "\t\"goal\": [";
	for (size_t i = 0; i < L.goal.size(); i++) o << (i ? ", " : "") << L.goal[i];
	o << "],\n";
	const char* layers[3] = {"blocks", "holds", "pistons"};
	for (int pass = 0; pass < 3; pass++) {
		o << "\t\"" << layers[pass] << "\": [\n";
		for (int y = 0; y < L.h; y++) {
			o << "\t\t[";
			for (int x = 0; x < L.w; x++) {
				uint8_t v = L.cells[y * L.w + x];
				int out = -1;
				if (pass == 0 && is_block(v)) out = block_color(v);
				if (pass == 1 && is_hold(v)) out = hold_color(v);
				if (pass == 2 && is_piston(v)) out = piston_dir(v);
				char buf[8];
				snprintf(buf, sizeof buf, "%3d", out);
				o << (x ? ", " : "") << buf;
			}
			o << "]" << (y < L.h - 1 ? "," : "") << "\n";
		}
		o << "\t]" << (pass < 2 || r ? "," : "") << "\n";
	}
	if (r) {
		o << "\t\"solution\": \"" << r->keys << "\",\n";
		o << "\t\"stats\": {\"actions\": " << r->actions << ", \"decisions\": " << r->segments << ", \"colour_shifts\": " << r->shifts
		  << ", \"hold_pushes\": " << r->hold_pushes << ", \"keys\": " << r->keys.size()
		  << ", \"states\": " << r->states << "}\n";
	}
	o << "}\n";
	return o.str();
}

string board_text(const vector<uint8_t>& s, int p, int w) {
	string out;
	for (size_t i = 0; i < s.size(); i++) {
		char buf[8];
		snprintf(buf, sizeof buf, "%d", (int)s[i]);
		out += (i ? "," : "");
		out += ((int)i == p) ? "P" : buf;
	}
	(void)w;
	return out;
}

// --------------------------------------------------------------- generator
struct Gen {
	mt19937_64 rng;
	int w, h, colors;
	Gen(uint64_t seed, int w_, int h_, int c) : rng(seed), w(w_), h(h_), colors(c) {}
	int rnd(int n) { return (int)(rng() % (uint64_t)n); }
	double unit() { return (rng() >> 11) * (1.0 / 9007199254740992.0); }

	int count(const Level& L, bool holds) {
		int k = 0;
		for (uint8_t v : L.cells) k += holds ? is_hold(v) : is_block(v);
		return k;
	}
	int empty_cell(const Level& L) {
		for (int tries = 0; tries < 400; tries++) {
			int c = rnd(w * h);
			if (L.cells[c] == 0 && c != L.player) return c;
		}
		return -1;
	}
	uint8_t random_block() { return make_block(rnd(colors + 1)); }
	uint8_t random_hold() {
		int r = rnd(colors + 3);  // off, colours, wild (wild twice as likely)
		return r == 0 ? make_hold(0) : (r <= colors ? make_hold(r) : make_hold(WILD));
	}
	void random_goal(Level& L) {
		L.goal.assign(3 + rnd(2), 0);
		for (int& g : L.goal) g = 1 + rnd(colors);
	}

	// A rigid wall: an OFF hold with an arm of OFF blocks (or the board edge)
	// on every side. Nothing can stand next to the hold, so it never moves,
	// and every arm block is held OFF for good.
	bool add_wall(Level& L) {
		int c = rnd(w * h);
		if (L.cells[c] != 0 || c == L.player) return false;
		vector<int> placed = {c};
		int x0 = c % w, y0 = c / w;
		for (int d = 0; d < 4; d++) {
			int len = rnd(w * h <= 49 ? 2 : 4) + 1;  // shorter arms on small boards
			int x = x0, y = y0;
			for (int k = 0; k < len; k++) {
				x += DX[d]; y += DY[d];
				if (x < 0 || y < 0 || x >= w || y >= h) break;
				int m = y * w + x;
				if (L.cells[m] != 0 || m == L.player) {
					if (k == 0) { for (int q : placed) L.cells[q] = 0; return false; }
					break;
				}
				L.cells[m] = make_block(0);
				placed.push_back(m);
			}
		}
		L.cells[c] = make_hold(0);
		return true;
	}

	Level random_level() {
		Level L;
		L.w = w; L.h = h; L.colors = colors;
		L.cells.assign(w * h, 0);
		L.player = rnd(w * h);
		bool small = w * h <= 49;
		int blocks = 3 + rnd(3), holds = 1 + rnd(3), walls = small ? rnd(2) : 4 + rnd(5);
		for (int i = 0, tries = 0; i < walls && tries < 50; tries++) i += add_wall(L);
		for (int i = 0; i < blocks; i++) { int c = empty_cell(L); if (c >= 0) L.cells[c] = random_block(); }
		for (int i = 0; i < holds; i++) { int c = empty_cell(L); if (c >= 0) L.cells[c] = random_hold(); }
		random_goal(L);
		return L;
	}

	Level mutate(const Level& base) {
		Level L = base;
		int ops = 1 + rnd(3);
		for (int o = 0; o < ops; o++) {
			int op = rnd(10);
			if (op <= 2) {            // move something
				int c = rnd(w * h);
				if (L.cells[c] == 0) continue;
				int e = empty_cell(L);
				if (e >= 0) { L.cells[e] = L.cells[c]; L.cells[c] = 0; }
			} else if (op == 3) {     // recolour a block or hold
				int c = rnd(w * h);
				if (is_block(L.cells[c])) L.cells[c] = random_block();
				else if (is_hold(L.cells[c])) L.cells[c] = random_hold();
			} else if (op == 4 && count(L, false) < 40) {   // add a block or wall piece
				int e = empty_cell(L);
				if (e >= 0) L.cells[e] = rnd(5) == 0 ? make_block(0) : random_block();
			} else if (op == 5 && count(L, true) < 4) {     // add a hold
				int e = empty_cell(L);
				if (e >= 0) L.cells[e] = random_hold();
			} else if (op == 6) {     // remove something, or add a wall
				if (rnd(4) == 0) { add_wall(L); continue; }
				int c = rnd(w * h);
				if (L.cells[c] != 0 && count(L, false) > 3) L.cells[c] = 0;
			} else if (op == 7) {     // move the player
				int e = empty_cell(L);
				if (e >= 0) L.player = e;
			} else if (op == 8) {     // tweak the goal
				if (rnd(3) == 0) random_goal(L);
				else L.goal[rnd((int)L.goal.size())] = 1 + rnd(colors);
			} else {                  // swap two cells
				int a = rnd(w * h), b = rnd(w * h);
				swap(L.cells[a], L.cells[b]);
				if (L.player == a || L.player == b) L.player = L.cells[L.player] == 0 ? L.player : base.player;
			}
		}
		if (L.player >= 0 && L.cells[L.player] != 0) L.player = empty_cell(L);
		return L;
	}
};

// Difficulty score: mostly the number of distinct decisions in the optimal
// solution, plus its length, small bonuses for using more mechanics, and a
// bigger space of reachable positions to get lost in.
double score(const SolveResult& r) {
	if (!r.solved || r.actions < 2) return -1;
	return r.segments * 1.0 + r.actions * 0.25 + 0.5 * min(r.shifts, 6) + 0.8 * min(r.hold_pushes, 4)
		+ 0.05 * log2((double)r.states + 1) - 0.6 * max(0, r.pieces - 5);
}

// A piece is useless if the puzzle is still solvable without it and its
// optimal solution is no shorter. Hard puzzles shouldn't contain any.
int useless_pieces(const Level& L, const SolveResult& base, long cap) {
	int useless = 0;
	for (int c = 0; c < L.w * L.h; c++) {
		if (L.cells[c] == 0) continue;
		Level t = L;
		t.cells[c] = 0;
		SolveResult r = solve(t, cap, false);
		if (r.solved && r.actions >= base.actions) useless++;
	}
	return useless;
}

// Score with a heavy penalty for every useless piece on the board.
double evaluate(const Level& L, const SolveResult& r, long cap) {
	double sc = score(r);
	if (sc < 0) return sc;
	return sc - 4.0 * useless_pieces(L, r, cap);
}

// Removes useless pieces one at a time until every piece left is needed.
Level prune(Level L, long cap) {
	bool changed = true;
	while (changed) {
		changed = false;
		SolveResult base = solve(L, cap, false);
		if (!base.solved) return L;
		for (int c = 0; c < L.w * L.h && !changed; c++) {
			if (L.cells[c] == 0) continue;
			Level t = L;
			t.cells[c] = 0;
			SolveResult r = solve(t, cap, false);
			if (r.solved && r.actions >= base.actions && score(r) >= score(base)) { L = t; changed = true; }
		}
	}
	return L;
}

int main(int argc, char** argv) {
	if (argc < 3) {
		fprintf(stderr, "usage: prism_lab solve|replay|random|generate ...\n");
		return 1;
	}
	string mode = argv[1];
	if (mode == "solve") {
		Level L = load_level(argv[2]);
		long cap = argc > 3 ? atol(argv[3]) : 5000000;
		auto t0 = chrono::steady_clock::now();
		SolveResult r = solve(L, cap, true);
		double secs = chrono::duration<double>(chrono::steady_clock::now() - t0).count();
		if (!r.solved) {
			printf("%s: no solution found (%ld states%s, %.1fs)\n", L.name.c_str(), r.states, r.capped ? ", hit the cap" : "", secs);
			return 2;
		}
		printf("%s: solved in %d actions = %d decisions (%d colour shifts, %d hold pushes), %zu keys, %ld states, %.1fs\n%s\n",
			L.name.c_str(), r.actions, r.segments, r.shifts, r.hold_pushes, r.keys.size(), r.states, secs, r.keys.c_str());
		return 0;
	}
	if (mode == "replay") {
		Level L = load_level(argv[2]);
		Rules R(L);
		vector<uint8_t> s = L.cells;
		int p = L.player;
		R.update_locks(s);
		R.settle(s, p);
		printf("%s\n", board_text(s, p, L.w).c_str());
		for (char k : string(argv[3])) {
			if (k == 'E') R.interact(s, p);
			else { int d = (int)string("RLDU").find(k); R.move(s, p, d); }
			printf("%s%s\n", board_text(s, p, L.w).c_str(), R.won(s) ? " WIN" : "");
		}
		return 0;
	}
	if (mode == "random") {
		int w = argc > 4 ? atoi(argv[4]) : 6, h = argc > 5 ? atoi(argv[5]) : 6;
		Gen g(strtoull(argv[3], nullptr, 10), w, h, 2 + (int)(strtoull(argv[3], nullptr, 10) % 5));
		Level L = g.random_level();
		// Fuzz levels also get pistons, most with a hold right behind them.
		int pistons = g.rnd(4);
		for (int i = 0; i < pistons; i++) {
			int c = g.empty_cell(L);
			if (c < 0) break;
			int d = g.rnd(4);
			L.cells[c] = make_piston(d);
			int x = c % w - DX[d], y = c / w - DY[d];
			if (x >= 0 && y >= 0 && x < w && y < h && L.cells[y * w + x] == 0 && y * w + x != L.player && g.rnd(10) < 8)
				L.cells[y * w + x] = g.random_hold();
		}
		L.name = "fuzz";
		ofstream(argv[2]) << level_json(L, nullptr);
		return 0;
	}
	if (mode == "generate" || mode == "improve") {
		// generate <out> <seed> <seconds> [w h colors]
		// improve  <in> <out> <seed> <seconds> [cap]
		bool improve = mode == "improve";
		int ai = improve ? 3 : 2;
		string out_path = argv[ai];
		uint64_t seed = strtoull(argv[ai + 1], nullptr, 10);
		double seconds = atof(argv[ai + 2]);
		Level start;
		int w = 10, h = 10, colors = 3;
		long cap = 80000;
		if (improve) {
			start = load_level(argv[2]);
			w = start.w; h = start.h; colors = start.colors;
			if (argc > 6) cap = atol(argv[6]);
		} else {
			if (argc > 5) w = atoi(argv[5]);
			if (argc > 6) h = atoi(argv[6]);
			if (argc > 7) colors = atoi(argv[7]);
		}
		Gen g(seed, w, h, colors);
		auto t0 = chrono::steady_clock::now();
		auto elapsed = [&]() { return chrono::duration<double>(chrono::steady_clock::now() - t0).count(); };
		Level best, cur;
		double best_s = -1, cur_s = -1;
		long evals = 0;
		auto save_best = [&]() {
			Level named = prune(best, cap);
			SolveResult r = solve(named, max(cap, 3000000L), true);
			named.name = "Generated";
			ofstream(out_path) << level_json(named, &r);
		};
		while (elapsed() < seconds) {
			if (improve) {
				cur = best_s < 0 ? start : best;  // keep climbing from the best so far
				cur_s = evaluate(cur, solve(cur, cap, false), cap);
			} else {
				// Restart from a fresh random level.
				cur_s = -1;
				for (int tries = 0; cur_s < 0 && tries < 200; tries++) {
					cur = g.random_level();
					cur_s = evaluate(cur, solve(cur, cap, false), cap);
					evals++;
				}
				if (cur_s < 0) continue;
			}
			if (cur_s > best_s) { best = cur; best_s = cur_s; save_best(); }
			double temp = improve ? 0.6 : 2.0;
			int stale = 0;
			while (stale < 2500 && elapsed() < seconds) {
				Level cand = g.mutate(cur);
				SolveResult r = solve(cand, cap, false);
				evals++;
				// The necessity test is expensive, so skip it for candidates
				// that couldn't be accepted even with no useless pieces.
				double sc = score(r);
				if (sc >= 0 && sc >= cur_s - 4.0 * temp) sc = evaluate(cand, r, cap);
				else sc = -1;
				if (sc < 0) { stale++; continue; }
				if (sc >= cur_s || g.unit() < exp((sc - cur_s) / temp)) {
					if (sc > cur_s + 1e-9) stale = 0; else stale++;
					cur = cand;
					cur_s = sc;
				} else {
					stale++;
				}
				temp = max(0.05, temp * 0.9995);
				if (cur_s > best_s + 1e-9) {
					best = cur;
					best_s = cur_s;
					save_best();
					fprintf(stderr, "[seed %llu %.0fs] best score %.2f (%d actions, %d decisions, %d shifts, %d hold pushes, %ld states) after %ld evals\n",
						(unsigned long long)seed, elapsed(), best_s, r.actions, r.segments, r.shifts, r.hold_pushes, r.states, evals);
				}
			}
		}
		best = prune(best, cap);
		SolveResult r = solve(best, max(cap, 3000000L), true);
		printf("useless pieces left: %d\n", useless_pieces(best, r, cap));
		printf("best: %d actions, %d decisions (%d shifts, %d hold pushes), %zu keys, %ld states, score %.2f, %ld evals\n",
			r.actions, r.segments, r.shifts, r.hold_pushes, r.keys.size(), r.states, best_s, evals);
		return 0;
	}
	fprintf(stderr, "unknown mode\n");
	return 1;
}
