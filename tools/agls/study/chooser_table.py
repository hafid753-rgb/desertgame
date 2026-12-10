"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import json,sys
d=json.load(open(sys.argv[1]))
ENUMS={'AGLS_MovementDirectionState':['F','B','LL','LR','RL','RR'],'CALS_Gait':['Walk','Run','Sprint'],'CALS_Stance':['Stand','Crouch'],
'CALS_MovementState':['None','Grounded','InAir','Mantling','Ragdoll','Crawl','Prone'],'AGLS_RunningType':['Default','Jog','RelaxedRun','StealthRun','InjuredRun','SlowJog','Other'],
'AGLS_SprintingType':['Default','NormalRun','RelaxedSprint','FastSprint','InjuredSprint','SlowSprint','Other'],'AGLS_WalkingType':['Default','RelaxedWalk','StealthWalk','InjuredWalk','SlowWalk','Other'],
'AGLS_CoveringDirection':['L','R','AimL','AimR','AimF','Uncover']}
def colname(c):
    iv=c.get('InputValue') or {}
    b=iv.get('Binding',{}) if isinstance(iv,dict) else {}
    ch=b.get('PropertyBindingChain') or []
    return '.'.join(ch) or c['_t'], (b.get('Enum') or '').replace('obj:','')
def cell(c,i):
    t=c['_t']
    if t=='EnumColumn':
        r=c['RowValues'][i]; cmp=r['Comparison'].split('::')[-1]
        if cmp=='MatchAny': return '*'
        return ('!' if cmp=='MatchNotEqual' else '')+r['ValueName'].split('::')[-1]
    if t=='MultiEnumColumn':
        v=c['RowValues'][i]['Value']; en=colname(c)[1]; labels=ENUMS.get(en,[])
        if not isinstance(v,int): return str(v)
        if v==0: return '*'
        return '|'.join(labels[k] if k<len(labels) else str(k) for k in range(32) if v>>k&1)
    if t=='BoolColumn':
        r=c['RowValuesWithAny'][i].split('::')[-1]; return {'MatchTrue':'T','MatchFalse':'F','MatchAny':'*'}.get(r,r)
    if t in('FloatRangeColumn',):
        r=c['RowValues'][i]; return '%s..%s'%(r.get('Min','?'),r.get('Max','?'))
    if t=='OutputFloatColumn':
        return str(c['RowValues'][i])
    rv=c.get('RowValues')
    return str(rv[i]) if isinstance(rv,list) and i<len(rv) else '?'
for name,t in d.items():
    rs=t.get('ResultsStructs'); cs=t.get('ColumnsStructs')
    if not isinstance(rs,list): continue
    print('\n=== %s ==='%name)
    cols=[c for c in (cs or []) if isinstance(c,dict) and not c.get('bDisabled')]
    print('  cols:', ' | '.join(colname(c)[0]+'['+c['_t'].replace('Column','')+']' for c in cols))
    dis=t.get('DisabledRows') or []
    for i,r in enumerate(rs):
        if r is None: res='<none>'
        elif r['_t']=='EvaluateChooser' or r['_t']=='NestedChooser': res='-> '+str(r.get('Chooser') or r.get('Nested'))
        else: res=str(r.get('Asset'))
        off=' (DISABLED)' if i<len(dis) and dis[i] else ''
        conds=[]
        for c in cols:
            try: conds.append(cell(c,i))
            except Exception as e: conds.append('?')
        print('  %2d %-48s %s%s'%(i,res,' | '.join(conds),off))
