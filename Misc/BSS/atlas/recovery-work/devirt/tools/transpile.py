import pickle,json,re,collections,sys
from luaast import *
variants=pickle.load(open('variants.pkl','rb'))
HELPERS=set('y b O F H w t j z B l m r A K V W U'.split())
KEYWORDS={'and','break','do','else','elseif','end','false','for','function','if','in','local','nil','not','or','repeat','return','then','true','until','while','continue'}
ARITH={'Add':'add','Sub':'sub','Mul':'mul','Div':'div','FloorDiv':'idiv','Mod':'mod','Pow':'pow','Concat':'concat',
       'CompareEq':'eq','CompareNe':'ne','CompareLt':'lt','CompareLe':'le','CompareGt':'gt','CompareGe':'ge'}
class Ctx:
    def __init__(s,opvar,opval,declared):
        s.opvar=opvar; s.opval=opval; s.declared=declared; s.loopdepth=0; s.tmp=0; s.errors=[]
def isx(n):
    return n['type']=='AstExprLocal' and lname(n)=='x' and decl(n)=='8895,14 - 8895,15'
def lit(v):
    if isinstance(v,bool): return 'true' if v else 'false'
    if isinstance(v,float) and v==int(v) and abs(v)<2**53: return str(int(v))
    return repr(v)
def tx(n,c):
    t=n['type']
    if t=='AstExprConstantNumber': return lit(n['value'])
    if t=='AstExprConstantString': return json.dumps(n['value'])
    if t=='AstExprConstantBool': return 'true' if n['value'] else 'false'
    if t=='AstExprConstantNil': return 'nil'
    if t=='AstExprVarargs': return 'VARARGS'
    if t=='AstExprGroup': return '('+tx(n['expr'],c)+')'
    if t=='AstExprGlobal': return 'GLOBAL(%s)'%json.dumps(n['global'])
    if t=='AstExprLocal':
        name=lname(n); d=decl(n)
        if d in c.declared: return 'l_'+name
        if name==c.opvar and d.startswith(c.opdecl): return str(c.opval)
        if name in HELPERS: return 'HF.'+name
        if name=='x': c.errors.append('bare x'); return 'st.x'
        if d.split(',')[0] in ('8900','10436','11965','13602') : # loop head locals other than opvar
            return 'nil'
        return 'st.'+name
    if t=='AstExprIndexName':
        return 'IDX(%s,%s)'%(tx(n['expr'],c),json.dumps(n['index']))
    if t=='AstExprIndexExpr':
        if isx(n['expr']): return 'RD(st,%s)'%tx(n['index'],c)
        # upvalue cell deref pattern  C[6][C[5]]
        e=n['expr']; i=n['index']
        if e['type']=='AstExprIndexExpr' and e['index']['type']=='AstExprConstantNumber' and e['index']['value']==6 \
           and i['type']=='AstExprIndexExpr' and i['index']['type']=='AstExprConstantNumber' and i['index']['value']==5 \
           and e['expr']['type']=='AstExprLocal' and i['expr']['type']=='AstExprLocal' and lname(e['expr'])==lname(i['expr']):
            return 'DEREF(%s)'%tx(e['expr'],c)
        return 'IDX(%s,%s)'%(tx(e,c),tx(i,c))
    if t=='AstExprCall':
        args=[tx(a,c) for a in n['args']]
        if n.get('self'):
            f=n['func']; return 'CALLM(%s,%s%s)'%(tx(f['expr'],c),json.dumps(f['index']),''.join(','+a for a in args))
        f=n['func']
        if f['type']=='AstExprLocal' and lname(f) in HELPERS and decl(f) not in c.declared:
            return 'HF.%s(%s)'%(lname(f),','.join(args))
        return 'CALL(%s%s)'%(tx(f,c),''.join(','+a for a in args))
    if t=='AstExprBinary':
        op=n['op']
        if op=='And': return 'AND(%s,function() return %s end)'%(tx(n['left'],c),tx(n['right'],c))
        if op=='Or': return 'OR(%s,function() return %s end)'%(tx(n['left'],c),tx(n['right'],c))
        return 'BIN(%s,%s,%s)'%(json.dumps(ARITH[op]),tx(n['left'],c),tx(n['right'],c))
    if t=='AstExprUnary':
        op=n['op']; e=tx(n['expr'],c)
        return {'Not':'NOT','Minus':'UNM','Len':'LEN'}[op]+'('+e+')'
    if t=='AstExprIfElse':
        return 'IFELSE(TRUTH(%s),function() return %s end,function() return %s end)'%(tx(n['condition'],c),tx(n['trueExpr'],c),tx(n['falseExpr'],c))
    if t=='AstExprTable':
        items=[]
        if any(it['kind']=='item' and it['value']['type']=='AstExprVarargs' for it in n['items']): return 'VARARGTBL'
        for it in n['items']:
            if it['kind']=='item': items.append(tx(it['value'],c))
            else: c.errors.append('table item kind '+it['kind']); 
        return 'TABLE({%s})'%','.join(items)
    c.errors.append('expr '+t); return 'nil'
