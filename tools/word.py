from PIL import Image, ImageDraw, ImageFont
import sys,glob
icon=Image.open(sys.argv[1]).convert('RGBA')
f=[p for p in glob.glob('/usr/share/fonts/opentype/inter/InterDisplay-Black.otf')+glob.glob('/usr/share/fonts/opentype/inter/InterDisplay-ExtraBold.otf')][0]
for name,l1,l2,out in [('en','BUG','RESTORERS',sys.argv[2]),('ru','ЖУКИ-','РЕСТАВРАТОРЫ',sys.argv[3])]:
    W,H=1800,720; im=Image.new('RGBA',(W,H),'#2b1d1a'); d=ImageDraw.Draw(im)
    for r in range(900,0,-10):
        t=r/900; d.ellipse([W/2-r*1.4,H/2-r,W/2+r*1.4,H/2+r],fill=(int(95-55*t),int(38-22*t),int(32-17*t)))
    ic=icon.resize((600,600)); mk=Image.new('L',(600,600),0); ImageDraw.Draw(mk).rounded_rectangle([42,42,558,558],30,fill=255); ic.putalpha(mk); im.alpha_composite(ic,(50,60))
    def txt(y,s,size,fill):
        fo=ImageFont.truetype(f,size)
        while d.textlength(s,font=fo)>1060: size-=6; fo=ImageFont.truetype(f,size)
        d.text((700,y+12),s,font=fo,fill='#120a06',stroke_width=14,stroke_fill='#120a06')
        d.text((700,y),s,font=fo,fill=fill,stroke_width=12,stroke_fill='#5a3418')
    txt(110,l1,240,'#ffd23f'); txt(360,l2,190,'#f6a93b')
    fo=ImageFont.truetype(f,54); s='Hungry bugs. Hidden masterpieces.' if name=='en' else 'Голодные жуки. Спрятанные шедевры.'
    d.text((706,600),s,font=fo,fill='#f5ead8')
    im.convert('RGB').save(out)
print('ok')
