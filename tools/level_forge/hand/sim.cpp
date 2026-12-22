// Fast solver + quality checks for hand-made levels: maps 1-5 (everything but
// the misc blocks). A copy of scripts/level_state.gd,
// function by function; crosscheck.py proves it. Build: g++ -O2 -std=c++17 -o sim sim.cpp
//   sim check <set.txt> [id ...] [--show] [--quick] [--cap N]
//   sim trace   (stdin: level + moves; prints the board after every move)
// Level: "= id Name", rows, then optional "& x y >" (a belt / toggle under the piece there).
// @ Nano (any number: they all take every step together)
// k black  J junction  g grey  s slime  t teleport  P power  o small  * prism  @ Nano
// > < v ^ belts   r b red / blue   1 2 red / blue junction   f toggle (off)
// R L D U piston facing right / left / down / up   X null   K kill   W wild junction
// B Blinker   S Switch   I Index
// # black (same as k)   n plain box (tests only)
#include <bits/stdc++.h>
using namespace std;
typedef unsigned char u8; typedef signed char i8; typedef unsigned long long u64;
// block codes as in the game (c), holds (h), pistons (p) and heads (hd): direction, floor (f)
enum {NO=-1,OFF=0,RED=1,BLU=2,POW=7,BLK=8,NUL=9,KIL=10,BLI=11,SML=12,TEL=13,SWI=17,IDX=18,SLM=19,BLT=40,TOG=44,BOX=60};
enum {WILD=100,PRISM=101}; const int F_TOG=5; // several Nanos: s.pls; one in a push group is the token pt(k)
inline int pt(int k){return -2-k;} inline bool isp_(int a){return a<=-2;}
const int DX[4]={1,-1,0,0},DY[4]={0,0,1,-1};
const string PCH=".kJgstPo*n><v^rb12FXKWRLDU]}{~+BSI"; // display + key code of each piece
int W,H,N;
// One value per cell, no memory allocation: copying a board has to be cheap
template<class T> struct Arr{ T v[336]; int n=0; Arr(){} Arr(const Arr&o){n=o.n;memcpy(v,o.v,n*sizeof(T));} Arr&operator=(const Arr&o){n=o.n;memcpy(v,o.v,n*sizeof(T));return *this;}
  void assign(int k,T x){n=k;for(int i=0;i<k;i++)v[i]=x;} T&operator[](int i){return v[i];} const T&operator[](int i)const{return v[i];} size_t size()const{return n;} void clear(){n=0;} bool operator==(const Arr&o)const{return n==o.n&&!memcmp(v,o.v,n*sizeof(T));} };
struct S{ Arr<i8> c,h,p,hd,f; vector<int> pls,pid; int cur=0,curat=-1; bool dead=false,quirk=false; int facing=-1;
  Arr<u8> on,frz,bed,pw,net,kon; Arr<short> id; int nid=0;
  // observers: watched sides, which power blocks they own / invert / hold on
  bool obs=false,carry=false; Arr<u8> sides,linked,inv,held;
  typedef array<int,8> Sig; struct Wt{int at,sides;Sig g[4];};
  set<pair<int,int>> bits,flips; map<int,int> touch; set<int> pulse; map<int,Wt> watch; set<int> passed; };
