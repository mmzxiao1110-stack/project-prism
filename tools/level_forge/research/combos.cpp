// Looks for effects that need several pieces at once. It drops 2-4 units
// (a unit = one piece, or a working part such as a live wire or a plate) near
// each other on an open board, plays random keys, and writes down every effect
// that does NOT happen with any one of the units taken away.
//   g++ -O3 -march=native -std=c++17 -o combos combos.cpp && ./combos <units 2-4> <seconds> <seed>
#define main sim_main
#include "../hand/sim.cpp"
#undef main
struct Unit{string n;vector<pair<pair<int,int>,char>> c;};
vector<Unit> U;
void add(string n,vector<string> r){Unit u;u.n=n;for(int y=0;y<(int)r.size();y++)for(int x=0;x<(int)r[y].size();x++)if(r[y][x]!=' ')u.c.push_back({{x,y},r[y][x]});U.push_back(u);}
Unit turn(Unit u,int k){string a="RLDU><v^",b="DULRv^<>"; while(k--)for(auto&q:u.c){q.first={-q.first.second,q.first.first};size_t z=a.find(q.second);if(z!=string::npos)q.second=b[z];}return u;}
string evs(S s,const string&mv,set<string>&out,int&last){ // the effects, one label each
  string all;
  for(size_t m=0;m<mv.size();m++){S b=s;vector<int> g;int k=0;if(mv[m]=='E')press(s);else k=walk(s,string("RLDU").find(mv[m]),&g);
    if(s.quirk)break; map<int,int> at0,at1;for(int i=0;i<N;i++){if(b.id[i]!=NO&&b.c[i]<BLT)at0[b.id[i]]=i;if(s.id[i]!=NO&&s.c[i]<BLT)at1[s.id[i]]=i;}
    auto L=[&](string x){if(out.insert(x).second)last=m;};
    for(auto&q:at0){char c=PCH[code(b,q.second)>=26&&code(b,q.second)<30?code(b,q.second)-4:code(b,q.second)];string n(1,string("RLDU").find(c)!=string::npos?'R':c);if(n=="b")n="r";
      auto it=at1.find(q.first);if(it==at1.end())L("burns "+n);
      else if(it->second!=q.second){int d=abs(it->second%W-q.second%W)+abs(it->second/W-q.second/W);bool ing=false;for(int a:g)if(a==q.second)ing=true;
        if(c=='t'&&d>1)L("teleport flies"+string(ing?"":" (not pushed by you)"));else if(!ing)L(n+" moves"+(mv[m]=='E'?" on E":" on a step")+(d>1?" 2+":""));}}
    if(s.pls.size()<b.pls.size())L("Nano pops");
    for(int p:b.pid){int x=-1,y=-1;for(size_t q=0;q<b.pid.size();q++)if(b.pid[q]==p)x=b.pls[q];for(size_t q=0;q<s.pid.size();q++)if(s.pid[q]==p)y=s.pls[q];
      if(x>=0&&y>=0){int d=abs(x%W-y%W)+abs(x/W-y/W);if(mv[m]=='E'&&d)L("Nano carried on E");else if(mv[m]!='E'&&d>1)L("Nano shoved on a step");}}
    for(int i=0;i<N;i++){ if(s.hd[i]!=NO&&b.hd[i]==NO&&mv[m]=='E')L("piston fires on E");else if(s.hd[i]!=NO&&b.hd[i]==NO&&!k)L("piston fires");else if(s.hd[i]!=NO&&b.hd[i]==NO)L("piston fires on a step");
      if(s.c[i]==TOG&&b.c[i]!=TOG)L("toggle rises");if(b.c[i]==TOG&&offt(s,i))L("toggle drops");
      if(live(s,i)&&!live(b,i)&&b.c[i]==KIL)L("kill lights");if(live(b,i)&&s.c[i]==KIL&&!live(s,i))L("kill goes out");
      if(running(s,i)&&!running(b,i))L("belt starts");if(running(b,i)&&!running(s,i))L("belt stops");
      if(s.c[i]==POW&&b.c[i]==POW&&s.id[i]==b.id[i]&&works(s,i)!=works(b,i))L(works(s,i)?"power turns on":"power turns off");
      if(colr(s.c[i])&&s.id[i]==b.id[i]&&s.c[i]==b.c[i]&&mv[m]=='E')L("colour stays on E");}
    if(won(s)){L("wins");break;} if(s.dead)break;}
  return all;}
