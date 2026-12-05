// prism_sim: a fast C++ copy of Project Prism's rules (scripts/level_state.gd)
// with a solver and level generators. Covers blocks (2 colours, grey, black,
// lamps), holds (red, blue, wild, black), the prism, pistons, diodes and
// gauges, on a fixed board (no free roam). prism_parity.gd checks it against
// the real rules.
//
// Goal: step onto the prism. Walking is free, so a level is won once the
// player can walk to the prism's cell (after the pistons have settled). The
// player can't push holds (only pistons can), except the prism with a block in front.
// A move is a push or an E press.
//
//   prism_sim solve < level.txt
//   prism_sim check < level.txt      (solve + states + pieces you can remove)
//   prism_sim climb KIND SEED SECONDS MIN_LEN MAX_PIECES      (JSON lines)
//   prism_sim back  KIND SEED SECONDS MIN_LEN MAX_PIECES [WMIN WMAX HMIN HMAX [CAP]]
//
// level.txt: "W H", then H rows of W tokens "blk/hold/piston", then "PX PY".
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;

enum { EMPTY = -1, OFF = 0, RED = 1, BLUE = 2, LAMP = 7, BLACK = 8, NUL = 9 };  // LAMP = the power block
static bool lamp_like(int c) { return c == LAMP || c == NUL; }
static bool player_sticky = false;
static bool sticky_pistons = true;  // level toggle: retracting pistons pull the piece in front back
enum { WILD = 100, DIODE = 200, GAUGE = 210, PRISM = 300 };
static const int PLAYER = -2;
static const int DX[4] = {1, -1, 0, 0}, DY[4] = {0, 0, 1, -1};
static const char *DL = "RLDU";
static const int MAX_SETTLE = 64;

struct S {
	int w = 0, h = 0;
	vector<int> blk, hold, pis, head;
	int px = -1, py = -1;
	vector<char> rock, neton, powered;   // refreshed by update_locks only (like the game)
	int pistons = 0;            // how many pistons (none: skip the piston and wire code)

	bool inb(int x, int y) const { return x >= 0 && y >= 0 && x < w && y < h; }
	int idx(int x, int y) const { return y * w + x; }
	bool occ(int i) const { return blk[i] != EMPTY || hold[i] != EMPTY || pis[i] != EMPTY || head[i] != EMPTY; }
	int anchor(int i) const {
		if (head[i] != EMPTY) { int d = head[i]; return idx(i % w - DX[d], i / w - DY[d]); }
		return occ(i) ? i : EMPTY;
	}
	bool extended(int b) const {
		int d = pis[b], x = b % w + DX[d], y = b / w + DY[d];
		return inb(x, y) && head[idx(x, y)] == d;
	}
};

// Scratch space for one tick (not part of a board state, so not copied).
static vector<char> g_extending, g_moved_into;

static bool plain_hold(int v) { return v != EMPTY && v < DIODE; }
static bool is_link(int v) { return v >= DIODE && v < PRISM; }
static bool is_gauge(int v) { return v >= GAUGE && v < PRISM; }
static int link_dir(int v) { return (v - DIODE) % 10; }

static bool hold_takes(int hold, int block) {
	if (hold >= DIODE) return false;
	if (hold == OFF) return block == BLACK;
	if (block == OFF || lamp_like(block) || block == BLACK) return false;
	if (hold == WILD) return true;
	return hold == block;
}

// Each hold floods out through every block it can take that's joined to it
// (around corners too). Fills cnt[h] = how many blocks hold h holds.
static void held_counts(const S &s, vector<int> &cnt) {
	int n = s.w * s.h;
	cnt.assign(n, 0);
	static vector<int> seen, st;
	seen.assign(n, -1);
	for (int h = 0; h < n; h++) {
		if (!plain_hold(s.hold[h])) continue;
		st.clear();
		st.push_back(h);
		int c = 0;
		while (!st.empty()) {
			int j = st.back(); st.pop_back();
			int x = j % s.w, y = j / s.w;
			for (int d = 0; d < 4; d++) {
				int nx = x + DX[d], ny = y + DY[d];
				if (!s.inb(nx, ny)) continue;
				int i = s.idx(nx, ny);
				if (seen[i] == h || s.blk[i] == EMPTY || !hold_takes(s.hold[h], s.blk[i])) continue;
				if (s.blk[i] != BLACK && !s.powered[i]) continue;  // unpowered blocks are off
				seen[i] = h;
				c++;
				st.push_back(i);
			}
		}
		cnt[h] = c;
	}
}

// ---- networks: every plain hold is its own wire; diodes and gauges link them.
struct Prop { vector<char> on; vector<int> str; vector<char> lit; vector<int> lstr; };

static void gauge_inputs(const S &s, int g, const vector<int> &str, const vector<char> &lit, const vector<int> &lstr, int &a, int &b) {
	int d = link_dir(s.hold[g]), x = g % s.w, y = g / s.w;
	a = 0;
	int bx = x - DX[d], by = y - DY[d];
	if (s.inb(bx, by)) {
		int bk = s.idx(bx, by);
		if (plain_hold(s.hold[bk])) a = str[bk];
		else if (is_gauge(s.hold[bk]) && bx + DX[link_dir(s.hold[bk])] == x && by + DY[link_dir(s.hold[bk])] == y && lit[bk]) a = lstr[bk];
	}
	b = 0;
	int sides[2];
	if (d < 2) { sides[0] = 2; sides[1] = 3; } else { sides[0] = 0; sides[1] = 1; }
	for (int k = 0; k < 2; k++) {
		int sx = x + DX[sides[k]], sy = y + DY[sides[k]];
		if (s.inb(sx, sy) && plain_hold(s.hold[s.idx(sx, sy)])) b += str[s.idx(sx, sy)];  // separate holds, never the same one twice
	}
}

static Prop propagate(const S &s, const vector<int> &links, const vector<char> &base_on, const vector<int> &base_str, const vector<char> &blocked) {
	int n = s.w * s.h;
	Prop p{base_on, base_str, vector<char>(n, 0), vector<int>(n, 0)};
	bool changed = true;
	while (changed) {
		changed = false;
		for (int i : links) {
			int d = link_dir(s.hold[i]), x = i % s.w, y = i / s.w;
			bool lit = false;
			int out = 0;
			if (is_gauge(s.hold[i])) {
				if (blocked[i]) continue;
				int a, b;
				gauge_inputs(s, i, p.str, p.lit, p.lstr, a, b);
				lit = a > b;
				out = a;
			} else {
				int bx = x - DX[d], by = y - DY[d];
				if (s.inb(bx, by)) {
					int bk = s.idx(bx, by);
					if (plain_hold(s.hold[bk])) lit = p.on[bk];
					else if (is_link(s.hold[bk]) && !is_gauge(s.hold[bk]) && bx + DX[link_dir(s.hold[bk])] == x && by + DY[link_dir(s.hold[bk])] == y) lit = p.lit[bk];
					else if (is_gauge(s.hold[bk]) && bx + DX[link_dir(s.hold[bk])] == x && by + DY[link_dir(s.hold[bk])] == y) lit = p.lit[bk];
				}
			}
			if (!lit) continue;
			if (!p.lit[i] || p.lstr[i] < out) { p.lit[i] = 1; p.lstr[i] = out; changed = true; }
			int fx = x + DX[d], fy = y + DY[d];
			if (s.inb(fx, fy)) {
				int f = s.idx(fx, fy);
				if (plain_hold(s.hold[f])) {
					if (!p.on[f]) { p.on[f] = 1; changed = true; }
					if (p.str[f] < out) { p.str[f] = out; changed = true; }
				}
			}
		}
	}
	return p;
}

