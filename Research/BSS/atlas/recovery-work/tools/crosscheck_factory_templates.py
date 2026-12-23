#!/usr/bin/env python3
"""Cross-check decompiled factories that write a captured parameter against
the native template in the captured VM: a write is a LOST write when the
template accesses that upvalue as a cell (X[6][X[5]]).

Matching: same upvalue count and inner arity, then Jaccard similarity of
string constants + field names. Scores below ~0.7 are not a match.

Usage: python3 -I crosscheck_factory_templates.py LUAU_AST ATLAS_DIR
"""
import json, subprocess, csv, sys
LA = sys.argv[1]
A = sys.argv[2].rstrip('/') + '/'
VM_TABLE_SRC = None
def ast(p): return json.loads(subprocess.run([LA,p],check=True,stdout=subprocess.PIPE).stdout)
def walk(node, visit):
    st=[node]
    while st:
        n=st.pop()
        if isinstance(n,dict):
            if 'type' in n: visit(n)
            for k,v in n.items():
                if k!='location' and isinstance(v,(dict,list)): st.append(v)
        elif isinstance(n,list): st.extend(n)
def facts(a):
    out=[]
    for st in a['root']['body']:
        if st['type']!='AstStatLocalFunction': continue
        fn=st['func']; b=fn['body']['body']
        if not b or b[-1]['type']!='AstStatReturn' or not b[-1]['list'] or b[-1]['list'][0].get('type')!='AstExprFunction': continue
        inner=b[-1]['list'][0]
        strs=set(); fields=set()
        def v(n):
            if n['type']=='AstExprConstantString': strs.add(n['value'])
            if n['type']=='AstExprIndexName': fields.add(n['index'])
        walk(inner,v)
        params=[x['name'] for x in fn['args']]
        locs={x['location']:i+1 for i,x in enumerate(fn['args'])}
        written=set()
        def w(n):
            if n['type']=='AstStatAssign':
                for t in n['vars']:
                    if t.get('type')=='AstExprLocal' and t['local']['location'] in locs: written.add(locs[t['local']['location']])
        walk(inner,w)
        out.append(dict(name=st['name']['name'],params=params,np=len(params),ni=len(inner['args']),strs=strs,fields=fields,written=written))
    return out
p5=facts(ast(A+'pass5-loadspread.lua.txt'))
orig=facts(ast(A+'original.lua.txt'))
# templates
rows=list(csv.DictReader(open(A+'recovery-work/data/native-templates.csv')))
import tempfile, os
raw=open(A+'recovery/atlas-recovered-vm.lua','rb').read().decode('latin-1')
tmp=tempfile.NamedTemporaryFile('w',suffix='.lua',delete=False,encoding='latin-1')
tmp.write(raw[raw.index('\nreturn setmetatable')+1:]); tmp.close()
vm=ast(tmp.name); os.unlink(tmp.name)
tbl=vm['root']['body'][0]['list'][0]['func']['expr']['args'][0]
vmf={}
for it in tbl['items']:
    k=(it.get('key') or {}).get('value'); v=it['value']
    if v.get('type')!='AstExprFunction': continue
    strs=set(); fields=set()
    def vv(n):
        if n['type']=='AstExprConstantString': strs.add(n['value'])
        if n['type']=='AstExprIndexName': fields.add(n['index'])
    walk(v,vv); vmf[str(k)]=(strs,fields)
for f in p5:
    if not f['written']: continue
    cands=[]
    for r in rows:
        ups=[x for x in r['upvalue_usage'].split() if not x.endswith('lazy')]
        if len(ups)!=f['np'] or int(r['inner_params'])!=f['ni']: continue
        s,fl=vmf[r['key']]
        sc=len((f['strs']|f['fields'])&(s|fl))/max(1,len((f['strs']|f['fields'])|(s|fl)))
        cands.append((round(sc,2),r['key'],r['upvalue_usage']))
    cands.sort(reverse=True)
    print(f['name'], 'writes', sorted(f['written']), [f['params'][i-1] for i in sorted(f['written'])])
    for c in cands[:3]: print('    ',c)
