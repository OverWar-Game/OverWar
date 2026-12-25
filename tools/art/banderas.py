"""Las banderas propias de la tienda, dibujadas aqui. En pequeno (120 x 80, 24 colores) las pinta el juego en una
EditableImage con src/shared/Assets/WarFlags.luau (una letra por pixel, repeticiones comprimidas); en grande
(504 x 336, con brillo y pliegues de tela) van en arte/paises/war1.png y war2.png, que se suben a Roblox."""
import os; import numpy as np
from PIL import Image,ImageDraw,ImageFilter
here=os.path.dirname(os.path.abspath(__file__)); W,H,S=120,80,17
Y,X=np.mgrid[0:H*S,0:W*S].astype(np.float32)/S
class C:
    def __init__(s,bg): s.im=bg if isinstance(bg,Image.Image) else Image.new("RGB",(W*S,H*S),bg); s.d=ImageDraw.Draw(s.im)
    def poly(s,p,c): s.d.polygon([(x*S,y*S) for x,y in p],fill=c)
    def ell(s,x,y,rx,ry,c): s.d.ellipse([(x-rx)*S,(y-ry)*S,(x+rx)*S,(y+ry)*S],fill=c)
    def line(s,p,w,c): s.d.line([(x*S,y*S) for x,y in p],fill=c,width=int(w*S),joint="curve"); [s.ell(x,y,w/2,w/2,c) for x,y in(p[0],p[-1])]
    def rect(s,a,b,c_,d,c): s.d.rectangle([a*S,b*S,c_*S,d*S],fill=c)
    def star(s,x,y,r,c,k=.4): s.poly([(x+(r if i%2==0 else r*k)*np.cos(-np.pi/2+i*np.pi/5),y+(r if i%2==0 else r*k)*np.sin(-np.pi/2+i*np.pi/5)) for i in range(10)],c)
def glow(bg,x,y,r,co,k=1.):
    """un resplandor redondo sobre un fondo liso"""
    f=(k*np.exp(-(((X-x)/r)**2+((Y-y)/(r*.85))**2)))[...,None].clip(0,1); return Image.fromarray((np.array(bg,np.float32)*(1-f)+np.array(co,np.float32)*f).astype(np.uint8))
def noise(seed,k):
    r=np.random.default_rng(seed).random((int(H/k)+3,int(W/k)+3)).astype(np.float32); return np.asarray(Image.fromarray(r).resize((W*S,H*S),Image.BICUBIC))
def rot(p,a,cx,cy,k=1): c,s=np.cos(a),np.sin(a); return [(cx+k*(x*c-y*s),cy+k*(x*s+y*c)) for x,y in p]
AM=(236,186,84); AD=(176,124,40); WH=(238,242,246); BK=(16,18,23)
def over():
    c=C((22,32,43)); c.poly([(0,0),(46,0),(0,80*.98)],(38,54,70)); c.poly([(30,0),(56,0),(10,80),(-16,80)],AM); c.poly([(62,0),(67,0),(21,80),(16,80)],AM)
    c.star(84,40,21,AM); c.star(84,40,12.5,(22,32,43)); c.star(84,40,7.5,AM); return c
def sword(c,a,cx,cy,k,bl,hi):
    P=lambda p:rot(p,a,cx,cy,k); c.poly(P([(-2.3,-34),(0,-40),(2.3,-34),(2.3,14),(-2.3,14)]),bl); c.poly(P([(0,-40),(2.3,-34),(2.3,14),(0,14)]),tuple(int(v*.72) for v in bl))
    c.poly(P([(-9,14),(9,14),(9,17.5),(-9,17.5)]),hi); c.poly(P([(-1.9,17.5),(1.9,17.5),(1.9,28),(-1.9,28)]),(92,58,34)); x,y=P([(0,30.5)])[0]; c.ell(x,y,3*k,3*k,hi)
def pirate():
    c=C(BK); sword(c,np.pi*.31,60,42,.98,(200,208,216),(150,156,164)); sword(c,-np.pi*.31,60,42,.98,(200,208,216),(150,156,164))
    c.ell(60,34,18.5,17.5,BK); c.rect(49,40,71,58,BK); c.ell(60,33,16,15,WH); c.poly([(50,42),(70,42),(68,55),(52,55)],WH); c.ell(53.6,35,4.6,5,BK); c.ell(66.4,35,4.6,5,BK); c.poly([(60,40),(62.6,45.5),(57.4,45.5)],BK)
    for x in(56,60,64): c.rect(x-.7,49,x+.7,56,BK)
    return c
