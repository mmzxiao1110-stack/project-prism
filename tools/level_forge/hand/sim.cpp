// Fast solver + quality checks for hand-made levels: maps 1-3 (belts, power, small
// blocks, red / blue, coloured junctions, toggles and everything from map 1). Same rules as scripts/level_state.gd; crosscheck.py
// proves it. Build: g++ -O2 -std=c++17 -o sim sim.cpp
//   sim check <set.txt> [id ...] [--show] [--cap N]
//   sim trace   (stdin: level + moves; prints the board after every move)
// Level: "= id Name", rows, then optional "& x y >" (a belt under the piece there).
// k black  J junction  g grey  s slime  t teleport  P power  o small  * prism
// @ Nano   > < v ^ belts   r b red / blue   1 2 red / blue junction   f toggle (off)   # black (same as k)   n plain box (tests only)
#include <bits/stdc++.h>
using namespace std;
typedef unsigned char u8; typedef unsigned long long u64;
enum {E0,BLK,JUN,GRY,SLM,TEL,POW,SML,PRI,BOX,B_R,B_L,B_D,B_U,RED,BLU,JR,JB,TOG};
const int F_TOG=4;
const int DX[4]={1,-1,0,0},DY[4]={0,0,1,-1};
const string PCH=".kJgstPo*n><v^rb12F";
int W,H,N;
struct S{ vector<u8> p; vector<signed char> f; int pl; bool quirk=false; int facing=-1;
  vector<u8> on,bed; };
