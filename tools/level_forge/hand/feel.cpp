// How hard does a level feel? Explores all of it, joins positions Nano can stroll between
// into one, and works out how likely someone who tries things at random is to win.
//   ./feel <set.txt> [ids]        one line per level
//   ./feel <set.txt> --vary [ids] lines ": x y ABC" are slots: tries the letters there, shows the best boards
//   ./feel <set.txt> --trim [ids] takes out every piece, wire and inner wall the level does not need
#define NO_MAIN
#include "deep.cpp"
#include <cmath>
#include <chrono>
#include <thread>
#include <mutex>
#include <atomic>
static size_t CAP=1500,TOP=3;static int SEED=1,JOBS=4;
struct F{int len=-1,acts=0,e=0,push=0,events=0,kinds=0,idle=0,waste=0,cov=0;size_t states=0,regs=0;double hard=0,lost=0;bool big=false,quirk=false;string path,what;double score=0;};
static string bd(const string&k){size_t p=N+1+2*(u8)k[N];return k.substr(0,N)+k.substr(p);}
F feel(const S&s0,size_t cap,bool deepq=true){F r;vector<string> K;unordered_map<string,int> id;vector<array<int,5>> nx;vector<int> par;vector<char> pm,win;
  auto add=[&](const S&t,int p,int m){string k=key(t);auto it=id.find(k);if(it!=id.end())return it->second;int v=K.size();id.emplace(k,v);K.push_back(k);par.push_back(p);pm.push_back(m);win.push_back(won(t));nx.push_back({-1,-1,-1,-1,-1});return v;};
  add(s0,-1,0);int w=-1;
  for(size_t u=0;u<K.size();u++){if(win[u]){if(w<0)w=u;continue;}if(K.size()>cap){r.big=true;break;}S s=unkey(K[u]);
    for(int m=0;m<5;m++){S t=s;if(m==4){t.facing=-1;press(t);}else if(!walk(t,m))continue;if(t.quirk)continue;if(t.dead){nx[u][m]=-2;continue;}int v=add(t,u,m);if(v!=(int)u)nx[u][m]=v;}}
  r.states=K.size();if(w<0)return r;for(int v=w;v>0;v=par[v])r.path+="RLDUE"[(int)pm[v]];reverse(r.path.begin(),r.path.end());r.len=r.path.size();if(r.big||!deepq)return r;
  int n=K.size();vector<string> B(n);for(int i=0;i<n;i++)B[i]=bd(K[i]);vector<int> uf(n);for(int i=0;i<n;i++)uf[i]=i;auto fnd=[&](int x){while(uf[x]!=x)x=uf[x]=uf[uf[x]];return x;};
  for(int u=0;u<n;u++)for(int m=0;m<4;m++){int v=nx[u][m];if(v>=0&&!win[v]&&!win[u]&&B[u]==B[v])uf[fnd(u)]=fnd(v);}
  vector<set<int>> out(n);vector<char> al(n,0);int R=0;for(int u=0;u<n;u++){if(fnd(u)==u)R++;for(int m=0;m<5;m++){int v=nx[u][m];if(v==-2)continue;if(v>=0&&fnd(v)!=fnd(u))out[fnd(u)].insert(win[v]?-1:fnd(v));}}r.regs=R;
  {vector<vector<int>> in(n);vector<int> q;for(int u=0;u<n;u++)for(int v:out[u]){if(v==-1){if(!al[u]){al[u]=1;q.push_back(u);}}else in[v].push_back(u);}while(q.size()){int v=q.back();q.pop_back();for(int u:in[v])if(!al[u]){al[u]=1;q.push_back(u);}}int d=0;for(int u=0;u<n;u++)if(fnd(u)==u&&!win[u]&&!al[u])d++;r.lost=double(d)/max(1,R);}
  // the shortest path's own number of doings
  {int c=fnd(0);S s=s0;set<string> kinds;for(char m:r.path){S b=s;int k=0;vector<int> g;if(m=='E'){press(s);r.e++;}else{k=walk(s,string("RLDU").find(m),&g);if(k==2)r.push++;}
      bool ev=false;auto K_=[&](const char*q){kinds.insert(q);ev=true;};
      for(int i=0;i<N;i++){if(s.hd[i]!=b.hd[i])K_("piston");if((s.c[i]==TOG)!=(b.c[i]==TOG))K_("door");if(live(s,i)!=live(b,i))K_("fire");if(isbelt(s,i)!=isbelt(b,i)||running(s,i)!=running(b,i))K_("belt");if(s.c[i]!=b.c[i]&&(b.c[i]==RED||b.c[i]==BLU)&&(s.c[i]==RED||s.c[i]==BLU))K_("colour");
        if(sens(b.c[i])&&s.c[i]==b.c[i])for(int d=0;d<4;d++){int q=step(i,d);if(q>=0&&(occ(s,q)||at(s,q))!=(occ(b,q)||at(b,q)))kinds.insert(b.c[i]==BLI?"B":b.c[i]==SWI?"S":"I");}}
      if(m=='E'&&s.pls!=b.pls)K_("ride");if(k==2)for(int a:g)if(!isp_(a)){string z="push ";z+=(char)PCH[min(33,code(b,a))];kinds.insert(z);} if(ev)r.events++;}
    r.kinds=kinds.size();(void)c;}
  {vector<int> d(n,-1);vector<int> q{fnd(0)};d[fnd(0)]=0;for(size_t i=0;i<q.size()&&!r.acts;i++)for(int v:out[q[i]]){if(v==-1){r.acts=d[q[i]]+1;break;}if(d[v]<0){d[v]=d[q[i]]+1;q.push_back(v);}}}
  int T=3*r.acts+5;vector<double> p(n,0),q(n,0);p[fnd(0)]=1;double W=0;for(int t=0;t<T;t++){fill(q.begin(),q.end(),0);for(int u=0;u<n;u++)if(p[u]>1e-15&&out[u].size()){double x=p[u]/out[u].size();for(int v:out[u])if(v==-1)W+=x;else q[v]+=x;}swap(p,q);}
  r.hard=-log2(max(W,1e-15));return r;}