def targets(n,c):
    pass
def isclose(s):
    return s['type']=='AstStatIf' and s['condition']['type']=='AstExprLocal' and lname(s['condition']) in ('D','d') and decl(s['condition'])=='8894,44 - 8894,45' or (s['type']=='AstStatIf' and s['condition']['type']=='AstExprLocal' and lname(s['condition'])=='d' and decl(s['condition'])=='8894,35 - 8894,36')
FAMS=[
 ('SETLIST',r'^O\(x,C \+ 1,C \+ Z,n \+ 1,N\)$'),
 ('VARARG_OPEN',r'^O\(Z,1,C - 1,n,x\)$'),
 ('VARARG_FIXED',r'^O\(C,1,\w+\[f\],Z,x\)$'),
 ('CALL_OPEN',r'^R = P\.n$'),
 ('CALL_FIXED',r'^N,L,P = C \+ n - 1,C \+ Z,l\(x\[C\]\(K\(x,C \+ 1,C \+ Z\)\)\)$'),
 ('SETLIST_OPEN',r'^O\(x,C \+ 1,L - 1,n \+ 1,N\)$'),
 ('TAILCALL_FIXED',r'^return x\[C\]\(K\(x,C \+ 1,n\)\)$'),
 ('TAILCALL_OPEN',r'^N\.n = Z \+ L - 1$'),
 ('CALL_MULTIRES',r'^x\[C\] = l\(x\[C\]\(K\(x,C \+ 1,N\)\)\)$'),
 ('CALL_OPEN_MULTIRES',r'^L\.n = R$'),
 ('PACKREGS',r'^n = \{n=Z - C \+ 1\}$'),
 ('FORLOOP',r'^i \+= g$'),
]
def famreplace(stmts,c):
    """If stmts contain a family tail, return (prelude_stmts, luau_for_tail) else None."""
    texts=[unparse(x) for x in stmts]
    whole='\n'.join(texts)
    # closure family
    if '[-2]' in whole and '{[5]=' in whole and re.search(r'for \w+ = 1, \w+, 1 do',whole):
        k=None
        for i,s_ in enumerate(stmts):
            if s_['type']=='AstStatIf': k=i;break
        last=stmts[-1]; tgt=last['vars'][0]
        dst=tx(tgt['index'],c)
        # find: local c = q(K(m,1,m[-2]))
        cal=None
        for s_ in stmts[k:]:
            if s_['type']=='AstStatLocal' and s_['values'] and s_['values'][0]['type']=='AstExprCall' and s_['values'][0]['args'] and s_['values'][0]['args'][0]['type']=='AstExprCall':
                cal=s_['values'][0]
        tpl=tx(cal['func'],c); args=tx(cal['args'][0]['args'][0],c)
        return stmts[:k],'FAM.CLOSURE(st,%s,%s,%s)'%(dst,tpl,args)
    if 'W(U)' in whole:
        for i,s_ in enumerate(stmts):
            if s_['type']=='AstStatAssign' and len(s_['vars'])==3 and unparse(s_['vars'][0])=='I':
                cexpr=tx(s_['values'][1],c)
                sexpr=tx(stmts[i+2]['values'][0],c)
                texpr=tx(stmts[i+3]['values'][0],c)
                return stmts[:i],'FAM.TFORPREP(st,%s,%s,%s)'%(cexpr,sexpr,texpr)
    if '[7]=g' in whole and 'i = x[C] - g' in whole:
        for i,s_ in enumerate(stmts):
            if s_['type']=='AstStatAssign' and len(s_['vars'])==2 and unparse(s_['vars'][0])=='I':
                cexpr=tx(s_['values'][1],c)
                texpr=tx(stmts[i+3]['values'][0],c)
                return stmts[:i],'FAM.FORPREP(st,%s,%s)'%(cexpr,texpr)
    if re.fullmatch(r'x\[\w+\[f\]\] = x',whole):
        return [],'FAM.GETREGS(st,%s)'%tx(stmts[0]['vars'][0]['index'],c)
    for name,rx in FAMS:
        for i,t in enumerate(texts):
            if re.match(rx,t):
                extra=''
                if name=='VARARG_FIXED': extra=','+tx(stmts[i]['expr']['args'][2],c)
                if name=='PACKREGS': extra=','+tx(stmts[-1]['vars'][0]['index'],c)
                if name=='FORLOOP':
                    ifs=stmts[i+2]
                    v=tx(ifs['thenbody']['body'][0]['vars'][0]['index'],c)
                    t1=tx(ifs['thenbody']['body'][1]['values'][0],c)
                    t2=tx(ifs['elsebody']['body'][0]['values'][0],c)
                    return stmts[:i],'FAM.FORLOOP(st,%s,%s,%s)'%(v,t1,t2)
                return stmts[:i],'FAM.%s(st%s)'%(name,extra)
    return None