int pch(const S&s,int i){for(size_t k=0;k<s.pls.size();k++)if(s.pls[k]==i)return k;return -1;}
bool at(const S&s,int i){return pch(s,i)>=0;}
short NB[336][4]; // neighbour of each cell, -1 off the board (set by load0)
inline int step(int i,int d){return NB[i][d];}
void grid(){for(int i=0;i<N;i++)for(int d=0;d<4;d++){int x=i%W+DX[d],y=i/W+DY[d];NB[i][d]=(x<0||y<0||x>=W||y>=H)?-1:y*W+x;}}
bool glue(int c){return c==OFF||c==SLM;}
bool beltblk(int c){return c>=BLT&&c<BLT+4;}
bool colr(int c){return c==RED||c==BLU;}
bool sens(int c){return c==BLI||c==SWI||c==IDX;}
bool lampy(int c){return c==POW||c==NUL||sens(c);} // observers stick and burn like power blocks
bool occ(const S&s,int i){return s.c[i]!=NO||s.h[i]!=NO||s.p[i]!=NO||s.hd[i]!=NO;}
bool ext(const S&s,int b){int q=step(b,s.p[b]);return q>=0&&s.hd[q]==s.p[b];}
int anchor(const S&s,int i){return s.hd[i]!=NO?step(i,s.hd[i]^1):occ(s,i)?i:NO;}
bool offt(const S&s,int i){return s.f[i]==F_TOG;}
bool offree(const S&s,int i){return offt(s,i)&&!occ(s,i)&&!at(s,i);}
bool togp(const S&s,int a){return a>=0&&(s.c[a]==TOG||offree(s,a));}
int panchor(const S&s,int i){int o=anchor(s,i);return o==NO&&offree(s,i)?i:o;}
bool isbelt(const S&s,int i){return s.f[i]>=0&&s.f[i]<4;}
bool running(const S&s,int i){return isbelt(s,i)&&s.on[i]&&!s.frz[i];}
bool item(const S&s,int a){return s.c[a]==SML||s.h[a]==PRISM;}
bool rider(const S&s,int a){return !isp_(a)&&(s.c[a]==SML||s.h[a]!=NO);} // (a piston can't shove Nano onto a belt)
bool lets(const S&s,int a,int to){return s.f[to]==NO||rider(s,a);}
bool live(const S&s,int i){return s.c[i]==KIL&&s.kon[i];}
void wipe(S&s,int a){s.c[a]=s.h[a]=s.p[a]=NO;s.id[a]=NO;}
void burn(S&s,int a){if(s.p[a]!=NO&&ext(s,a))s.hd[step(a,s.p[a])]=NO;wipe(s,a);}
void upd(S&s);
bool works(const S&s,int i){return s.c[i]==POW&&(!s.obs||!s.linked[i]||((s.inv[i]!=s.held[i])!=(s.pulse.count(s.id[i])>0)));}
void pops(S&s){ bool any=false;for(int k=(int)s.pls.size()-1;k>=0;k--){int q=s.pls[k];if(live(s,q)){s.pls.erase(s.pls.begin()+k);s.pid.erase(s.pid.begin()+k);burn(s,q);any=true;}} if(any)upd(s); if(s.pls.empty())s.dead=true; }
static thread_local vector<int> st;
void belts(S&s){
  s.on.assign(N,0);s.frz.assign(N,0); static thread_local vector<int> dir;dir.assign(N,-1);bool any=false;
  for(int i=0;i<N;i++){if(isbelt(s,i)){dir[i]=s.f[i];any=true;}else if(beltblk(s.c[i])){dir[i]=s.c[i]-BLT;any=true;}}
  if(!any)return; st.clear();
  for(int i=0;i<N;i++)if(dir[i]>=0)for(int d=0;d<4;d++){if((d>>1)==(dir[i]>>1))continue;int n=step(i,d);if(n>=0&&works(s,n)){s.on[i]=1;st.push_back(i);break;}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&dir[n]>=0&&!s.on[n]){s.on[n]=1;st.push_back(n);}}}
  for(int i=0;i<N;i++)if(dir[i]>=0){ if(s.on[i]&&beltblk(s.c[i])){s.f[i]=dir[i];s.c[i]=NO;s.id[i]=NO;} else if(!s.on[i]&&isbelt(s,i)&&!occ(s,i)&&!at(s,i)){s.c[i]=BLT+dir[i];s.id[i]=s.nid++;s.f[i]=NO;} }
  static thread_local vector<char> seen;seen.assign(N,0);
  for(int i=0;i<N;i++){if(!s.on[i]||seen[i]||!isbelt(s,i))continue; vector<int> ch{i};seen[i]=1;bool nul=false;
    for(size_t k=0;k<ch.size();k++)for(int d=0;d<4;d++){int n=step(ch[k],d);if(n<0)continue;if(s.c[n]==NUL)nul=true;if(s.on[n]&&!seen[n]&&isbelt(s,n)){seen[n]=1;ch.push_back(n);}}
    if(nul)for(int j:ch)s.frz[j]=1;}
}
void toggles(S&s){
  bool any=false;for(int i=0;i<N;i++)if(s.c[i]==TOG||offt(s,i)){any=true;break;} if(!any)return;
  static thread_local vector<char> tp;tp.assign(N,0);st.clear();
  auto car=[&](int i){return s.c[i]==TOG||offree(s,i);};
  for(int i=0;i<N;i++)if(s.net[i])for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&!tp[n]&&car(n)){tp[n]=1;st.push_back(n);}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&!tp[n]&&car(n)){tp[n]=1;st.push_back(n);}}}
  for(int i=0;i<N;i++){if(s.c[i]==TOG&&!tp[i]){s.c[i]=NO;s.id[i]=NO;s.f[i]=F_TOG;}else if(tp[i]&&offt(s,i)){s.c[i]=TOG;s.id[i]=s.nid++;s.f[i]=NO;}}
}
// ---- observers (Blinker, Switch, Index)
void power(S&s){
  s.pw.assign(N,0);st.clear();
  for(int i=0;i<N;i++)if(colr(s.c[i]))for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&works(s,n)){s.pw[i]=1;st.push_back(i);break;}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&!s.pw[n]&&s.c[n]==s.c[j]){s.pw[n]=1;st.push_back(n);}}}
}
bool unseen(const S&s,int i){return colr(s.c[i])&&!s.pw[i];}
bool seen_(const S&s,int i){if(i<0)return false;if(at(s,i))return true;if(unseen(s,i))return s.h[i]!=NO||s.p[i]!=NO||s.hd[i]!=NO;return occ(s,i);}
S::Sig sig(const S&s,int i){if(i<0)return{-9};bool u=unseen(s,i);return{u?NO:s.c[i],s.h[i],s.p[i],s.hd[i],s.f[i],u?NO:s.id[i],at(s,i),live(s,i)};}
bool sigocc(const S::Sig&g){return g[0]!=-9&&(g[0]!=NO||g[1]!=NO||g[2]!=NO||g[3]!=NO||g[6]);}
bool recol(const S::Sig&a,const S::Sig&b){return a[0]!=-9&&b[0]!=-9&&a[5]!=NO&&a[5]==b[5]&&a[0]!=b[0];}
int pows(const S&s,int i){int m=0;for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.c[n]==POW)m|=1<<d;}return m;}
bool gate(int m){return m==3||m==12;}
vector<int> drives(const S&s,int i,int hits){vector<int> o;int m=pows(s,i);
  if(gate(m)){int need=2;if(s.c[i]==BLI)for(int d=0;d<4;d++)if(s.sides[i]>>d&1){int n=step(i,d);if(n>=0&&s.c[n]==NUL)need=1;}
    if(__builtin_popcount(hits)>=need)for(int d=0;d<4;d++)if(m>>d&1)o.push_back(step(i,d));return o;}
  for(int d=0;d<4;d++)if(hits>>d&1){int n=step(i,d^1);if(n>=0&&s.c[n]==POW)o.push_back(n);}return o;}
void observers(S&s){
  s.obs=false;for(int i=0;i<N;i++)if(sens(s.c[i])){s.obs=true;break;}
  if(!s.obs)return; s.sides.assign(N,0);s.linked.assign(N,0);s.inv.assign(N,0);if((int)s.pw.size()!=N)s.pw.assign(N,0);
  for(int i=0;i<N;i++)if(sens(s.c[i])){int m=pows(s,i);bool nul=false;for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.c[n]==NUL)nul=true;if(m>>d&1)s.linked[n]=1;}
    if(nul)for(int d=0;d<4;d++)if(m>>d&1){int f=step(i,d^1);if(gate(m)||!(f>=0&&s.c[f]==NUL))s.inv[step(i,d)]^=1;}
    int k=__builtin_popcount(m);if(k==1){for(int d=0;d<4;d++)if(m>>d&1)s.sides[i]=1<<(d^1);}else if(k==2||k==3)s.sides[i]=15&~m;}
  static thread_local Arr<u8> last;last.clear();
  for(int pass=0;pass<256;pass++){
    s.held.assign(N,0);
    for(int i=0;i<N;i++){ if(s.c[i]==SWI){int h=0;for(int d=0;d<4;d++)if(s.sides[i]>>d&1){pair<int,int> k{s.id[i],d};if(!seen_(s,step(i,d)))s.flips.erase(k);else if(!s.flips.count(k))h|=1<<d;}
        for(int p:drives(s,i,h))s.held[p]^=1;}
      if(s.c[i]==IDX&&s.bits.size())for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.c[n]==POW&&s.bits.count({s.id[i],s.id[n]}))s.held[n]^=1;}}
    if(pass&&s.held==last)break; last=s.held; power(s);
  }
}
void beginstep(S&s){s.watch.clear();s.passed.clear();if(!s.obs)return;
  for(int i=0;i<N;i++)if(sens(s.c[i])&&s.sides[i]){S::Wt w;w.at=i;w.sides=s.sides[i];for(int d=0;d<4;d++)if(w.sides>>d&1)w.g[d]=sig(s,step(i,d));s.watch[s.id[i]]=w;}}
