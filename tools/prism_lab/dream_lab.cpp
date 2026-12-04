// dream_lab: a fast solver and level generator for the Dream map's pieces:
// coloured blocks (2 colours), grey/black blocks, lamps, holds (red, blue,
// wild, black) and the prism. No pistons, diodes or gauges. Mirrors
// scripts/level_state.gd for those pieces; tools/prism_lab/dream_parity.gd
// checks the two agree.
//
//   dream_lab gen KIND SEED SECONDS          -> JSON lines of levels that pass
//   dream_lab solve  < level.txt             -> solves one level (text form)
//
// A level passes if it has exactly one shortest solution (walking is free: a
// move is a push or an E press) and every piece is essential (removing any
// piece makes it unsolvable or changes its shortest length).
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <unordered_map>
#include <vector>

using namespace std;

enum { EMPTY = -1, OFF = 0, RED = 1, BLUE = 2, LAMP = 7, BLACK = 8 };
enum { WILD = 100, PRISM = 300 };
static const int DX[4] = {1, -1, 0, 0}, DY[4] = {0, 0, 1, -1};
static const char *DL = "RLDU";

struct Level {
	int w = 0, h = 0;
	vector<int> blk, hold;  // per cell
	int player = -1;
	string name = "gen";
};

struct Board {
	int w, h;
	vector<int> blk, hold;
	int player;
	bool inb(int x, int y) const { return x >= 0 && y >= 0 && x < w && y < h; }
	bool occ(int i) const { return blk[i] != EMPTY || hold[i] != EMPTY; }
};

static bool hold_takes(int hold, int block) {
	if (hold >= 200) return false;
	if (hold == OFF) return block == BLACK;
	if (block == OFF || block == LAMP || block == BLACK) return false;
	if (hold == WILD) return true;
	return hold == block;
}

static bool plain_hold(int v) { return v != EMPTY && v < 200; }

static bool hold_on(const Board &b, int i) {
	int x = i % b.w, y = i / b.w;
	for (int d = 0; d < 4; d++) {
		int nx = x + DX[d], ny = y + DY[d];
		if (!b.inb(nx, ny)) continue;
		int j = ny * b.w + nx;
		if (b.blk[j] != EMPTY && hold_takes(b.hold[i], b.blk[j])) return true;
	}
	return false;
}

static bool won(const Board &b) {
	int prisms = 0;
	for (int i = 0; i < b.w * b.h; i++) {
		if (b.hold[i] != PRISM) continue;
		prisms++;
		int x = i % b.w, y = i / b.w;
		bool lit = false;
		for (int d = 0; d < 4 && !lit; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!b.inb(nx, ny)) continue;
			int j = ny * b.w + nx;
			if (plain_hold(b.hold[j]) && hold_on(b, j)) lit = true;
		}
		if (!lit) return false;
	}
	return prisms > 0;
}

// Black blocks in a blob touching a black or wild hold can't move.
static vector<char> bedrock(const Board &b) {
	int n = b.w * b.h;
	vector<char> rock(n, 0);
	vector<int> st;
	for (int i = 0; i < n; i++) {
		if (b.hold[i] != OFF && b.hold[i] != WILD) continue;
		int x = i % b.w, y = i / b.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!b.inb(nx, ny)) continue;
			int j = ny * b.w + nx;
			if (b.blk[j] == BLACK && !rock[j]) { rock[j] = 1; st.push_back(j); }
		}
	}
	while (!st.empty()) {
		int j = st.back(); st.pop_back();
		int x = j % b.w, y = j / b.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!b.inb(nx, ny)) continue;
			int k = ny * b.w + nx;
			if (b.blk[k] == BLACK && !rock[k]) { rock[k] = 1; st.push_back(k); }
		}
	}
	return rock;
}

// The player at `from` pushes in direction d: the piece in front plus the
// straight row of pieces beyond it. Returns false if blocked.
static bool push(Board &b, int from, int d) {
	int x = from % b.w + DX[d], y = from / b.w + DY[d];
	if (!b.inb(x, y)) return false;
	int t = y * b.w + x;
	if (!b.occ(t)) return false;
	vector<char> rock = bedrock(b);
	vector<int> row;
	int cx = x, cy = y;
	while (b.inb(cx, cy) && b.occ(cy * b.w + cx)) {
		int i = cy * b.w + cx;
		if (rock[i]) return false;
		row.push_back(i);
		cx += DX[d]; cy += DY[d];
	}
	if (!b.inb(cx, cy)) return false;
	for (int k = (int)row.size() - 1; k >= 0; k--) {
		int i = row[k];
		int j = i + DY[d] * b.w + DX[d];
		b.blk[j] = b.blk[i]; b.hold[j] = b.hold[i];
		b.blk[i] = EMPTY; b.hold[i] = EMPTY;
	}
	b.player = t;
	return true;
}