def tstmts(stmts,c,top=False):
    out=[]
    if top:
        fr=famreplace([x for x in stmts if not isclose(x)],c)
        if fr:
            pre,tail=fr
            return tstmts(pre,c)+'\n'+tail
    for s in stmts:
        if isclose(s): continue
        out.append(tstmt(s,c,top))
    return '\n'.join(out)
def assign_one(var,val,c):
    t=var['type']
    if t=='AstExprLocal':
        name=lname(var); d=decl(var)
        if d in c.declared: return 'l_%s = %s'%(name,val)
        if name in ('Em','X'): return 'st.%s = KEY(%s)'%(name,val)
        return 'st.%s = %s'%(name,val)
    if t=='AstExprGlobal': return 'SETGLOBAL(st,%s,%s)'%(json.dumps(var['global']),val)
    if t=='AstExprIndexExpr':
        if isx(var['expr']): return 'WR(st,%s,%s)'%(tx(var['index'],c),val)
        e=var['expr']; i=var['index']
        if e['type']=='AstExprIndexExpr' and e['index']['type']=='AstExprConstantNumber' and e['index']['value']==6 \
           and i['type']=='AstExprIndexExpr' and i['index']['type']=='AstExprConstantNumber' and i['index']['value']==5 \
           and e['expr']['type']=='AstExprLocal' and i['expr']['type']=='AstExprLocal' and lname(e['expr'])==lname(i['expr']):
            return 'SETDEREF(st,%s,%s)'%(tx(e['expr'],c),val)
        return 'SETIDX(st,%s,%s,%s)'%(tx(e,c),tx(i,c),val)
    if t=='AstExprIndexName':
        return 'SETIDX(st,%s,%s,%s)'%(tx(var['expr'],c),json.dumps(var['index']),val)
    c.errors.append('assign target '+t); return '-- bad target'