void lookbefore(S&s){beginstep(s);s.carry=true;}
set<int> pulses(S&s){set<int> o;if(s.watch.empty())return o;
  for(int i=0;i<N;i++)if(s.c[i]==BLI&&s.sides[i]){auto it=s.watch.find(s.id[i]);if(it==s.watch.end()||it->second.sides!=s.sides[i])continue;auto&w=it->second;bool mvd=w.at!=i;int hits=0;
    for(int d=0;d<4;d++)if(w.sides>>d&1){int q=step(i,d);auto a=w.g[d],b=sig(s,q);if(mvd)a[4]=b[4]=0;if(a!=b||(q>=0&&s.passed.count(q)))hits|=1<<d;}
    if(hits)for(int p:drives(s,i,hits))o.insert(s.id[p]);}
  return o;}
bool edges(S&s){bool fl=false;if(s.watch.empty())return false;
  for(int i=0;i<N;i++)if(s.c[i]==IDX&&s.sides[i]){auto it=s.watch.find(s.id[i]);if(it==s.watch.end()||it->second.sides!=s.sides[i])continue;auto&w=it->second;int r=0;bool rc=false,bef=true,now=true;
    for(int d=0;d<4;d++)if(w.sides>>d&1){int q=step(i,d);bool a=sigocc(w.g[d]),b=seen_(s,q);bef&=a;now&=b;if(!a&&b)r|=1<<d;else if(recol(w.g[d],sig(s,q))){r|=1<<d;rc=true;}}
    if(gate(pows(s,i)))r=now&&(!bef||rc)?w.sides:0;
    if(r)for(int p:drives(s,i,r)){pair<int,int> k{s.id[i],s.id[p]};if(!s.bits.erase(k))s.bits.insert(k);fl=true;}}
  for(int i=0;i<N;i++)if(s.c[i]==SWI&&s.sides[i]){auto it=s.watch.find(s.id[i]);if(it==s.watch.end()||it->second.sides!=s.sides[i]||it->second.at!=i)continue;auto&w=it->second;
    for(int d=0;d<4;d++)if(w.sides>>d&1)if(recol(w.g[d],sig(s,step(i,d)))){pair<int,int> k{s.id[i],d};if(!s.flips.erase(k))s.flips.insert(k);fl=true;}}
  return fl;}
void endstep(S&s){if(!s.obs){return;}auto p=pulses(s);bool f=edges(s);if(p.empty()&&!f)return;s.pulse.insert(p.begin(),p.end());lookbefore(s);upd(s);}
void upd(S&s){
  observers(s); power(s);
  belts(s);
  s.net.assign(N,0);s.bed.assign(N,0);
  for(int i=0;i<N;i++){int h=s.h[i];if(h==NO||h==PRISM)continue;
    for(int d=0;d<4;d++){int n=step(i,d);if(n<0)continue;
      if(h!=OFF&&colr(s.c[n])&&s.pw[n]&&(h==WILD||h==s.c[n]))s.net[i]=1;
      if((h==OFF||h==WILD)&&s.c[n]==BLK&&!s.bed[n]){s.bed[n]=1;st.push_back(n);}}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&s.c[n]==BLK&&!s.bed[n]){s.bed[n]=1;st.push_back(n);}}}
  toggles(s);
  s.kon.assign(N,0);
  for(int i=0;i<N;i++)if(s.c[i]==KIL&&!s.kon[i])for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.net[n]){s.kon[i]=1;st.push_back(i);break;}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&s.c[n]==KIL&&!s.kon[n]){s.kon[n]=1;st.push_back(n);}}}
  pops(s);
}
// ---- moving
static thread_local set<int> bmov,btar,contested,into,extending; static thread_local bool bypist=false;
void noburn(){bmov.clear();btar.clear();}
bool diesk(const S&s,int a){return s.p[a]!=NO||s.h[a]==PRISM||lampy(s.c[a]);}
bool burns(const S&s,int a){return s.c[a]!=KIL&&(s.h[a]==NO||s.h[a]==PRISM);} // everything but kill blocks and junctions
bool fight(S&s,int a,int o){ // true: something burned, o isn't pushed
  if(live(s,o)&&burns(s,a)){bmov.insert(a);if(diesk(s,a))btar.insert(o);return true;}
  if(s.c[a]==KIL&&(live(s,a)||bypist)&&burns(s,o)){btar.insert(o);if(diesk(s,o))bmov.insert(a);return true;}
  return false;}
int front(const S&s,int b){int d=s.p[b],q=step(b,d);if(ext(s,b)&&q>=0)q=step(q,d);return q;}
bool stick(const S&s,int a,int b){
  if(s.h[a]==PRISM||s.h[b]==PRISM)return false;
  if(contested.size()&&(contested.count(s.id[a])||contested.count(s.id[b])))return false;
  bool ta=togp(s,a),tb=togp(s,b); if(ta||tb)return ta&&tb;
  int ca=s.c[a],cb=s.c[b];
  if(ca==KIL||cb==KIL){if(ca==cb)return true;int k=ca==KIL?a:b,o=k==a?b:a;return s.p[o]!=NO&&k==front(s,o);}
  if(glue(ca)&&glue(cb))return ca==cb;
  auto sp=[](int c){return c==SML||c==TEL||beltblk(c)||c==BOX;}; if(sp(ca)||sp(cb))return false;
  if(ca==BLK||cb==BLK)return ca==cb;
  if(lampy(ca)||lampy(cb)){int l=lampy(ca)?a:b,o=l==a?b:a;if(s.p[o]!=NO)return l==front(s,o);return glue(s.c[o]);}
  if(glue(ca)||glue(cb))return true;
  bool pa=s.p[a]!=NO,pb=s.p[b]!=NO;
  if(pa&&pb){bool x=b==front(s,a),y=a==front(s,b);return x!=y;}
  if(s.h[a]!=NO||s.h[b]!=NO){if(s.h[a]==WILD&&pb)return a==front(s,b);if(s.h[b]==WILD&&pa)return b==front(s,a);return false;}
  if(pa)return b==front(s,a); if(pb)return a==front(s,b);
  return ca==cb;}