static bool coloured(int c) { return c >= 1 && c <= 6; }

static void update_power(S &s) {
	int n = s.w * s.h;
	s.powered.assign(n, 0);
	static vector<int> st;
	st.clear();
	for (int i = 0; i < n; i++) {
		if (s.blk[i] != LAMP) continue;
		int x = i % s.w, y = i / s.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) continue;
			int j = s.idx(nx, ny);
			if (coloured(s.blk[j]) && !s.powered[j]) { s.powered[j] = 1; st.push_back(j); }
		}
	}
	while (!st.empty()) {
		int j = st.back(); st.pop_back();
		int x = j % s.w, y = j / s.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) continue;
			int k = s.idx(nx, ny);
			if (s.blk[k] == s.blk[j] && !s.powered[k]) { s.powered[k] = 1; st.push_back(k); }
		}
	}
}

static void update_locks(S &s) {
	int n = s.w * s.h;
	update_power(s);
	// bedrock: black blobs touching a black or wild hold
	s.rock.assign(n, 0);
	vector<int> st;
	for (int i = 0; i < n; i++) {
		if (s.hold[i] != OFF && s.hold[i] != WILD) continue;
		int x = i % s.w, y = i / s.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) continue;
			int j = s.idx(nx, ny);
			if (s.blk[j] == BLACK && !s.rock[j]) { s.rock[j] = 1; st.push_back(j); }
		}
	}
	while (!st.empty()) {
		int j = st.back(); st.pop_back();
		int x = j % s.w, y = j / s.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) continue;
			int k = s.idx(nx, ny);
			if (s.blk[k] == BLACK && !s.rock[k]) { s.rock[k] = 1; st.push_back(k); }
		}
	}
	if (s.pistons == 0) { s.neton.assign(n, 0); return; }  // only pistons read the wires
	vector<char> on(n, 0);
	vector<int> str;
	held_counts(s, str);
	vector<int> links;
	for (int i = 0; i < n; i++) {
		if (plain_hold(s.hold[i])) on[i] = str[i] > 0;
		else { str[i] = 0; if (is_link(s.hold[i])) links.push_back(i); }
	}
	vector<char> blocked(n, 0);
	Prop res;
	for (size_t attempt = 0; attempt <= links.size(); attempt++) {
		res = propagate(s, links, on, str, blocked);
		bool bad = false;
		for (int g : links) {
			if (!res.lit[g] || !is_gauge(s.hold[g]) || blocked[g]) continue;
			int a, b;
			gauge_inputs(s, g, res.str, res.lit, res.lstr, a, b);
			if (a <= b) { blocked[g] = 1; bad = true; }
		}
		if (!bad) break;
	}
	s.neton.assign(n, 0);
	for (int i = 0; i < n; i++) {
		if (plain_hold(s.hold[i]) && res.on[i]) s.neton[i] = 1;
		if (is_link(s.hold[i]) && res.lit[i]) s.neton[i] = 1;
	}
}

static bool piston_active(const S &s, int base) {
	int d = s.pis[base], x = base % s.w, y = base / s.w;
	int bx = x - DX[d], by = y - DY[d];
	if (!s.inb(bx, by)) return false;
	int b = s.idx(bx, by);
	if (s.hold[b] == EMPTY || !s.neton[b]) return false;
	if (s.hold[b] == PRISM) return false;
	if (!is_link(s.hold[b])) return true;
	int ld = link_dir(s.hold[b]);
	return bx + DX[ld] == x && by + DY[ld] == y;
}

static void piston_front(const S &s, int base, int &fx, int &fy) {
	int d = s.pis[base];
	fx = base % s.w + DX[d]; fy = base / s.w + DY[d];
	if (s.extended(base)) { fx += DX[d]; fy += DY[d]; }
}

static bool at(const S &s, int i, int x, int y) { return i % s.w == x && i / s.w == y; }

static bool pieces_stick(const S &s, int a, int b) {
	if (s.hold[a] == PRISM || s.hold[b] == PRISM) return false;
	int ca = s.blk[a], cb = s.blk[b];
	if (ca == BLACK || cb == BLACK) return ca == cb;
	if (lamp_like(ca) || lamp_like(cb)) {
		int lamp = lamp_like(ca) ? a : b, other = lamp == a ? b : a;
		if (s.pis[other] != EMPTY) { int fx, fy; piston_front(s, other, fx, fy); return at(s, lamp, fx, fy); }
		return s.blk[other] == OFF;  // lamps stick to grey (default rule)
	}
	if (ca == OFF || cb == OFF) return true;
	bool ap = s.pis[a] != EMPTY, bp = s.pis[b] != EMPTY;
	if (ap && bp) {
		int fx, fy;
		piston_front(s, a, fx, fy); bool a_to_b = at(s, b, fx, fy);
		piston_front(s, b, fx, fy); bool b_to_a = at(s, a, fx, fy);
		if (a_to_b && b_to_a) return false;
		return a_to_b || b_to_a;
	}
	if (s.hold[a] != EMPTY || s.hold[b] != EMPTY) {
		int fx, fy;
		if (s.hold[a] == WILD && bp) { piston_front(s, b, fx, fy); return at(s, a, fx, fy); }
		if (s.hold[b] == WILD && ap) { piston_front(s, a, fx, fy); return at(s, b, fx, fy); }
		return false;
	}
	int fx, fy;
	if (ap) { piston_front(s, a, fx, fy); return at(s, b, fx, fy); }
	if (bp) { piston_front(s, b, fx, fy); return at(s, a, fx, fy); }
	return ca == cb;
}

static void piece_cells(const S &s, int a, int out[2], int &n) {
	n = 0;
	out[n++] = a;
	if (s.pis[a] != EMPTY && s.extended(a)) { int d = s.pis[a]; out[n++] = s.idx(a % s.w + DX[d], a / s.w + DY[d]); }
}

static bool has(const vector<int> &g, int v) { return find(g.begin(), g.end(), v) != g.end(); }