// E: every coloured block flips red <-> blue, except same-colour blobs
// touching a lamp. Returns false if nothing changed.
static bool press_e(Board &b) {
	int n = b.w * b.h;
	vector<char> frozen(n, 0);
	vector<int> st;
	auto coloured = [&](int i) { int c = b.blk[i]; return c == RED || c == BLUE; };
	for (int i = 0; i < n; i++) {
		if (b.blk[i] != LAMP) continue;
		int x = i % b.w, y = i / b.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!b.inb(nx, ny)) continue;
			int j = ny * b.w + nx;
			if (coloured(j) && !frozen[j]) { frozen[j] = 1; st.push_back(j); }
		}
	}
	while (!st.empty()) {
		int j = st.back(); st.pop_back();
		int x = j % b.w, y = j / b.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!b.inb(nx, ny)) continue;
			int k = ny * b.w + nx;
			if (b.blk[k] == b.blk[j] && !frozen[k]) { frozen[k] = 1; st.push_back(k); }
		}
	}
	bool changed = false;
	for (int i = 0; i < n; i++)
		if (coloured(i) && !frozen[i]) { b.blk[i] = b.blk[i] == RED ? BLUE : RED; changed = true; }
	return changed;
}

static vector<char> region(const Board &b) {
	int n = b.w * b.h;
	vector<char> seen(n, 0);
	if (b.player < 0) return seen;
	vector<int> st{b.player};
	seen[b.player] = 1;
	while (!st.empty()) {
		int i = st.back(); st.pop_back();
		int x = i % b.w, y = i / b.w;
		for (int d = 0; d < 4; d++) {
			int nx = x + DX[d], ny = y + DY[d];
			if (!b.inb(nx, ny)) continue;
			int j = ny * b.w + nx;
			if (!seen[j] && !b.occ(j)) { seen[j] = 1; st.push_back(j); }
		}
	}
	return seen;
}

static string key(Board &b, const vector<char> &reg) {
	int first = -1;
	for (size_t i = 0; i < reg.size(); i++) if (reg[i]) { first = (int)i; break; }
	b.player = first;
	string k;
	k.reserve(b.blk.size() * 2 + 4);
	for (size_t i = 0; i < b.blk.size(); i++) {
		k.push_back((char)(b.blk[i] + 2));
		int h = b.hold[i];
		k.push_back((char)(h == EMPTY ? 0 : h == WILD ? 10 : h == PRISM ? 11 : h + 2));
	}
	k += to_string(first);
	return k;
}

struct Result { bool solvable = false; int length = -1; int count = 0; int ends = 0; bool capped = false; vector<string> path; size_t states = 0; };

struct Node { int depth; int count; string parent; string move; };