#define HAS(g,x) (find((g).begin(),(g).end(),x)!=(g).end())
vector<int> cells(const S&s,int a){vector<int> v{a};if(s.p[a]!=NO&&ext(s,a))v.push_back(step(a,s.p[a]));return v;}
// _push_group: walking = Nano (or a belt rider) pushes; shove = a piston head pushes Nano
vector<int> group(S&s,int start,int d,bool shove,bool walking){
  noburn();bypist=false; vector<int> g{isp_(start)?start:anchor(s,start)};
  for(size_t k=0;k<g.size();k++){int a=g[k];vector<int> cs;
    if(isp_(a))cs.push_back(s.pls[-2-a]);
    else{ if(s.bed[a]||s.c[a]==TOG)return{}; if(!shove&&s.h[a]!=NO&&s.h[a]!=PRISM)return{};
      if(!shove&&glue(s.c[a]))for(int q=0;q<4;q++){int n=step(a,q);if(n<0)continue;int o=anchor(s,n);if(o!=NO&&!HAS(g,o)&&s.h[o]==NO&&stick(s,a,o))g.push_back(o);}
      cs=cells(s,a);}
    for(int c:cs){int n=step(c,d);if(n<0)return{}; if(!lets(s,a,n))return{};
      int pk=pch(s,n);bool pc=pk>=0;
      if(!shove&&pc&&!(walking&&s.facing==d&&pk==s.cur&&n==s.curat)){ if(!walking&&(s.facing==d||s.facing==-1))s.quirk=true; return{}; }
      if(shove&&pc){ if(!isp_(a)&&s.c[a]==KIL){} else if(!HAS(g,pt(pk)))g.push_back(pt(pk)); }
      int o=anchor(s,n); if(o==NO||o==a||HAS(g,o))continue;
      if(isp_(a)){if(s.c[o]!=KIL)g.push_back(o);continue;}
      if(!fight(s,a,o))g.push_back(o);}
  }
  return g;}
void hop(S&s,int a,int b){s.c[b]=s.c[a];s.h[b]=s.h[a];s.id[b]=s.id[a];s.c[a]=s.h[a]=NO;s.id[a]=NO;}
void killupd(S&s){ // _update_kill alone (holds as they were)
  s.kon.assign(N,0);st.clear();for(int i=0;i<N;i++)if(s.c[i]==KIL)for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&s.net[n]&&s.h[n]!=NO&&s.h[n]!=PRISM){s.kon[i]=1;st.push_back(i);break;}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&s.c[n]==KIL&&!s.kon[n]){s.kon[n]=1;st.push_back(n);}}} pops(s);}
void zoom(S&s,int c,int d){ while(true){int n=step(c,d);if(n<0||at(s,n))break;
    if(s.c[n]==KIL){ if(live(s,n)){burn(s,n);burn(s,c);killupd(s);return;}
      int o=n;while(o>=0&&s.c[o]==KIL&&!live(s,o))o=step(o,d); if(o<0||at(s,o)||occ(s,o)||s.f[o]!=NO)break; hop(s,c,o);s.passed.insert(o);c=o;continue;}
    if(occ(s,n)||s.f[n]!=NO)break; hop(s,c,n);s.passed.insert(n);c=n;} }
void mv(S&s,const vector<int>&g,int d){
  auto bt=btar;for(int o:bt)if(!HAS(g,o))burn(s,o);
  struct T{int a,c,h,p,id,head;bool b;int fl;};vector<T> v;
  for(int a:g){if(isp_(a))continue;T t{a,s.c[a],s.h[a],s.p[a],s.id[a],NO,bmov.count(a)>0,NO};
    if(s.p[a]!=NO&&ext(s,a))t.head=step(a,s.p[a]);
    if(s.c[a]==NO&&s.h[a]==NO&&s.p[a]==NO&&offt(s,a)){t.fl=s.f[a];s.f[a]=NO;}
    v.push_back(t);wipe(s,a);if(t.head!=NO)s.hd[t.head]=NO;}
  for(auto&t:v){if(t.b)continue;int to=step(t.a,d);into.insert(to);s.c[to]=t.c;s.h[to]=t.h;s.p[to]=t.p;s.id[to]=t.id;if(t.head!=NO)s.hd[step(t.head,d)]=t.p;if(t.fl!=NO)s.f[to]=t.fl;}
  for(int a:g)if(isp_(a))s.pls[-2-a]=step(s.pls[-2-a],d);
  for(auto&t:v)if(t.c==TEL&&!t.b){int to=step(t.a,d);if(s.c[to]==TEL)zoom(s,to,d);}
  noburn();}
// ---- pistons
vector<int> pcluster(S&s,int start,int d,int skip,bool away,bool&small){
  noburn();bypist=true;small=false; map<int,int> sp; vector<int> g{panchor(s,start)}; if(at(s,start))g.push_back(pt(pch(s,start)));
  for(size_t k=0;k<g.size();k++){int a=g[k];
    if(isp_(a)){int t=step(s.pls[-2-a],d);if(t<0)return{};int o=anchor(s,t);if(o!=NO&&o==skip)return{};if(at(s,t)){if(!HAS(g,pt(pch(s,t))))g.push_back(pt(pch(s,t)));continue;}if(o!=NO&&s.c[o]==KIL)continue;if(o!=NO&&!HAS(g,o))g.push_back(o);continue;}
    if(s.c[a]==SML)small=true; bool pl=away&&sp.count(a);
    if(s.bed[a]&&!(pl&&sp[a]==1))return{};
    for(int c:cells(s,a)){
      if(!pl)for(int q=0;q<4;q++){int n=step(c,q);if(n<0)continue;if(togp(s,a)&&offt(s,n)&&!offree(s,n))return{};int o=panchor(s,n);if(o==NO||o==skip||HAS(g,o)||!stick(s,a,o))continue;g.push_back(o);}
      int n=step(c,d);if(n<0)return{}; bool onto=lets(s,a,n); if(!onto&&!offree(s,n))return{};
      bool offa=s.c[a]==NO&&togp(s,a);
      if(at(s,n)&&!offa&&s.c[a]!=KIL&&!HAS(g,pt(pch(s,n))))g.push_back(pt(pch(s,n)));
      int o=onto?anchor(s,n):n; if(offa&&o!=NO&&(rider(s,o)||s.h[o]!=NO))continue;
      if(o==skip)return{}; if(o==NO||HAS(g,o))continue;
      if(!fight(s,a,o)){g.push_back(o);if(s.c[a]==SML)sp[o]=1;else if(pl)sp[o]=2;}
    }}
  for(int a:g)if(!isp_(a)&&s.p[a]==(d^1)&&extending.count(a))return{};
  return g;}
