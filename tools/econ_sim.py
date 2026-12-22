import json, sys
G='/home/claude/game/data/'
R=json.load(open(G+'restorations.json')); V=json.load(open(G+'vehicles.json')); D={d['id']:d for d in json.load(open(G+'districts.json'))}
DM={"square":1.0,"harbor":1.25,"farms":1.5,"works":1.8,"airfield":2.1}
def sim(r_scale, v_scale, xp_curve, mansion, job_min=1.25, verbose=False):
    coins,xp,lv,t=150,0,1,0.0
    todo_r=sorted(R,key=lambda r:r['cost']); todo_v=sorted([v for v in V if not v.get('special') and v.get('price',0)>0],key=lambda v:v['price'])
    todo_m=list(mansion)  # [(cost, xp, level_req)]
    ms={}
    stick_coins=40*25+sum(d.get('sticker_reward_coins',0) for d in D.values())+10*60; stick_xp=700
    def lvup():
        nonlocal lv
        while lv<len(xp_curve) and xp>=xp_curve[lv]:
            lv+=1
            for d in D.values():
                if d['unlock_level']==lv: ms.setdefault(d['name'],t)
    while todo_r or todo_v or todo_m:
        t+=1
        unl=[d for d in DM if lv>=D[d]['unlock_level']]
        dm=sum(DM[d] for d in unl)/len(unl)
        coins+=89/job_min*dm; xp+=35/job_min*dm
        coins+=(95*(1+0.12*(lv-1))*0.85)/6.0
        coins+=stick_coins/900; xp+=stick_xp/900
        lvup()
        while True:
            opts=[]
            for r in todo_r:
                if lv>=D[r['district']]['unlock_level']: opts.append((r['cost']*r_scale,'r',r))
            for v in todo_v:
                if lv>=v['unlock_level']: opts.append((v['price']*v_scale*1.15,'v',v))  # vehicles a bit lower priority
            if todo_m and lv>=todo_m[0][2]: opts.append((todo_m[0][0],'m',todo_m[0]))
            if not opts: break
            c,k,o=min(opts,key=lambda x:x[0])
            real = c/1.15 if k=='v' else c
            if coins<real: break
            coins-=real
            if k=='r': xp+=o['xp']*1.0; todo_r.remove(o)
            elif k=='v': todo_v.remove(o)
            else: xp+=o[1]; todo_m.pop(0); 
            if k=='m' and not todo_m: ms['mansion done']=t
            lvup()
        if not todo_r and 'restorations done' not in ms: ms['restorations done']=t
        if t>3000: break
    fmt=lambda v: f"{v/60:.1f}h" if v>=60 else f"{v:.0f}m"
    return {k:fmt(v) for k,v in ms.items()}, t/60, lv
if __name__=='__main__':
    P=json.load(open(G+'progression.json'))['xp_per_level']
    print('current:', sim(1,1,P,[]))

def mansion_plan(total, n=14, first_lv=2, last_lv=20, xp_total=2400):
    # ramped stage costs (geometric-ish), level gates spread across the game
    w=[1.0+0.22*i for i in range(n)]; s=sum(w)
    costs=[int(round(total*x/s/50.0))*50 for x in w]
    lvls=[int(round(first_lv+(last_lv-first_lv)*i/(n-1))) for i in range(n)]
    xps=[int(round(xp_total*x/s/10.0))*10 for x in w]
    return list(zip(costs,xps,lvls))

def curve(f, base):
    return [int(round(x*f/10.0))*10 for x in base]

if __name__=='__main__' and len(sys.argv)>1:
    P=json.load(open(G+'progression.json'))['xp_per_level']
    best=None
    for f in [1.8,2.0,2.2,2.4,2.6]:
        for rs in [1.4,1.6,1.8]:
            for vs in [1.3,1.5,1.7]:
                for mt in [30000,40000,50000]:
                    m,h,lv=sim(rs,vs,curve(f,P),mansion_plan(mt))
                    def hh(k):
                        v=m.get(k,'99h'); return float(v[:-1]) if v.endswith('h') else float(v[:-1])/60
                    err=abs(h-15)*2+abs(hh('Seaside Harbor')-0.25)*8+abs(hh('Clover Farms')-1.0)*3+abs(hh('Ironworks Quarry')-2.5)*1.5+abs(hh('Skyfield Airfield')-4.5)
                    if best is None or err<best[0]: best=(err,f,rs,vs,mt,m,round(h,1),lv)
    print(best)