static Result solve(const Level &lv, size_t max_states = 200000, int max_depth = 40) {
	Board b{lv.w, lv.h, lv.blk, lv.hold, lv.player};
	Result res;
	vector<char> reg = region(b);
	if (won(b)) { res.solvable = true; res.length = 0; res.count = 1; res.ends = 1; return res; }
	string sk = key(b, reg);
	unordered_map<string, Node> info;
	info[sk] = {0, 1, "", ""};
	vector<pair<string, Board>> frontier{{sk, b}};
	vector<string> winners;
	int depth = 0;
	while (!frontier.empty() && depth < max_depth && winners.empty()) {
		depth++;
		vector<pair<string, Board>> next;
		for (auto &it : frontier) {
			const string &k = it.first;
			Board &s = it.second;
			int pc = info[k].count;
			vector<char> rg = region(s);
			unordered_map<string, char> seen;
			auto consider = [&](Board &c, const string &label) {
				vector<char> r2 = region(c);
				string ck = key(c, r2);
				if (seen.count(ck)) return;
				seen[ck] = 1;
				auto f = info.find(ck);
				if (f == info.end()) {
					info[ck] = {depth, pc, k, label};
					if (won(c)) winners.push_back(ck);
					else next.push_back({ck, c});
				} else if (f->second.depth == depth) {
					f->second.count = min(2, f->second.count + pc);
				}
			};
			int n = s.w * s.h;
			for (int i = 0; i < n; i++) {
				if (!rg[i]) continue;
				for (int d = 0; d < 4; d++) {
					Board c = s;
					c.player = i;
					if (!push(c, i, d)) continue;
					char lab[32];
					snprintf(lab, sizeof lab, "%c@%d,%d", DL[d], i % s.w, i / s.w);
					consider(c, lab);
				}
			}
			Board c = s;
			if (press_e(c)) consider(c, "E");
			if (info.size() > max_states) { res.capped = true; break; }
		}
		if (res.capped) break;
		frontier.swap(next);
	}
	res.states = info.size();
	if (winners.empty()) return res;
	int total = 0;
	for (auto &w : winners) total += info[w].count;
	res.solvable = true;
	res.length = depth;
	res.count = min(total, 2);
	// Shortest solutions that end with the same board are the same solution
	// (the order of independent moves doesn't matter).
	{
		unordered_map<string, char> ends;
		for (auto &w : winners) {
			size_t colon = w.find_last_not_of("0123456789-");
			ends[w.substr(0, colon + 1)] = 1;
		}
		res.ends = (int)ends.size();
	}
	string k = winners[0];
	while (!info[k].parent.empty()) { res.path.insert(res.path.begin(), info[k].move); k = info[k].parent; }
	return res;
}

static bool all_essential(const Level &lv, const Result &base) {
	for (int i = 0; i < lv.w * lv.h; i++) {
		if (lv.blk[i] == EMPTY && lv.hold[i] == EMPTY) continue;
		Level l = lv;
		l.blk[i] = EMPTY; l.hold[i] = EMPTY;
		Result r = solve(l, 200000, base.length + 2);
		if (r.solvable && r.ends == 1 && r.path == base.path) return false;
	}
	return true;
}

static string to_json(const Level &lv, const Result &r, const string &kind) {
	string s = "{\"kind\":\"" + kind + "\",\"length\":" + to_string(r.length) + ",\"states\":" + to_string(r.states) + ",\"level\":{";
	s += "\"name\":\"" + lv.name + "\",\"width\":" + to_string(lv.w) + ",\"height\":" + to_string(lv.h) + ",\"colors\":2,";
	s += "\"player\":[" + to_string(lv.player % lv.w) + "," + to_string(lv.player / lv.w) + "],\"goal\":[],";
	string sol;
	for (size_t i = 0; i < r.path.size(); i++) sol += (i ? " " : "") + r.path[i];
	s += "\"solution\":\"" + sol + "\",";
	for (int layer = 0; layer < 3; layer++) {
		s += layer == 0 ? "\"blocks\":[" : layer == 1 ? ",\"holds\":[" : ",\"pistons\":[";
		for (int y = 0; y < lv.h; y++) {
			s += y ? ",[" : "[";
			for (int x = 0; x < lv.w; x++) {
				int i = y * lv.w + x;
				int v = layer == 0 ? lv.blk[i] : layer == 1 ? lv.hold[i] : -1;
				s += (x ? "," : "") + to_string(v);
			}
			s += "]";
		}
		s += "]";
	}
	s += "}}";
	return s;
}

// ------------------------------------------------------------ generator

static mt19937 rng;
static int rnd(int a, int b) { return uniform_int_distribution<int>(a, b)(rng); }

static Level random_level(const string &kind) {
	Level lv;
	lv.w = rnd(4, 6);
	lv.h = rnd(4, 5);
	int n = lv.w * lv.h;
	lv.blk.assign(n, EMPTY);
	lv.hold.assign(n, EMPTY);
	vector<int> cells(n);
	for (int i = 0; i < n; i++) cells[i] = i;
	shuffle(cells.begin(), cells.end(), rng);
	size_t k = 0;
	auto take = [&]() { return cells[k++]; };
	lv.hold[take()] = PRISM;
	auto holds = [&](int count, bool wild, bool black) {
		vector<int> kinds{RED, BLUE};
		if (wild) { kinds.push_back(WILD); kinds.push_back(WILD); }
		if (black) kinds.push_back(OFF);
		for (int i = 0; i < count; i++) lv.hold[take()] = kinds[rnd(0, kinds.size() - 1)];
	};
	auto blocks = [&](int count, vector<int> cols) {
		for (int i = 0; i < count; i++) lv.blk[take()] = cols[rnd(0, cols.size() - 1)];
	};
	if (kind == "basic") {          // wild holds, pushing
		holds(rnd(1, 2), true, false);
		blocks(rnd(1, 4), {RED, BLUE, BLACK});
	} else if (kind == "colour") {  // coloured holds and E
		holds(rnd(1, 2), false, false);
		blocks(rnd(1, 4), {RED, BLUE, RED, BLUE, BLACK});
	} else if (kind == "black") {   // black blocks and black holds
		holds(1, true, true);
		holds(rnd(0, 1), false, true);
		blocks(rnd(2, 4), {BLACK, BLACK, RED, BLUE});
	} else {                        // lamp
		holds(rnd(1, 2), kind == "lampwild", false);
		blocks(rnd(1, 3), {RED, BLUE});
		int lamps = rnd(1, 2);
		for (int i = 0; i < lamps; i++) lv.blk[take()] = LAMP;
	}
	lv.player = take();
	return lv;
}