// Straight-row push (the player, or a piston pushing the player).
static vector<int> push_group(const S &s, int start, int d, bool push_player) {
	vector<int> g{start == PLAYER ? PLAYER : s.anchor(start)};
	for (size_t k = 0; k < g.size(); k++) {
		int a = g[k];
		int cells[2], n = 0;
		int cx[2], cy[2];
		if (a == PLAYER) { cx[0] = s.px; cy[0] = s.py; n = 1; }
		else {
			if (s.rock[a]) return {};
			if (!push_player && s.hold[a] != EMPTY && s.hold[a] != PRISM) return {};  // the player can't push holds (the prism can be pushed with a block)
			if (!push_player && player_sticky && coloured(s.blk[a])) {
				int ax = a % s.w, ay = a / s.w;
				for (int sd = 0; sd < 4; sd++) {
					int nx = ax + DX[sd], ny = ay + DY[sd];
					if (s.inb(nx, ny) && s.blk[s.idx(nx, ny)] == s.blk[a] && !has(g, s.idx(nx, ny))) g.push_back(s.idx(nx, ny));
				}
			}
			if (!push_player && s.blk[a] == OFF) {
				// grey: whatever it sticks to comes along, even for the player
				int ax = a % s.w, ay = a / s.w;
				for (int sd = 0; sd < 4; sd++) {
					int nx = ax + DX[sd], ny = ay + DY[sd];
					if (!s.inb(nx, ny)) continue;
					int o = s.anchor(s.idx(nx, ny));
					if (o != EMPTY && !has(g, o) && s.hold[o] == EMPTY && pieces_stick(s, a, o)) g.push_back(o);  // holds stay put
				}
			}
			piece_cells(s, a, cells, n);
			for (int i = 0; i < n; i++) { cx[i] = cells[i] % s.w; cy[i] = cells[i] / s.w; }
		}
		for (int i = 0; i < n; i++) {
			int nx = cx[i] + DX[d], ny = cy[i] + DY[d];
			if (!s.inb(nx, ny)) return {};
			if (!push_player && nx == s.px && ny == s.py) return {};  // can't fold back onto the player
			int other = (push_player && nx == s.px && ny == s.py) ? PLAYER : s.anchor(s.idx(nx, ny));
			if (other != EMPTY && other != a && !has(g, other)) g.push_back(other);
		}
	}
	return g;
}

static vector<int> push_cluster(const S &s, int start, int d, int skip) {
	vector<int> g{s.anchor(start)};
	for (size_t k = 0; k < g.size(); k++) {
		int a = g[k];
		if (a == PLAYER) {
			int nx = s.px + DX[d], ny = s.py + DY[d];
			if (!s.inb(nx, ny)) return {};
			int po = s.anchor(s.idx(nx, ny));
			if (po == skip) return {};
			if (po != EMPTY && !has(g, po)) g.push_back(po);
			continue;
		}
		if (s.rock[a]) return {};
		int cells[2], n;
		piece_cells(s, a, cells, n);
		for (int i = 0; i < n; i++) {
			int x = cells[i] % s.w, y = cells[i] / s.w;
			for (int sd = 0; sd < 4; sd++) {
				int nx = x + DX[sd], ny = y + DY[sd];
				if (!s.inb(nx, ny)) continue;
				int o = s.anchor(s.idx(nx, ny));
				if (o != EMPTY && o != skip && !has(g, o) && pieces_stick(s, a, o)) g.push_back(o);
			}
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) return {};
			if (nx == s.px && ny == s.py) { if (!has(g, PLAYER)) g.push_back(PLAYER); }
			else {
				int fo = s.anchor(s.idx(nx, ny));
				if (fo == skip) return {};
				if (fo != EMPTY && !has(g, fo)) g.push_back(fo);
			}
		}
	}
	for (int a : g)
		if (a != PLAYER && s.pis[a] == (d ^ 1) && g_extending[a]) return {};
	return g;
}

static vector<int> cluster(const S &s, int start, int skip) {
	vector<int> g{s.anchor(start)};
	for (size_t k = 0; k < g.size(); k++) {
		int a = g[k];
		if (s.rock[a]) return {};
		int cells[2], n;
		piece_cells(s, a, cells, n);
		for (int i = 0; i < n; i++) {
			int x = cells[i] % s.w, y = cells[i] / s.w;
			for (int d = 0; d < 4; d++) {
				int nx = x + DX[d], ny = y + DY[d];
				if (!s.inb(nx, ny)) continue;
				int o = s.anchor(s.idx(nx, ny));
				if (o != EMPTY && o != skip && !has(g, o) && pieces_stick(s, a, o)) g.push_back(o);
			}
		}
	}
	return g;
}

static bool cluster_can_move(const S &s, vector<int> &g, int d, int skip, int vx, int vy, bool push_player) {
	vector<int> copy = g;
	for (int a : copy) {
		int cells[2], n;
		piece_cells(s, a, cells, n);
		for (int i = 0; i < n; i++) {
			int tx = cells[i] % s.w + DX[d], ty = cells[i] / s.w + DY[d];
			if (!s.inb(tx, ty)) return false;
			if (tx == vx && ty == vy) continue;
			if (tx == s.px && ty == s.py) {
				if (!push_player) return false;
				int nx = s.px + DX[d], ny = s.py + DY[d];
				if (!s.inb(nx, ny)) return false;
				int po = s.anchor(s.idx(nx, ny));
				if (po != EMPTY && !has(g, po)) return false;
				if (!has(g, PLAYER)) g.push_back(PLAYER);
				continue;
			}
			int o = s.anchor(s.idx(tx, ty));
			if (o != EMPTY && (o == skip || !has(g, o))) return false;
		}
	}
	return true;
}

static void move_group(S &s, const vector<int> &g, int d) {
	struct It { int a, blk, hold, pis, head; };
	vector<It> saved;
	for (int a : g) {
		if (a == PLAYER) continue;
		int headc = EMPTY;
		if (s.pis[a] != EMPTY && s.extended(a)) { int pd = s.pis[a]; headc = s.idx(a % s.w + DX[pd], a / s.w + DY[pd]); }
		saved.push_back({a, s.blk[a], s.hold[a], s.pis[a], headc});
		s.blk[a] = EMPTY; s.hold[a] = EMPTY; s.pis[a] = EMPTY;
		if (headc != EMPTY) s.head[headc] = EMPTY;
	}
	for (auto &it : saved) {
		int to = s.idx(it.a % s.w + DX[d], it.a / s.w + DY[d]);
		if (to < (int)g_moved_into.size()) g_moved_into[to] = 1;
		s.blk[to] = it.blk; s.hold[to] = it.hold; s.pis[to] = it.pis;
		if (it.head != EMPTY) s.head[s.idx(it.head % s.w + DX[d], it.head / s.w + DY[d])] = it.pis;
	}
	if (has(g, PLAYER)) { s.px += DX[d]; s.py += DY[d]; }
}