// The same for one Nano, much faster: a stroll that touches nothing is no move at all.
static bool QUICK=false;
F feel1(const S&s0,size_t cap,bool rest=true){F r;bool pis=false;for(int i=0;i<N;i++)if(s0.p[i]!=NO)pis=true;unordered_map<u64,int> id;vector<string> K;struct Nd{int par;short at;char m;};vector<Nd> nd;vector<char> win;vector<vector<int>> out;struct Ed{int v;short at,to;char m;};vector<vector<Ed>> ed;
  vector<u8> hot,h0;vector<int> reg,r0;vector<short> pa,p0;auto canon=[&](S&t){Quo::hotc(t,hot);if(hot[t.pls[0]])return;Quo::flood(t,hot,t.pls[0],reg,pa);t.pls[0]=*min_element(reg.begin(),reg.end());};
  auto add=[&](S&t,int p,int at,int m){bool w=won(t);if(!w)canon(t);string k=key(t);u64 h=Deep::hs(k);auto it=id.find(h);if(it!=id.end())return it->second;int v=K.size();id[h]=v;K.push_back(k);nd.push_back({p,(short)at,(char)m});win.push_back(w);out.push_back({});return v;};
  {S t=s0;add(t,-1,s0.pls[0],0);}int w=-1;vector<char> cv(N,0);
  for(size_t u=0;u<K.size();u++){if(win[u]){if(w<0){w=u;if(!rest)break;if(QUICK){int d=0;for(int v=u;v>0;v=nd[v].par)d++;if(d<=3){r.len=r.acts=d;r.states=K.size();return r;}}}continue;}if(K.size()>cap){r.big=true;break;}S s=unkey(K[u]);if(s.pls.size()!=1)continue;Quo::hotc(s,h0);Quo::flood(s,h0,s.pls[0],r0,p0);for(int x:r0)if(!cv[x]){cv[x]=1;r.cov++;}
    auto go=[&](int from,int m){S t=s;t.pls[0]=from;if(m==4){t.facing=-1;press(t);}else if(!walk(t,m))return;if(t.quirk||t.dead)return;short to=t.pls.size()?t.pls[0]:-1;int v=add(t,u,from,m);ed.resize(K.size());if(v!=(int)u)ed[u].push_back({v,(short)from,to,(char)m});if(v!=(int)u&&!HAS(out[u],v))out[u].push_back(v);};
    for(int x:r0){for(int d=0;d<4;d++){int n=step(x,d);if(n<0)continue;if(!h0[x]&&!h0[n]&&!occ(s,n))continue;if((s.c[n]==BLK&&s.bed[n])||(s.h[n]!=NO&&s.h[n]!=PRISM))continue;go(x,d);}if(pis)go(x,4);}if(!pis)go(r0[0],4);}
  int n=K.size();r.states=r.regs=n;if(w<0)return r;
  {vector<int> ch;for(int v=w;v>0;v=nd[v].par)ch.push_back(v);reverse(ch.begin(),ch.end());r.acts=ch.size();S s=s0;
    for(int v:ch){Quo::hotc(s,hot);Quo::flood(s,hot,s.pls[0],reg,pa);int to=nd[v].at;string q;while(to!=s.pls[0]&&pa[to]>=0&&pa[to]<4){q+=NMV[pa[to]];to=step(to,pa[to]^1);}reverse(q.begin(),q.end());q+=NMV[(int)nd[v].m];for(char c:q){if(c=='E'){s.facing=-1;press(s);}else walk(s,string("RLDU").find(c));}r.path+=q;}
    if(!won(s)){r.len=-1;return r;}r.len=r.path.size();}
  if(!rest||r.big)return r;
  {vector<vector<int>> in(n);vector<int> q;vector<char> al(n,0);for(int u=0;u<n;u++)for(int v:out[u])in[v].push_back(u);for(int u=0;u<n;u++)if(win[u]){al[u]=1;q.push_back(u);}while(q.size()){int v=q.back();q.pop_back();for(int u:in[v])if(!al[u]){al[u]=1;q.push_back(u);}}int d=0;for(int u=0;u<n;u++)d+=!al[u];r.lost=double(d)/n;}
  // parts that never do their own job: a sensor that sees no change, a piston that never fires, a wire never lit...
  {S s=s0;set<int> all,used;auto look=[&](const S&s,const S*b){for(int i=0;i<N;i++){int h=s.c[i],id=s.id[i];bool k=h==NUL||h==POW||h==TEL||sens(h)||colr(h)||s.p[i]!=NO,u=false;if(b&&(h==TOG)!=(b->c[i]==TOG))used.insert(100000+i);
        if(!k)continue;if(!b)all.insert(id);
        if(sens(h)&&b){for(int d=0;d<4;d++)if(s.sides[i]>>d&1){int q=step(i,d);if(q>=0&&b->c[i]==h&&b->id[i]==id&&seen_(s,q)!=seen_(*b,q))u=true;}}
        else if(colr(h))u=s.pw[i];else if(h==NUL||h==POW){for(int d=0;d<4;d++){int n=step(i,d);if(n>=0&&(sens(s.c[n])||colr(s.c[n])||(h==POW&&(beltblk(s.c[n])||s.p[n]!=NO))))u=true;}}
        else if(s.p[i]!=NO){int n=step(i,s.p[i]);u=n>=0&&s.hd[n]!=NO&&b;}
        if(u)used.insert(id);}};
    look(s,nullptr);for(char m:r.path){S b=s;if(m=='E')press(s);else walk(s,string("RLDU").find(m));look(s,&b);if(b.pls.size()&&!won(s)){set<int> now;for(int i=0;i<N;i++)if(s.c[i]!=NO||s.p[i]!=NO)now.insert(s.id[i]);for(int i=0;i<N;i++)if((b.c[i]!=NO||b.p[i]!=NO)&&all.count(b.id[i])&&!now.count(b.id[i]))used.insert(b.id[i]);}}
    bool bel=false,car=false;for(int i=0;i<N;i++)if(isbelt(s0,i)||beltblk(s0.c[i]))bel=true;if(bel){S q=s0;for(char m:r.path){S b=q;if(m=='E'){press(q);if(b.pls!=q.pls)car=true;for(int i=0;i<N;i++)if(isbelt(b,i)&&b.c[i]!=NO&&b.id[i]!=q.id[i])car=true;}else walk(q,string("RLDU").find(m));}}
    r.waste=bel&&!car?2:0;for(int x:all)r.waste+=!used.count(x);for(int i=0;i<N;i++)if((s0.f[i]==F_TOG||s0.c[i]==TOG)&&!used.count(100000+i))r.waste++;}
  {S s=s0;set<string> kinds;for(char m:r.path){S b=s;int k=0;vector<int> g;if(m=='E'){press(s);r.e++;}else{k=walk(s,string("RLDU").find(m),&g);if(k==2)r.push++;}bool ev=false;auto K_=[&](const char*q){kinds.insert(q);ev=true;};
      for(int i=0;i<N;i++){if(s.hd[i]!=b.hd[i])K_("piston");if((s.c[i]==TOG)!=(b.c[i]==TOG))K_("door");if(live(s,i)!=live(b,i))K_("fire");if(isbelt(s,i)&&isbelt(b,i)&&running(s,i)!=running(b,i))K_("belt");if(isbelt(s,i)!=isbelt(b,i))K_("belt");
        if(sens(b.c[i])&&s.c[i]==b.c[i])for(int d=0;d<4;d++)if(b.sides[i]>>d&1){int q=step(i,d);if(q>=0&&(occ(s,q)||at(s,q))!=(occ(b,q)||at(b,q)))kinds.insert(b.c[i]==BLI?"B":b.c[i]==SWI?"S":"I");}}
      if(m=='E'&&s.pls!=b.pls)K_("ride");if(k==2)for(int a:g)if(!isp_(a)){string z="push ";z+=(char)PCH[min(33,code(b,a))];kinds.insert(z);}if(ev)r.events++;}r.kinds=kinds.size();r.what="";for(auto&k:kinds)r.what+=(r.what.size()?",":"")+k;}
  // a decision is one key held: a straight push of any length, or one E. The random player picks among those.
  ed.resize(n);for(int u=0;u<n;u++){vector<int> o;for(auto&e:ed[u]){int v=e.v,to=e.to;if(!HAS(o,v))o.push_back(v);if(e.m<4)for(int g=0;g<20&&!win[v];g++){int nx=-1;for(auto&x:ed[v])if(x.m==e.m&&x.at==to){nx=x.v;to=x.to;break;}if(nx<0)break;v=nx;if(v!=u&&!HAS(o,v))o.push_back(v);}}out[u]=o;}
  {vector<int> d(n,-1);vector<int> q{0};d[0]=0;for(size_t i=0;i<q.size();i++){int u=q[i];if(win[u]){r.acts=d[u];break;}for(int v:out[u])if(d[v]<0){d[v]=d[u]+1;q.push_back(v);}}}
  int T=2*r.acts+4;vector<double> p(n,0),q(n,0);p[0]=1;double W=0;for(int t=0;t<T;t++){fill(q.begin(),q.end(),0);for(int u=0;u<n;u++)if(p[u]>1e-15&&out[u].size()){double x=p[u]/out[u].size();for(int v:out[u])if(win[v])W+=x;else q[v]+=x;}swap(p,q);}
  r.hard=-log2(max(W,1e-15));return r;}