bool active(const S&s,int b){int q=step(b,s.p[b]^1);return q>=0&&s.net[q];}
bool tick(S&s){
  vector<pair<int,bool>> plan;extending.clear();contested.clear();into.clear();
  for(int i=0;i<N;i++)if(s.p[i]!=NO){bool on=active(s,i);plan.push_back({i,on});if(on&&!ext(s,i))extending.insert(i);}
  if(plan.empty())return false;
  auto acts=[&](int a){for(auto&q:plan)if(q.first==a)return q.second!=ext(s,a);return false;};
  {map<int,int> seen;for(auto&q:plan){int b=q.first,d=s.p[b];bool e=ext(s,b);vector<int> g;int st0=NO;bool ahead=false;
      if(q.second&&!e){int f=step(b,d);if(f>=0&&occ(s,f)&&s.f[f]==NO){st0=f;ahead=true;}}
      else if(e&&!q.second){int f=step(step(b,d),d);if(f>=0&&occ(s,f))st0=f;}
      if(st0==NO)continue; g.push_back(anchor(s,st0));
      for(size_t k=0;k<g.size();k++){int a=g[k];for(int c:cells(s,a))for(int z=0;z<4;z++){int n=step(c,z);if(n<0)continue;int o=panchor(s,n);if(o==NO||o==b||HAS(g,o))continue;if(stick(s,a,o)||(ahead&&z==d))g.push_back(o);}}
      set<int> mine;for(int a:g){if(a==b||(s.p[a]!=NO&&acts(a)))continue;mine.insert(s.id[a]);} for(int e2:mine)seen[e2]++;}
    for(auto&q:seen)if(q.second>=2)contested.insert(q.first);}
  bool ch=false;
  for(auto&q:plan){int b=q.first;if(s.p[b]==NO||into.count(b))continue;int d=s.p[b];bool e=ext(s,b);
    if(q.second&&!e){int f=step(b,d);if(f<0)continue;if(s.f[f]!=NO&&!offree(s,f))continue;bool sm=false;
      if(offree(s,f)){auto g=pcluster(s,f,d,b,false,sm);if(g.empty())continue;mv(s,g,d);}
      else if(at(s,f)&&!occ(s,f)){auto g=group(s,pt(pch(s,f)),d,true,false);if(g.empty()||HAS(g,b))continue;mv(s,g,d);}
      else if(occ(s,f)){auto g=pcluster(s,f,d,b,false,sm);if(g.empty()&&sm)g=pcluster(s,f,d,b,true,sm);if(g.empty())continue;mv(s,g,d);}
      s.hd[f]=d;ch=true;}
    else if(e&&!q.second){int hd=step(b,d);s.hd[hd]=NO;int f=step(hd,d);
      if(f>=0&&occ(s,f)&&s.c[anchor(s,f)]!=TOG){
        auto can=[&](vector<int>&g){vector<int> g0=g;for(int a:g0)if(!isp_(a))for(int c:cells(s,a)){int to=step(c,d^1);if(to<0)return false;if(to==hd)continue;
            if(!lets(s,a,to)&&!HAS(g,to))return false;
            if(at(s,to)&&s.c[a]!=KIL)return false;
            int o=anchor(s,to);if(o!=NO&&(o==b||!HAS(g,o))){if(o!=b&&fight(s,a,o))continue;return false;}}return true;};
        noburn();bypist=true;vector<int> g{anchor(s,f)};bool bad=false;
        for(size_t k=0;k<g.size()&&!bad;k++){int a=g[k];if(s.bed[a]){bad=true;break;}for(int c:cells(s,a))for(int z=0;z<4;z++){int n=step(c,z);if(n<0)continue;if(togp(s,a)&&offt(s,n)&&!offree(s,n))bad=true;int o=panchor(s,n);if(o!=NO&&o!=b&&!HAS(g,o)&&stick(s,a,o))g.push_back(o);}}
        if(!bad&&can(g))mv(s,g,d^1);
        else{int a=anchor(s,f);if(colr(s.c[a])&&!contested.count(s.id[a])){vector<int> o{a};if(can(o))mv(s,o,d^1);}}}
      ch=true;}
  }
  extending.clear();contested.clear();return ch;}
bool round_(S&s){ if(!s.carry)beginstep(s); s.carry=false; bool ch=tick(s); if(!s.obs&&s.pulse.empty()){if(ch)upd(s);return ch;}
  bool had=s.pulse.size()>0; s.pulse=pulses(s); bool f=edges(s); if(ch||had||f||s.pulse.size()){lookbefore(s);upd(s);return true;} return false;}
void settle(S&s){for(int r=0;r<64;r++)if(!round_(s))return; s.quirk=true;}
// returns 0 nothing, 1 walked, 2 pushed. Every Nano takes the step, the front-most first.
int walk1(S&s,int k,int d,vector<int>*moved){ // one Nano's step; s.pls[k] is set at the end, as in the game
  int from=s.pls[k],t=step(from,d); s.cur=k;s.curat=from; if(t<0||at(s,t))return 0;
  if(running(s,from)&&s.f[from]==(d^1))return 0; if(running(s,t)&&s.f[t]==(d^1))return 0;
  int r=1,id=s.pid[k];
  if(s.h[t]==PRISM||s.c[t]==KIL){}
  else{ bool left=offt(s,from); if(occ(s,t)){auto g=group(s,t,d,false,true);if(g.empty())return 0;mv(s,g,d);if(moved)moved->insert(moved->end(),g.begin(),g.end());r=2;}
    if(r==2||left)upd(s); } // the game looks at the board before Nano's new cell counts
  for(size_t q=0;q<s.pid.size();q++)if(s.pid[q]==id){s.pls[q]=t;if(beltblk(s.c[t])||s.c[t]==TOG)s.quirk=true;}
  return r;}
