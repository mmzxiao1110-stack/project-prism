// recipe <file>: plays the boards of docs/COMBOS.txt ("= id title", "| text", "/ keys", rows) and
// prints what happens, step by step.   g++ -O2 -std=c++17 -o recipe recipe.cpp
#define COMBOS_LIB
#include "combos.cpp"
string pic(const S&s0,int y){string o;for(int x=0;x<W;x++){int i=y*W+x,c=code(s0,i);char h=PCH[c];if(c==30)h=s0.hd[i]<2?'-':'|';else if(c>=26)h=PCH[c-4];else if(s0.c[i]==KIL)h=live(s0,i)?'%':'K';if(h=='.'&&offt(s0,i))h='f';if(h=='.'&&isbelt(s0,i))h="><v^"[s0.f[i]];if(at(s0,i))h='@';o+=h;}return o;}
int main(int ac,char**av){ ifstream f(av[1]);string l;vector<array<string,3>> h;vector<vector<string>> rows;
  while(getline(f,l)){if(l.rfind("= ",0)==0){h.push_back({l.substr(2),"",""});rows.push_back({});}else if(h.empty()||l.empty())continue;else if(l[0]=='|')h.back()[1]=l;else if(l[0]=='/')h.back()[2]=l.substr(2);else rows.back().push_back(l);}
  for(size_t k=0;k<h.size();k++){stringstream b;b<<"= a a\n";size_t w=0;for(auto&r:rows[k])w=max(w,r.size());for(auto r:rows[k]){r.resize(w,'.');b<<r<<"\n";}
    auto v=readset(b);S s=load0(v[0]);upd(s);settle(s);vector<S> t={s};set<string> all;string mv=h[k][2];
    for(char c:mv){S q=s;set<string> e;int z;evs(q,string(1,c),e,z);all.insert(e.begin(),e.end());if(c=='E'){s.facing=-1;press(s);}else walk(s,string("RLDU").find(c));t.push_back(s);}
    printf("== %s  %s\n",h[k][0].c_str(),mv.c_str());for(int y=0;y<H;y++){for(auto&q:t)printf("%s   ",pic(q,y).c_str());puts("");}
    printf("   ");for(auto&e:all)printf("[%s] ",e.c_str());puts("\n");}
}
