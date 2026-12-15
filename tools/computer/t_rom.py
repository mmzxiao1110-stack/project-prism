import random
from grid import *; from parts import *; from run import run
random.seed(5)
R=16; NL=4
rows=[[ (r>>1)&1, (r>>2)&1, (r>>3)&1, 1-(r&1)] for r in range(R)]
rom=[[random.randint(0,1) for j in range(7)] for r in range(R)]
g0, OX = decoder_rom(rows, rom, NL); g=Grid(); g.paste(g0)
for k in range(NL):
    g.wire("L%d"%k, (4*k+1,-1)) if False else None
    g.power((4*k+1,-1), "L%d"%k)
print(g.ascii()[:2000])
lvl, org = g.level("rom")
print(lvl["width"], lvl["height"])
st=[]
for r in range(R):
    for k in range(NL):
        st.append({"op":"drive","at":[4*k+1,-1],"on":bool(rows[r][k])})
    st.append({"op":"settle"})
    st.append({"op":"read","name":str(r),"cells":[[OX+4*j,3*R] for j in range(7)]})
reads, settles = run(lvl,org,st,"rom")
ok=0
for (n,b),s in zip(reads,settles):
    want="".join(map(str,rom[int(n)]))
    ok += b==want
    print(n,b,want,s)
print("ok",ok,"/",R)