int walk(S&s,int d,vector<int>*moved=0){
  if(s.dead)return 0; if(!s.carry)beginstep(s); s.carry=false; s.facing=d;
  vector<int> o(s.pls.size());for(size_t k=0;k<o.size();k++)o[k]=k;auto pr=[&](int k){int c=s.pls[k];return c%W*DX[d]+c/W*DY[d];};
  stable_sort(o.begin(),o.end(),[&](int a,int b){return pr(a)>pr(b);}); vector<int> ids;for(int k:o)ids.push_back(s.pid[k]);
  int r=0;for(int id:ids){int k=-1;for(size_t q=0;q<s.pid.size();q++)if(s.pid[q]==id)k=q;if(k>=0)r=max(r,walk1(s,k,d,moved));}
  if(!r)return 0; upd(s);pops(s); for(int q:s.pls)if(beltblk(s.c[q])||s.c[q]==TOG)s.quirk=true; endstep(s);settle(s);pops(s);return r;}
bool won(const S&s){if(!s.dead)for(int q:s.pls)if(s.h[q]==PRISM)return true;return false;}
void press(S&s){ if(s.dead)return; if(!s.carry)beginstep(s); s.carry=false;
  static thread_local vector<char> fz;fz.assign(N,0);st.clear();
  for(int i=0;i<N;i++)if(s.c[i]==NUL)for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&colr(s.c[n])&&!fz[n]){fz[n]=1;st.push_back(n);}}
  while(st.size()){int j=st.back();st.pop_back();for(int d=0;d<4;d++){int n=step(j,d);if(n>=0&&s.c[n]==s.c[j]&&!fz[n]){fz[n]=1;st.push_back(n);}}}
  for(int i=0;i<N;i++)if(colr(s.c[i])&&!fz[i])s.c[i]=3-s.c[i];
  upd(s); bool any=false; vector<int> R;
  for(auto it=s.touch.begin();it!=s.touch.end();){int at=NO;for(int i=0;i<N;i++)if(s.id[i]==it->first&&s.c[i]!=NO)at=i;bool ok=false;if(at>=0)for(int d=0;d<4;d++){int n=step(at,d);if(n>=0&&s.id[n]==it->second)ok=true;}if(ok)++it;else it=s.touch.erase(it);}
  for(int i=0;i<N;i++)if(running(s,i)){any=true;if(item(s,i)||s.h[i]!=NO||at(s,i))R.push_back(i);}
  if(!any){endstep(s);settle(s);return;}
  vector<char> m(N,0);bool prog=true;
  while(prog){prog=false;for(int i:R){if(m[i])continue;bool isp=at(s,i)&&!item(s,i)&&s.h[i]==NO;int d=s.f[i],t=step(i,d);if(t<0||at(s,t))continue;
    if(isp){if(s.h[t]==PRISM||!occ(s,t)||s.c[t]==KIL)s.pls[pch(s,i)]=t;else continue;}
    else{ if(occ(s,t)){
        auto tel=[&]{int b=step(t,d);if(b>=0&&!occ(s,b)&&s.f[b]==NO&&!at(s,b)){hop(s,t,b);zoom(s,b,d);hop(s,i,t);m[i]=1;prog=true;}};
        if(s.h[i]!=NO&&s.h[i]!=PRISM){ if(s.c[t]==TEL)tel(); else if(!running(s,t)){auto g=group(s,t,d,false,false);if(g.size()){mv(s,g,d);if(!occ(s,t)){hop(s,i,t);m[i]=1;prog=true;}}} continue; }
        if(s.c[i]==SML&&s.c[t]!=KIL&&s.c[t]!=TEL&&!running(s,t)){auto g=group(s,t,d,false,false);if(g.size()){mv(s,g,d);if(!occ(s,t)){hop(s,i,t);m[i]=1;prog=true;continue;}}}
        if(s.c[i]==SML){if(s.c[t]==KIL&&live(s,t)){burn(s,t);burn(s,i);m[i]=1;prog=true;}else if(s.c[t]==TEL)tel();
          else if(s.c[t]==BLI){auto q=s.touch.find(s.id[i]);if(q==s.touch.end()||q->second!=s.id[t]){s.touch[s.id[i]]=s.id[t];for(int p:drives(s,t,1<<(d^1)))s.pulse.insert(s.id[p]);}}}
        continue; }
      hop(s,i,t);s.touch.erase(s.id[t]); }
    m[i]=1;prog=true; }}
  vector<char> stuck(N,0);for(int i:R)if(!m[i])stuck[i]=1;
  for(int a:R){if(!stuck[a]||m[a])continue;vector<int> ring{a};int cur=a;bool closed=false;
    while(true){int t=step(cur,s.f[cur]);if(t<0)break;if(t==a){closed=ring.size()>=3;break;}if(!stuck[t]||m[t]||HAS(ring,t)||!isbelt(s,t))break;ring.push_back(t);cur=t;}
    if(closed){vector<array<int,4>> v;auto np=s.pls;for(int r:ring){int isp=s.c[r]==NO&&s.h[r]==NO?pch(s,r)+1:0;v.push_back({s.c[r],s.h[r],isp,s.id[r]});s.c[r]=s.h[r]=NO;s.id[r]=NO;}
      for(size_t k=0;k<ring.size();k++){int t=step(ring[k],s.f[ring[k]]);if(v[k][2])np[v[k][2]-1]=t;else{s.c[t]=v[k][0];s.h[t]=v[k][1];s.id[t]=v[k][3];}} s.pls=np;for(int r:ring)m[r]=1;}
  }
  upd(s);endstep(s);settle(s);pops(s);
}
// ---- one byte per cell: what's there * 6 + the floor
int code(const S&s,int i){ if(s.hd[i]!=NO)return 30; if(s.p[i]!=NO)return 22+s.p[i]+(ext(s,i)?4:0);
  switch(s.h[i]){case OFF:return 2;case RED:return 16;case BLU:return 17;case WILD:return 21;case PRISM:return 8;}
  int c=s.c[i];if(beltblk(c))return 10+c-BLT;
  switch(c){case BLK:return 1;case OFF:return 3;case SLM:return 4;case TEL:return 5;case POW:return 6;case SML:return 7;case BOX:return 9;case RED:return 14;case BLU:return 15;case TOG:return 18;case NUL:return 19;case KIL:return 20;case BLI:return 31;case SWI:return 32;case IDX:return 33;}return 0;}