static bool tick(S &s) {
	int n = s.w * s.h;
	bool changed = false;
	vector<pair<int, bool>> plans;
	if (s.pistons == 0) return false;
	g_extending.assign(n, 0);
	for (int i = 0; i < n; i++)
		if (s.pis[i] != EMPTY) {
			bool on = piston_active(s, i);
			plans.push_back({i, on});
			if (on && !s.extended(i)) g_extending[i] = 1;
		}
	g_moved_into.assign(n, 0);
	for (auto &pl : plans) {
		int base = pl.first;
		if (s.pis[base] == EMPTY || g_moved_into[base]) continue;
		int d = s.pis[base];
		bool ext = s.extended(base);
		int x = base % s.w, y = base / s.w;
		if (pl.second && !ext) {
			int fx = x + DX[d], fy = y + DY[d];
			if (!s.inb(fx, fy)) continue;
			int fi = s.idx(fx, fy);
			if (fx == s.px && fy == s.py) {
				vector<int> pg = push_group(s, PLAYER, d, true);
				if (pg.empty() || has(pg, base)) continue;
				move_group(s, pg, d);
			} else if (s.occ(fi)) {
				vector<int> g = push_cluster(s, fi, d, base);
				if (g.empty()) continue;
				move_group(s, g, d);
			}
			s.head[fi] = d;
			changed = true;
		} else if (ext && !pl.second) {
			int hx = x + DX[d], hy = y + DY[d];
			s.head[s.idx(hx, hy)] = EMPTY;
			int sx = hx + DX[d], sy = hy + DY[d];
			if (sticky_pistons && s.inb(sx, sy) && s.occ(s.idx(sx, sy))) {
				vector<int> g = cluster(s, s.idx(sx, sy), base);
				if (!g.empty() && cluster_can_move(s, g, d ^ 1, base, hx, hy, false)) move_group(s, g, d ^ 1);
			}
			changed = true;
		}
	}
	g_extending.assign(n, 0);
	return changed;
}

static bool g_unstable = false;  // a settle never came to rest (a piston clock)
static void settle(S &s) {
	for (int r = 0; r < MAX_SETTLE; r++) {
		if (!tick(s)) return;
		update_locks(s);
	}
	g_unstable = true;
}

static bool try_push(S &s, int d) {
	int tx = s.px + DX[d], ty = s.py + DY[d];
	if (!s.inb(tx, ty)) return false;
	int t = s.idx(tx, ty);
	if (s.hold[t] == PRISM) { s.px = tx; s.py = ty; return true; }
	bool pushed = s.occ(t);
	if (pushed) {
		vector<int> g = push_group(s, t, d, false);
		if (g.empty()) return false;
		g_moved_into.assign(s.w * s.h, 0);
		move_group(s, g, d);
	}
	s.px = tx; s.py = ty;
	if (pushed) update_locks(s);
	return true;
}

static bool press_e(S &s) {
	int n = s.w * s.h;
	vector<char> frozen(n, 0);
	vector<int> st;
	auto col = [&](int i) { int c = s.blk[i]; return c >= 1 && c <= 6; };
	for (int i = 0; i < n; i++) {
		if (s.blk[i] != NUL) continue;
		int x = i % s.w, y = i / s.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) continue;
			int j = s.idx(nx, ny);
			if (col(j) && !frozen[j]) { frozen[j] = 1; st.push_back(j); }
		}
	}
	while (!st.empty()) {
		int j = st.back(); st.pop_back();
		int x = j % s.w, y = j / s.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!s.inb(nx, ny)) continue;
			int k = s.idx(nx, ny);
			if (s.blk[k] == s.blk[j] && !frozen[k]) { frozen[k] = 1; st.push_back(k); }
		}
	}
	bool changed = false;
	for (int i = 0; i < n; i++)
		if (col(i) && !frozen[i]) { s.blk[i] = s.blk[i] % 2 + 1; changed = true; }
	update_locks(s);
	return changed;
}

// ------------------------------------------------------------------ solver

// Cells the player can walk to (the prism's cell counts: stepping on it wins).
static void region(const S &s, vector<char> &seen) {
	int n = s.w * s.h;
	seen.assign(n, 0);
	if (!s.inb(s.px, s.py)) return;
	if (n <= 64) {
		// Bitboard flood fill: grow the region a whole step at a time.
		uint64_t open = 0, colL = 0, colR = 0;
		for (int i = 0; i < n; i++) {
			if (!s.occ(i) || s.hold[i] == PRISM) open |= 1ULL << i;
			if (i % s.w == 0) colL |= 1ULL << i;
			if (i % s.w == s.w - 1) colR |= 1ULL << i;
		}
		uint64_t all = n == 64 ? ~0ULL : (1ULL << n) - 1;
		uint64_t r = 1ULL << s.idx(s.px, s.py);
		while (true) {
			uint64_t g = r | ((r & ~colR) << 1) | ((r & ~colL) >> 1) | (r << s.w) | (r >> s.w);
			g &= open & all;
			g |= r;
			if (g == r) break;
			r = g;
		}
		while (r) { int i = __builtin_ctzll(r); seen[i] = 1; r &= r - 1; }
		return;
	}
	static vector<int> st;
	st.clear();
	int p = s.idx(s.px, s.py);
	st.push_back(p);
	seen[p] = 1;
	while (!st.empty()) {
		int i = st.back(); st.pop_back();
		int x = i % s.w, y = i / s.w;
		if (x > 0 && !seen[i - 1] && (!s.occ(i - 1) || s.hold[i - 1] == PRISM)) { seen[i - 1] = 1; st.push_back(i - 1); }
		if (x < s.w - 1 && !seen[i + 1] && (!s.occ(i + 1) || s.hold[i + 1] == PRISM)) { seen[i + 1] = 1; st.push_back(i + 1); }
		if (y > 0 && !seen[i - s.w] && (!s.occ(i - s.w) || s.hold[i - s.w] == PRISM)) { seen[i - s.w] = 1; st.push_back(i - s.w); }
		if (y < s.h - 1 && !seen[i + s.w] && (!s.occ(i + s.w) || s.hold[i + s.w] == PRISM)) { seen[i + s.w] = 1; st.push_back(i + s.w); }
	}
}

static vector<char> region(const S &s) {
	vector<char> r;
	region(s, r);
	return r;
}

static bool touches(const S &s, const vector<char> &reg) {
	for (int i = 0; i < s.w * s.h; i++)
		if (s.hold[i] == PRISM) return reg[i];
	return false;
}

static int first_cell(const vector<char> &reg) {
	for (size_t i = 0; i < reg.size(); i++) if (reg[i]) return (int)i;
	return -1;
}

static inline uint64_t mix(uint64_t h, uint64_t v) {
	h ^= v + 0x9e3779b97f4a7c15ULL + (h << 6) + (h >> 2);
	h *= 0xff51afd7ed558ccdULL;
	return h ^ (h >> 31);
}

