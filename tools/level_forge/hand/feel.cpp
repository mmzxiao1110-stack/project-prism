// How hard does a level feel? Explores all of it, joins positions Nano can stroll between
// into one, and works out how likely someone who tries things at random is to win.
//   ./feel <set.txt> [ids]        one line per level
//   ./feel <set.txt> --vary [ids] lines ": x y ABC" are slots: tries the letters there, shows the best boards
#define main sim_main
#include "sim.cpp"
#undef main
#include <cmath>
#include <chrono>
#include <thread>
#include <mutex>
#include <atomic>
struct F{int len=-1,acts=0,e=0,push=0,events=0,kinds=0,idle=0;size_t states=0,regs=0;double hard=0,lost=0;bool big=false,quirk=false;string path;double score=0;};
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
void line(const L&l,const F&r){printf("== %s %s (%dx%d): %s len %d acts %d E %d push %d events %d kinds %d | hard %.1f lost %.0f%% | %zu states\n   %s\n",l.id.c_str(),l.name.c_str(),W,H,r.big?"BIG":r.len<0?"NONE":"",r.len,r.acts,r.e,r.push,r.events,r.kinds,r.hard,100*r.lost,r.states,r.path.c_str());}
int main(int ac,char**av){ifstream f(av[1]);string all((istreambuf_iterator<char>(f)),{});bool vary=false;set<string> want;int sec=45;for(int i=2;i<ac;i++){string a=av[i];if(a=="--vary")vary=true;else if(a=="--sec")sec=atoi(av[++i]);else want.insert(a);}
  map<string,vector<array<string,2>>> slots;{stringstream q(all);string s,id;while(getline(q,s)){if(s.rfind("= ",0)==0)id=s.substr(2,s.find(' ',2)-2);else if(s[0]==':'){stringstream z(s.substr(1));string x,y,c;z>>x>>y>>c;slots[id].push_back({x+" "+y,c});}}}
  string cl;{stringstream q(all);string s;while(getline(q,s))if(s[0]!=':')cl+=s+"\n";}stringstream g(cl);auto v=readset(g);
  for(auto&l:v){if(want.size()&&!want.count(l.id))continue;S s=load(l);if(!vary){line(l,feel(s,120000));continue;}
    auto&sl=slots[l.id];double tot=1;for(auto&q:sl)tot*=q[1].size();mutex mu;vector<pair<double,pair<L,F>>> best;auto t0=chrono::steady_clock::now();atomic<long> ctr{0};
    auto work=[&](int j){u64 rs=j*7919+1;while(true){long k=ctr++;if(tot<=4e5?k>=tot:chrono::duration<double>(chrono::steady_clock::now()-t0).count()>sec)break;if(chrono::duration<double>(chrono::steady_clock::now()-t0).count()>sec)break;
        L c=l;long z=k;for(auto&q:sl){int x,y;sscanf(q[0].c_str(),"%d %d",&x,&y);int i;if(tot<=4e5){i=z%q[1].size();z/=q[1].size();}else{rs=mix(rs+k);i=rs%q[1].size();}c.rows[y][x]=q[1][i];}
        int np=0,pr=0;for(auto&r:c.rows)for(char h:r){np+=h=='@';pr+=h=='*';}if(np!=(int)l.rows.size()&&np<1)continue;if(pr!=1)continue;
        S t=load(c);if(t.quirk||t.dead)continue;F r=feel(t,25000);if(r.len<0||r.big||r.len>60)continue;
        // every machine part must matter: without it the shortest way changes
        int idle=0;S q0=load0(c);for(int i=0;i<N;i++){int h=q0.c[i];if(!(sens(h)||h==NUL||h==SML||h==TEL||h==POW||q0.p[i]!=NO||h==OFF||h==SLM))continue;S u=q0;u.c[i]=u.p[i]=NO;if(q0.p[i]!=NO&&q0.hd[max(0,step(i,q0.p[i]))]!=NO)continue;upd(u);settle(u);if(u.quirk||u.dead)continue;F x=feel(u,25000,false);if(x.len==r.len&&!x.big)idle++;}
        r.idle=idle;r.score=r.hard*1.5+r.kinds*2+r.events*.6-idle*6-max(0,r.len-3*r.acts)*.3-max(0,r.len-40)*.5;lock_guard<mutex> lk(mu);best.push_back({r.score,{c,r}});sort(best.begin(),best.end(),[](auto&a,auto&b){return a.first>b.first;});if(best.size()>4)best.resize(4);}};
    vector<thread> th;for(int j=0;j<4;j++)th.emplace_back([&,j]{load(l);work(j);});for(auto&t:th)t.join();
    printf("#### %s: %.0f boards, tried %ld\n",l.id.c_str(),tot,(long)ctr);load(l);for(auto&b:best){printf("score %.1f idle %d ",b.first,b.second.second.idle);line(b.second.first,b.second.second);for(auto&r:b.second.first.rows)printf("%s\n",r.c_str());for(auto&u:b.second.first.under)printf("& %d %d %s\n",u[0],u[1],u[2]==5||u[2]==F_TOG?"f":u[2]==0?">":u[2]==1?"<":u[2]==2?"v":"^");}fflush(stdout);}}