void place(S&s,int i,int q){ switch(q){case 1:s.c[i]=BLK;break;case 2:s.h[i]=OFF;break;case 3:s.c[i]=OFF;break;case 4:s.c[i]=SLM;break;case 5:s.c[i]=TEL;break;case 6:s.c[i]=POW;break;case 7:s.c[i]=SML;break;case 8:s.h[i]=PRISM;break;case 9:s.c[i]=BOX;break;
    case 14:s.c[i]=RED;break;case 15:s.c[i]=BLU;break;case 16:s.h[i]=RED;break;case 17:s.h[i]=BLU;break;case 18:s.c[i]=TOG;break;case 19:s.c[i]=NUL;break;case 20:s.c[i]=KIL;break;case 21:s.h[i]=WILD;break;case 31:s.c[i]=BLI;break;case 32:s.c[i]=SWI;break;case 33:s.c[i]=IDX;break;}
  s.id[i]=i;s.nid=N;
  if(q>=10&&q<14)s.c[i]=BLT+q-10; if(q>=22&&q<30){int d=(q-22)&3;s.p[i]=d;if(q>=26)s.hd[step(i,d)]=d;} }
void blank(S&s){s.c.assign(N,NO);s.h=s.p=s.hd=s.f=s.c;s.on.assign(N,0);s.frz=s.bed=s.pw=s.net=s.kon=s.sides=s.linked=s.inv=s.held=s.on;s.id.assign(N,NO);}
int flc(const S&s,int i){return s.f[i]==NO?0:s.f[i]==F_TOG?5:s.f[i]+1;}
struct L{string id,name;vector<string> rows;vector<array<int,3>> under;};
S load0(const L&l){ {int w=0,h=l.rows.size();for(auto&r:l.rows)w=max(w,(int)r.size());if(w!=W||h!=H){W=w;H=h;N=W*H;grid();}} // (threads share these: only touched when they change)
  S s;blank(s);
  for(int y=0;y<H;y++)for(int x=0;x<(int)l.rows[y].size();x++){char c=l.rows[y][x];int i=y*W+x;if(c=='#')c='k';if(c=='f'){s.f[i]=F_TOG;continue;}if(c=='@'){s.pid.push_back(s.pls.size());s.pls.push_back(i);continue;}
    size_t q=PCH.find(c);if(q==string::npos||(q>=26&&q<31)){fprintf(stderr,"bad char %c\n",c);exit(1);} if(q>=10&&q<14)s.f[i]=q-10;else place(s,i,q);}
  for(auto&u:l.under)s.f[u[1]*W+u[0]]=u[2];
  if(s.pls.empty()){fprintf(stderr,"%s: no player\n",l.id.c_str());exit(1);} return s;}
S load(const L&l){S s=load0(l);upd(s);settle(s);return s;}
void show(const S&s,const char*ind="    "){for(int y=0;y<H;y++){printf("%s",ind);for(int x=0;x<W;x++){int i=y*W+x,q=code(s,i);char c=PCH[q];
      if(q==30){int d=s.hd[i];c=d<2?'-':'|';} else if(q>=26)c="RLDU"[q-26]; if(q>=10&&q<14)c="}{!~"[q-10]; if(q==0&&s.f[i]>=0)c=offt(s,i)?'f':"><v^"[s.f[i]]; if(q==20&&live(s,i))c='%'; if(at(s,i))c='@';putchar(c);}putchar('\n');}}
string board(const S&s){string k(N+1,0);for(int i=0;i<N;i++)k[i]=code(s,i)*6+flc(s,i);k[N]=s.pls.size();vector<int> p=s.pls;sort(p.begin(),p.end());for(int q:p){k+=(char)(q&255);k+=(char)(q>>8);}return k;}
// what the game shows (trace): the board, then each power block on or off
string trk(const S&s){string k=board(s);for(int i=0;i<N;i++)if(s.c[i]==POW)k+=(char)works(s,i);return k;}
// the board plus what the observers remember
string key(const S&s){string k=board(s);if(!s.obs||(s.bits.empty()&&s.flips.empty()&&s.touch.empty()))return k;map<int,int> at;for(int i=0;i<N;i++)if(s.id[i]!=NO)at[s.id[i]]=i;set<array<int,3>> v;
  for(auto&b:s.bits)if(at.count(b.first)&&at.count(b.second))v.insert({1,at[b.first],at[b.second]});for(auto&b:s.flips)if(at.count(b.first))v.insert({2,at[b.first],b.second});for(auto&b:s.touch)if(at.count(b.first)&&at.count(b.second))v.insert({3,at[b.first],at[b.second]});
  for(auto&a:v){k+=(char)a[0];k+=(char)a[1];k+=(char)a[2];}return k;}