def wings():
    c=C((30,74,138)); c.rect(0,0,120,9,(20,50,98)); c.rect(0,71,120,80,(20,50,98))
    for sg in(1,-1):
        for i,(l,y,w) in enumerate(((46,30,7),(40,38,6.4),(32,45.6,5.8),(22,52,5))):
            x0=60+sg*8; c.poly([(x0,y-w*.2),(60+sg*l,y-w*1.0-3+i),(60+sg*(l+3),y-w*.5-2+i),(60+sg*(l-6),y+w*.45),(x0,y+w*.8)],WH if i%2==0 else (206,218,232))
    c.ell(60,41,14,14,(30,74,138)); c.ell(60,41,12,12,WH); c.ell(60,41,10,10,(190,46,44)); c.star(60,41.5,8.6,WH); return c
def anchor():
    c=C((20,42,72)); c.poly([(0,0),(34,40),(0,80)],AM); c.poly([(0,9),(26,40),(0,71)],(20,42,72)); x=76
    c.ell(x,17,7,7,AM); c.ell(x,17,3.6,3.6,(20,42,72)); c.rect(x-2.6,22,x+2.6,64,AM); c.rect(x-13,28,x+13,32.6,AM)
    t=np.linspace(.12*np.pi,.88*np.pi,40); c.line([(x+25*np.cos(a),41+25*np.sin(a)) for a in t],5.4,AM)
    for sg in(1,-1): c.poly([(x+sg*31.5,53),(x+sg*24.5,35),(x+sg*14.5,51)],AM)
    return c
def bolt():
    c=C((24,26,32)); 
    for i in range(-2,8): c.poly([(i*20,80),(i*20+10,80),(i*20+18,68),(i*20+8,68)],AM); c.poly([(i*20,12),(i*20+10,12),(i*20+18,0),(i*20+8,0)],AM)
    c.rect(0,12,120,14,(24,26,32)); p=[(70,15),(40,44),(56,44),(46,66),(81,34),(63,34)]; c.poly([(x+1.8,y+1.6) for x,y in p],(110,78,22)); c.poly(p,(255,206,72)); c.poly([(70,15),(48,38),(54,38),(66,24)],(255,238,168)); return c
def swords():
    c=C((122,22,30)); c.rect(0,0,120,7,(84,12,20)); c.rect(0,73,120,80,(84,12,20)); c.rect(0,7,120,9,AM); c.rect(0,71,120,73,AM)
    sword(c,np.pi*.25,60,41,.92,(222,228,234),AM); sword(c,-np.pi*.25,60,41,.92,(222,228,234),AM)
    sh=lambda k:[(60-15*k,40-15*k),(60,40-19*k),(60+15*k,40-15*k),(60+15*k,40+3*k),(60+9*k,40+14*k),(60,40+20*k),(60-9*k,40+14*k),(60-15*k,40+3*k)]
    c.poly(sh(1.06),AM); c.poly(sh(.86),(36,44,56)); c.star(60,40,10.5,AM); return c
def crown():
    c=C(glow((14,14,18),60,40,34,(120,78,22),.75)); c.rect(0,0,120,3,AM); c.rect(0,77,120,80,AM); c.rect(0,5,120,6,AD); c.rect(0,74,120,75,AD)
    Z=c.poly; c.poly=lambda p,k:Z([(60+(x-60)*1.12,(y-36)*1.12+41) for x,y in p],k); E=c.ell; c.ell=lambda x,y,a,b,k:E(60+(x-60)*1.12,(y-36)*1.12+41,a,b,k); c.poly([(38,48),(33,24),(47,35),(60,16),(73,35),(87,24),(82,48)],AM); c.poly([(60,16),(73,35),(87,24),(82,48),(60,48)],(214,160,60)); c.poly([(38,50.5),(82,50.5),(82,56),(38,56)],AM); c.poly([(60,50.5),(82,50.5),(82,56),(60,56)],(214,160,60))
    for x,y,r in((33,21.5,3.2),(60,13,3.8),(87,21.5,3.2)): c.ell(x,y,r,r,(255,226,150))
    for x,k in((47,(196,44,52)),(60,(66,140,220)),(73,(196,44,52))): c.poly([(x,38.5),(x+3.2,43),(x,47.5),(x-3.2,43)],k)
    return c
