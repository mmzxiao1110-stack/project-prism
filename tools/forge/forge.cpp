// Map-1 level forge: a fast model of TESERRA's first-map rules, and a solver.
//
// The pieces (one char per cell):
//   .  empty           #  black junction (wall: nothing moves it on map 1)
//   b  black block     g  grey block      s  green slime     t  teleport
//   x  plain box (the small block: pushes, sticks to nothing; used by checks)
//   *  prism           @  the player (on an empty cell)
//
// The rules (scripts/level_state.gd, player pushes only: map 1 has no pistons):
//   - Step onto the prism: win. Step into a piece: push it and the row ahead.
//   - Grey sticks to grey, slime to slime (never to each other, nor to black,
//     teleports, boxes, junctions or the prism): a glue piece in a push brings
//     its whole glue cluster, and each piece of that pushes what's ahead of it.
//   - A black blob touching a junction is bedrock: a push that needs to move
//     it fails. Junctions never move. The board edge is a wall.
//   - A pushed teleport zooms on until the next cell holds anything (or the
//     edge, or the player), in push order.
//
// Input (stdin), any number of jobs:
//   JOB <name> <mode> <cap>      mode: solve | analyse | push | replay
//   <w> <h>
//   <h rows of w chars>
// Output: one line per job, "name key=value ...".
#include <bits/stdc++.h>
using namespace std;

static int W, H, N;
static vector<char> walls;   // '#' where a junction is
static bool fixed_prism = false;   // "pushfix": the prism can't be shoved (to test that shoving it matters)
static int DXS[4] = {1, -1, 0, 0}, DYS[4] = {0, 0, 1, -1};
static const char DCH[4] = {'R', 'L', 'D', 'U'};

struct St {
    string c;   // N chars: movable pieces (b g s t x *) or '.'
    int p;
};

static inline bool glue(char c) { return c == 'g' || c == 's'; }
static inline bool occ(const St& s, int i) { return walls[i] || s.c[i] != '.'; }

static int nb(int i, int d) {
    int x = i % W + DXS[d], y = i / W + DYS[d];
    if (x < 0 || y < 0 || x >= W || y >= H) return -1;
    return y * W + x;
}

static vector<char> bedrock(const St& s) {
    vector<char> bed(N, 0);
    vector<int> st;
    for (int h = 0; h < N; h++) {
        if (!walls[h]) continue;
        for (int d = 0; d < 4; d++) {
            int j = nb(h, d);
            if (j >= 0 && s.c[j] == 'b' && !bed[j]) { bed[j] = 1; st.push_back(j); }
        }
    }
    while (!st.empty()) {
        int j = st.back(); st.pop_back();
        for (int d = 0; d < 4; d++) {
            int k = nb(j, d);
            if (k >= 0 && s.c[k] == 'b' && !bed[k]) { bed[k] = 1; st.push_back(k); }
        }
    }
    return bed;
}

// 0 = blocked, 1 = moved, 2 = won. Changes s in place when it moves.
static int step(St& s, int d, bool* pushed = nullptr) {
    if (pushed) *pushed = false;
    int t = nb(s.p, d);
    if (t < 0) return 0;
    if (s.c[t] == '*') { s.p = t; return 2; }
    if (!occ(s, t)) { s.p = t; return 1; }
    if (walls[t]) return 0;
    vector<char> bed = bedrock(s);
    vector<int> group = {t};
    vector<char> in(N, 0);
    in[t] = 1;
    for (size_t k = 0; k < group.size(); k++) {
        int a = group[k];
        if (walls[a]) return 0;          // a junction: only pistons move them
        if (fixed_prism && s.c[a] == '*') return 0;
        if (bed[a]) return 0;            // bedrock
        char ca = s.c[a];
        if (glue(ca)) {
            for (int sd = 0; sd < 4; sd++) {
                int o = nb(a, sd);
                if (o < 0 || in[o] || walls[o]) continue;
                if (s.c[o] == ca) { in[o] = 1; group.push_back(o); }
            }
        }
        int nx = nb(a, d);
        if (nx < 0) return 0;
        if (nx == s.p) continue;         // the pusher's own cell: it steps forward
        if (!occ(s, nx) || in[nx]) continue;
        in[nx] = 1;
        group.push_back(nx);
    }
    // move them all at once
    vector<pair<int, char>> saved;
    for (int a : group) { saved.push_back({a, s.c[a]}); s.c[a] = '.'; }
    for (auto& it : saved) s.c[nb(it.first, d)] = it.second;
    int oldp = s.p;
    // teleports zoom on, in push order (the player still counts at its old cell)
    for (auto& it : saved) {
        if (it.second != 't') continue;
        int c = nb(it.first, d);
        if (s.c[c] != 't') continue;
        while (true) {
            int n2 = nb(c, d);
            if (n2 < 0 || n2 == oldp || occ(s, n2)) break;
            s.c[n2] = 't'; s.c[c] = '.'; c = n2;
        }
    }
    s.p = t;
    if (pushed) *pushed = true;
    return 1;
}

