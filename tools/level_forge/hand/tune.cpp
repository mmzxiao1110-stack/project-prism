// Nudges a hand-drawn level: moves a loose piece a few cells, slides a doorway
// along its wall, or adds / takes a wall cell that touches a wall, and keeps
// what makes the shortest solution longer. The machines (wires, plates, belts,
// doors) stay as drawn, every wall stays one locked piece.
//   g++ -O3 -march=native -std=c++17 -pthread -o tune tune.cpp
//   ./tune <set.txt> <id> [--secs N] [--cap N] [--seed N] [--jobs N] [--walls 0/1] [--keep "o"]   (prints the level it ends with)
// A line "; x y x y ..." in a level pins those cells: they never change.
#define NO_MAIN
#include "deep.cpp"
static set<pair<int,int>> LOOSE;
struct Ev{double sc=-1e9;size_t len=0,states=0;string path;Tale t;};
static int LUMP0=0,FILL0=0;static vector<string> DRAWN; // the walls as I drew them: every changed cell costs
static int strayed(const L&l){auto w=[](char c){return c=='k'||c=='J';};int n=0;for(size_t y=0;y<DRAWN.size();y++)for(size_t x=0;x<DRAWN[y].size();x++)n+=w(DRAWN[y][x])!=w(l.rows[y][x]);return n;}
int lumps(const L&l){int n=0;auto w=[&](int x,int y){char c=l.rows[y][x];return c=='k'||c=='J';};for(int y=0;y+1<H;y++)for(int x=0;x+1<W;x++)n+=w(x,y)&&w(x+1,y)&&w(x,y+1)&&w(x+1,y+1);return n;}
Ev eval(const L&l,size_t cap){Ev e;S s0=load0(l);machines(l,LOOSE);upd(s0);for(int i=0;i<N;i++)if(l.rows[i/W][i%W]=='k'&&!s0.bed[i])return e;
  S s=s0;settle(s);if(s.dead||won(s)||s.quirk)return e;struct{string path;size_t states;}d;int acts=0;
  if(s.pls.size()==1){Quo z;z.run(s,cap,MACH);if(z.win<0||z.broke||z.path.empty()||z.path=="?")return e;d.path=z.path;d.states=z.states;acts=z.acts;
    bool col=false;for(auto&r:l.rows)for(char c:r)col|=c=='1'||c=='2'||c=='K'; // fewest actions isn't fewest keys: E or a step over dark fire can be a way round
    if(col){Deep x;x.jobs=1;x.strict=true;x.run(s,cap,false);if(x.broke>=0)return e;if(x.win>=0&&x.path.size()&&x.path.size()<d.path.size()){d.path=x.path;}}}
  else{Deep x;x.jobs=1;x.strict=true;x.run(s,cap,false);if(x.win<0||x.path.empty())return e;d.path=x.path;d.states=x.states;}

  e.len=d.path.size();e.path=d.path;e.states=d.states;e.t=tale(s,d.path);int fill=0;for(auto&r:l.rows)for(char c:r)fill+=c=='k'||c=='J';
  int room=0;for(int i=0;i<N;i++)room+=s0.c[i]!=BLK;(void)room;
  int A=e.t.push+e.t.e;if(s.pls.size()>1)A+=e.t.split/2;e.sc=3.0*min(A,60)+0.25*min<int>(e.len,150)-0.5*max(0,(int)e.len-6*A-40)+1.0*min(e.t.door+e.t.obs+e.t.piston+e.t.ride,20)+4.0*e.t.pushed.size()+7.0*min<int>(e.t.doors.size(),6)+7.0*e.t.outs.size()+5.0*min<int>(e.t.moved.size(),8)-0.3*fill-4.0*max(0,lumps(l)-LUMP0)-1.5*max(0,fill-FILL0-8)-2.0*strayed(l);return e;}
