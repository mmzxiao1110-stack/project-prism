// Solver for big open levels (map 8). Same rules as sim.cpp, which it includes.
// Finds the solution with the fewest inputs, on every core, then explores every
// position the level can reach to say how much room for error it has.
//   g++ -O3 -march=native -std=c++17 -pthread -o deep deep.cpp
//   ./deep <set.txt> [id ...] [--cap N] [--jobs N] [--full] [--pieces] [--show] [--moves UDLRE..]
// --full: how many reachable positions are lost (no win any more), and how many
//         steps of the solution have a wrong key next to them that loses.
// --pieces: takes out every piece in turn: what the level doesn't need.
#define main sim_main
#include "sim.cpp"
#undef main
#include <thread>
#include <mutex>
#include <atomic>
static const char*NMV="RLDUE";
// The parts of a machine (wires, plates, power...) and the prism: Nano must not be able to push them.
// A piece counts as loose when nothing but walls, small blocks and Nanos touches it, or when a line
// "~ x y x y ..." says so.
static thread_local vector<char> MACH;
void machines(const L&l,const set<pair<int,int>>&loose){MACH.assign(N,0);auto at=[&](int x,int y)->char{return x<0||y<0||x>=W||y>=H||x>=(int)l.rows[y].size()?'k':l.rows[y][x];};
  for(int i=0;i<N;i++){int x=i%W,y=i/W;char c=at(x,y);if(loose.count({x,y})||string(".kJ@ogst#fK").find(c)!=string::npos)continue;if(c=='*'){MACH[i]=1;continue;}
    bool lone=true;for(int d=0;d<4;d++){char z=at(x+DX[d],y+DY[d]);if(string(".kJ@ogst#").find(z)==string::npos)lone=false;}for(auto&u:l.under)if(u[0]==x&&u[1]==y)lone=false;MACH[i]=!lone||string("><v^").find(c)!=string::npos;}}
