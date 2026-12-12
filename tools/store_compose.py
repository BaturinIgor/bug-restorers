import json, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from fontTools.ttLib import TTFont
R='/home/claude/bug-restorers/BugRestorers/Resources'
CAP=json.load(open('/mnt/project-files/ios-games/store/captions.json'))
SHOT={'game_board':'game','painting_restored':'painting_complete','win_3_stars':'win','museum_home':'home',
      'bug_card_album':'album','greenhouse':'greenhouse','dice_board_event':'event_board','league':'rating'}
BG={'game_board':'bg_game','painting_restored':'bg_collections','win_3_stars':'bg_home','museum_home':'bg_home',
    'bug_card_album':'bg_collections','greenhouse':'bg_greenhouse','dice_board_event':'bg_event_board','league':'bg_race'}
LOC2LANG={'en-US':'en','ru':'ru','de-DE':'de','fr-FR':'fr','es-ES':'es','es-MX':'es','it':'it','pt-BR':'pt-BR','ja':'ja','ko':'ko',
 'zh-Hans':'zh-Hans','zh-Hant':'zh-Hant','tr':'tr','pl':'pl','nl-NL':'nl','sv':'sv','id':'id','th':'th','vi':'vi','uk':'uk','ar-SA':'ar'}
F='/tmp/fonts'
SPECIAL={'ja':F+'/NotoSansJP.ttf','ko':F+'/NotoSansKR.ttf','zh-Hans':F+'/NotoSansSC.ttf','zh-Hant':F+'/NotoSansTC.ttf',
         'th':F+'/NotoSansThai.ttf','ar-SA':F+'/NotoNaskhArabic.ttf'}
YES=R+'/Fonts/YesevaOne-Regular.ttf'; NUN=R+'/Fonts/Nunito-Black.ttf'
_cm={}
def covers(path, text):
    if path not in _cm: _cm[path]=set(TTFont(path).getBestCmap())
    return all(ord(c) in _cm[path] or c.isspace() for c in text)
def font_for(loc, text, size):
    p = SPECIAL.get(loc) or (YES if covers(YES, text) else NUN)
    f = ImageFont.truetype(p, size, layout_engine=ImageFont.Layout.RAQM)
    try: f.set_variation_by_name('Bold')
    except Exception: pass
    return f, p
W,H=1320,2868
def wrap(draw, text, font, maxw, rtl):
    words=text.split(' ') if ' ' in text else list(text)
    sep=' ' if ' ' in text else ''
    lines=[]; cur=''
    for w in words:
        t=(cur+sep+w) if cur else w
        if draw.textlength(t,font=font, direction='rtl' if rtl else None)<=maxw: cur=t
        else: lines.append(cur); cur=w
    lines.append(cur); return lines
def compose(loc, key, out):
    lang=LOC2LANG[loc]; src=f'/tmp/store/{SHOT[key]}__{lang}__store.jpg'
    shot=Image.open(src).convert('RGB')
    bgp=f'{R}/UIArt/{BG[key]}.jpg'
    bg=Image.open(bgp).convert('RGB') if os.path.exists(bgp) else shot.copy()
    s=max(W/bg.width,H/bg.height); bg=bg.resize((int(bg.width*s)+1,int(bg.height*s)+1),Image.LANCZOS)
    bg=bg.crop(((bg.width-W)//2,(bg.height-H)//2,(bg.width-W)//2+W,(bg.height-H)//2+H)).filter(ImageFilter.GaussianBlur(18))
    dark=Image.new('RGB',(W,H),(40,22,14)); bg=Image.blend(bg,dark,0.45)
    canvas=bg.convert('RGBA')
    sc=0.80; sw,sh=int(W*sc),int(H*sc); sm=shot.resize((sw,sh),Image.LANCZOS)
    x0=(W-sw)//2; y0=H-sh-70
    mask=Image.new('L',(sw,sh),0); ImageDraw.Draw(mask).rounded_rectangle((0,0,sw-1,sh-1),radius=70,fill=255)
    sh_l=Image.new('RGBA',(W,H),(0,0,0,0)); ImageDraw.Draw(sh_l).rounded_rectangle((x0-6,y0+10,x0+sw+6,y0+sh+26),radius=80,fill=(0,0,0,170))
    canvas.alpha_composite(sh_l.filter(ImageFilter.GaussianBlur(24)))
    border=Image.new('RGBA',(W,H),(0,0,0,0)); ImageDraw.Draw(border).rounded_rectangle((x0-10,y0-10,x0+sw+10,y0+sh+10),radius=80,fill=(226,178,84,255))
    canvas.alpha_composite(border)
    canvas.paste(sm,(x0,y0),mask)
    text=CAP['locales'][loc][key]; rtl=loc=='ar-SA'
    d=ImageDraw.Draw(canvas)
    size=118
    while True:
        f,_=font_for(loc,text,size)
        lines=wrap(d,text,f,W-160,rtl)
        lh=int(size*1.22)
        if len(lines)<=2 and lh*len(lines)<=y0-90: break
        size-=6
    total=lh*len(lines); ty=(y0-10-total)//2
    for i,l in enumerate(lines):
        tw=d.textlength(l,font=f,direction='rtl' if rtl else None)
        tx=(W-tw)/2; yy=ty+i*lh
        kw={'direction':'rtl'} if rtl else {}
        d.text((tx,yy+8),l,font=f,fill=(40,18,8,200),**kw)
        d.text((tx,yy),l,font=f,fill=(255,224,140),stroke_width=7,stroke_fill=(74,36,14),**kw)
    canvas.convert('RGB').save(out,'JPEG',quality=93)
if __name__=='__main__':
    outroot=sys.argv[1]; locs=sys.argv[2].split(',') if len(sys.argv)>2 else list(CAP['locales'])
    for loc in locs:
        d=f'{outroot}/{loc}/APP_IPHONE_67'; os.makedirs(d,exist_ok=True)
        for i,k in enumerate([k for k in CAP['order'] if k!='league']): compose(loc,k,f'{d}/{i+1:02d}_{k}.jpg')
        print(loc)