// A 64-bit fingerprint of the board (not the player). With a million states
// the chance of two boards sharing one is about 1 in 30 million.
static uint64_t board_hash(const S &s) {
	uint64_t h = 1469598103934665603ULL;
	int n = s.w * s.h;
	for (int i = 0; i < n; i++) {
		int hv = s.hold[i];
		uint64_t c = (uint64_t)(s.blk[i] + 2) | ((uint64_t)(hv == EMPTY ? 0 : hv + 1) << 4);
		if (s.pistons) c |= ((uint64_t)(s.pis[i] + 2) << 16) | ((uint64_t)(s.head[i] + 2) << 20);
		h = mix(h, c * 31 + i);
	}
	return h;
}

static string board_key(const S &s) { return to_string(board_hash(s)); }

static void canonical(S &s, const vector<char> &reg) {
	int f = first_cell(reg);
	if (f >= 0) { s.px = f % s.w; s.py = f / s.w; }
}

struct Result { bool solvable = false; int length = -1; int count = 0; int ends = 0; bool capped = false; bool unstable = false; vector<string> path; size_t states = 0; };
// move: d * 100000 + cell for a push from `cell`, -1 - cell for E pressed on `cell`, START_MOVE for the start
static const int START_MOVE = -1000000000;
struct Node { int depth; int count; uint64_t parent; int move; uint64_t board; };

static S make_state(const S &lv) {
	S s = lv;
	int n = s.w * s.h;
	s.head.assign(n, EMPTY);
	s.pistons = 0;
	for (int v : s.pis) if (v != EMPTY) s.pistons++;
	update_locks(s);
	settle(s);
	return s;
}

struct Item { uint64_t key; S s; vector<char> reg; };

// Open-addressing hash table from state key to Node (much faster than
// unordered_map here). Keys are never 0 (0 marks an empty slot).
struct NodeMap {
	vector<uint64_t> keys;
	vector<Node> vals;
	size_t mask = 0, used = 0;
	void init(size_t want) {
		size_t cap = 1024;
		while (cap < want * 2) cap <<= 1;
		keys.assign(cap, 0); vals.resize(cap); mask = cap - 1; used = 0;
	}
	void grow() {
		vector<uint64_t> ok = std::move(keys);
		vector<Node> ov = std::move(vals);
		size_t cap = (mask + 1) * 2;
		keys.assign(cap, 0); vals.resize(cap); mask = cap - 1; used = 0;
		for (size_t i = 0; i < ok.size(); i++) if (ok[i]) put(ok[i], ov[i]);
	}
	Node *find(uint64_t k) {
		for (size_t i = k & mask;; i = (i + 1) & mask) {
			if (keys[i] == k) return &vals[i];
			if (keys[i] == 0) return nullptr;
		}
	}
	void put(uint64_t k, const Node &v) {
		if ((used + 1) * 2 > mask + 1) grow();
		size_t i = k & mask;
		while (keys[i] != 0 && keys[i] != k) i = (i + 1) & mask;
		if (keys[i] == 0) used++;
		keys[i] = k; vals[i] = v;
	}
	size_t size() const { return used; }
};
static inline uint64_t nz(uint64_t k) { return k ? k : 1; }

static Result solve_inner(const S &lv, size_t max_states, int max_depth);
static Result solve(const S &lv, size_t max_states = 300000, int max_depth = 40) {
	bool outer = g_unstable;
	g_unstable = false;
	Result r = solve_inner(lv, max_states, max_depth);
	r.unstable = g_unstable;
	g_unstable = outer || g_unstable;
	return r;
}

static Result solve_inner(const S &lv, size_t max_states, int max_depth) {
	Result res;
	S s = make_state(lv);
	vector<char> reg = region(s);
	if (touches(s, reg)) { res.solvable = true; res.length = 0; res.count = 1; res.ends = 1; return res; }
	canonical(s, reg);
	uint64_t sb = board_hash(s), sk = nz(mix(sb, first_cell(reg)));
	NodeMap info;
	info.init(min<size_t>(max_states, 1 << 20) + 1024);
	info.put(sk, {0, 1, 0, START_MOVE, sb});
	vector<Item> frontier;
	frontier.push_back({sk, s, reg});
	vector<uint64_t> winners;
	vector<uint64_t> seen;
	vector<char> r2;
	int depth = 0;
	while (!frontier.empty() && depth < max_depth && winners.empty()) {
		depth++;
		vector<Item> next;
		for (auto &it : frontier) {
			uint64_t k = it.key;
			const S &cur = it.s;
			const vector<char> &rg = it.reg;
			int pc = info.find(k)->count;
			seen.clear();
			auto consider = [&](S &c, int label) {
				region(c, r2);
				bool win = touches(c, r2);
				canonical(c, r2);
				uint64_t cb = board_hash(c), ck = nz(mix(cb, first_cell(r2)));
				if (find(seen.begin(), seen.end(), ck) != seen.end()) return;
				seen.push_back(ck);
				Node *f = info.find(ck);
				if (!f) {
					info.put(ck, {depth, pc, k, label, cb});
					if (win) winners.push_back(ck);
					else next.push_back({ck, std::move(c), r2});
				} else if (f->depth == depth) {
					f->count = min(2, f->count + pc);
				}
			};
			int n = cur.w * cur.h;
			for (int i = 0; i < n; i++) {
				if (!rg[i]) continue;
				int x = i % cur.w, y = i / cur.w;
				for (int d = 0; d < 4; d++) {
					int tx = x + DX[d], ty = y + DY[d];
					if (!cur.inb(tx, ty) || !cur.occ(cur.idx(tx, ty)) || cur.hold[cur.idx(tx, ty)] != EMPTY) continue;
					S c = cur;
					c.px = x; c.py = y;
					if (!try_push(c, d)) continue;
					settle(c);
					consider(c, d * 100000 + i);
				}
			}
			// E from every cell the player can reach: where they stand matters
			// (a piston can push them, or be blocked by them).
			for (int i = 0; i < n; i++) {
				if (!rg[i] || cur.hold[i] == PRISM) continue;
				S c = cur;
				c.px = i % cur.w; c.py = i / cur.w;
				press_e(c);
				settle(c);
				region(c, r2);
				if (c.blk != cur.blk || r2 != rg) consider(c, -1 - i);
			}
			if (info.size() > max_states) { res.capped = true; break; }
		}
		if (res.capped) break;
		frontier.swap(next);
	}
	res.states = info.size();
	if (winners.empty()) return res;
	int total = 0;
	unordered_set<uint64_t> ends;
	for (auto w : winners) { total += info.find(w)->count; ends.insert(info.find(w)->board); }
	res.solvable = true;
	res.length = depth;
	res.count = min(total, 2);
	res.ends = (int)ends.size();
	uint64_t k = winners[0];
	int w = lv.w;
	while (info.find(k)->move != START_MOVE) {
		int m = info.find(k)->move;
		char lab[32];
		if (m < 0) snprintf(lab, sizeof lab, "E@%d,%d", (-1 - m) % w, (-1 - m) / w);
		else snprintf(lab, sizeof lab, "%c@%d,%d", DL[m / 100000], (m % 100000) % w, (m % 100000) / w);
		res.path.insert(res.path.begin(), lab);
		k = info.find(k)->parent;
	}
	return res;
}