struct Deep{ atomic<int> broke{-1}; bool strict=false; vector<char> mach;
  struct Shard{mutex m;unordered_map<u64,unsigned> t;};
  vector<int> code0; unordered_map<string,S> dummy; vector<Shard> sh; vector<unsigned> par; vector<char> mvc; vector<pair<unsigned,unsigned>> edges; vector<char> winst;
  size_t states=0; bool big=false; int win=-1; string path; int jobs=4;
  Deep():sh(256){}
  static u64 hs(const string&k){u64 h=1469598103934665603ULL;size_t i=0;for(;i+8<=k.size();i+=8){u64 w;memcpy(&w,k.data()+i,8);h=mix(h^w);}u64 w=0;memcpy(&w,k.data()+i,k.size()-i);return mix(h^w^(k.size()<<56));}
  // A step where nothing but Nanos can change: returns 1 done, 0 nothing moves, -1 needs the real rules
  static int fast(const S&s,int d,const vector<u8>&hot,vector<int>&np){
    int n=s.pls.size();np=s.pls;static thread_local vector<int> o;o.resize(n);for(int k=0;k<n;k++)o[k]=k;
    auto pr=[&](int k){int c=s.pls[k];return c%W*DX[d]+c/W*DY[d];};
    if(n>1)stable_sort(o.begin(),o.end(),[&](int a,int b){return pr(a)>pr(b);});
    bool any=false;
    for(int k:o){int f=np[k],t=step(f,d);if(t<0)continue;bool bl=false;for(int q=0;q<n;q++)if(np[q]==t)bl=true;if(bl)continue;
      if((s.c[t]==BLK&&s.bed[t])||(s.h[t]!=NO&&s.h[t]!=PRISM))  {if(hot[f]&2)return -1;continue;}
      if(hot[f]||hot[t]||occ(s,t))return -1; np[k]=t;any=true;}
    return any;}
  void run(const S&s0,size_t cap,bool full){
    mach=MACH;code0.resize(N);for(int i=0;i<N;i++)code0[i]=code(s0,i);int np=s0.pls.size();size_t base=N+1; (void)base;
    vector<pair<unsigned,string>> cur,nxt; string k0=key(s0); sh[hs(k0)>>56].t[hs(k0)]=0; par.push_back(0);mvc.push_back(0);winst.push_back(won(s0));cur.push_back({0,k0});
    atomic<unsigned> cnt{1}; par.reserve(cap+cap/8+1000000);mvc.reserve(cap+cap/8+1000000);winst.reserve(cap+cap/8+1000000); vector<int> winsv; (void)np;
    while(cur.size()){
      int J=cur.size()<200?1:jobs; vector<vector<pair<unsigned,string>>> out(J); vector<vector<pair<unsigned,unsigned>>> eo(J); vector<vector<array<unsigned,3>>> rec(J);
      atomic<size_t> pos{0};
      auto work=[&](int j){ vector<u8> hot; vector<int> npv; string kk,bk; struct Ce{S first;vector<u8> second;bool noE=false;}; unordered_map<string,Ce> cache;
        while(true){size_t a=pos.fetch_add(32);if(a>=cur.size())break;for(size_t q=a;q<min(cur.size(),a+32);q++){
          unsigned u=cur[q].first; const string&ck=cur[q].second; int npl=(u8)ck[N]; size_t tl=N+1+2*npl;
          bk.assign(ck,0,N+1);bk.append(ck,tl,string::npos); bool calm=true; Ce*ce=0; auto ci=cache.find(bk); S s;
          if(ci!=cache.end()){for(int i=0;i<npl;i++){int p=(u8)ck[N+1+2*i]|((u8)ck[N+2+2*i]<<8);if(ci->second.second[p])calm=false;}}
          if(ci!=cache.end()&&calm){s=ci->second.first;for(int i=0;i<npl;i++)s.pls[i]=(u8)ck[N+1+2*i]|((u8)ck[N+2+2*i]<<8);hot=ci->second.second;ce=&ci->second;}
          else s=unkey(ck);
          bool frus=s.obs&&false; for(int i=0;i<N&&!frus;i++)if(s.p[i]!=NO&&active(s,i)!=ext(s,i))frus=true;
          if(!(ci!=cache.end()&&calm)){hot.assign(N,0);for(int i=0;i<N;i++){if(s.f[i]!=NO||s.c[i]==KIL)hot[i]=1;if(s.obs&&sens(s.c[i])){hot[i]=1;for(int d=0;d<4;d++){int n=step(i,d);if(n>=0)hot[n]=1;}}}
            bool cl=true;for(int p:s.pls)if(hot[p])cl=false; if(cl&&s.watch.empty()&&s.touch.empty()){if(cache.size()>400)cache.clear();Ce&e=cache[bk];e.first=s;e.second=hot;ce=&e;}}
          size_t tail=N+1+2*s.pls.size();
          for(int m=0;m<5;m++){ kk.clear();bool w=false;
            int fr=(m<4&&!frus&&!s.carry&&s.pulse.empty())?fast(s,m,hot,npv):-1; if(fr==0)continue;
            if(fr==1){kk=cur[q].second;sort(npv.begin(),npv.end());for(size_t i=0;i<npv.size();i++){kk[N+1+2*i]=(char)(npv[i]&255);kk[N+2+2*i]=(char)(npv[i]>>8);if(s.h[npv[i]]==PRISM)w=true;} (void)tail;}
            else{if(m==4&&ce&&ce->noE)continue; S t=s;if(m==4){t.facing=-1;press(t);}else{vector<int> g;int k=walk(t,m,&g);if(!k)continue;if(k==2&&mach.size()&&broke<0)for(int a:g)if(!isp_(a)&&mach[a]&&code(s,a)==code0[a]){broke=a;if(strict)return;}} if(t.dead||t.quirk)continue; kk=key(t);w=won(t);if(kk==cur[q].second){if(m==4&&ce)ce->noE=true;continue;}}
            u64 h=hs(kk);auto&S_=sh[h>>56];unsigned v;bool nw=false;{lock_guard<mutex> g(S_.m);auto it=S_.t.find(h);if(it==S_.t.end()){v=cnt++;S_.t.emplace(h,v);nw=true;}else v=it->second;}
            if(full)eo[j].push_back({v,u}); if(nw){rec[j].push_back({v,u,(unsigned)m|(w?8u:0u)});if(!w)out[j].push_back({v,kk});}
          }}}};
      vector<thread> th;for(int j=1;j<J;j++)th.emplace_back(work,j);work(0);for(auto&t:th)t.join(); if(strict&&broke>=0){win=-1;states=cnt;return;}
      par.resize(cnt);mvc.resize(cnt);winst.resize(cnt); nxt.clear();
      for(int j=0;j<J;j++){for(auto&r:rec[j]){par[r[0]]=r[1];mvc[r[0]]=r[2]&7;winst[r[0]]=r[2]>>3;if((r[2]>>3)&&win<0)win=r[0];}
        for(auto&x:out[j])nxt.push_back(move(x)); edges.insert(edges.end(),eo[j].begin(),eo[j].end());}
      states=cnt; swap(cur,nxt); if(win>=0&&!full)break; if(states>cap){big=true;break;}
    }
    if(win>=0){for(int u=win;u;u=par[u])path+=NMV[(int)mvc[u]];reverse(path.begin(),path.end());}
  }
  // after a full run: which positions can still win
  vector<char> alive(){int n=states;vector<unsigned> st(n+1,0);for(auto&e:edges)st[e.first+1]++;for(int i=0;i<n;i++)st[i+1]+=st[i];vector<unsigned> to(edges.size()),at(st.begin(),st.end());for(auto&e:edges)to[at[e.first]++]=e.second;
    vector<char> al(n,0);vector<unsigned> q;for(int i=0;i<n;i++)if(winst[i]){al[i]=1;q.push_back(i);}
    while(q.size()){unsigned v=q.back();q.pop_back();for(unsigned i=st[v];i<st[v+1];i++)if(!al[to[i]]){al[to[i]]=1;q.push_back(to[i]);}}return al;}
};
// One Nano: everywhere it can stroll without touching anything is one position. Counts actions
// (pushes, E, and steps on or next to something that notices), so big halls stay small.
struct Quo{ size_t states=0;bool big=false,broke=false;int win=-1,acts=0;string path;
  static void hotc(const S&s,vector<u8>&hot){bool frus=false;for(int i=0;i<N&&!frus;i++)if(s.p[i]!=NO&&active(s,i)!=ext(s,i))frus=true;
    hot.assign(N,frus);for(int i=0;i<N;i++){if(s.f[i]!=NO||s.c[i]==KIL||s.h[i]==PRISM)hot[i]=1;if(s.obs&&sens(s.c[i])){hot[i]=1;for(int d=0;d<4;d++){int n=step(i,d);if(n>=0)hot[n]=1;}}}}
  static void flood(const S&s,const vector<u8>&hot,int from,vector<int>&reg,vector<short>&pa){pa.assign(N,-1);reg.clear();reg.push_back(from);pa[from]=4;
    if(hot[from])return;for(size_t k=0;k<reg.size();k++)for(int d=0;d<4;d++){int n=step(reg[k],d);if(n<0||pa[n]>=0||hot[n]||occ(s,n))continue;pa[n]=d;reg.push_back(n);}}
  struct Nd{int par;short at;char m;int cost;};
  void run(const S&s0,size_t cap,const vector<char>&mach){
    vector<int> code0(N);for(int i=0;i<N;i++)code0[i]=code(s0,i); bool pis=false;for(int i=0;i<N;i++)if(s0.p[i]!=NO)pis=true;
    unordered_map<u64,int> id;vector<Nd> nd;vector<pair<int,string>> cur,nxt;vector<u8> hot;vector<int> reg;vector<short> pa;
    auto canon=[&](S&t){hotc(t,hot);if(hot[t.pls[0]])return;flood(t,hot,t.pls[0],reg,pa);t.pls[0]=*min_element(reg.begin(),reg.end());};
    {S t=s0;canon(t);string k=key(t);id[Deep::hs(k)]=0;nd.push_back({-1,(short)s0.pls[0],0,0});cur.push_back({0,k});}
    vector<u8> h0;vector<int> r0;vector<short> p0;
    while(cur.size()){nxt.clear();
      for(auto&c:cur){S s=unkey(c.second);if(s.pls.size()!=1)continue;hotc(s,h0);flood(s,h0,s.pls[0],r0,p0);
        auto go=[&](int from,int m){S t=s;t.pls[0]=from;if(m==4){t.facing=-1;press(t);}else{vector<int> g;int k=walk(t,m,&g);if(!k)return;if(k==2)for(int a:g)if(!isp_(a)&&mach[a]&&code(s,a)==code0[a])broke=true;}
          if(t.dead||t.quirk)return;bool w=won(t);if(!w)canon(t);string k=key(t);u64 h=Deep::hs(k);auto it=id.find(h);if(it!=id.end())return;int v=nd.size();id[h]=v;nd.push_back({c.first,(short)from,(char)m,nd[c.first].cost+1});if(w){if(win<0)win=v;}else nxt.push_back({v,k});};
        for(int x:r0){for(int d=0;d<4;d++){int n=step(x,d);if(n<0)continue;if(!h0[x]&&!h0[n]&&!occ(s,n))continue;if((s.c[n]==BLK&&s.bed[n])||(s.h[n]!=NO&&s.h[n]!=PRISM))continue;go(x,d);if(broke){states=nd.size();return;}}
          if(pis)go(x,4);}
        if(!pis)go(r0[0],4);
        if(nd.size()>cap){big=true;states=nd.size();return;}
      }
      if(win>=0)break;swap(cur,nxt);}
    states=nd.size();if(win<0)return; acts=nd[win].cost;
    vector<int> ch;for(int v=win;v>0;v=nd[v].par)ch.push_back(v);reverse(ch.begin(),ch.end());S s=s0;
    for(int v:ch){hotc(s,hot);flood(s,hot,s.pls[0],reg,pa);int to=nd[v].at;string w;while(to!=s.pls[0]&&pa[to]>=0&&pa[to]<4){w+=NMV[pa[to]];to=step(to,pa[to]^1);}reverse(w.begin(),w.end());w+=NMV[(int)nd[v].m];
      for(char c:w){if(c=='E'){s.facing=-1;press(s);}else walk(s,string("RLDU").find(c));}path+=w;}
    if(!won(s)){path="?";}
  }};
