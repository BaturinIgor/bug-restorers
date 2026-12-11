import json,sys
raw='/home/claude/promo_raw3'; OFF=float(sys.argv[1]) if len(sys.argv)>1 else -36.3
S=3.0
rec0=float(open(raw+'/record_start.txt').read())-2
ev=[json.loads(l) for l in open(raw+'/events.jsonl')]
for e in ev: e['vt']=e['t']-rec0+OFF
v9=json.load(open('pilot_v9.json'))
VF=[g for g in v9['segments'] if 'file' not in g][0]['vf']
cards=[g for g in v9['segments'] if 'file' in g]
mv=[e for e in ev if e['ev']=='move' and e.get('level')==28]
segs=[cards[0]];t=1.8
ls=[e for e in ev if e['ev']=='level_start' and e.get('level')==28][0]['vt']
cur=max(mv[0]['vt']-1.6-0.6*S, ls+1.9)
for m in mv:
    a=m['vt']-1.6
    if a-cur>0.05: segs.append(dict(a=cur,b=a,speed=3*S,crop_y=110,vf=VF,texts=[])); t+=(a-cur)/(3*S)
    b=m['vt']+m['eat_done']*S+(0.75 if m.get('final') else 0.35)*S
    segs.append(dict(a=a,b=b,speed=S,crop_y=110,vf=VF,texts=[])); t+=(b-a)/S; cur=b
gp_end=t
segs.append(cards[1])
g=v9['global_texts']; g[1]['to']=round(gp_end,2)
json.dump(dict(offset=OFF,time_scale=S,music_volume=0.24,segments=segs,global_texts=g),open('pilot_v10.json','w'),indent=1)
print('gameplay end',round(gp_end,2))
