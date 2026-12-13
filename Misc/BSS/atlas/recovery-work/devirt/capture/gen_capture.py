#!/usr/bin/env python3
"""Build instrumented COPIES of the captured VM payload (never modifies the originals).

    python3 gen_capture.py ATLAS_DIR OUT_DIR

Writes into OUT_DIR:
  vm_chunk.luau   the paced-free payload (recovery/atlas-recovered-vm.lua) with hooks that
                  record every prototype constructor call, every template registration and
                  every closure instantiation (keys c and q).  Used by the static lifter.
  vm_trace.luau   the same plus a per-instruction trace hook (pc, opcode, dispatch loop,
                  register table, keys X/Em, prototype id).  Used to compare the lifter with
                  what the real interpreter does, offline, in the Luau CLI.
  vm_b64.luau     the Base64 VM buffer as a module string.

Both chunks take (CAP, REGT, INST[, TR], buffer) and return the entry function exactly like
the payload does.  Roblox constructors the payload touches at load time are stubbed as locals.
No Atlas program code is run by building these files.
"""
import os
import sys

atlas, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
rec = os.path.join(atlas, "recovery")
raw = open(os.path.join(rec, "atlas-recovered-vm.lua"), "rb").read().decode("latin-1")
body = raw[raw.index("\nreturn setmetatable") + 1:]


def sub1(old, new):
    global body
    if body.count(old) != 1:
        raise SystemExit("anchor not found exactly once: " + old[:60])
    body = body.replace(old, new)


# Duplicate parameter names: Lua keeps the LAST binding, so rename the earlier ones.
sub1("[3707]=function(E,s,M,Q,Y,p,h,h,T,k,k,P,J,e,o,n)local n,g,N,",
     "[3707]=function(E,s,M,Q,Y,p,hA,h,T,kA,k,P,J,e,o,n)"
     "local __id=__CAP(3707,{E=E,s=s,M=M,Q=Q,Y=Y,p=p,h=h,T=T,k=k,P=P,J=J,e=e,o=o,n=n});local n,g,N,")
sub1("[6796]=function(E,s,M,Q,Y,p,h,h,T,T,T,T,k,P,J)local J,e,o,n,g,N=",
     "[6796]=function(E,s,M,Q,Y,p,hA,h,TA,TB,TC,T,k,P,J)"
     "local __id=__CAP(6796,{E=E,s=s,M=M,Q=Q,Y=Y,p=p,h=h,T=T,k=k,P=P,J=J});local J,e,o,n,g,N=")
sub1("return 146,E[h](E,e,R,g,o,J,nil,Q,T,k,s,C,n,M,P),p,N,k",
     "return 146,__REGT(E[h](E,e,R,g,o,J,nil,Q,T,k,s,C,n,M,P),h),p,N,k")
sub1("return 146,E[h](E,nil,Y),k,P,s,J", "return 146,__REGT(E[h](E,nil,Y),h),k,P,s,J")
sub1("return function(G,G,c,c,q,y,y)local y,b,O,F,H,w,t,j,z,B,l,m,r,A,K,V,W,U=n,g,N,C,R,u,S,d,Z,_,D,i,a,L,x,I,f,X;",
     "return function(G,G,c,c,q,y,y)__INST(__id,G,c,q);"
     "local y,b,O,F,H,w,t,j,z,B,l,m,r,A,K,V,W,U=n,g,N,C,R,u,S,d,Z,_,D,i,a,L,x,I,f,X;")

names = ["UDim2", "UDim", "Vector2", "Vector3", "Color3", "Rect", "CFrame", "Enum", "TweenInfo",
         "Instance", "NumberRange", "NumberSequence", "ColorSequence", "Region3", "Ray",
         "BrickColor", "Random", "OverlapParams", "RaycastParams"]
stubs = "".join("local %s={new=function(...)return {__stub=%r,...} end}\n" % (n, n)
                for n in names if n != "Random")
# Random is used by the protection itself: a plain PRNG with the two methods it calls.
# It is NOT Roblox's PCG sequence; any check that compares against Roblox's exact outputs
# will still fail offline (see README, "dynamic route").
stubs += ("local Random={new=function(seed)local o={};"
          "function o:NextInteger(a,b)return math.random(a,b)end;"
          "function o:NextNumber(a,b)if a then return a+math.random()*(b-a)end return math.random()end;"
          "return o end}\n")

plain = "return function(__CAP,__REGT,__INST, ...)\n" + stubs + body + "\nend\n"
open(os.path.join(out, "vm_chunk.luau"), "w", encoding="latin-1").write(plain)

traced = body
heads = [
    ("while true do local Mm,Qm,Ym,pm=p[f];", 0),
    ("while true do local T=s[f];", 1),
    ("while true do local T,e=J[f];", 2),
    ("while true do local Q,T=Y[f];", 3),
]
for head, var in heads:
    var_op = {0: "Mm", 1: "T", 2: "T", 3: "Q"}[var]
    if traced.count(head) != 1:
        raise SystemExit("dispatch head not found exactly once: " + head)
    traced = traced.replace(head, head + "__TR(f,%s,%d,x,X,Em,__id);" % (var_op, var))
open(os.path.join(out, "vm_trace.luau"), "w", encoding="latin-1").write(
    "return function(__CAP,__REGT,__INST,__TR, ...)\n" + stubs + traced + "\nend\n")

b64 = open(os.path.join(rec, "atlas-vm-buffer.bin.b64")).read().strip()
open(os.path.join(out, "vm_b64.luau"), "w").write('return "' + b64 + '"\n')
print("wrote vm_chunk.luau, vm_trace.luau, vm_b64.luau to", out)