// what happens along a solution
set<pair<int,int>> looseof(const char*file,const string&id){set<pair<int,int>> o;ifstream f(file);string l;bool in=false;while(getline(f,l)){if(l.rfind("= ",0)==0)in=l.substr(2,l.find(' ',2)-2)==id;else if(in&&l[0]=='~'){stringstream q(l.substr(1));int x,y;while(q>>x>>y)o.insert({x,y});}}return o;}
struct Tale{set<int> doors,outs,moved;int push=0,e=0,walk=0,ride=0,burnt=0,piston=0,door=0,obs=0,split=0,zoom=0,reach=0;set<char> pushed;};
Tale tale(S s,const string&p){Tale t;
  for(char m:p){S b=s;int k=0;vector<int> g;if(m=='E'){press(s);t.e++;}else{k=walk(s,string("RLDU").find(m),&g);if(k==2)t.push++;else t.walk++;}
    set<int> ib,ia;for(int i=0;i<N;i++){if(b.id[i]!=NO&&b.id[i]<N&&!(b.c[i]>=BLT))ib.insert(b.id[i]);if(s.id[i]!=NO&&s.id[i]<N&&!(s.c[i]>=BLT))ia.insert(s.id[i]);}
    for(int x:ib)if(!ia.count(x))t.burnt++;
    if(k==2)for(int a:g)if(!isp_(a)){t.pushed.insert(PCH[min(33,code(b,a)>=26&&code(b,a)<30?code(b,a)-4:code(b,a))]);t.moved.insert(b.id[a]);}
    bool pi=false,dr=false,ob=false;for(int i=0;i<N;i++){if(s.hd[i]!=b.hd[i])pi=true;if((s.c[i]==TOG)!=(b.c[i]==TOG)||live(s,i)!=live(b,i)){dr=true;t.doors.insert(i);}else if(isbelt(s,i)&&beltblk(b.c[i]))t.doors.insert(i);if(b.c[i]==POW&&s.c[i]==POW&&works(b,i)!=works(s,i)){ob=true;t.outs.insert(i);}}
    t.piston+=pi;t.door+=dr;t.obs+=ob; if(m=='E')for(size_t q=0;q<min(b.pls.size(),s.pls.size());q++)if(s.pls[q]!=b.pls[q])t.ride++;
    if(m!='E'&&s.pls.size()>1&&s.pls.size()==b.pls.size()){int mvd=0;for(size_t q=0;q<s.pls.size();q++)mvd+=s.pls[q]!=b.pls[q];if(mvd&&mvd<(int)s.pls.size())t.split++;}
  }return t;}