int main(int ac,char**av){
  ifstream f(av[1]);string id=av[2];double secs=60;size_t cap=200000;int jobs=4,seed=1,walls=1,vary=1;
  for(int i=3;i<ac;i++){string a=av[i];if(a=="--secs")secs=atof(av[++i]);else if(a=="--cap")cap=atol(av[++i]);else if(a=="--seed")seed=atoi(av[++i]);else if(a=="--jobs")jobs=atoi(av[++i]);else if(a=="--vary")vary=atoi(av[++i]);else if(a=="--walls")walls=atoi(av[++i]);}
  string txt,line;vector<L> v;set<pair<int,int>> pin;{stringstream b;bool in=false;while(getline(f,line)){if(line.rfind("= ",0)==0)in=line.substr(2,line.find(' ',2)-2)==id;if(in){if(line[0]==';'){stringstream q(line.substr(1));int x,y;while(q>>x>>y)pin.insert({x,y});}else b<<line<<"\n";}}v=readset(b);}
  if(v.empty()){puts("no such level");return 1;} LOOSE=looseof(av[1],id);L cur=v[0];{size_t w=0;for(auto&r:cur.rows)w=max(w,r.size());for(auto&r:cur.rows)r.resize(w,'.');} load0(cur);
  auto un=[&](const L&l,int x,int y){for(auto&u:l.under)if(u[0]==x&&u[1]==y)return true;return false;};
  // the machines stay as drawn: pin every cell round them
  for(int y=0;y<H;y++)for(int x=0;x<W;x++){machines(cur,LOOSE);if(MACH[y*W+x])for(int a=-1;a<2;a++)for(int b=-1;b<2;b++){int X=x+a,Y=y+b;if(X>=0&&Y>=0&&X<W&&Y<H&&(cur.rows[Y][X]=='k'||cur.rows[Y][X]=='J'||cur.rows[Y][X]=='*'||cur.rows[Y][X]=='X'))pin.insert({X,Y});}}
  LUMP0=lumps(cur);for(auto&r:cur.rows)for(char c:r)FILL0+=c=='k'||c=='J';
  DRAWN=cur.rows;const L drawn=cur;
  Ev best=eval(cur,cap*2);Ev start=best;L cb=cur;Ev ce=best; auto t0=chrono::steady_clock::now();mutex mu;long tried=0,won_=0;
  auto el=[&]{return chrono::duration<double>(chrono::steady_clock::now()-t0).count();};
  set<string> seenl;
  auto work=[&](int j){mt19937 R(seed*100+j);
    while(el()<secs){L l;{lock_guard<mutex> g(mu);l=cur;}
      auto at=[&](int x,int y)->char{return x<0||y<0||x>=W||y>=H?'k':l.rows[y][x];};auto wall=[&](char c){return c=='k'||c=='J';};
      int n=R()%3==0?2:1; if(ce.sc<-1e8)n=1+R()%6; if(vary&&R()%9==0){ // a machine gets another part in the same place
        for(int tr=0;tr<100;tr++){int x=R()%W,y=R()%H;char c=l.rows[y][x];if(pin.count({x,y})||un(l,x,y))continue;char z=0;bool sn=false;for(int d=0;d<4;d++)if(string("SIB").find(at(x+DX[d],y+DY[d]))!=string::npos)sn=true;
          if(c=='S')z='I';else if(c=='I')z='S';else if(c=='1'||c=='2'||c=='W')z="12W"[R()%3];else if(c=='>')z='<';else if(c=='<')z='>';else if(c=='^')z='v';else if(c=='v')z='^';else if(c=='X'&&sn)z='k';else if(c=='k'&&sn&&R()%2)z='X';else if(c=='r'&&R()%4==0)z='b';
          if(z&&z!=c){l.rows[y][x]=z;break;}}n=R()%2;}
      bool ok=true;
      for(int q=0;q<n&&ok;q++){int r=R()%10;ok=false;
        for(int tr=0;tr<200&&!ok;tr++){int x=R()%W,y=R()%H;char c=l.rows[y][x];if(pin.count({x,y}))continue;
          auto lone=[&]{for(int d=0;d<4;d++){char z=at(x+DX[d],y+DY[d]);if(z!='.'&&!wall(z)&&z!='@'&&z!='o')return false;}return true;};
          if(r<6||!walls){ // a loose piece goes elsewhere
            if(c=='.'||wall(c)||c=='*'||c=='f'||c=='K'||string("><v^1W2").find(c)!=string::npos||un(l,x,y))continue; if(string("ogst#X@").find(c)==string::npos&&!lone())continue; if(c=='X'&&!lone())continue;
            int rad=1+R()%4,a=x+(int)(R()%(2*rad+1))-rad,b=y+(int)(R()%(2*rad+1))-rad;if(a<0||b<0||a>=W||b>=H||pin.count({a,b}))continue;char z=l.rows[b][a];if(un(l,a,b))continue;
            if(z=='.'||(z!=c&&string("ogst#X@").find(z)!=string::npos&&R()%3==0)){l.rows[y][x]=z;l.rows[b][a]=c;ok=true;}}
          else if(r<8){ // a doorway slides along its wall
            if(c!='.')continue;int d=R()%4;char z=at(x+DX[d],y+DY[d]);if(!wall(at(x+DX[d^1],y+DY[d^1]))||z!='k'||x+DX[d]<0||y+DY[d]<0||x+DX[d]>=W||y+DY[d]>=H||pin.count({x+DX[d],y+DY[d]}))continue;l.rows[y][x]='k';l.rows[y+DY[d]][x+DX[d]]='.';ok=true;}
          else{ // a straight wall gets one cell longer or shorter at its open end (never a lump)
            if(c!='.'&&c!='k')continue;int d=R()%4;bool grow=c=='.';if(!wall(at(x+DX[d],y+DY[d])))continue;int p1=d<2?2:0,p2=p1+1;
            if(wall(at(x+DX[p1],y+DY[p1]))||wall(at(x+DX[p2],y+DY[p2]))||wall(at(x+DX[d^1],y+DY[d^1])))continue;
            int a=x+DX[d],b=y+DY[d];bool in=a>=0&&b>=0&&a<W&&b<H; if(!in&&!grow)continue;
            if(grow&&in){ // it goes on in the same line, or starts a new wall square off a longer one
              bool line_=wall(at(a+DX[d],b+DY[d])),cross=wall(at(a+DX[p1],b+DY[p1]))&&wall(at(a+DX[p2],b+DY[p2]));if(!line_&&!cross)continue;
              if(wall(at(x+DX[p1]+DX[d^1],y+DY[p1]+DY[d^1]))||wall(at(x+DX[p2]+DX[d^1],y+DY[p2]+DY[d^1])))continue;}
            l.rows[y][x]=grow?'k':'.';ok=true;}
        }}
      if(!ok)continue;string k;for(auto&r:l.rows)k+=r;{lock_guard<mutex> g(mu);if(!seenl.insert(k).second)continue;}
      Ev e=eval(l,cap);lock_guard<mutex> g(mu);tried++;if(e.sc<-1e8)continue;won_++; double T=6.0*max(0.0,1-el()/(secs*0.8));
      if(e.sc>ce.sc-(T>0?T*-log((R()%10000+1)/10001.0)*0.5:0)){cur=l;ce=e;} if(e.sc>best.sc){best=e;cb=l;}
      if(ce.sc<best.sc-25){cur=cb;ce=best;}
    }};
  vector<thread> th;for(int j=0;j<jobs;j++)th.emplace_back(work,j);for(auto&t:th)t.join();
  // put back every wall that didn't matter
  if(best.sc>-1e8)for(int k=0;k<2;k++)for(int i=0;i<N&&el()<secs*1.25;i++){int x=i%W,y=i/W;char a=drawn.rows[y][x],b=cb.rows[y][x];bool wa=a=='k'||a=='J',wb=b=='k'||b=='J';if(wa==wb||(!wa&&!wb)||(!wb&&b!='.'))continue;L l=cb;l.rows[y][x]=wa?a:'.';Ev e=eval(l,cap);if(e.sc>=best.sc-4){best=e;cb=l;}}
  printf("= %s %s\n",cb.id.c_str(),cb.name.c_str());for(auto&r:cb.rows)puts(r.c_str());for(auto&u:cb.under)printf("& %d %d %c\n",u[0],u[1],u[2]==F_TOG?'f':"><v^"[u[2]]);
  printf("| was %zu now %zu inputs: %d push %d E, door %d (%zu) obs %d (%zu) moved %zu piston %d ride %d burnt %d split %d pushes %s, %zu states (%ld tried, %ld solvable)\n| %s\n",start.len,best.len,best.t.push,best.t.e,best.t.door,best.t.doors.size(),best.t.obs,best.t.outs.size(),best.t.moved.size(),best.t.piston,best.t.ride,best.t.burnt,best.t.split,string(best.t.pushed.begin(),best.t.pushed.end()).c_str(),best.states,tried,won_,best.path.c_str());
}