def tstmt(s,c,top=False):
    t=s['type']
    if t=='AstStatLocal':
        names=','.join('l_'+v['name'] for v in s['vars'])
        if s['values']: return 'local %s = %s'%(names,','.join(tx(v,c) for v in s['values']))
        return 'local '+names
    if t=='AstStatAssign':
        vars_=s['vars']; vals=s['values']
        if len(vars_)==1 and len(vals)==1: return assign_one(vars_[0],tx(vals[0],c),c)
        if len(vals)==1 and vals[0]['type']=='AstExprCall' and len(vars_)>1:
            # multi results from one call
            c.tmp+=1; tmp='t%d'%c.tmp
            lines=['local %s = %s'%(tmp,tx(vals[0],c))]
            for i,v in enumerate(vars_):
                lines.append(assign_one(v,'RESULT(%s,%d)'%(tmp,i+1),c))
            return '\n'.join(lines)
        # parallel assign: evaluate RHS first
        c.tmp+=1; base=c.tmp
        names=['t%d_%d'%(base,i) for i in range(len(vals))]
        lines=['local %s = %s'%(','.join(names),','.join(tx(v,c) for v in vals))]
        for i,v in enumerate(vars_):
            lines.append(assign_one(v,names[i] if i<len(names) else 'nil',c))
        return '\n'.join(lines)
    if t=='AstStatCompoundAssign':
        var=s['var']; op=ARITH[s['op']]
        cur=tx(var,c)
        return assign_one(var,'BIN(%s,%s,%s)'%(json.dumps(op),cur,tx(s['value'],c)),c)
    if t=='AstStatExpr': 
        e=s['expr']
        return 'EMITCALL(st,'+tx(e,c)+')'
    if t=='AstStatReturn':
        return 'do RET(st%s) return end'%''.join(','+tx(v,c) for v in s['list'])
    if t=='AstStatBreak':
        if c.loopdepth==0: return 'do st.brk = true return end'
        return 'break'
    if t=='AstStatIf':
        out='if TRUTH(%s) then\n%s'%(tx(s['condition'],c),tstmts(s['thenbody']['body'],c))
        eb=s.get('elsebody')
        while eb is not None:
            if eb['type']=='AstStatIf':
                out+='\nelseif TRUTH(%s) then\n%s'%(tx(eb['condition'],c),tstmts(eb['thenbody']['body'],c))
                eb=eb.get('elsebody')
            else:
                out+='\nelse\n%s'%tstmts(eb['body'],c); eb=None
        return out+'\nend'
    if t=='AstStatFor':
        c.loopdepth+=1
        d=c.declared
        body=tstmts(s['body']['body'],c)
        c.loopdepth-=1
        step=','+tx(s['step'],c) if s.get('step') else ''
        return 'for l_%s = %s,%s%s do\n%s\nend'%(s['var']['name'],tx(s['from'],c),tx(s['to'],c),step,body)
    if t=='AstStatForIn':
        c.loopdepth+=1
        body=tstmts(s['body']['body'],c)
        c.loopdepth-=1
        return 'for %s in %s do\n%s\nend'%(','.join('l_'+v['name'] for v in s['vars']),','.join(tx(v,c) for v in s['values']),body)
    if t=='AstStatRepeat':
        c.loopdepth+=1
        body=tstmts(s['body']['body'],c)
        c.loopdepth-=1
        return 'repeat\n%s\nuntil TRUTH(%s)'%(body,tx(s['condition'],c))
    if t=='AstStatWhile':
        c.loopdepth+=1
        body=tstmts(s['body']['body'],c)
        c.loopdepth-=1
        return 'while TRUTH(%s) do\n%s\nend'%(tx(s['condition'],c),body)
    c.errors.append('stmt '+t); return '-- unsupported '+t
def declared_in(stmts):
    d=set()
    def w(n):
        if isinstance(n,dict):
            t=n.get('type')
            if t=='AstStatLocal':
                for v in n['vars']: d.add(v['location'])
            if t=='AstStatFor': d.add(n['var']['location'])
            if t=='AstStatForIn':
                for v in n['vars']: d.add(v['location'])
            for v in n.values(): w(v)
        elif isinstance(n,list):
            for v in n: w(v)
    w(stmts); return d
if __name__=='__main__':
    allerrs=collections.Counter()
    out=['-- GENERATED by transpile.py from the captured interpreter [3707]; do not edit','return function(RT)','local RD,WR,IDX,SETIDX,BIN,AND,OR,NOT,UNM,LEN,TRUTH,IFELSE,CALL,CALLM,RESULT,GLOBAL,SETGLOBAL,DEREF,SETDEREF,RET,TABLE,HF,FAM,EMITCALL,VARARGS,VARARGTBL,KEY = RT.RD,RT.WR,RT.IDX,RT.SETIDX,RT.BIN,RT.AND,RT.OR,RT.NOT,RT.UNM,RT.LEN,RT.TRUTH,RT.IFELSE,RT.CALL,RT.CALLM,RT.RESULT,RT.GLOBAL,RT.SETGLOBAL,RT.DEREF,RT.SETDEREF,RT.RET,RT.TABLE,RT.HF,RT.FAM,RT.EMITCALL,RT.VARARGS,RT.VARARGTBL,RT.KEY','local V = {}']
    meta={}
    for vi,V in enumerate(variants):
        out.append('V[%d] = {}'%vi)
        seen={}
        for opv in range(256):
            st=V['ops'][opv]
            txt='\n'.join(unparse(x) for x in st)
            if txt in seen:
                out.append('V[%d][%d] = V[%d][%d]'%(vi,opv,vi,seen[txt])); continue
            seen[txt]=opv
            c=Ctx(V['opvar'],opv,declared_in(st))
            # op var decl location prefix
            c.opdecl={0:'8900',1:'10436',2:'11965',3:'13602'}[vi]
            body=tstmts(st,c,top=True)
            if c.errors:
                for e in c.errors: allerrs[(vi,e)]+=1
            out.append('V[%d][%d] = function(st)\n%s\nend'%(vi,opv,body))
            meta['%d:%d'%(vi,opv)]=txt
    out.append('return V')
    out.append('end')
    open('handlers.luau','w').write('\n'.join(out))
    json.dump(meta,open('handlers_src.json','w'))
    print(allerrs)