def phoenix():
    c=C(glow((34,10,20),60,38,40,(176,44,26),.8))
    for sg in(1,-1):
        for i in range(8):
            a=-.98+i*.235; l=45-abs(i-1.5)*3.4; co=[(255,214,96),(252,168,52),(240,112,34),(214,62,34)][min(3,i//2)]
            x,y=60+sg*l*np.cos(a),36+l*.86*np.sin(a); nx,ny=-np.sin(a),np.cos(a); b=(60+sg*5,40); c.poly([b,(60+sg*(l*.62*np.cos(a)-nx*4.6),38+l*.6*np.sin(a)-ny*4.6),(x,y),(60+sg*(l*.62*np.cos(a)+nx*4.2),39+l*.6*np.sin(a)+ny*4.2)],co)
    c.poly([(60,20),(67,36),(65,52),(70,74),(60,66),(50,74),(55,52),(53,36)],(255,196,70)); c.poly([(60,28),(64,40),(60,62),(56,40)],(255,240,184)); c.ell(60,20,5.4,5.6,(255,214,96)); c.poly([(64,18),(71,21.5),(64,23)],(214,62,34)); c.poly([(57,16),(52,8),(60,14.5),(62,6),(63,15)],(240,112,34)); c.ell(61.6,19,1.1,1.1,(34,10,20)); return c
def nuclear():
    Q=(246,198,44); c=C(Q); c.rect(0,0,120,5,BK); c.rect(0,75,120,80,BK); c.ell(60,40,29,29,BK); c.ell(60,40,26.4,26.4,Q)
    for i in range(3):
        a0=np.pi/2+i*2*np.pi/3-np.pi/6; t=np.linspace(a0,a0+np.pi/3,24); c.poly([(60+23*np.cos(a),40+23*np.sin(a)) for a in t]+[(60+7.6*np.cos(a),40+7.6*np.sin(a)) for a in t[::-1]],BK)
    c.ell(60,40,4.7,4.7,BK); return c
def spartan():
    BR=(222,160,74); BD=(164,108,44); BL=(248,206,128); RD=(196,34,38); c=C(glow((30,22,28),60,38,38,(96,22,28),.9))
    for sg in(1,-1):
        c.line([(60-sg*40,72),(60+sg*38,12)],2,(150,104,56)); x,y=60+sg*38,12; c.poly(rot([(0,-9),(3.4,0),(0,3),(-3.4,0)],sg*.96,x,y),(206,214,222))
    t=np.linspace(np.pi*1.02,np.pi*1.98,40); c.poly([(60+31*np.cos(a),36+32*np.sin(a)) for a in t]+[(60+15*np.cos(a),36+15*np.sin(a)) for a in t[::-1]],RD)
    for a in np.linspace(np.pi*1.08,np.pi*1.92,11): c.line([(60+20*np.cos(a),36+20*np.sin(a)),(60+30*np.cos(a),36+31*np.sin(a))],.8,(142,18,26))
    c.ell(60,35,21,23,BR); c.poly([(39,34),(81,34),(80,58),(69,73),(64.6,58),(55.4,58),(51,73),(40,58)],BR); c.poly([(60,12),(81,34),(80,58),(69,73),(64.6,58),(60,58)],BD)
    c.poly([(57.6,11.6),(62.4,11.6),(62.4,40),(57.6,40)],BL)
    for sg in(1,-1): c.poly([(60+sg*3.2,39),(60+sg*17,35.5),(60+sg*16,43.5),(60+sg*4.6,47.4)],(14,12,16)); c.poly([(60+sg*3,36.4),(60+sg*18.4,32.6),(60+sg*17,35.5),(60+sg*3.2,39)],BL)
    c.poly([(60,44),(63.4,48),(66.4,74),(53.6,74),(56.6,48)],(14,12,16)); c.poly([(58.2,38),(61.8,38),(62.6,56),(57.4,56)],BL); return c
def wolf():
    c=C(glow((14,20,38),60,38,46,(52,74,124),.9)); c.ell(60,37,33,33,(214,224,240)); c.ell(60,37,31,31,(232,239,250)); c.ell(74,24,5,5,(208,218,234)); c.ell(44,56,4,4,(208,218,234)); c.ell(80,48,3,3,(208,218,234))
    for x,y,r in((12,14,1.6),(22,58,1.2),(104,16,1.4),(110,60,1.7),(16,38,1),(100,40,1),(30,10,1),(92,70,1.1)): c.star(x,y,r,WH)
    for sg in(1,-1):
        P=lambda p:[(60+sg*x*1.06,y+1.5) for x,y in p]
        c.poly(P([(5,19),(27,3),(31,34),(16,30)]),(44,54,72)); c.poly(P([(13,20),(25,9),(27,28),(17,27)]),(86,66,84))
        c.poly(P([(0,15),(8,18),(24,28),(33,38),(37,51),(29,56),(25,66),(17,62),(9,71),(0,76)]),(64,78,100))
        c.poly(P([(0,15),(8,18),(10,33),(0,42)]),(118,136,160)); c.poly(P([(8,18),(24,28),(31,37),(20,38),(10,33)]),(84,100,124))
        c.poly(P([(31,37),(37,51),(29,56),(25,66),(17,62),(21,50),(20,38)]),(52,64,84)); c.poly(P([(37,51),(29,56),(25,66),(17,62),(22,53)]),(190,202,218))
        c.poly(P([(0,42),(10,33),(20,38),(21,50),(17,62),(9,60),(5,50)]),(150,166,188)); c.poly(P([(0,42),(5,50),(9,60),(0,66)]),(222,231,241))
        c.poly(P([(0,66),(9,60),(9,71),(0,76)]),(104,120,142)); c.poly(P([(0,55.5),(4.8,55.5),(3.4,59),(0,61.6)]),(16,18,26)); c.poly(P([(0,61),(.5,61),(.5,66),(0,66)]),(16,18,26))
        c.poly(P([(8,37.5),(20,36.5),(17,42.6),(11,43.2)]),(20,24,36)); c.poly(P([(10,38.6),(18,38),(15.6,41.8),(12,42)]),(255,190,56)); c.ell(60+sg*14.6*1.06,41.4,1.1,1.5,(20,16,20))
    return c
def galaxy():
    a,b,d=noise(4,26)*.55+noise(5,12)*.3+noise(6,5)*.15,noise(14,24)*.6+noise(15,9)*.4,noise(24,30)*.6+noise(25,11)*.4
    m=lambda v,lo,hi:((v-lo)/(hi-lo)).clip(0,1)[...,None]
    band=np.exp(-(((Y-40)-(60-X)*.42)/20)**2)[...,None]; im=np.array((12,8,30),np.float32)*np.ones((H*S,W*S,1),np.float32)
    for v,co,k in((m(a,.3,.75),(104,46,200),.95),(m(b,.4,.8),(230,64,168),.75),(m(d,.45,.85),(52,140,255),.7)): f=v*band*k; im=im*(1-f)+np.array(co,np.float32)*f
    f=(band**6)*m(a,.35,.7)*.55; im=im*(1-f)+np.array((255,226,250),np.float32)*f; c=C(Image.fromarray(im.clip(0,255).astype(np.uint8)))
    r=np.random.default_rng(3)
    for _ in range(90): x,y,q=r.random()*120,r.random()*80,r.random(); c.ell(x,y,.25+.4*q*q,.25+.4*q*q,(255,255,255) if q>.4 else (190,200,255))
    for x,y,k in((18,16,4.6),(101,64,5.2),(96,12,3),(30,66,3.2)): c.poly([(x+(k if i%2==0 else k*.16)*np.cos(i*np.pi/4),y+(k if i%2==0 else k*.16)*np.sin(i*np.pi/4)) for i in range(8)],WH)
    def ring(front):
        for rr,co,w in((29,(255,214,130),2.6),(25,(240,160,110),1.6)):
            t=np.linspace(0,np.pi,60) if front else np.linspace(np.pi,2*np.pi,60); p=rot([(rr*np.cos(q),rr*.27*np.sin(q)) for q in t],-.34,60,40); c.line(p,w,co)
    ring(False)
    pl=np.hypot(X-60,Y-40)<17; sh=((X-60)*.55+(Y-40)*.8)/17; st=np.sin((Y-40+(X-60)*.35)*.62+2.2*noise(9,14))*.5+.5
    col=np.array((255,150,96),np.float32)*(1-st[...,None])+np.array((214,70,140),np.float32)*st[...,None]; col=col*(1.12-.62*(sh[...,None]+.35).clip(0,1.2)); z=np.asarray(c.im).copy(); z[pl]=col[pl].clip(0,255).astype(np.uint8); c=C(Image.fromarray(z))
    ring(True); return c
L=[("over","OverWar Banner","rare",over),("pirate","Jolly Roger","rare",pirate),("wings","Air Command","rare",wings),("anchor","High Fleet","rare",anchor),("nuclear","Nuclear Alert","rare",nuclear),
("bolt","Lightning Division","epic",bolt),("swords","Crossed Swords","epic",swords),("spartan","Spartan","epic",spartan),("wolf","Wolf Pack","legendary",wolf),
("crown","Golden Crown","exclusive",crown),("phoenix","Phoenix","exclusive",phoenix),("galaxy","Galaxy","exclusive",galaxy)]
STARS=dict(rare=6000,epic=15000,legendary=40000)
BW,BH=504,336   # en grande: 2 x 3 por hoja de 1024
def big(im):
    a=np.asarray(im.resize((BW*2,BH*2),Image.LANCZOS),np.float32); y,x=np.mgrid[0:BH*2,0:BW*2].astype(np.float32); u,v=x/(BW*2),y/(BH*2)
    # el dorado liso, con brillo de metal
    g=np.abs(a-np.array(AM,np.float32)).max(2)<14; t=(np.sin((u*1.5+v)*np.pi*2.2)*.5+.5)[...,None]; m=np.array((206,146,52),np.float32)*(1-t)+np.array((255,222,138),np.float32)*t; a=np.where(g[...,None],m,a)
    # pliegues suaves de la tela y un poco de sombra en las esquinas
    w=.055*np.sin(u*np.pi*4.2+v*1.6+.5)+.03*np.sin(u*np.pi*9-v*2.2); k=(1+w-.16*((u-.5)**2+(v-.5)**2)*1.6)[...,None]
    return Image.fromarray((a*k).clip(0,255).astype(np.uint8)).resize((BW,BH),Image.LANCZOS)
sheet=Image.new("RGB",(W*4*3+50,H*3*3+40),(12,18,26)); out=[]; rects=[]
os.makedirs(here+"/paises",exist_ok=True); bigs=[Image.new("RGB",(1024,1024),(16,18,23)) for _ in range((len(L)+5)//6)]
for i,(id,n,r,f) in enumerate(L):
    full=f().im; im=full.resize((W,H),Image.LANCZOS).quantize(24,method=Image.MAXCOVERAGE,kmeans=4,dither=0); a=np.asarray(im); pal=im.getpalette()[:72]
    b=big(full); k=i%6; x0,y0=4+(k%2)*512,2+(k//2)*341; e=Image.new("RGB",(BW+4,BH+4)); e.paste(b.resize((BW+4,BH+4))); e.paste(b,(2,2)); bigs[i//6].paste(e,(x0-2,y0-2)); rects.append(("war_"+id,i//6,x0,y0))
    sheet.paste(b.resize((W*3,H*3),Image.LANCZOS),(10+(i%4)*(W*3+10),10+(i//4)*(H*3+10)))
    rows=a.reshape(-1); s=""; k=0
    while k<len(rows):
        j=k
        while j<len(rows) and rows[j]==rows[k]: j+=1
        c="abcdefghijklmnopqrstuvwx"[rows[k]]; s+=(c+(str(j-k) if j-k>1 else "")); k=j
    how=("stars = %d, "%STARS[r] if r in STARS else "")+'product = "war_%s"'%id
    out.append('\t{ id = "%s", name = "%s", rarity = "%s", %s, pal = { %s }, px = "%s" },'%(id,n,r,how,", ".join("0x%02X%02X%02X"%tuple(pal[q*3:q*3+3]) for q in range(len(pal)//3)),s))
sheet.save(here+"/banderas.png")
for i,b in enumerate(bigs): b.save(here+"/paises/war%d.png"%(i+1),optimize=True)
ids=[l.strip() for l in open(here+"/paises/war_ids.txt")] if os.path.exists(here+"/paises/war_ids.txt") else ["0"]*len(bigs)
open(here+"/../src/shared/Assets/WarFlags.luau","w",encoding="utf-8",newline="\n").write('--!strict\n-- Las banderas propias (HECHO POR arte/banderas.py): 120 x 80, una letra por pixel (a..x = `pal`) seguida de\n-- cuántas veces se repite: así las pinta client/UI/FlagArt en pequeño. En grande, de las hojas subidas (`big`:\n-- hoja y esquina de cada una, a 504 x 336).\nreturn {\n\tW = 120,\n\tH = 80,\n\tBW = %d,\n\tBH = %d,\n\tsheets = { %s },\n\tbig = { %s } :: { { number } },\n\tflags = {\n'%(BW,BH,", ".join('"rbxassetid://%s"'%i for i in ids),", ".join("{ %d, %d, %d }"%(s+1,x,y) for _,s,x,y in rects))+"\n".join("\t"+o for o in out)+"\n\t} :: { any },\n}\n")
print(os.path.getsize(here+"/../src/shared/Assets/WarFlags.luau"))