static string key(const St& s) { return s.c + char(s.p & 255) + char(s.p >> 8); }

// Shortest solution in steps (BFS over every state).
static pair<string, long> solve(const St& start, long cap) {
    unordered_map<string, pair<string, char>> par;   // key -> (parent key, move)
    deque<St> q;
    par[key(start)] = {"", 0};
    q.push_back(start);
    while (!q.empty()) {
        if ((long)par.size() > cap) return {"?CAP", (long)par.size()};
        St s = q.front(); q.pop_front();
        string ks = key(s);
        for (int d = 0; d < 4; d++) {
            St n = s;
            int r = step(n, d);
            if (r == 0) continue;
            if (r == 2) {
                string path(1, DCH[d]);
                string k = ks;
                while (par[k].second) { path += par[k].second; k = par[k].first; }
                reverse(path.begin(), path.end());
                return {path, (long)par.size()};
            }
            string kn = key(n);
            if (par.count(kn)) continue;
            par[kn] = {ks, DCH[d]};
            q.push_back(n);
        }
    }
    return {"", (long)par.size()};
}

// Where the player can walk without pushing (prism excluded): a bitset.
static vector<char> region(const St& s, bool* touches_prism) {
    vector<char> r(N, 0);
    vector<int> st = {s.p};
    r[s.p] = 1;
    *touches_prism = false;
    while (!st.empty()) {
        int j = st.back(); st.pop_back();
        for (int d = 0; d < 4; d++) {
            int k = nb(j, d);
            if (k < 0 || r[k]) continue;
            if (s.c[k] == '*') { *touches_prism = true; continue; }
            if (occ(s, k)) continue;
            r[k] = 1; st.push_back(k);
        }
    }
    return r;
}

