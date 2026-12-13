import json,sys
def lit(v):
    if isinstance(v,str): return json.dumps(v,ensure_ascii=False)
    if v is None: return 'nil'
    if v is True: return 'true'
    if v is False: return 'false'
    return str(v)
BINOP={'add':'+','sub':'-','mul':'*','div':'/','idiv':'//','mod':'%','pow':'^','concat':'..','eq':'==','ne':'~=','lt':'<','le':'<=','gt':'>','ge':'>='}
def ex(e):
    if not isinstance(e,dict): return lit(e)
    k=e['k']
    if k=='reg': return 'r%d'%e['n']
    if k=='bin': return '(%s %s %s)'%(ex(e['a']),BINOP[e['op']],ex(e['b']))
    if k=='idx': return '%s[%s]'%(ex(e['a']),ex(e['b']))
    if k=='call': return '%s(%s)'%(ex(e['f']),', '.join(ex(a) for a in e['args']))
    if k=='callm': return '%s:%s(%s)'%(ex(e['obj']),e['name'],', '.join(ex(a) for a in e['args']))
    if k=='global': return 'G.'+e['name']
    if k=='up': return 'U%d'%e['n']
    if k=='bi': return e['name']
    if k=='not': return 'not '+ex(e['a'])
    if k=='unm': return '-'+ex(e['a'])
    if k=='len': return '#'+ex(e['a'])
    if k=='tbl': return '{'+', '.join(ex(a) for a in e['items'])+'}'
    if k=='pack': return 'pack('+ex(e['e'])+')'
    if k=='expand': return '...'+ex(e['e'])
    if k=='res': return 'res%d(%s)'%(e['i'],ex(e['call']))
    if k=='proto': return '<proto %d>'%e['id']
    if k=='native': return '<native %s>'%e['key']
    if k=='closure': return 'closure(%s, desc=%s)'%(e['proto'],e['desc'])
    if k=='tforv': return 'tfor%d'%e['i']
    if k=='forcond': return 'forcond'
    if k=='forvar': return 'forvar'
    return '<%s>'%k
def st(s):
    t=s['t']
    if t=='set': return 'r%d = %s'%(s['dst'],ex(s['e']))
    if t=='setidx': return '%s[%s] = %s'%(ex(s['obj']),ex(s['key']),ex(s['e']))
    if t=='setglobal': return 'G.%s = %s'%(s['name'],ex(s['e']))
    if t=='setup': return 'U%d = %s'%(s['n'],ex(s['e']))
    if t=='callstmt': return ex(s['e'])
    if t=='ret': return 'return '+', '.join(ex(v) for v in s['vals'])
    if t=='setmulti': return 'r%d..r%d = %s'%(s['dst'],s['dst']+s['nres']-1,ex(s['e']))
    if t=='setlist': return 'setlist %s [%s] %s+%d'%(ex(s['tbl']),', '.join(ex(v) for v in s['vals']),('tail '+ex(s['tail'])) if 'tail' in s else '',s['start'])
    if t=='vararg': return 'vararg r%d count=%d open=%s'%(s['dst'],s['count'],s['open'])
    if t=='forprep': return 'forprep base=%s jump=%s'%(s['base'],s['jump'])
    if t=='tforprep': return 'tforprep base=%s nv=%s jump=%s'%(s['base'],s['nv'],s['jump'])
    return json.dumps(s)
def load(path):
    ir={}
    for line in open(path):
        if line.startswith('{"pc"'):
            d=json.loads(line); ir[d['pc']]=d
    return ir
def show(ir,pc):
    d=ir.get(pc)
    if not d: return '%5d  (elided)'%pc
    if 'err' in d: return '%5d v%d ERR %s'%(pc,d['v'],d['err'])
    out=[]
    for lf in d['leaves']:
        c=' && '.join(('' if x['v'] else '!')+ex(x['e']) for x in lf['conds'])
        s='; '.join(st(x) for x in lf['stmts'])
        nxt='ret' if lf.get('ret') else ('-> %s%s'%(lf.get('next'),' v%d'%lf['nextv'] if 'nextv' in lf else ''))
        out.append('%5d v%d [%3d] %s%s  %s'%(pc,d['v'],lf['op'],('if '+c+': ') if c else '',s,nxt))
    return '\n'.join(out)
if __name__=='__main__':
    ir=load(sys.argv[1])
    a=int(sys.argv[2]); b=int(sys.argv[3])
    for pc in range(a,b+1): print(show(ir,pc))