F fe(const S&s,size_t cap,bool rest=true){return s.pls.size()==1?feel1(s,cap,rest):feel(s,cap*4,rest);}
void line(const L&l,const F&r){printf("== %s %s (%dx%d): %s len %d acts %d E %d push %d events %d kinds %d | hard %.1f lost %.0f%% | %zu states | %s\n   %s\n",l.id.c_str(),l.name.c_str(),W,H,r.big?"BIG":r.len<0?"NONE":"",r.len,r.acts,r.e,r.push,r.events,r.kinds,r.hard,100*r.lost,r.states,r.what.c_str(),r.path.c_str());}
static const int DX_[4]={1,-1,0,0},DY_[4]={0,0,1,-1};
int main(int ac,char**av){ifstream f(av[1]);string all((istreambuf_iterator<char>(f)),{});bool vary=false,trim=false;set<string> want;int sec=45;for(int i=2;i<ac;i++){string a=av[i];if(a=="--vary")vary=true;else if(a=="--trim")trim=true;else if(a=="--sec")sec=atoi(av[++i]);else if(a=="--cap")CAP=atoi(av[++i]);else if(a=="--seed")SEED=atoi(av[++i]);else if(a=="--top")TOP=atoi(av[++i]);else if(a=="--jobs")JOBS=atoi(av[++i]);else want.insert(a);}
  map<string,vector<array<string,2>>> slots;{stringstream q(all);string s,id;while(getline(q,s)){if(s.rfind("= ",0)==0)id=s.substr(2,s.find(' ',2)-2);else if(s[0]==':'){stringstream z(s.substr(1));string x,y,c;z>>x>>y>>c;slots[id].push_back({x+" "+y,c});}}}
  string cl;{stringstream q(all);string s;while(getline(q,s))if(s[0]!=':')cl+=s+"\n";}stringstream g(cl);auto v=readset(g);
  for(auto&l:v){if(want.size()&&!want.count(l.id))continue;S s=load(l);if(trim){ // take out, one at a time, every piece, wire and inner wall the level doesn't need
      L c=l;S s1=load(c);int loose=0;for(int i=0;i<N;i++)loose+=s1.c[i]==BLK&&!s1.bed[i];F r=fe(s1,12000);bool again=true;auto fl=[&](char h){return h=='.'||h=='@'||h=='*'||h=='f'||h=='>'||h=='<'||h=='v'||h=='^';};
      while(again){again=false;for(int y=1;y<(int)c.rows.size()-1;y++)for(int x=0;x<(int)c.rows[y].size();x++){char h=c.rows[y][x];if(h=='.'||h=='k'||h=='@'||h=='*')continue;
          int w=0;for(int d=0;d<4;d++){int X=x+DX_[d],Y=y+DY_[d];if(X<0||Y<0||X>=(int)c.rows[y].size()||!fl(c.rows[Y][X]))w++;}
          for(char to:string(w>=3?"k.":".k")){if(to=='.'&&w==4)continue;L d=c;d.rows[y][x]=to;S t=load(d);if(t.quirk||t.dead)continue;int lo=0;for(int i=0;i<N;i++)lo+=t.c[i]==BLK&&!t.bed[i];if(lo>loose)continue;F q=fe(t,12000);if(q.len!=r.len||q.big||q.hard<r.hard*.93||q.waste>r.waste)continue;c=d;r=q;again=true;break;}}}
      printf("= %s %s\n",l.id.c_str(),l.name.c_str());for(auto&z:c.rows)printf("%s\n",z.c_str());for(auto&z:c.under)printf("& %d %d %c\n",z[0],z[1],(char)z[2]);printf("; hard %.1f len %d acts %d kinds %d waste %d lost %.0f%% | %s\n\n",r.hard,r.len,r.acts,r.kinds,r.waste,100*r.lost,r.what.c_str());fflush(stdout);continue;}
    if(!vary){line(l,fe(s,60000));continue;}
    auto&sl=slots[l.id];double tot=1;for(auto&q:sl)tot*=q[1].size();mutex mu;vector<pair<double,pair<L,F>>> best;auto t0=chrono::steady_clock::now();atomic<long> ctr{0};
    auto left=[&]{return chrono::duration<double>(chrono::steady_clock::now()-t0).count()<sec;};
    // one board: its score, or a very low one
    auto eval=[&](const L&c,F&r,double cur)->double{S t=load(c);if(t.quirk||t.dead)return -200;r=fe(t,CAP);int lo=0;for(auto&z:sl){int x,y;sscanf(z[0].c_str(),"%d %d",&x,&y);lo+=c.rows[y][x]!='.';}if(r.len<0)return (r.big?-110-lo:-100)+r.cov;if(r.big)return -90-lo;if(r.len>70)return -80;
        double sc=min(r.hard,20.)*2+min(r.acts,14)*1.+r.kinds*2+min(r.events,10)*.7-max(0,r.len-40)*.6;
        int idle=0;S q0=load0(c);if(sc>12&&sc>cur-4)for(int i=0;i<N;i++){int h=q0.c[i];if(!(sens(h)||h==NUL||h==SML||h==TEL||h==POW||q0.p[i]!=NO||h==OFF||h==SLM))continue;S u=q0;u.c[i]=u.p[i]=NO;u.id[i]=NO;upd(u);settle(u);if(u.quirk||u.dead)continue;F x=fe(u,CAP,false);if(x.len==r.len)idle++;}
        r.idle=idle;return r.score=sc-idle*5-r.waste*8-max(0,lo-5)*1.5;};
    QUICK=true;
    auto work=[&](int j){u64 rs=mix(j*7919+SEED);auto rnd=[&](int n){rs=mix(rs+1);return int(rs%n);};
      auto put=[&](L&c,int q,char h){int x,y;sscanf(sl[q][0].c_str(),"%d %d",&x,&y);c.rows[y][x]=h;};auto get=[&](const L&c,int q){int x,y;sscanf(sl[q][0].c_str(),"%d %d",&x,&y);return c.rows[y][x];};
      while(left()){L c=l;for(size_t q=0;q<sl.size();q++){auto&z=sl[q][1];put(c,q,z[0]=='.'&&rnd(100)<65?'.':z[rnd(z.size())]);}F r;double sc=eval(c,r,-1e9);ctr++;int stale=0;
        while(left()&&stale<250){L d=c;int k=1+rnd(3);for(int e=0;e<k;e++){int q=rnd(sl.size());if(rnd(3)==0){int p=rnd(sl.size());char A=get(d,p),B=get(d,q);if(sl[q][1].find(A)!=string::npos&&sl[p][1].find(B)!=string::npos){put(d,p,B);put(d,q,A);}}else put(d,q,sl[q][1][rnd(sl[q][1].size())]);}
          if(d.rows==c.rows)continue;F f;double x=eval(d,f,sc);ctr++;if(x>sc)stale=0;else stale++;if(x>=sc||(x>-50&&rnd(1000)<1000*exp((x-sc)/1.5))){c=d;sc=x;r=f;if(x>0){lock_guard<mutex> lk(mu);bool dup=false;for(auto&b:best)if(b.second.first.rows==c.rows)dup=true;if(!dup){best.push_back({x,{c,r}});sort(best.begin(),best.end(),[](auto&a,auto&b){return a.first>b.first;});if(best.size()>TOP)best.resize(TOP);}}}}
      }};
    vector<thread> th;for(int j=0;j<JOBS;j++)th.emplace_back([&,j]{load(l);work(j);});for(auto&t:th)t.join();
    printf("#### %s: %.0f boards, tried %ld\n",l.id.c_str(),tot,(long)ctr);load(l);for(auto&b:best){printf("score %.1f idle %d waste %d ",b.first,b.second.second.idle,b.second.second.waste);line(b.second.first,b.second.second);for(auto&r:b.second.first.rows)printf("%s\n",r.c_str());for(auto&u:b.second.first.under)printf("& %d %d %s\n",u[0],u[1],u[2]==5||u[2]==F_TOG?"f":u[2]==0?">":u[2]==1?"<":u[2]==2?"v":"^");}fflush(stdout);}}