static bool uses_e(const Result &r);

// Number of pieces whose removal leaves the shortest solution unchanged.
static int inessential_count(const Level &lv, const Result &base) {
	int bad = 0;
	for (int i = 0; i < lv.w * lv.h; i++) {
		if (lv.blk[i] == EMPTY && lv.hold[i] == EMPTY) continue;
		Level l = lv;
		l.blk[i] = EMPTY; l.hold[i] = EMPTY;
		Result r = solve(l, 60000, base.length + 2);
		if (r.solvable && r.ends == 1 && r.path == base.path) bad++;
	}
	return bad;
}

static vector<int> kind_blocks(const string &kind) {
	if (kind == "basic") return {RED, BLUE, BLACK};
	if (kind == "colour") return {RED, BLUE, BLACK};
	if (kind == "black") return {BLACK, BLACK, RED, BLUE};
	return {RED, BLUE, LAMP, BLACK};
}

static vector<int> kind_holds(const string &kind) {
	if (kind == "basic") return {WILD};
	if (kind == "colour") return {RED, BLUE};
	if (kind == "black") return {WILD, OFF, RED, BLUE};
	if (kind == "lampwild") return {RED, BLUE, WILD};
	return {RED, BLUE};
}

static int count_pieces(const Level &lv) {
	int k = 0;
	for (int i = 0; i < lv.w * lv.h; i++) if (lv.blk[i] != EMPTY || lv.hold[i] != EMPTY) k++;
	return k;
}

static bool has_block(const Level &lv, int v) {
	for (int x : lv.blk) if (x == v) return true;
	return false;
}

// One small random change to a level.
static Level mutate(const Level &lv, const string &kind, int max_pieces) {
	Level m = lv;
	int n = m.w * m.h;
	vector<int> pieces, empty;
	for (int i = 0; i < n; i++) {
		if (m.blk[i] != EMPTY || m.hold[i] != EMPTY) pieces.push_back(i);
		else if (i != m.player) empty.push_back(i);
	}
	int op = rnd(0, 5);
	if (op == 0 && !pieces.empty() && !empty.empty()) {          // move a piece
		int a = pieces[rnd(0, pieces.size() - 1)], b = empty[rnd(0, empty.size() - 1)];
		m.blk[b] = m.blk[a]; m.hold[b] = m.hold[a]; m.blk[a] = EMPTY; m.hold[a] = EMPTY;
	} else if (op == 1 && !empty.empty()) {                      // move the player
		m.player = empty[rnd(0, empty.size() - 1)];
	} else if (op == 2 && !pieces.empty()) {                     // recolour a block / retype a hold
		int a = pieces[rnd(0, pieces.size() - 1)];
		if (m.blk[a] != EMPTY) { auto bs = kind_blocks(kind); m.blk[a] = bs[rnd(0, bs.size() - 1)]; }
		else if (m.hold[a] != PRISM) { auto hs = kind_holds(kind); m.hold[a] = hs[rnd(0, hs.size() - 1)]; }
	} else if (op == 3 && (int)pieces.size() < max_pieces && !empty.empty()) {  // add a block
		auto bs = kind_blocks(kind);
		m.blk[empty[rnd(0, empty.size() - 1)]] = bs[rnd(0, bs.size() - 1)];
	} else if (op == 4 && (int)pieces.size() < max_pieces && !empty.empty()) {  // add a hold
		auto hs = kind_holds(kind);
		m.hold[empty[rnd(0, empty.size() - 1)]] = hs[rnd(0, hs.size() - 1)];
	} else if (op == 5 && pieces.size() > 3) {                   // remove a piece (never the prism)
		int a = pieces[rnd(0, pieces.size() - 1)];
		if (m.hold[a] != PRISM) { m.blk[a] = EMPTY; m.hold[a] = EMPTY; }
	}
	return m;
}