int step(int i,int d){int x=i%W+DX[d],y=i/W+DY[d];return (x<0||y<0||x>=W||y>=H)?-1:y*W+x;}
bool isbeltblk(u8 c){return c>=B_R&&c<=B_U;}
bool isjun(u8 c){return c==JUN||c==JR||c==JB;}
bool onbelt(const S&s,int i){return s.f[i]>=0&&s.f[i]<4;}
// lit red / blue blobs -> coloured junctions -> toggle chains (a wire, cut where something stands)
void toggles(S&s){
  static vector<char> pw,tp; static vector<int> st; bool any=false; for(int i=0;i<N;i++)if(s.p[i]==TOG||s.f[i]==F_TOG){any=true;break;} if(!any)return;
  pw.assign(N,0);tp.assign(N,0);st.clear();
  for(int i=0;i<N;i++)if(s.p[i]==RED||s.p[i]==BLU)for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.p[n]==POW){pw[i]=1;st.push_back(i);break;}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&!pw[n]&&s.p[n]==s.p[j]){pw[n]=1;st.push_back(n);}}}
  auto carries=[&](int i){return s.p[i]==TOG||(s.f[i]==F_TOG&&s.p[i]==E0&&s.pl!=i);};
  for(int i=0;i<N;i++)if(s.p[i]==JR||s.p[i]==JB){u8 c=s.p[i]==JR?RED:BLU;bool on=false;for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.p[n]==c&&pw[n])on=true;}
    if(on)for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&!tp[n]&&carries(n)){tp[n]=1;st.push_back(n);}}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&!tp[n]&&carries(n)){tp[n]=1;st.push_back(n);}}}
  for(int i=0;i<N;i++){if(s.p[i]==TOG&&!tp[i]){s.p[i]=E0;s.f[i]=F_TOG;}else if(tp[i]&&s.f[i]==F_TOG){s.p[i]=TOG;s.f[i]=-1;}}
}
void upd(S&s){
  s.on.assign(N,0); s.bed.assign(N,0); static vector<int> st; st.clear();
  static vector<int> dir; dir.assign(N,-1); bool any=false;
  for(int i=0;i<N;i++){ if(onbelt(s,i))dir[i]=s.f[i]; else if(isbeltblk(s.p[i]))dir[i]=s.p[i]-B_R; if(dir[i]>=0)any=true;}
  if(any){
    for(int i=0;i<N;i++) if(dir[i]>=0) for(int d=0;d<4;d++){ if((d>>1)==(dir[i]>>1))continue; int j=step(i,d); if(j>=0&&s.p[j]==POW){s.on[i]=1;st.push_back(i);break;} }
    while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&dir[n]>=0&&!s.on[n]){s.on[n]=1;st.push_back(n);}}}
    for(int i=0;i<N;i++) if(dir[i]>=0){ if(s.on[i]&&isbeltblk(s.p[i])){s.f[i]=dir[i];s.p[i]=E0;} else if(!s.on[i]&&onbelt(s,i)&&s.p[i]==E0&&s.pl!=i){s.p[i]=B_R+dir[i];s.f[i]=-1;} }
  }
  for(int i=0;i<N;i++) if(s.p[i]==JUN) for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.p[n]==BLK&&!s.bed[n]){s.bed[n]=1;st.push_back(n);}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&s.p[n]==BLK&&!s.bed[n]){s.bed[n]=1;st.push_back(n);}}}
  toggles(s);
}
bool running(const S&s,int i){return onbelt(s,i)&&s.on[i];}
bool rider(u8 c){return c==SML||c==PRI||isjun(c);}
bool glue(u8 c){return c==GRY||c==SLM;}
bool stick(u8 a,u8 o){ return glue(a)&&(o==a||o==POW||o==RED||o==BLU); }
vector<int> group(S&s,int start,int d,bool walking){
  vector<int> g{start};
  for(size_t k=0;k<g.size();k++){int a=g[k];u8 c=s.p[a];
    if(c==BLK&&s.bed[a])return{}; if(isjun(c)||c==TOG)return{};
    if(glue(c))for(int q=0;q<4;q++){int o=step(a,q);if(o>=0&&s.p[o]!=E0&&!isjun(s.p[o])&&stick(c,s.p[o])&&find(g.begin(),g.end(),o)==g.end())g.push_back(o);}
    // glue sticking works both ways round only from the glue side (as in the game)
    int n=step(a,d); if(n<0)return{};
    if(s.f[n]>=0&&!rider(c))return{};
    if(n==s.pl&&!walking){ if(s.facing==d||s.facing==-1)s.quirk=true; return{}; }
    if(s.p[n]!=E0&&find(g.begin(),g.end(),n)==g.end())g.push_back(n);
  }
  return g;
}
void zoom(S&s,int c,int d){ while(true){int n=step(c,d);if(n<0||n==s.pl||s.p[n]!=E0||s.f[n]>=0)break; s.p[n]=s.p[c];s.p[c]=E0;c=n;} }
void mv(S&s,const vector<int>&g,int d){
  vector<u8> c;for(int a:g){c.push_back(s.p[a]);s.p[a]=E0;}
  for(size_t i=0;i<g.size();i++)s.p[step(g[i],d)]=c[i];
  for(size_t i=0;i<g.size();i++)if(c[i]==TEL&&s.p[step(g[i],d)]==TEL)zoom(s,step(g[i],d),d);
}
// returns 0 nothing, 1 walked, 2 pushed
int walk(S&s,int d,vector<int>*moved=0){
  int t=step(s.pl,d); s.facing=d; if(t<0)return 0;
  if(running(s,s.pl)&&s.f[s.pl]==(d^1))return 0;
  if(running(s,t)&&s.f[t]==(d^1))return 0;
  int r=1; bool up=s.f[s.pl]>=0;
  if(s.p[t]!=E0&&s.p[t]!=PRI){ auto g=group(s,t,d,true); if(g.empty())return 0; mv(s,g,d); if(moved)*moved=g; r=2; up=true; }
  if(r==2)upd(s); // the game looks at the belts before Nano's new cell counts
  s.pl=t; if(up)upd(s); if(isbeltblk(s.p[t])||s.p[t]==TOG)s.quirk=true; return r;
}
bool won(const S&s){return s.p[s.pl]==PRI;}
void press(S&s){
  bool col=false; for(int i=0;i<N;i++){if(s.p[i]==RED){s.p[i]=BLU;col=true;}else if(s.p[i]==BLU){s.p[i]=RED;col=true;}} if(col)upd(s);
  vector<int> R; for(int i=0;i<N;i++)if(running(s,i)&&(rider(s.p[i])||s.pl==i))R.push_back(i);
  if(R.empty())return;
  vector<char> m(N,0); bool prog=true;
  while(prog){prog=false; for(int i:R){ if(m[i])continue; bool isp=s.pl==i&&!rider(s.p[i]); int d=s.f[i],t=step(i,d); if(t<0||t==s.pl)continue;
    if(isp){ if(s.p[t]!=PRI&&s.p[t]!=E0)continue; s.pl=t; }
    else{ if(s.p[t]!=E0){
        u8 c=s.p[i];
        if(isjun(c)||c==SML){
          if(s.p[t]==TEL){int b=step(t,d); if(b>=0&&s.p[b]==E0&&s.f[b]<0&&b!=s.pl){s.p[b]=TEL;s.p[t]=E0;zoom(s,b,d);s.p[t]=c;s.p[i]=E0;m[i]=1;prog=true;}}
          else if(!running(s,t)){auto g=group(s,t,d,false); if(!g.empty()){mv(s,g,d); if(s.p[t]==E0){s.p[t]=c;s.p[i]=E0;m[i]=1;prog=true;}}}
        }
        continue; }
      s.p[t]=s.p[i];s.p[i]=E0; }
    m[i]=1;prog=true; }}
  vector<char> stuck(N,0); for(int i:R)if(!m[i])stuck[i]=1;
  for(int a:R){ if(!stuck[a]||m[a])continue; vector<int> ring{a}; int cur=a;bool closed=false;
    while(true){int t=step(cur,s.f[cur]); if(t<0)break; if(t==a){closed=ring.size()>=3;break;} if(!stuck[t]||m[t]||find(ring.begin(),ring.end(),t)!=ring.end()||s.f[t]<0)break; ring.push_back(t);cur=t;}
    if(closed){ vector<u8> c;int np=s.pl; for(int r:ring){c.push_back(s.p[r]);s.p[r]=E0;} for(size_t k=0;k<ring.size();k++){int t=step(ring[k],s.f[ring[k]]); if(s.pl==ring[k]&&c[k]==E0)np=t; else s.p[t]=c[k];} s.pl=np; for(int r:ring)m[r]=1; }
  }
  upd(s);
}
struct L{string id,name;vector<string> rows;vector<array<int,3>> under;};
S load(const L&l){ H=l.rows.size();W=0;for(auto&r:l.rows)W=max(W,(int)r.size());N=W*H; S s;s.p.assign(N,E0);s.f.assign(N,-1);s.pl=-1;
  for(int y=0;y<H;y++)for(int x=0;x<(int)l.rows[y].size();x++){char c=l.rows[y][x];if(c=='#')c='k'; if(c=='f'){s.f[y*W+x]=F_TOG;continue;}if(c=='@')s.pl=y*W+x;else{size_t q=PCH.find(c);if(q==string::npos){fprintf(stderr,"bad char %c\n",c);exit(1);}if(isbeltblk(q))s.f[y*W+x]=q-B_R;else s.p[y*W+x]=q;}}
  for(auto&u:l.under)s.f[u[1]*W+u[0]]=u[2];
  if(s.pl<0){fprintf(stderr,"%s: no player\n",l.id.c_str());exit(1);} upd(s);return s;}