#ifdef COMBOS_LIB
int combos_main(int ac,char**av){
#else
int main(int ac,char**av){
#endif
  int k=atoi(av[1]);double secs=atof(av[2]);mt19937 R(atoi(av[3]));
  add("grey",{"g"});add("grey2",{"gg"});add("slime",{"s"});add("teleport",{"t"});add("small",{"o"});add("black",{"k"});add("null",{"X"});add("kill",{"K"});add("kills",{"KKK"});add("toggle",{"f"});add("toggles",{"fff"});
  add("power",{"P"});add("prism",{"*"});add("Nano2",{"@"});add("wire",{"rr"});add("live wire",{"Prr"});add("signal",{"PrW"});add("red signal",{"Pr1"});add("piston",{"R"});add("arm",{"PrWR"});add("red arm",{"Pr1R"});add("junction",{"W"});add("red junction",{"1"});add("wall",{"kJ"});
  add("plate",{"SP"});add("sensor",{"BP"});add("counter",{"IP"});add("switch",{"S"});add("belt",{">>>"});add("live belt",{">>>"," P "});add("plate belt",{" S "," P ",">>>"});
  W=9;H=7;N=W*H;grid(); auto t0=chrono::steady_clock::now(); map<string,pair<int,string>> best;map<string,int> num; long n=0;
  while(chrono::duration<double>(chrono::steady_clock::now()-t0).count()<secs){ n++;
    vector<int> us;for(int i=0;i<k;i++)us.push_back(R()%U.size()); vector<map<int,char>> put(k);map<int,char> all;bool ok=true; int px=2+R()%5,py=1+R()%5;
    for(int i=0;i<k&&ok;i++){Unit u=turn(U[us[i]],R()%4);bool set_=false;for(int tr=0;tr<12&&!set_;tr++){int ox=1+R()%7,oy=1+R()%5;map<int,char> c;bool f=true,near=i==0;
          for(auto&q:u.c){int x=ox+q.first.first,y=oy+q.first.second;if(x<0||y<0||x>=W||y>=H||all.count(y*W+x)||(x==px&&y==py)){f=false;break;}c[y*W+x]=q.second;for(int d=0;d<4;d++){int m=step(y*W+x,d);if(m>=0&&all.count(m))near=true;}}
          if(f&&(near||tr>8)){put[i]=c;all.insert(c.begin(),c.end());set_=true;}}ok=set_;}
    if(!ok)continue; string mv;for(int i=0;i<7;i++)mv+="RLDUE"[R()%5];
    auto mk=[&](int skip){S s;blank(s);s.pls={py*W+px};s.pid={0};for(int i=0;i<k;i++)if(i!=skip)for(auto&q:put[i]){char c=q.second;int z=q.first;if(c=='f')s.f[z]=F_TOG;else if(c=='@'){s.pid.push_back(s.pls.size());s.pls.push_back(z);}else{size_t p=PCH.find(c);if(p>=10&&p<14)s.f[z]=p-10;else place(s,z,p);}}upd(s);settle(s);s.quirk=false;return s;};
    S s=mk(-1);if(s.dead)continue; set<string> ev;int last=0;evs(s,mv,ev,last);if(ev.empty())continue; set<string> less;for(int i=0;i<k;i++){int l;evs(mk(i),mv,less,l);}
    vector<string> nm;for(int u:us)nm.push_back(U[u].n);sort(nm.begin(),nm.end());string key;for(auto&x:nm)key+=(key.size()?" + ":"")+x;
    for(auto&e:ev)if(!less.count(e)){string q=key+" => "+e;num[q]++; // shortest key list that still does it
        size_t len=mv.size();for(size_t z=1;z<mv.size();z++){set<string> x;int l;evs(s,mv.substr(0,z),x,l);if(x.count(e)){len=z;break;}}
        auto it=best.find(q);if(it==best.end()||(int)len<it->second.first){string o;S s0=s;for(int y=0;y<H;y++){for(int x=0;x<W;x++){int i=y*W+x;int c=code(s0,i);char h=PCH[c];if(c==30)h=s0.hd[i]<2?'-':'|';else if(c>=26)h="RLDU"[c-26];if(c>=10&&c<14)h="}{!~"[c-10];if(c==0&&s0.f[i]>=0)h=offt(s0,i)?'f':"><v^"[s0.f[i]];if(c==20&&live(s0,i))h='%';if(at(s0,i))h='@';o+=h;}o+='/';}best[q]={len,mv.substr(0,len)+" "+o};}}
  }
  fprintf(stderr,"%ld boards, %zu effects\n",n,best.size()); for(auto&b:best)printf("%d\t%s\t%d\t%s\n",num[b.first],b.first.c_str(),b.second.first,b.second.second.c_str());
  return 0;
}
