import json
BIN={'Add':'+','Sub':'-','Mul':'*','Div':'/','FloorDiv':'//','Mod':'%','Pow':'^','Concat':'..',
 'CompareEq':'==','CompareNe':'~=','CompareLt':'<','CompareLe':'<=','CompareGt':'>','CompareGe':'>=','And':'and','Or':'or'}
UN={'Not':'not ','Minus':'-','Len':'#'}
def lname(n): return n['local']['name']
def decl(n): return n['local']['location']
def unparse(n,ind=0):
    t=n['type']; P='  '*ind
    if t=='AstExprLocal': return n['local']['name']
    if t=='AstExprGlobal': return n['global']
    if t=='AstExprConstantNumber':
        v=n['value']; return str(int(v)) if v==int(v) and abs(v)<1e15 else repr(v)
    if t=='AstExprConstantString': return json.dumps(n['value'])
    if t=='AstExprConstantBool': return 'true' if n['value'] else 'false'
    if t=='AstExprConstantNil': return 'nil'
    if t=='AstExprVarargs': return '...'
    if t=='AstExprGroup': return '('+unparse(n['expr'])+')'
    if t=='AstExprIndexName': return unparse(n['expr'])+'.'+n['index']
    if t=='AstExprIndexExpr': return unparse(n['expr'])+'['+unparse(n['index'])+']'
    if t=='AstExprCall':
        a=','.join(unparse(x) for x in n['args'])
        if n.get('self'): 
            f=n['func']; return unparse(f['expr'])+':'+f['index']+'('+a+')'
        return unparse(n['func'])+'('+a+')'
    if t=='AstExprBinary': return unparse(n['left'])+' '+BIN[n['op']]+' '+unparse(n['right'])
    if t=='AstExprUnary': return UN[n['op']]+unparse(n['expr'])
    if t=='AstExprIfElse': return 'if '+unparse(n['condition'])+' then '+unparse(n['trueExpr'])+' else '+unparse(n['falseExpr'])
    if t=='AstExprTable':
        its=[]
        for it in n['items']:
            if it['kind']=='item': its.append(unparse(it['value']))
            elif it['kind']=='record': its.append(it['key']['value']+'='+unparse(it['value']))
            else: its.append('['+unparse(it['key'])+']='+unparse(it['value']))
        return '{'+','.join(its)+'}'
    if t=='AstExprFunction': return 'function(...) ... end'
    # statements
    if t=='AstStatBlock': return '\n'.join(unparse(s,ind) for s in n['body'])
    if t=='AstStatLocal':
        s=P+'local '+','.join(v['name'] for v in n['vars'])
        if n['values']: s+=' = '+','.join(unparse(v) for v in n['values'])
        return s
    if t=='AstStatAssign': return P+','.join(unparse(v) for v in n['vars'])+' = '+','.join(unparse(v) for v in n['values'])
    if t=='AstStatCompoundAssign': return P+unparse(n['var'])+' '+BIN[n['op']]+'= '+unparse(n['value'])
    if t=='AstStatExpr': return P+unparse(n['expr'])
    if t=='AstStatReturn': return P+'return '+','.join(unparse(v) for v in n['list'])
    if t=='AstStatBreak': return P+'break'
    if t=='AstStatContinue': return P+'continue'
    if t=='AstStatIf':
        s=P+'if '+unparse(n['condition'])+' then\n'+unparse(n['thenbody'],ind+1)
        eb=n.get('elsebody')
        while eb is not None:
            if eb['type']=='AstStatIf':
                s+='\n'+P+'elseif '+unparse(eb['condition'])+' then\n'+unparse(eb['thenbody'],ind+1)
                eb=eb.get('elsebody')
            else:
                s+='\n'+P+'else\n'+unparse(eb,ind+1); eb=None
        return s+'\n'+P+'end'
    if t=='AstStatWhile': return P+'while '+unparse(n['condition'])+' do\n'+unparse(n['body'],ind+1)+'\n'+P+'end'
    if t=='AstStatRepeat': return P+'repeat\n'+unparse(n['body'],ind+1)+'\n'+P+'until '+unparse(n['condition'])
    if t=='AstStatFor':
        s=P+'for '+n['var']['name']+' = '+unparse(n['from'])+', '+unparse(n['to'])
        if n.get('step'): s+=', '+unparse(n['step'])
        return s+' do\n'+unparse(n['body'],ind+1)+'\n'+P+'end'
    if t=='AstStatForIn':
        return P+'for '+','.join(v['name'] for v in n['vars'])+' in '+','.join(unparse(v) for v in n['values'])+' do\n'+unparse(n['body'],ind+1)+'\n'+P+'end'
    raise Exception('unparse '+t)