// The push graph: nodes are (pieces, player's walking region); an edge is one push.
// Reports the fewest pushes, how many different push sequences reach a win in
// that many pushes, how many positions there are, and how many of them can
// still be won (the rest are dead ends).
static void analyse(const St& start, long cap, map<string, string>& out) {
    unordered_map<string, int> id;
    vector<string> cfgs;
    vector<int> reps;
    vector<vector<int>> adj;
    vector<char> win;
    auto norm = [&](St s, bool* tp) {
        vector<char> r = region(s, tp);
        int rep = 0;
        while (!r[rep]) rep++;
        return rep;
    };
    auto get = [&](const St& s) -> int {
        bool tp;
        int rep = norm(s, &tp);
        string k = s.c + char(rep & 255) + char(rep >> 8);
        auto it = id.find(k);
        if (it != id.end()) return it->second;
        int n = cfgs.size();
        id[k] = n;
        cfgs.push_back(s.c);
        reps.push_back(rep);
        adj.push_back({});
        win.push_back(tp);
        return n;
    };
    get(start);
    bool capped = false;
    for (size_t u = 0; u < cfgs.size(); u++) {
        if ((long)cfgs.size() > cap) { capped = true; break; }
        if (win[u]) continue;
        St s{cfgs[u], reps[u]};
        bool tp;
        vector<char> r = region(s, &tp);
        set<int> seen;
        for (int i = 0; i < N; i++) {
            if (!r[i]) continue;
            for (int d = 0; d < 4; d++) {
                int t = nb(i, d);
                if (t < 0 || !occ(s, t) || walls[t] || s.c[t] == '*') continue;
                St n{s.c, i};
                bool pushed;
                if (step(n, d, &pushed) != 1 || !pushed) continue;
                int v = get(n);
                if (seen.insert(v).second) adj[u].push_back(v);
            }
        }
    }
    int n = cfgs.size();
    // fewest pushes and the number of fewest-push sequences (by positions)
    vector<int> dist(n, -1);
    vector<double> ways(n, 0);
    dist[0] = 0; ways[0] = 1;
    deque<int> q = {0};
    int best = -1;
    double best_ways = 0;
    while (!q.empty()) {
        int u = q.front(); q.pop_front();
        if (win[u]) {
            if (best == -1) best = dist[u];
            if (dist[u] == best) best_ways += ways[u];
            continue;
        }
        if (best != -1 && dist[u] >= best) continue;
        for (int v : adj[u]) {
            if (dist[v] == -1) { dist[v] = dist[u] + 1; q.push_back(v); }
            if (dist[v] == dist[u] + 1) ways[v] += ways[u];
        }
    }
    // alive: can still reach a win
    vector<vector<int>> radj(n);
    for (int u = 0; u < n; u++) for (int v : adj[u]) radj[v].push_back(u);
    vector<char> alive(n, 0);
    deque<int> q2;
    for (int u = 0; u < n; u++) if (win[u]) { alive[u] = 1; q2.push_back(u); }
    while (!q2.empty()) {
        int v = q2.front(); q2.pop_front();
        for (int u : radj[v]) if (!alive[u]) { alive[u] = 1; q2.push_back(u); }
    }
    long nalive = 0, nwin = 0;
    for (int u = 0; u < n; u++) { nalive += alive[u]; nwin += win[u]; }
    // distinct winning end positions of the pieces (how many "endings")
    set<string> ends;
    for (int u = 0; u < n; u++) if (win[u]) ends.insert(cfgs[u]);
    // branching on the winning path: how many alive choices at each step of
    // a fewest-push solution (1 everywhere = a single line through the level)
    out["pushes"] = to_string(best);
    out["paths"] = to_string((long long)min(best_ways, 1e15));
    out["positions"] = to_string(n);
    out["alive"] = to_string(nalive);
    out["wins"] = to_string(nwin);
    out["endings"] = to_string(ends.size());
    out["capped"] = capped ? "1" : "0";
    // start's alive successors
    int as = 0;
    for (int v : adj[0]) as += alive[v];
    out["start_choices"] = to_string(as);
}

int main() {
    ios::sync_with_stdio(false);
    string tag;
    while (cin >> tag) {
        if (tag != "JOB") continue;
        string name, mode;
        long cap;
        cin >> name >> mode >> cap >> W >> H;
        N = W * H;
        walls.assign(N, 0);
        St s{string(N, '.'), -1};
        for (int y = 0; y < H; y++) {
            string row;
            cin >> row;
            for (int x = 0; x < W; x++) {
                char c = x < (int)row.size() ? row[x] : '.';
                int i = y * W + x;
                if (c == '#') walls[i] = 1;
                else if (c == '@') s.p = i;
                else if (c != '.') s.c[i] = c;
            }
        }
        map<string, string> out;
        if (s.p < 0) { cout << name << " error=noplayer" << endl; continue; }
        if (mode == "replay") {
            // the row after the grid is a move string: print the end state
            string mv; cin >> mv;
            for (char ch : mv) {
                int d = string("RLDU").find(ch);
                if (d < 0 || d > 3) continue;
                if (step(s, d) == 2) { cout << name << " won" << endl; goto next; }
            }
            {
                string g = s.c;
                for (int i = 0; i < N; i++) if (walls[i]) g[i] = '#';
                g[s.p] = '@';
                cout << name << " grid=" << g << endl;
            }
            next:
            continue;
        }
        fixed_prism = mode == "pushfix";
        if (mode == "push" || mode == "pushfix") {
            // the push graph only: cheap, enough for the generator's checks
            analyse(s, cap, out);
            cout << name;
            for (auto& kv : out) cout << " " << kv.first << "=" << kv.second;
            cout << endl;
            continue;
        }
        auto r = solve(s, cap);
        out["moves"] = r.first == "?CAP" ? "-2" : (r.first.empty() ? "-1" : to_string(r.first.size()));
        out["sol"] = r.first.empty() ? "-" : r.first;
        out["states"] = to_string(r.second);
        if (mode == "analyse" && !r.first.empty() && r.first != "?CAP") analyse(s, cap, out);
        cout << name;
        for (auto& kv : out) cout << " " << kv.first << "=" << kv.second;
        cout << endl;
    }
}