// Hill-climbs from random solvable levels towards long, unique levels where
// every piece matters; prints each one that passes.
static void climb(const string &kind, double seconds, int min_len, int max_pieces) {
	auto t0 = chrono::steady_clock::now();
	unordered_map<string, char> printed;
	long kept = 0, restarts = 0;
	auto elapsed = [&]() { return chrono::duration<double>(chrono::steady_clock::now() - t0).count(); };
	bool needs_e = kind == "colour" || kind.rfind("lamp", 0) == 0;
	bool needs_lamp = kind.rfind("lamp", 0) == 0;
	while (elapsed() < seconds) {
		restarts++;
		Level cur = random_level(kind);
		Result cr = solve(cur, 60000, 24);
		if (!cr.solvable || cr.capped) continue;
		auto score = [&](const Level &lv, const Result &r) {
			double s = r.length * 10.0;
			if (r.ends == 1) s += 25;
			if (needs_e && !uses_e(r)) s -= 30;
			if (needs_lamp && !has_block(lv, LAMP)) s -= 50;
			s -= count_pieces(lv) * 2.0;
			return s;
		};
		double cs = score(cur, cr);
		for (int it = 0; it < 300 && elapsed() < seconds; it++) {
			Level nx = mutate(cur, kind, max_pieces);
			Result nr = solve(nx, 60000, 24);
			if (!nr.solvable || nr.capped) continue;
			double ns = score(nx, nr);
			bool candidate = nr.ends == 1 && nr.length >= min_len && (!needs_e || uses_e(nr)) && (!needs_lamp || has_block(nx, LAMP));
			int ine = 0;
			if (candidate) {
				ine = inessential_count(nx, nr);
				ns -= ine * 8.0;
			} else {
				ns -= 12.0;
			}
			if (ns >= cs) {
				cur = nx; cr = nr; cs = ns;
				if (candidate && ine == 0) {
					Board b{cur.w, cur.h, cur.blk, cur.hold, cur.player};
					vector<char> rg = region(b);
					string k = key(b, rg);
					if (!printed.count(k)) {
						printed[k] = 1;
						kept++;
						printf("%s\n", to_json(cur, cr, kind).c_str());
						fflush(stdout);
					}
				}
			}
		}
	}
	fprintf(stderr, "%s climb: restarts %ld kept %ld\n", kind.c_str(), restarts, kept);
}

static bool uses_e(const Result &r) {
	for (auto &m : r.path) if (m == "E") return true;
	return false;
}

