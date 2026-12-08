from PIL import Image, ImageDraw, ImageFilter
import math, random, sys
S=2048; random.seed(7)
img=Image.new('RGB',(S,S),'#2b1d1a'); d=ImageDraw.Draw(img)
# radial bg
for r in range(S,0,-8):
    t=r/S; c=(int(90-50*t),int(35-20*t),int(30-15*t)); d.ellipse([S/2-r,S/2-r,S/2+r,S/2+r],fill=c)
# frame
def rrect(b,rad,fill,outline=None,w=0): d.rounded_rectangle(b,rad,fill=fill,outline=outline,width=w)
m=150; rrect([m,m,S-m,S-m],90,'#8c5a1e'); rrect([m+30,m+30,S-m-30,S-m-30],70,'#d9a441'); rrect([m+70,m+70,S-m-70,S-m-70],50,'#a8711f'); 
ix0,iy0,ix1,iy1=m+110,m+110,S-m-110,S-m-110
# painting pixels: starry-night-like
N=16; cw=(ix1-ix0)/N
pal_sky=['#1d3d8f','#2a57b8','#3f78d6','#5d96e8']; 
def paint_color(r,c):
    cx,cy=11.5,3.5
    if (c-cx)**2+(r-cy)**2<4.5: return '#ffe066' if (c-cx)**2+(r-cy)**2<2 else '#ffd23f'
    if r>=12: return ['#1b2f5e','#24407a'][(c+r)%2]
    if 2<=c<=4 and r>=5: return '#16301f' if (r+c)%2 else '#1f4a2a'
    sw=math.sin(c*0.8+r*0.6)+math.cos(r*0.9-c*0.3)
    if abs(sw)<0.25: return '#ffffff' if (r*c)%5==0 else '#c9e3ff'
    return pal_sky[int((sw+2)/4*3.99)%4]
grime=['#4e6b2e','#5e7d3a','#6f8f45']
for r in range(N):
    for c in range(N):
        x0=ix0+c*cw; y0=iy0+r*cw
        covered = (c+r*0.9) < 10.5 + (random.random()*1.2)
        if covered:
            col=random.choice(grime); d.rectangle([x0,y0,x0+cw+1,y0+cw+1],fill=col)
            for k in range(3):
                px=x0+random.random()*cw; py=y0+random.random()*cw; rr=cw*0.07
                d.ellipse([px-rr,py-rr,px+rr,py+rr],fill='#89a95a')
        else:
            d.rectangle([x0,y0,x0+cw+1,y0+cw+1],fill=paint_color(r,c))
# crumbs
for i in range(26):
    x=ix0+ (6+random.random()*7)*cw; y=iy0+(6+random.random()*8)*cw
    s=cw*(0.15+random.random()*0.2); d.rectangle([x,y,x+s,y+s],fill=random.choice(grime+['#89a95a']))
# shadow layer for bug
sh=Image.new('L',(S,S),0); sd=ImageDraw.Draw(sh); sd.ellipse([620,1180,1560,1900],fill=170); sh=sh.filter(ImageFilter.GaussianBlur(50))
img.paste(Image.new('RGB',(S,S),'#000000'),(0,0),sh)
d=ImageDraw.Draw(img)
bx,by=1080,1450
# legs
for side in (-1,1):
    for k,ang in enumerate([-35,5,40]):
        a=math.radians(ang); x0=bx+side*260; y0=by-40+k*120
        x1=x0+side*190*math.cos(a); y1=y0+190*math.sin(a)+30
        d.line([x0,y0,x1,y1],fill='#3a1f0e',width=46); d.ellipse([x1-28,y1-28,x1+28,y1+28],fill='#3a1f0e')
# body shell
d.ellipse([bx-330,by-260,bx+330,by+420],fill='#3a1f0e')
d.ellipse([bx-305,by-235,bx+305,by+395],fill='#e8891c')
d.ellipse([bx-250,by-200,bx+180,by+250],fill='#f6a93b')
d.line([bx,by-120,bx,by+390],fill='#3a1f0e',width=22)
for (sx,sy,sr) in [(-170,90,55),(150,60,48),(-120,260,42),(170,250,50)]:
    d.ellipse([bx+sx-sr,by+sy-sr,bx+sx+sr,by+sy+sr],fill='#7a3d10')
d.ellipse([bx-200,by-180,bx-60,by-90],fill='#fff2c4')
# head
hx,hy=bx,by-300
for side in (-1,1):  # antennae
    d.line([hx+side*90,hy-150,hx+side*210,hy-380],fill='#3a1f0e',width=34)
    d.ellipse([hx+side*210-48,hy-380-48,hx+side*210+48,hy-380+48],fill='#3a1f0e')
d.ellipse([hx-250,hy-210,hx+250,hy+220],fill='#3a1f0e')
d.ellipse([hx-230,hy-190,hx+230,hy+200],fill='#5a3418')
# eyes
for side in (-1,1):
    ex=hx+side*115; ey=hy-40
    d.ellipse([ex-105,ey-120,ex+105,ey+110],fill='#ffffff',outline='#3a1f0e',width=14)
    d.ellipse([ex-55+side*15,ey-40,ex+65+side*15,ey+85],fill='#1a0f08')
    d.ellipse([ex-25+side*15,ey-20,ex+10+side*15,ey+15],fill='#ffffff')
# open mouth chewing with grime piece
d.chord([hx-120,hy+40,hx+120,hy+210],0,180,fill='#2a0d06')
d.rectangle([hx-70,hy+125,hx-20,hy+150],fill='#ffffff'); d.rectangle([hx+20,hy+125,hx+70,hy+150],fill='#ffffff')
d.ellipse([hx-55,hy+150,hx+55,hy+205],fill='#e5484d')
# crumbs flying from the side of the mouth (outside the face)
for (cx,cy,cs) in [(hx+250,hy+120,46),(hx+320,hy+40,34),(hx+300,hy+200,28),(hx+380,hy+130,22),(hx-280,hy+150,30)]:
    d.rectangle([cx,cy,cx+cs,cy+cs],fill='#5e7d3a'); d.rectangle([cx+cs*0.3,cy+cs*0.3,cx+cs*0.6,cy+cs*0.6],fill='#89a95a')
# cheeks
for side in (-1,1): d.ellipse([hx+side*170-45,hy+70,hx+side*170+45,hy+130],fill='#c8553d')
# sparkles
def spark(x,y,s):
    d.polygon([(x,y-s),(x+s*0.25,y-s*0.25),(x+s,y),(x+s*0.25,y+s*0.25),(x,y+s),(x-s*0.25,y+s*0.25),(x-s,y),(x-s*0.25,y-s*0.25)],fill='#fff6c8')
spark(1600,520,90); spark(1720,780,55); spark(1420,380,45)
out=img.resize((1024,1024),Image.LANCZOS)
out.save(sys.argv[1]); print('ok')