static int piece_count(const S &s) {
	int k = 0;
	for (int i = 0; i < s.w * s.h; i++) if (s.blk[i] != EMPTY || s.hold[i] != EMPTY || s.pis[i] != EMPTY) k++;
	return k;
}

static int inessential(const S &lv, const Result &base, size_t max_states) {
	int bad = 0;
	for (int i = 0; i < lv.w * lv.h; i++) {
		if (lv.blk[i] == EMPTY && lv.hold[i] == EMPTY && lv.pis[i] == EMPTY) continue;
		S l = lv;
		l.blk[i] = EMPTY; l.hold[i] = EMPTY; l.pis[i] = EMPTY;
		Result r = solve(l, max_states, base.length + 2);
		if (r.capped || (r.solvable && r.ends == 1 && r.path == base.path)) bad++;  // capped: not sure, so not proven essential
	}
	return bad;
}

// ------------------------------------------------------------------ I/O

static bool read_level(S &s) {
	if (scanf("%d %d", &s.w, &s.h) != 2) return false;
	int n = s.w * s.h;
	s.blk.assign(n, EMPTY); s.hold.assign(n, EMPTY); s.pis.assign(n, EMPTY); s.head.assign(n, EMPTY);
	for (int i = 0; i < n; i++) if (scanf("%d/%d/%d", &s.blk[i], &s.hold[i], &s.pis[i]) != 3) return false;
	if (scanf("%d %d", &s.px, &s.py) != 2) return false;
	int ps;
	if (scanf("%d", &ps) == 1) player_sticky = ps != 0;  // optional: player obeys sticky
	if (scanf("%d", &ps) == 1) sticky_pistons = ps != 0;  // optional: sticky pistons (default on)
	return true;
}

static int real_moves(const vector<string> &path);
static string to_json(const S &lv, const Result &r, const string &kind) {
	string s = "{\"kind\":\"" + kind + "\",\"moves\":" + to_string(real_moves(r.path)) + ",\"length\":" + to_string(r.length) + ",\"states\":" + to_string(r.states) + ",\"level\":{";
	s += "\"name\":\"gen\",\"width\":" + to_string(lv.w) + ",\"height\":" + to_string(lv.h) + ",\"colors\":2,";
	s += "\"player\":[" + to_string(lv.px) + "," + to_string(lv.py) + "],\"goal\":[],";
	string sol;
	for (size_t i = 0; i < r.path.size(); i++) sol += (i ? " " : "") + r.path[i];
	s += "\"solution\":\"" + sol + "\"";
	const char *names[3] = {"blocks", "holds", "pistons"};
	for (int layer = 0; layer < 3; layer++) {
		s += string(",\"") + names[layer] + "\":[";
		for (int y = 0; y < lv.h; y++) {
			s += y ? ",[" : "[";
			for (int x = 0; x < lv.w; x++) {
				int i = y * lv.w + x;
				int v = layer == 0 ? lv.blk[i] : layer == 1 ? lv.hold[i] : lv.pis[i];
				s += (x ? "," : "") + to_string(v);
			}
			s += "]";
		}
		s += "]";
	}
	s += "}}";
	return s;
}

// ------------------------------------------------------------- generators

static mt19937 rng;
static int W_MIN = 5, W_MAX = 7, H_MIN = 5, H_MAX = 6;
static size_t CAP = 60000;
static int rnd(int a, int b) { return uniform_int_distribution<int>(a, b)(rng); }

// Piece palettes per map.
struct Kind {
	vector<int> blocks;   // block colours
	vector<int> holds;    // hold values
	bool pistons;
	bool gauges;
};

static Kind kind_of(const string &k) {
	// No gauges or diodes. Blocks: red, blue, grey, black, power (LAMP), null.
	if (k == "dream") return {{RED, BLUE, RED, BLUE, OFF, BLACK, BLACK, LAMP, LAMP, NUL}, {WILD, OFF, RED, BLUE}, false, false};
	return {{RED, BLUE, RED, BLUE, OFF, BLACK, BLACK, LAMP, LAMP, NUL}, {WILD, OFF, RED, BLUE}, true, false};  // "farewell", "mine"
}

static vector<int> empty_cells(const S &s) {
	vector<int> e;
	for (int i = 0; i < s.w * s.h; i++)
		if (!s.occ(i) && s.pis[i] == EMPTY && !(i % s.w == s.px && i / s.w == s.py)) e.push_back(i);
	return e;
}

static vector<int> piece_cells_list(const S &s) {
	vector<int> p;
	for (int i = 0; i < s.w * s.h; i++) if (s.blk[i] != EMPTY || s.hold[i] != EMPTY || s.pis[i] != EMPTY) p.push_back(i);
	return p;
}

static int count_if_pis(const S &s) { int k = 0; for (int v : s.pis) if (v != EMPTY) k++; return k; }
static int count_gauges(const S &s) { int k = 0; for (int v : s.hold) if (is_gauge(v)) k++; return k; }

// A piston that E can switch: hold behind it, a red/blue block on the hold,
// and a power block touching that block. Returns false if it doesn't fit.
static bool add_station(S &m) {
	vector<int> emp = empty_cells(m);
	if (emp.size() < 4) return false;
	for (int tries = 0; tries < 30; tries++) {
		int c = emp[rnd(0, emp.size() - 1)], d = rnd(0, 3);
		int bx = c % m.w - DX[d], by = c / m.w - DY[d];
		if (!m.inb(bx, by)) continue;
		int b = m.idx(bx, by);
		if (m.occ(b) || m.pis[b] != EMPTY || (bx == m.px && by == m.py)) continue;
		int sd = rnd(0, 3), kx = bx + DX[sd], ky = by + DY[sd];
		if (!m.inb(kx, ky)) continue;
		int k = m.idx(kx, ky);
		if (k == c || m.occ(k) || m.pis[k] != EMPTY || (kx == m.px && ky == m.py)) continue;
		int pd = rnd(0, 3), qx = kx + DX[pd], qy = ky + DY[pd];
		if (!m.inb(qx, qy)) continue;
		int q = m.idx(qx, qy);
		if (q == b || q == c || m.occ(q) || m.pis[q] != EMPTY || (qx == m.px && qy == m.py)) continue;
		int col = rnd(1, 2);
		m.pis[c] = d;
		m.hold[b] = rnd(0, 2) ? col : WILD;
		m.blk[k] = rnd(0, 3) ? col : 3 - col;
		m.blk[q] = LAMP;
		return true;
	}
	return false;
}