int main(int argc, char **argv) {
	if (argc >= 2 && string(argv[1]) == "gen") {
		string kind = argv[2];
		rng.seed(atoi(argv[3]));
		double seconds = atof(argv[4]);
		int min_len = argc > 5 ? atoi(argv[5]) : 4;
		auto t0 = chrono::steady_clock::now();
		long tried = 0, kept = 0;
		while (chrono::duration<double>(chrono::steady_clock::now() - t0).count() < seconds) {
			Level lv = random_level(kind);
			tried++;
			Result r = solve(lv, 60000, 24);
			if (!r.solvable || r.capped || r.ends != 1 || r.length < min_len) continue;
			if ((kind == "colour" || kind.rfind("lamp", 0) == 0) && !uses_e(r)) continue;
			if (!all_essential(lv, r)) continue;
			kept++;
			printf("%s\n", to_json(lv, r, kind).c_str());
			fflush(stdout);
		}
		fprintf(stderr, "%s: tried %ld kept %ld\n", kind.c_str(), tried, kept);
		return 0;
	}
	if (argc >= 2 && string(argv[1]) == "climb") {
		// climb KIND SEED SECONDS [MIN_LEN] [MAX_PIECES]
		rng.seed(atoi(argv[3]));
		climb(argv[2], atof(argv[4]), argc > 5 ? atoi(argv[5]) : 4, argc > 6 ? atoi(argv[6]) : 8);
		return 0;
	}
	if (argc >= 2 && string(argv[1]) == "polish") {
		// polish SEED SECONDS < level: keep the same pieces, move them (and the
		// player) around, and print every arrangement that has exactly one
		// solution with every piece essential, longest last.
		rng.seed(atoi(argv[2]));
		double seconds = atof(argv[3]);
		string fixed = argc > 4 ? argv[4] : "";   // piece letters that stay put, e.g. "*" for the prism
		auto letter = [](const Level &l, int i) -> char {
			int b = l.blk[i], h = l.hold[i];
			if (b == RED) return 'r'; if (b == BLUE) return 'b'; if (b == OFF) return 'g';
			if (b == BLACK) return 'k'; if (b == LAMP) return 'n';
			if (h == RED) return 'R'; if (h == BLUE) return 'U'; if (h == WILD) return 'W';
			if (h == OFF) return 'K'; if (h == PRISM) return '*';
			return '?';
		};
		Level lv;
		if (scanf("%d %d", &lv.w, &lv.h) != 2) return 1;
		lv.blk.assign(lv.w * lv.h, EMPTY);
		lv.hold.assign(lv.w * lv.h, EMPTY);
		for (int i = 0; i < lv.w * lv.h; i++) if (scanf("%d/%d", &lv.blk[i], &lv.hold[i]) != 2) return 1;
		int px, py;
		if (scanf("%d %d", &px, &py) != 2) return 1;
		lv.player = py * lv.w + px;
		auto t0 = chrono::steady_clock::now();
		auto elapsed = [&]() { return chrono::duration<double>(chrono::steady_clock::now() - t0).count(); };
		unordered_map<string, char> printed;
		vector<pair<int, string>> found;
		while (elapsed() < seconds) {
			Level cur = lv;
			// scramble a little from the original
			for (int k = rnd(0, 3); k > 0; k--) {
				Level m = cur;
				int n = m.w * m.h;
				vector<int> pieces, empty;
				for (int i = 0; i < n; i++) {
					if (m.blk[i] != EMPTY || m.hold[i] != EMPTY) pieces.push_back(i);
					else if (i != m.player) empty.push_back(i);
				}
				if (empty.empty()) break;
				if (rnd(0, 3) == 0) m.player = empty[rnd(0, empty.size() - 1)];
				else {
					int a = pieces[rnd(0, pieces.size() - 1)], b = empty[rnd(0, empty.size() - 1)];
					if (fixed.find(letter(m, a)) != string::npos) continue;
					m.blk[b] = m.blk[a]; m.hold[b] = m.hold[a]; m.blk[a] = EMPTY; m.hold[a] = EMPTY;
				}
				cur = m;
			}
			Result r = solve(cur, 100000, 24);
			if (!r.solvable || r.capped || r.ends != 1 || r.length < 1) continue;
			if (!all_essential(cur, r)) continue;
			Board b{cur.w, cur.h, cur.blk, cur.hold, cur.player};
			vector<char> rg = region(b);
			string k = key(b, rg);
			if (printed.count(k)) continue;
			printed[k] = 1;
			found.push_back({r.length, to_json(cur, r, "polish")});
		}
		sort(found.begin(), found.end(), [](auto &a, auto &b) { return a.first < b.first; });
		for (auto &f : found) printf("%s\n", f.second.c_str());
		fprintf(stderr, "polish: %zu arrangements\n", found.size());
		return 0;
	}
	if (argc >= 2 && string(argv[1]) == "solve") {
		// stdin: w h, then h rows of w tokens "blk/hold" (e.g. -1/100), then player x y
		Level lv;
		if (scanf("%d %d", &lv.w, &lv.h) != 2) return 1;
		lv.blk.assign(lv.w * lv.h, EMPTY);
		lv.hold.assign(lv.w * lv.h, EMPTY);
		for (int i = 0; i < lv.w * lv.h; i++) if (scanf("%d/%d", &lv.blk[i], &lv.hold[i]) != 2) return 1;
		int px, py;
		if (scanf("%d %d", &px, &py) != 2) return 1;
		lv.player = py * lv.w + px;
		Result r = solve(lv);
		printf("%d %d %d %d", r.solvable ? 1 : 0, r.length, r.count, r.ends);
		for (auto &m : r.path) printf(" %s", m.c_str());
		printf("\n");
		return 0;
	}
	fprintf(stderr, "usage: dream_lab gen|climb KIND SEED SECONDS [MIN_LEN] [MAX_PIECES] | dream_lab solve < level\n");
	return 1;
}
