import json
raw='/home/claude/promo_raw'
rec0=float(open(raw+'/record_start.txt').read())-2
ev=[json.loads(l) for l in open(raw+'/events.jsonl')]
for e in ev: e['vt']=e['t']-rec0-14.05
old=json.load(open('pilot_v6.json'))
VF=old['segments'][0]['vf']
cards={k:g for k,g in enumerate(old['segments']) if 'file' in g}
GOLD='0xF2C76B'
def label(t): return {'text':t,'from':0,'to':-0.001,'y':295,'size':56,'box':False,'color':GOLD,'fade':0.001}
plan=[(25,'PIECE 1/4',1.6),(26,'PIECE 2/4',None),(27,'PIECE 3/4',None),(28,'LAST PIECE',1.8)]
FAST=3.6
IDLE=8.0
segs=[];t=0
for i,(lv,lab,sp) in enumerate(plan):
    mv=[e for e in ev if e['ev']=='move' and e.get('level')==lv]
    start=mv[0]['vt']-0.75
    cur=start
    if sp is None:
        b=mv[-1]['vt']+mv[-1]['eat_done']+1.0
        segs.append(dict(a=start,b=b,speed=FAST,crop_y=110,vf=VF,texts=[label(lab)])); t+=(b-start)/FAST
        mv=[]
    for j,m in enumerate(mv):
        a=m['vt']-0.6
        if a-cur>0.05:
            segs.append(dict(a=cur,b=a,speed=IDLE,crop_y=110,vf=VF,texts=[label(lab)])); t+=(a-cur)/IDLE
        tail=1.3 if m.get('final') else 0.35
        b=m['vt']+m['eat_done']+tail
        segs.append(dict(a=a,b=b,speed=sp,crop_y=110,vf=VF,texts=[label(lab)])); t+=(b-a)/sp
        cur=b
    if i<3:
        c=dict(cards[[1,3,5][i]]); segs.append(c)
        t+= [1.4,1.4,1.8][i]
    if i==0: p1=t
segs.append(cards[7])
spec=dict(offset=-14.05,music_volume=0.24,segments=segs,global_texts=[
 {'text':"Bet you can't name it\nfrom piece 1",'from':0,'to':3.4,'y':410,'size':84,'fade':0.01},
 {'text':"Bugs eat the grime...\nwhat's underneath?",'from':3.6,'to':7.6,'y':410,'size':70},
])
json.dump(spec,open('pilot_v7.json','w'),indent=1)
print('est',round(t+3.4,1),'piece1 end',round(p1,1),len(segs))