#ifndef NO_MAIN
int main(int ac,char**av){
  ifstream f(av[1]);auto v=readset(f);set<string> want;bool full=false,pieces=false,sh=false,line=false,quo=false;size_t cap=3000000;int jobs=4;string mv_;
  for(int i=2;i<ac;i++){string a=av[i];if(a=="--full")full=true;else if(a=="--pieces")pieces=true;else if(a=="--show")sh=true;else if(a=="--acts")quo=true;else if(a=="--line")line=true;else if(a=="--cap")cap=atol(av[++i]);else if(a=="--jobs")jobs=atoi(av[++i]);else if(a=="--moves")mv_=av[++i];else want.insert(a);}
  for(auto&l:v){if(want.size()&&!want.count(l.id))continue;S s=load(l);
    if(quo){machines(l,looseof(av[1],l.id));auto t0=chrono::steady_clock::now();Quo z;z.run(s,cap,MACH);printf("== %s %s: %s %d actions, %zu inputs, %zu states %s %.2fs\n   %s\n",l.id.c_str(),l.name.c_str(),z.big?"TOO BIG":z.broke?"BREAKS":z.win<0?"NO SOLUTION":"",z.acts,z.path.size(),z.states,"",chrono::duration<double>(chrono::steady_clock::now()-t0).count(),z.path.c_str());continue;}
    if(mv_.size()){show(s);for(char c:mv_){bool ev;if(c=='E'){press(s);ev=1;}else ev=walk(s,string("RLDU").find(c))==2;(void)ev;printf("   %c%s%s\n",c,won(s)?" WON":"",s.dead?" DEAD":"");show(s);}continue;}
    machines(l,looseof(av[1],l.id));auto*d=new Deep;d->jobs=jobs;d->run(s,cap,full);
    if(d->win<0){printf("== %s %s (%dx%d): %s (%zu states)\n",l.id.c_str(),l.name.c_str(),W,H,d->big?"TOO BIG":"NO SOLUTION",d->states);if(d->broke>=0)printf("  breaks %d,%d\n",d->broke%W,d->broke/W);if(!line&&!d->big)show(s);delete d;continue;}
    Tale t=tale(s,d->path);int fill=0;for(int i=0;i<N;i++)fill+=s.c[i]==BLK;
    printf("== %s %s (%dx%d): %zu inputs = %d push %d E %d walk | piston %d door %d obs %d ride %d burnt %d split %d | pushes %s | fill %d%% | %zu states%s",l.id.c_str(),l.name.c_str(),W,H,d->path.size(),t.push,t.e,t.walk,t.piston,t.door,t.obs,t.ride,t.burnt,t.split,string(t.pushed.begin(),t.pushed.end()).c_str(),100*fill/N,d->states,d->big?"+":"");
    if(d->broke>=0)printf(" | BREAKS %d,%d",d->broke%W,d->broke/W);
    if(full&&!d->big){auto al=d->alive();size_t dead=0;for(char c:al)dead+=!c; // traps: a wrong key on the solution's path that loses
      vector<vector<unsigned>> ch;vector<unsigned> pth;for(int u=d->win;;u=d->par[u]){pth.push_back(u);if(!u)break;}unordered_map<unsigned,int> on;for(unsigned u:pth)on[u]=1;set<unsigned> tr;for(auto&e:d->edges)if(on.count(e.second)&&!al[e.first])tr.insert(e.second);
      printf(" | lost %zu%%, traps on the way %zu",100*dead/al.size(),tr.size());}
    printf("\n   %s\n",d->path.c_str());size_t best=d->path.size();string bp=d->path;delete d;
    if(sh){S q=s;show(q);for(char c:bp){bool ev;if(c=='E'){press(q);ev=true;}else ev=walk(q,string("RLDU").find(c))==2;if(ev||won(q)){printf("   %c\n",c);show(q);}}}
    if(pieces){S s1=load0(l);vector<char> seen(N,0);
      auto test=[&](const string&nm,S t){upd(t);settle(t);auto*x=new Deep;x->jobs=jobs;x->run(t,cap,false);if(x->big)printf("   ~ %s: too big to say\n",nm.c_str());else if(x->win>=0)printf("   %s %s: %zu inputs %s\n",x->path.size()<best?"- easier without":"! same without",nm.c_str(),x->path.size(),x->path.c_str());delete x;};
      for(int i=0;i<N;i++){int c=s1.c[i];bool pis=s1.p[i]!=NO,bl=isbelt(s1,i),jn=s1.h[i]!=NO&&s1.h[i]!=OFF&&s1.h[i]!=PRISM,tg=offt(s1,i);if(seen[i]||!(pis||bl||jn||tg||(c!=NO&&c!=BLK)))continue;
        vector<int> cs{i};seen[i]=1;auto same=[&](int n){return bl?isbelt(s1,n):tg?offt(s1,n):s1.c[n]==c&&s1.p[n]==NO&&s1.h[n]==NO;};
        if(bl||tg||glue(c)||colr(c)||c==KIL)for(size_t k=0;k<cs.size();k++)for(int d=0;d<4;d++){int n=step(cs[k],d);if(n>=0&&!seen[n]&&same(n)){seen[n]=1;cs.push_back(n);}}
        S t=s1;for(int x:cs){if(bl||tg)t.f[x]=NO;else t.c[x]=t.h[x]=t.p[x]=NO,t.id[x]=NO;}
        test(string(1,l.rows[i/W][i%W])+" at "+to_string(i%W)+","+to_string(i/W)+(cs.size()>1?" (all "+to_string(cs.size())+")":""),t);}
      if(s1.pls.size()>1)for(size_t k=0;k<s1.pls.size();k++){S t=s1;int c=t.pls[k];t.pls.erase(t.pls.begin()+k);t.pid.pop_back();test("Nano at "+to_string(c%W)+","+to_string(c/W),t);}
    }
    fflush(stdout);
  }
}
#endif
