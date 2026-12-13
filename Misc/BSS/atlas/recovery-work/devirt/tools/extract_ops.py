import json,sys,pickle
from luaast import *
ast=json.load(open('vm.ast.json'))
def row(l): return int(l.split(',')[0])
funcs={}
def walk(n,f):
    if isinstance(n,dict):
        f(n)
        for v in n.values(): walk(v,f)
    elif isinstance(n,list):
        for v in n: walk(v,f)
walk(ast,lambda n: funcs.__setitem__(row(n['location']),n) if n.get('type')=='AstExprFunction' else None)
F3707=funcs[8888]
whiles=[]
def findw(n):
    if n.get('type')=='AstStatWhile':
        b=n['body']['body']
        if len(b)>=2 and b[0].get('type')=='AstStatLocal' and len(b[0]['values'])==1 and b[1].get('type')=='AstStatIf':
            v=b[0]['values'][0]
            if v.get('type')=='AstExprIndexExpr' and v['expr'].get('type')=='AstExprLocal' and v['index'].get('type')=='AstExprLocal' and lname(v['index'])=='f':
                whiles.append(n)
walk(F3707,findw)
CMP={'CompareLt':lambda a,b:a<b,'CompareLe':lambda a,b:a<=b,'CompareGt':lambda a,b:a>b,'CompareGe':lambda a,b:a>=b,'CompareEq':lambda a,b:a==b,'CompareNe':lambda a,b:a!=b}
def flatten(stmts,opvar,val):
    out=[]
    for st in stmts:
        if st['type']=='AstStatIf' and isopif(st,opvar):
            cur=st
            while True:
                c=cur['condition']
                if CMP[c['op']](val,c['right']['value']):
                    out+=flatten(cur['thenbody']['body'],opvar,val); break
                eb=cur.get('elsebody')
                if eb is None: break
                if eb['type']=='AstStatIf' and isopif(eb,opvar): cur=eb; continue
                if eb['type']=='AstStatIf': out+=[eb]; break
                out+=flatten(eb['body'],opvar,val); break
        else: out.append(st)
    return out
def isopif(st,opvar):
    c=st['condition']
    return c.get('type')=='AstExprBinary' and c['op'] in CMP and c['left'].get('type')=='AstExprLocal' and lname(c['left'])==opvar and c['right'].get('type')=='AstExprConstantNumber'
variants=[]
for w in whiles:
    b=w['body']['body']
    opvar=lname(b[1]['condition']['left'])
    sel=lname(b[0]['values'][0]['expr'])
    tail=b[2:]
    ops={}
    for v in range(0,256):
        st=flatten([b[1]],opvar,v)
        ops[v]=st
    variants.append(dict(opvar=opvar,sel=sel,tail=tail,ops=ops,pre=b[0]))
pickle.dump(variants,open('variants.pkl','wb'))
for i,V in enumerate(variants):
    forms={}
    for v,st in V['ops'].items():
        txt='\n'.join(unparse(s) for s in st)
        forms.setdefault(txt,[]).append(v)
    print('variant',i,'sel',V['sel'],'opvar',V['opvar'],'distinct bodies',len(forms),'tail',[unparse(t) for t in V['tail']])
    empty=[v for v,st in V['ops'].items() if not st]
    print('  empty opcodes:',len(empty),empty[:12])
