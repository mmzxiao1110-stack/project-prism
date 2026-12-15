from grid import *; from parts import *; from run import run
g = Grid()
g.paste(clock(), 0, 0)
g.wire("CLK", (1,3), *[(x,4) for x in range(1, 16)])
for k in range(2):
    g.paste(dff(), 2 + 7*k, -3, "f%d_" % k)
    g.power((3 + 7*k, -4), "f%d_D" % k)   # driver for D
print(g.ascii())
lvl, org = g.level("dff")
st=[]
seq=[(1,0),(1,1),(0,1),(0,1),(1,1),(0,0)]
for a,b in seq:
    st += [{"op":"drive","at":[3,-4],"on":bool(a)},{"op":"drive","at":[10,-4],"on":bool(b)},{"op":"rounds","n":3},
           {"op":"read","name":"preE D=%d%d"%(a,b),"cells":[[5,-1],[12,-1]]},{"op":"E"},{"op":"settle"},
           {"op":"read","name":"Q","cells":[[5,-1],[12,-1]]}]
print(run(lvl,org,st,"dff"))