void show(const S&s,const char*ind="    "){for(int y=0;y<H;y++){printf("%s",ind);for(int x=0;x<W;x++){int i=y*W+x;char c=PCH[s.p[i]];if(isbeltblk(s.p[i]))c="}{!~"[s.p[i]-B_R];if(s.p[i]==E0&&s.f[i]>=0)c=s.f[i]==F_TOG?'f':PCH[B_R+s.f[i]];if(i==s.pl)c='@';putchar(c);}putchar('\n');}}
string key(const S&s){string k(N+2,0);for(int i=0;i<N;i++)k[i]=s.p[i]|((s.f[i]+1)<<5);k[N]=s.pl&255;k[N+1]=s.pl>>8;return k;}
S unkey(const string&k){S s;s.p.resize(N);s.f.resize(N);for(int i=0;i<N;i++){s.p[i]=k[i]&31;s.f[i]=((u8)k[i]>>5)-1;}s.pl=(u8)k[N]|((u8)k[N+1]<<8);upd(s);return s;}
u64 mix(u64 x){x+=0x9e3779b97f4a7c15ULL;x=(x^(x>>30))*0xbf58476d1ce4e5b9ULL;x=(x^(x>>27))*0x94d049bb133111ebULL;return x^(x>>31);}
struct Res{int cost=-1;size_t states=0;bool big=false;size_t sets=0;string path;int quirks=0;int alt=-1;vector<string> dbg;};
// cost = pushes + E presses (walking is free). Counts distinct sets of pushes.
Res solve(const S&s0,size_t cap,bool count){
  Res r; unordered_map<string,int> id; vector<string> K;vector<int> cost,par;vector<char> pm; vector<set<u64>> sets;
  auto add=[&](const string&k,int c,int p,char m){auto it=id.find(k);if(it!=id.end())return make_pair(it->second,false);int n=K.size();id[k]=n;K.push_back(k);cost.push_back(c);par.push_back(p);pm.push_back(m);sets.emplace_back();return make_pair(n,true);};
  add(key(s0),0,-1,0);sets[0].insert(0); vector<int> layer{0}; int c=0; set<u64> fin;int win=-1; const char*NM="RLDU";
  while(layer.size()&&win<0){
    // walking closure in this layer
    vector<vector<pair<int,u64>>> ev; vector<pair<int,int>> we; vector<array<u64,2>> pe; vector<char> pmv;
    vector<pair<int,string>> next; vector<pair<int,pair<char,u64>>> nm; vector<int> wins;
    for(size_t q=0;q<layer.size();q++){int u=layer[q];S s=unkey(K[u]);
      for(int a=0;a<5;a++){S t=s;int k;u64 h;
        if(a==4){t.facing=-1;press(t);if(t.quirk)r.quirks++;string kk=key(t);if(kk==K[u])continue; h=mix(777); if(won(t)){auto z=add(kk,c+1,u,'E');for(auto x:sets[u])fin.insert(x+h);(void)z; } next.push_back({u,kk});nm.push_back({won(t),{'E',h}});continue;}
        vector<int> g;k=walk(t,a,&g);if(!k)continue;
        if(t.quirk)r.quirks++; if(k==1){ string kk=key(t); auto z=add(kk,c,u,NM[a]); if(won(t)){ if(win<0)win=z.first; wins.push_back(z.first);} if(z.second){layer.push_back(z.first);} we.push_back({u,z.first}); }
        else { int fr=step(s.pl,a); h=mix(fr*4+a+1000+(u64)s.p[fr]*100000); next.push_back({u,key(t)}); nm.push_back({0,{NM[a],h}});} }
      if(K.size()>cap){r.big=true;r.states=K.size();return r;}
    }
    if(count){ // propagate sets over free walks to a fixpoint
      bool ch=true;while(ch){ch=false;for(auto&e:we){ if(cost[e.second]!=c)continue; if(sets[e.second].size()>300)continue; size_t b=sets[e.second].size(); if(&sets[e.first]!=&sets[e.second])sets[e.second].insert(sets[e.first].begin(),sets[e.first].end()); if(sets[e.second].size()!=b)ch=true;}}
    }
    if(win>=0){ set<u64> all;for(int w:wins)all.insert(sets[w].begin(),sets[w].end()); r.sets=all.size(); break; }
    vector<int> nl; 
    for(size_t i=0;i<next.size();i++){auto z=add(next[i].second,c+1,next[i].first,nm[i].second.first); if(z.second)nl.push_back(z.first); if(cost[z.first]==c+1&&count&&sets[z.first].size()<=300)for(u64 x:sets[next[i].first])sets[z.first].insert(x+nm[i].second.second);}
    // Riding onto the prism wins too
    vector<int> w2; for(int v:nl){ S t=unkey(K[v]); if(won(t))w2.push_back(v); }
    if(w2.size()){ win=w2[0]; c++; set<u64> all;for(int w:w2)all.insert(sets[w].begin(),sets[w].end()); r.sets=all.size(); 
      // walking wins at the same cost are counted by the caller only roughly
      break; }
    if(!count)for(int u:layer)set<u64>().swap(sets[u]);
    else for(int u:layer)set<u64>().swap(sets[u]);
    layer=nl;c++;
  }
  r.states=K.size(); if(win<0)return r; r.cost=c; for(int u=win;par[u]>=0;u=par[u])r.path+=pm[u]; reverse(r.path.begin(),r.path.end()); return r;
}
vector<L> readset(istream&in){vector<L> v;string l;while(getline(in,l)){while(l.size()&&(l.back()==' '||l.back()=='\r'))l.pop_back(); if(l.empty()||l[0]=='|')continue; if(l.rfind("= ",0)==0){L x;stringstream ss(l.substr(2));ss>>x.id;getline(ss,x.name);if(x.name.size())x.name=x.name.substr(1);v.push_back(x);} else if(l[0]=='&'){stringstream ss(l.substr(1));int a,b;char c;ss>>a>>b>>c;v.back().under.push_back({a,b,c=='f'?F_TOG:(int)PCH.find(c)-B_R});} else v.back().rows.push_back(l);}return v;}
int main(int ac,char**av){
  string mode=av[1];
  if(mode=="trace"){ // "= id", rows, "! moves"
    vector<L> v;string all,l,mv_;stringstream buf;vector<string> mvs;while(getline(cin,l)){if(l[0]=='!')mvs.push_back(l.substr(1));else buf<<l<<"\n";}
    v=readset(buf);for(size_t i=0;i<v.size();i++){S s=load(v[i]);printf("%s",v[i].id.c_str());printf(" %s\n",[&]{string k=key(s),o;char b[4];for(char c:k){sprintf(b,"%02x",(u8)c);o+=b;}return o;}().c_str());
      for(char c:mvs[i]){ if(won(s))break; s.quirk=false; if(c=='E')press(s);else walk(s,(int)string("RLDU").find(c)); if(s.quirk&&c=='E'){puts("Q");break;} string k=key(s),o;char b[4];for(char q:k){sprintf(b,"%02x",(u8)q);o+=b;}printf("%s\n",o.c_str());}}
    return 0;}
  ifstream f(av[2]);auto v=readset(f);set<string> want;bool sh=false,quick=false;size_t cap=3000000;
  for(int i=3;i<ac;i++){string a=av[i];if(a=="--show")sh=true;else if(a=="--quick")quick=true;else if(a=="--cap")cap=atol(av[++i]);else want.insert(a);}
  for(auto&l:v){ if(want.size()&&!want.count(l.id))continue; S s=load(l);auto r=solve(s,cap,true);
    printf("== %s %s (%dx%d): ",l.id.c_str(),l.name.c_str(),W,H); if(r.big){printf("TOO BIG (%zu)\n",r.states);continue;} if(r.cost<0){printf("NO SOLUTION (%zu states)\n",r.states);show(s);continue;}
    int e=count(r.path.begin(),r.path.end(),'E'); printf("%d actions (%d E), %zu steps, %zu push sets, %zu states, quirk %d\n   %s\n",r.cost,e,r.path.size(),r.sets,r.states,r.quirks,r.path.c_str());
    if(sh){S t=s;show(t);char lastc=0;for(size_t i=0;i<r.path.size();i++){char c=r.path[i];bool ev;if(c=='E'){press(t);ev=true;}else{int k=walk(t,string("RLDU").find(c));ev=k==2||won(t);} if(ev){printf("   %c\n",c);show(t);}(void)lastc;}}
    if(quick)continue;
    // ablations: each piece group swapped for something without its power
    string loose;bool ok=true; vector<char> seen(N,0);
    S s1=load(l);
    // a helper (glue, teleport, small) must be needed; an obstacle (power, wires,
    // belts) may make it easier when swapped, but a swap that changes nothing means it's idle
    auto test=[&](const string&nm,S t,bool helper){upd(t);auto q=solve(t,cap,false); if(q.big||(q.cost>=0&&(helper||q.cost>=r.cost))){ok=false;printf("   ! still solvable (%d%s) with %s: %s\n",q.cost,q.big?" big":"",nm.c_str(),q.path.c_str());}};
    vector<char> moved(N,0); // pieces that take part
    {S t=s;vector<int> ids(N);iota(ids.begin(),ids.end(),0);}
    for(int i=0;i<N;i++){u8 c=s1.p[i];bool belt=onbelt(s1,i)||isbeltblk(c);char nm[80];
      if(!belt&&!seen[i]&&(c==GRY||c==SLM||c==TEL||c==POW||c==SML||c==RED||c==BLU)){
        vector<int> cells{i};seen[i]=1; if(glue(c)||c==RED||c==BLU)for(size_t k=0;k<cells.size();k++)for(int d=0;d<4;d++){int n=step(cells[k],d);if(n>=0&&!seen[n]&&s1.p[n]==c){seen[n]=1;cells.push_back(n);}}
        for(u8 to:{(u8)BOX,(u8)BLK}){ S t=s1;for(int x:cells)t.p[x]=to; sprintf(nm,"%c at %d,%d as %s",PCH[c],i%W,i/W,to==BOX?"box":to==BLK?"black":"nothing"); test(nm,t,glue(c)||c==TEL||c==SML);} }
    }
    fill(seen.begin(),seen.end(),0);
    for(int i=0;i<N;i++){auto b=[&](int x){return onbelt(s1,x)||isbeltblk(s1.p[x]);}; if(!b(i)||seen[i])continue; vector<int> cells{i};seen[i]=1;for(size_t k=0;k<cells.size();k++)for(int d=0;d<4;d++){int n=step(cells[k],d);if(n>=0&&!seen[n]&&b(n)){seen[n]=1;cells.push_back(n);}}
      char nm[80];for(u8 to:{(u8)BOX}){S t=s1;for(int x:cells){t.f[x]=-1;if(t.p[x]==E0||isbeltblk(t.p[x]))t.p[x]=x==t.pl?E0:to;} sprintf(nm,"belts from %d,%d as %s",i%W,i/W,to==BOX?"box":"nothing");test(nm,t,false);} }
    for(int i=0;i<N;i++)if(s1.p[i]==BLK&&!s1.bed[i]){ // loose black: does it matter
      S t=s1;t.p[i]=E0; auto q=solve(t,cap,false); if(q.cost>=0&&q.cost==r.cost)loose+=" "+to_string(i%W)+","+to_string(i/W);}
    if(loose.size())printf("   ? loose black that changes nothing:%s\n",loose.c_str());
    printf(ok&&r.sets==1?"   ALL GOOD\n":ok?"   pieces good, %zu ways\n":"   NOT YET\n",r.sets);
  }
}