static S mutate(const S &src, const Kind &kd, int max_pieces) {
	S m = src;
	vector<int> pcs = piece_cells_list(m), emp = empty_cells(m);
	if (emp.empty()) return m;
	int e = emp[rnd(0, emp.size() - 1)];
	int op = rnd(0, 8);
	if ((op <= 2) && !pcs.empty()) {          // move a piece
		int a = pcs[rnd(0, pcs.size() - 1)];
		m.blk[e] = m.blk[a]; m.hold[e] = m.hold[a]; m.pis[e] = m.pis[a];
		m.blk[a] = EMPTY; m.hold[a] = EMPTY; m.pis[a] = EMPTY;
	} else if (op == 3) {                     // move the player
		m.px = e % m.w; m.py = e / m.w;
	} else if (op == 4 && !pcs.empty()) {     // retype a piece
		int a = pcs[rnd(0, pcs.size() - 1)];
		if (m.blk[a] != EMPTY) m.blk[a] = kd.blocks[rnd(0, kd.blocks.size() - 1)];
		else if (m.pis[a] != EMPTY) m.pis[a] = rnd(0, 3);
		else if (is_gauge(m.hold[a])) m.hold[a] = GAUGE + rnd(0, 3);
		else if (m.hold[a] != PRISM) m.hold[a] = kd.holds[rnd(0, kd.holds.size() - 1)];
	} else if (op == 5 && (int)pcs.size() < max_pieces) {   // add a block (often a black wall)
		m.blk[e] = rnd(0, 1) ? BLACK : kd.blocks[rnd(0, kd.blocks.size() - 1)];
	} else if (op == 6 && (int)pcs.size() < max_pieces) {   // add a hold / piston / gauge
		int t = rnd(0, 5);
		if (t <= 2 || (!kd.pistons && !kd.gauges)) m.hold[e] = kd.holds[rnd(0, kd.holds.size() - 1)];
		else if (t <= 4 && kd.pistons) m.pis[e] = rnd(0, 3);
		else if (kd.gauges) m.hold[e] = GAUGE + rnd(0, 3);
	} else if (op == 7 && kd.pistons && (int)pcs.size() + 4 <= max_pieces && rnd(0, 2) == 0) {
		add_station(m);
	} else if (op >= 7 && pcs.size() > 3) {   // remove a piece (not the prism)
		int a = pcs[rnd(0, pcs.size() - 1)];
		if (m.hold[a] != PRISM) { m.blk[a] = EMPTY; m.hold[a] = EMPTY; m.pis[a] = EMPTY; }
	}
	return m;
}

static bool kind_ok(const S &s, const string &kind) {
	int prisms = 0;
	for (int v : s.hold) if (v == PRISM) prisms++;
	if (prisms != 1) return false;
	if (kind == "farewell" || kind == "piston") if (count_if_pis(s) == 0) return false;
	if (kind == "dream") if (count_if_pis(s) != 0 || count_gauges(s) != 0) return false;
	return true;
}

// Builds a solvable start the user's way: begin with the player touching the
// prism, then walk time backwards with "pulls" (a push undone), keeping each
// step only if the forward solver confirms it. Returns the furthest state found.
static S backwards_seed(const string &kind, const Kind &kd, int max_pieces, int steps) {
	S s;
	s.w = rnd(W_MIN, W_MAX); s.h = rnd(H_MIN, H_MAX);
	int n = s.w * s.h;
	s.blk.assign(n, EMPTY); s.hold.assign(n, EMPTY); s.pis.assign(n, EMPTY); s.head.assign(n, EMPTY);
	vector<int> cells(n);
	for (int i = 0; i < n; i++) cells[i] = i;
	shuffle(cells.begin(), cells.end(), rng);
	int p = cells[0];
	s.hold[p] = PRISM;
	// the player standing on the prism
	s.px = p % s.w; s.py = p / s.w;
	size_t k = 1;
	int pieces = rnd(4, max_pieces - 1);
	for (int i = 0; i < pieces && k < cells.size(); k++) {
		int c = cells[k];
		if (c % s.w == s.px && c / s.w == s.py) continue;
		int t = rnd(0, 9);
		if (kd.pistons && t <= 1) {
			int d = rnd(0, 3), bx = c % s.w - DX[d], by = c / s.w - DY[d];
			if (s.inb(bx, by) && !s.occ(s.idx(bx, by)) && !(bx == s.px && by == s.py)) {
				s.pis[c] = d;
				s.hold[s.idx(bx, by)] = kd.holds[rnd(0, kd.holds.size() - 1)];
				i += 2;
				continue;
			}
		}
		if (kd.gauges && t == 2) { s.hold[c] = GAUGE + rnd(0, 3); i++; continue; }
		if (t <= 4) s.hold[c] = kd.holds[rnd(0, kd.holds.size() - 1)];
		else s.blk[c] = kd.blocks[rnd(0, kd.blocks.size() - 1)];
		i++;
	}
	if (kd.pistons) { int st = rnd(1, 2); for (int i = 0; i < st; i++) add_station(s); }
	// Walk backwards: from the touching state, undo pushes (pull pieces back).
	S cur = s;
	int best_len = 0;
	S best = cur;
	for (int step = 0; step < steps; step++) {
		vector<S> cands;
		vector<char> reg = region(cur);
		for (int i = 0; i < n; i++) {
			if (!reg[i]) continue;
			int x = i % cur.w, y = i / cur.w;
			for (int d = 0; d < 4; d++) {
				// a pull: the player steps back from x,y to x-d, dragging the piece at x+d
				int bx = x - DX[d], by = y - DY[d], fx = x + DX[d], fy = y + DY[d];
				if (!cur.inb(bx, by) || cur.occ(cur.idx(bx, by)) || !cur.inb(fx, fy)) continue;
				int f = cur.idx(fx, fy);
				if (cur.blk[f] == EMPTY || cur.hold[i] != EMPTY) continue;  // the player only moves blocks
				S c = cur;
				c.blk[i] = c.blk[f];
				c.blk[f] = EMPTY;
				c.px = bx; c.py = by;
				cands.push_back(c);
			}
		}
		S e = cur;
		press_e(e);
		cands.push_back(e);
		if (cands.empty()) break;
		S pick = cands[rnd(0, cands.size() - 1)];
		Result r = solve(pick, 20000, 30);
		if (!r.solvable || r.capped) continue;
		cur = pick;
		if (r.length > best_len) { best_len = r.length; best = cur; }
	}
	return best;
}

// Solution length without repeats: pushing the same row on in the same
// direction (R@1,0 then R@2,0) counts as one move.
static int real_moves(const vector<string> &path) {
	int k = 0, lx = -99, ly = -99;
	char ld = 0;
	for (auto &m : path) {
		if (m[0] == 'E') { k++; ld = 'E'; continue; }
		char d = m[0];
		int x, y;
		sscanf(m.c_str() + 2, "%d,%d", &x, &y);
		int di = (int)(strchr(DL, d) - DL);
		if (!(d == ld && x == lx + DX[di] && y == ly + DY[di])) k++;
		ld = d; lx = x; ly = y;
	}
	return k;
}

