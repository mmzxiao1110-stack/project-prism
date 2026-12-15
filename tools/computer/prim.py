import itertools
from grid import *
from run import run
g = Grid()
def unit(g, y, null=False):
    g.wire("a%d"%y, (1, y)); g.relay((2, y)); g.power((3, y), "o%d"%y); g.wire("o%d"%y, (4, y))
    if null: g.null((2, y+1))
unit(g, 0); unit(g, 3, True)
g.wire("x", (1,7)); g.wire("y", (3,7)); g.relay((2,7)); g.power((2,6)); g.power((2,8), "and"); g.wire("and", (2,9))
g.wire("cw", (1,13)); g.wire("cn", (2,12)); g.relay((2,13)); g.power((3,13), "ce"); g.power((2,14), "cs")
g.wire("ce", (4,13)); g.wire("cs", (2,15))
g.wire("p",(1,18)); g.wire("q",(5,18)); g.relay((2,18)); g.relay((4,18)); g.power((3,18),"xor"); g.wire("xor",(3,19))
drv = {"a0":(0,0),"a3":(0,3),"x":(0,7),"y":(4,7),"cw":(0,13),"cn":(2,11),"p":(0,18),"q":(6,18)}
for k,c in drv.items(): g.power(c, k)
print(g.ascii())
lvl, org = g.level("prim")
outs = [(4,0),(4,3),(2,9),(4,13),(2,15),(3,19)]
steps=[]
for a,b in itertools.product([0,1],repeat=2):
    for k,c in drv.items():
        on = a if k in ("a0","a3","x","cw","p") else b
        steps.append({"op":"drive","at":list(c),"on":bool(on)})
    steps.append({"op":"settle"})
    steps.append({"op":"read","name":"%d%d"%(a,b),"cells":[list(c) for c in outs]})
print("cols: buf not and crossE crossS xor")
print(run(lvl, org, steps))