S unkey(const string&k){S s;blank(s);for(int i=0;i<N;i++){int q=(u8)k[i];int fl=q%6;q/=6;s.f[i]=fl==0?NO:fl==5?F_TOG:fl-1;if(q!=30)place(s,i,q);}int np=(u8)k[N];for(int q=0;q<np;q++){s.pls.push_back((u8)k[N+1+2*q]|((u8)k[N+2+2*q]<<8));s.pid.push_back(q);}s.nid=N;
  for(size_t q=N+1+2*np;q+2<k.size();q+=3){int a=(u8)k[q+1],b=(u8)k[q+2];if(k[q]==1)s.bits.insert({a,b});else if(k[q]==2)s.flips.insert({a,b});else s.touch[a]=b;}
  if(s.flips.size()){auto f=s.flips;for(int k=0;k<8;k++){s.flips=f;observers(s);power(s);}s.flips=f;} // (a Switch forgets a colour flip on a wire that's off: light the wires first)
  upd(s);return s;}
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
        if(a==4){t.facing=-1;press(t);if(t.quirk)r.quirks++;if(t.dead)continue;string kk=key(t);if(kk==K[u])continue; h=mix(777); if(won(t)){auto z=add(kk,c+1,u,'E');for(auto x:sets[u])fin.insert(x+h);(void)z; } next.push_back({u,kk});nm.push_back({won(t),{'E',h}});continue;}
        vector<int> g;k=walk(t,a,&g);if(!k||t.dead)continue;
        if(t.quirk)r.quirks++; if(k==1){ string kk=key(t); auto z=add(kk,c,u,NM[a]); if(won(t)){ if(win<0)win=z.first; wins.push_back(z.first);} if(z.second){layer.push_back(z.first);} we.push_back({u,z.first}); }
        else { h=a+1000;for(int q:g)h+=mix(q*4+a+(isp_(q)?0:(u64)code(s,q)*100000));h=mix(h); next.push_back({u,key(t)}); nm.push_back({0,{NM[a],h}});} }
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
vector<L> readset(istream&in){vector<L> v;string l;while(getline(in,l)){while(l.size()&&(l.back()==' '||l.back()=='\r'))l.pop_back(); if(l.empty()||l[0]=='|'||l[0]==';'||l[0]=='~')continue; if(l.rfind("= ",0)==0){L x;stringstream ss(l.substr(2));ss>>x.id;getline(ss,x.name);if(x.name.size())x.name=x.name.substr(1);v.push_back(x);} else if(l[0]=='&'){stringstream ss(l.substr(1));int a,b;char c;ss>>a>>b>>c;v.back().under.push_back({a,b,c=='f'?F_TOG:(int)PCH.find(c)-10});} else v.back().rows.push_back(l);}return v;}
int main(int ac,char**av){
  string mode=av[1];
  if(mode=="trace"){ // "= id", rows, "! moves"
    vector<L> v;string all,l,mv_;stringstream buf;vector<string> mvs;while(getline(cin,l)){if(l[0]=='!')mvs.push_back(l.substr(1));else buf<<l<<"\n";}
    v=readset(buf);for(size_t i=0;i<v.size();i++){S s=load(v[i]);printf("%s",v[i].id.c_str());printf(" %s\n",[&]{string k=trk(s),o;char b[4];for(char c:k){sprintf(b,"%02x",(u8)c);o+=b;}return o;}().c_str());
      for(char c:mvs[i]){ if(won(s))break; s.quirk=false; if(c=='E')press(s);else walk(s,(int)string("RLDU").find(c)); if(s.quirk&&c=='E'){puts("Q");break;} string k=trk(s),o;char b[4];for(char q:k){sprintf(b,"%02x",(u8)q);o+=b;}printf("%s\n",o.c_str());}}
    return 0;}
  ifstream f(av[2]);auto v=readset(f);set<string> want;bool sh=false,quick=false;size_t cap=3000000;
  for(int i=3;i<ac;i++){string a=av[i];if(a=="--show")sh=true;else if(a=="--quick")quick=true;else if(a=="--cap")cap=atol(av[++i]);else want.insert(a);}
  for(auto&l:v){ if(want.size()&&!want.count(l.id))continue; S s=load(l);auto r=solve(s,cap,true);
    printf("== %s %s (%dx%d): ",l.id.c_str(),l.name.c_str(),W,H); if(r.big){printf("TOO BIG (%zu)\n",r.states);continue;} if(r.cost<0){printf("NO SOLUTION (%zu states)\n",r.states);show(s);continue;}
    int e=count(r.path.begin(),r.path.end(),'E'); printf("%d actions (%d E), %zu steps, %zu push sets, %zu states, quirk %d\n   %s\n",r.cost,e,r.path.size(),r.sets,r.states,r.quirks,r.path.c_str());
    if(sh){S t=s;show(t);char lastc=0;for(size_t i=0;i<r.path.size();i++){char c=r.path[i];bool ev;if(c=='E'){press(t);ev=true;}else{int k=walk(t,string("RLDU").find(c));ev=k==2||won(t);} if(ev){printf("   %c\n",c);show(t);}(void)lastc;}}
    if(quick)continue;
    // ablations: each piece group swapped for something without its power.
    // A helper (glue, teleport, small, piston, null) must be needed; an obstacle (power,
    // wires, belts, kill) may make it easier when swapped, but a swap that changes nothing means it's idle
    string loose;bool ok=true;vector<char> seen(N,0);S s1=load0(l);
    auto test=[&](const string&nm,S t,bool helper){upd(t);settle(t);auto q=solve(t,cap,false);if(q.big||(q.cost>=0&&(helper||q.cost>=r.cost))){ok=false;printf("   ! still solvable (%d%s) with %s: %s\n",q.cost,q.big?" big":"",nm.c_str(),q.path.c_str());}};
    for(int i=0;i<N;i++){int c=s1.c[i];bool pis=s1.p[i]!=NO,wj=s1.h[i]==WILD,bl=isbelt(s1,i);
      if(seen[i]||!(pis||wj||bl||(c!=NO&&c!=BLK)))continue; int q=code(s1,i);
      vector<int> cs{i};seen[i]=1;
      if(glue(c)||colr(c)||c==KIL||bl)for(size_t k=0;k<cs.size();k++)for(int d=0;d<4;d++){int n=step(cs[k],d);if(n>=0&&!seen[n]&&(bl?isbelt(s1,n):code(s1,n)==q)){seen[n]=1;cs.push_back(n);}}
      for(int v=0;v<(bl?1:2);v++){S t=s1;for(int x:cs){bool rid=bl&&occ(t,x);if(bl)t.f[x]=NO;if(rid||at(t,x))continue;t.c[x]=t.h[x]=t.p[x]=NO;if(v&&(pis||wj))t.h[x]=OFF;else t.c[x]=v?BLK:BOX;t.id[x]=x;t.nid=N;}
        test(string(bl?"belts":string(1,q>=22?"RLDU"[q-22]:PCH[q]))+" at "+to_string(i%W)+","+to_string(i/W)+" as "+(!v?"box":pis||wj?"junction":"black"),t,glue(c)||c==TEL||c==SML||c==NUL||sens(c)||pis);}}
    if(s1.pls.size()>1)for(size_t k=0;k<s1.pls.size();k++){S t=s1;int c=t.pls[k];t.pls.erase(t.pls.begin()+k);t.pid.pop_back();test("Nano "+to_string(c%W)+","+to_string(c/W)+" gone",t,true);}
    {S b=s1;upd(b);for(int i=0;i<N;i++)if(s1.c[i]==BLK&&!b.bed[i]){S t=s1;t.c[i]=NO;upd(t);settle(t);auto q=solve(t,cap,false);if(q.cost>=0&&q.cost==r.cost)loose+=" "+to_string(i%W)+","+to_string(i/W);}}
    if(loose.size())printf("   ? loose black that changes nothing:%s\n",loose.c_str());
    printf(ok&&r.sets==1?"   ALL GOOD\n":ok?"   pieces good, %zu ways\n":"   NOT YET\n",r.sets);
  }
  return 0;
}