// Replays a solution and counts the interesting things in it: E presses,
// pistons firing, the player shoved by a piston, the prism moved by one.
struct Feats { int e = 0, fires = 0, shoved = 0, prism = 0, chain = 0; };
static Feats features(const S &lv, const vector<string> &path) {
	Feats f;
	S s = make_state(lv);
	int prism0 = -1;
	for (int i = 0; i < s.w * s.h; i++) if (s.hold[i] == PRISM) prism0 = i;
	for (auto &m : path) {
		int x, y;
		sscanf(m.c_str() + 2, "%d,%d", &x, &y);
		s.px = x; s.py = y;
		if (m[0] == 'E') { f.e++; press_e(s); }
		else try_push(s, (int)(strchr(DL, m[0]) - DL));
		int rounds = 0, p0x = s.px, p0y = s.py;
		for (int r = 0; r < MAX_SETTLE; r++) { if (!tick(s)) break; update_locks(s); rounds++; }
		if (rounds) f.fires++;
		if (rounds >= 3) f.chain++;
		if (s.px != p0x || s.py != p0y) f.shoved++;
	}
	for (int i = 0; i < s.w * s.h; i++) if (s.hold[i] == PRISM && i != prism0) f.prism = 1;
	return f;
}

static void search(const string &mode, const string &kind, double seconds, int min_len, int max_pieces) {
	Kind kd = kind_of(kind);
	auto t0 = chrono::steady_clock::now();
	auto elapsed = [&]() { return chrono::duration<double>(chrono::steady_clock::now() - t0).count(); };
	unordered_set<string> printed;
	long kept = 0, restarts = 0;
	while (elapsed() < seconds) {
		restarts++;
		S cur = (mode == "back" || mode == "mine") ? backwards_seed(kind, kd, max_pieces, 40) : S();
		if (mode != "back" && mode != "mine") {
			cur = backwards_seed(kind, kd, max_pieces, 0);
		}
		if (!kind_ok(cur, kind)) continue;
		Result cr = solve(cur, CAP, 40);
		if (!cr.solvable || cr.capped || cr.unstable) continue;
		auto score = [&](const S &lv, const Result &r, int ine) {
			double sc = real_moves(r.path) * 10.0 + r.length * 2.0 + min<double>(r.states, 40000) / 4000.0;
			if (r.solvable) {
				// steer towards solutions that use the machinery
				Feats f = features(lv, r.path);
				sc += min(f.e, 3) * 8 + min(f.fires, 4) * 8 + f.shoved * 12 + f.prism * 12 + f.chain * 10;
			}
			if (r.ends == 1) sc += 30;
			sc -= piece_count(lv) * 1.5;
			sc -= ine >= 0 ? ine * 10.0 : 15.0;
			return sc;
		};
		double cs = score(cur, cr, -1);
		int iters = mode == "mine" ? 250 : 400;
		for (int it = 0; it < iters && elapsed() < seconds; it++) {
			S nx = mutate(cur, kd, max_pieces);
			if (!kind_ok(nx, kind)) continue;
			Result nr = solve(nx, CAP, 40);
			if (!nr.solvable || nr.capped || nr.unstable) continue;
			bool cand = nr.ends == 1 && real_moves(nr.path) >= min_len;
			int ine = cand ? inessential(nx, nr, CAP) : -1;
			double ns = score(nx, nr, ine);
			if (mode == "mine" && cand && ine == 0) {
				// Mining: keep every valid level, not just the best ones.
				string k = board_key(make_state(nx)) + to_string(nx.px) + "," + to_string(nx.py);
				if (printed.insert(k).second) {
					kept++;
					printf("%s\n", to_json(nx, nr, kind).c_str());
					fflush(stdout);
				}
			}
			if (ns >= cs) {
				cur = nx; cr = nr; cs = ns;
				if (cand && ine == 0) {
					string k = board_key(make_state(cur)) + to_string(cur.px) + "," + to_string(cur.py);
					if (printed.insert(k).second) {
						kept++;
						printf("%s\n", to_json(cur, cr, kind).c_str());
						fflush(stdout);
					}
				}
			}
		}
	}
	fprintf(stderr, "%s %s: restarts %ld kept %ld\n", mode.c_str(), kind.c_str(), restarts, kept);
}

int main(int argc, char **argv) {
	if (argc >= 2 && string(argv[1]) == "solve") {
		S lv;
		if (!read_level(lv)) return 1;
		Result r = solve(lv);
		printf("%d %d %d %d", r.solvable ? 1 : 0, r.length, r.count, r.ends);
		for (auto &m : r.path) printf(" %s", m.c_str());
		printf("\n");
		fprintf(stderr, "states %zu%s\n", r.states, r.capped ? " (hit the search limit)" : "");
		return 0;
	}
	if (argc >= 2 && string(argv[1]) == "check") {
		// Like solve, plus the states searched and every piece you could
		// remove without changing the puzzle (same single solution).
		S lv;
		if (!read_level(lv)) return 1;
		Result r = solve(lv);
		printf("solvable %d  length %d  count %d  ends %d  states %zu%s\n", r.solvable ? 1 : 0, r.length, r.count, r.ends, r.states, r.capped ? " (capped)" : "");
		printf("path:");
		for (auto &m : r.path) printf(" %s", m.c_str());
		printf("\nunneeded (without it the level still has the same single solution):");
		for (int i = 0; i < lv.w * lv.h; i++) {
			if (lv.blk[i] == EMPTY && lv.hold[i] == EMPTY && lv.pis[i] == EMPTY) continue;
			S l = lv;
			l.blk[i] = EMPTY; l.hold[i] = EMPTY; l.pis[i] = EMPTY;
			Result q = solve(l, 300000, r.length + 2);
			if (q.solvable && q.ends == 1 && q.path == r.path) printf(" %d,%d", i % lv.w, i / lv.w);
		}
		printf("\n");
		return 0;
	}
	if (argc >= 7 && (string(argv[1]) == "climb" || string(argv[1]) == "back" || string(argv[1]) == "mine")) {
		rng.seed(atoi(argv[3]));
		if (argc >= 11) { W_MIN = atoi(argv[7]); W_MAX = atoi(argv[8]); H_MIN = atoi(argv[9]); H_MAX = atoi(argv[10]); }
		if (argc >= 12) CAP = atol(argv[11]);
		search(argv[1], argv[2], atof(argv[4]), atoi(argv[5]), atoi(argv[6]));
		return 0;
	}
	fprintf(stderr, "usage: prism_sim solve < level | prism_sim climb|back KIND SEED SECONDS MIN_LEN MAX_PIECES\n");
	return 1;
}
