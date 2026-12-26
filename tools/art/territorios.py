"""Los fondos de territorio (Data/Lands): 27 dibujos que se repiten sobre la tierra del jugador, un pixel por casilla.
Cada casilla es un numero: 0 = el suelo; 1..n = las capas del dibujo (`layers`): un tono del suelo (positivo mas claro,
negativo mas oscuro) o un color fijo. Cada fondo tiene su color de suelo (GROUND), con un poco del color del jugador
(KEEP, en Data/Cosmetics); el pais se reconoce por su frontera, que sigue siendo del color del jugador.
Escribe src/shared/Data/Lands.luau y arte/territorios.png (muestra)."""
import os,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
here=os.path.dirname(os.path.abspath(__file__)); sys.stdout.reconfigure(encoding="utf-8")
Z=1     # puntos por casilla: 1 para la partida; mas, para las hojas grandes de la tienda (el mismo dibujo, liso)
def grid(n):
    y,x=np.mgrid[0:n*Z,0:n*Z]; return (x,y) if Z==1 else ((x+.5)/Z-.5,(y+.5)/Z-.5)
def zz(n): return np.zeros((n*Z,n*Z),int)
def shade(m): return np.roll(np.roll(m,Z,0),Z,1)
def wn(n,seed,k):
    """ruido suave que empalma en los bordes; k = manchas por lado"""
    r=np.random.default_rng(seed).standard_normal((n,n)); f=np.fft.fftfreq(n)*n; fx,fy=np.meshgrid(f,f)
    F=np.fft.fft2(r)*np.exp(-(np.hypot(fx,fy)/k)**2); v=np.fft.ifft2(F).real; a,b=v.min(),v.max()
    if Z>1:
        E=np.exp(2j*np.pi*np.outer((np.arange(n*Z)+.5)/Z-.5,f)/n)/n; v=(E@F@E.T).real
    return (v-a)/(b-a)
def q(v,p): return v>np.quantile(v,p)
def wrapdraw(n,fn,s=None):
    """dibuja con PIL a s veces, repetido 3x3, y baja a n casillas: devuelve cobertura 0..1 que empalma"""
    s=s or (6 if Z==1 else Z*2); im=Image.new('L',(n*3*s,n*3*s)); d=ImageDraw.Draw(im)
    for ox in range(3):
        for oy in range(3): fn(d,lambda x,y:((x+ox*n)*s,(y+oy*n)*s),s)
    a=np.asarray(im.resize((n*3*Z,n*3*Z),Image.BOX),np.float32)/255; return a[n*Z:2*n*Z,n*Z:2*n*Z]
def star(P,cx,cy,r,k=.42,rot=-np.pi/2,m=5):
    return [P(cx+(r if i%2==0 else r*k)*np.cos(rot+i*np.pi/m),cy+(r if i%2==0 else r*k)*np.sin(rot+i*np.pi/m)) for i in range(2*m)]
def voronoi(n,seed,c):
    r=np.random.default_rng(seed); g=n/c; pts=[((i+.5+(r.random()-.5)*.8)*g,(j+.5+(r.random()-.5)*.8)*g) for i in range(c) for j in range(c)]
    x,y=grid(n); ds=[]
    for px,py in pts:
        dx=np.abs(x-px); dy=np.abs(y-py); ds.append(np.hypot(np.minimum(dx,n-dx),np.minimum(dy,n-dy)))
    d=np.stack(ds); o=np.sort(d,0); return o[1]-o[0],np.argmin(d,0)
T=lambda t:dict(tone=t)
A=lambda c,a=235:dict(accent=c,alpha=a)
def march():
    x,y=grid(24); v=(x+y+.5)%24; m=zz(24); m[v<9]=1; m[(v>=11)&(v<13)]=2; return m,[T(-.24),A(0xD2B65A)]
def trench():
    n=24; x,y=grid(n); v=(y+np.abs((x%12)-6)+.5)%12; m=zz(n); m[v<4]=1; m[(v>=4)&(v<5)]=2; return m,[T(-.4),T(.22)]
def mines():
    n=20; x,y=grid(n); m=zz(n)
    for cx,cy in((4.5,4.5),(14.5,14.5)):
        r=np.hypot(x-cx,y-cy); m[(r<4.6)&(r>=3.2)]=1; m[r<1.9]=2
    return m,[A(0x54452F),A(0xC23A26)]
def bunker():
    n=32; x,y=np.floor(np.array(grid(n))+.5).astype(int); r=y//8; xx=(x+(r%2)*8)%16; m=zz(n); m[y%8==7]=1; m[xx==15]=1
    m[(y%8==0)&(xx<15)]=2; m[(xx==0)&(y%8<7)]=2; return m,[T(-.36),T(.26)]
def grille():
    n=24; x,y=np.floor(np.array(grid(n))+.5).astype(int); m=zz(n); m[(x%8==0)|(y%8==0)]=1; m[(x%24==0)|(y%24==0)]=2
    c=((x%24<3)|(x%24>21))&((y%24<3)|(y%24>21)); m[c]=2; return m,[A(0x1E7463),A(0x49DDAA)]
def camo():
    n=64; a,b,c=wn(n,3,5),wn(n,11,5),wn(n,29,5); m=zz(n); m[q(a,.62)]=1; m[q(b,.68)]=2; m[q(c,.84)]=3; return m,[A(0x33502A),A(0x65482A),A(0xB3AA6C)]
def digital():
    global Z
    n=64; z,Z=Z,1; f=lambda s,k:np.kron(wn(n//2,s,k),np.ones((2,2))); g=lambda s:np.kron(np.random.default_rng(s).random((n//2,n//2)),np.ones((2,2)))
    m=zz(n); m[q(f(5,4)+.16*g(1),.6)]=1; m[q(f(17,4)+.16*g(2),.7)]=2; m[q(f(41,4)+.2*g(3),.86)]=3; Z=z; return np.kron(m,np.ones((Z,Z),int)),[A(0x647B88),A(0x2C3D4A),A(0xE2EAED)]
def sea():
    n=32; x,y=grid(n); m=zz(n)
    for row in range(-1,6):                       # escamas de olas, de arriba abajo
        for col in range(-1,4):
            cx=col*16+(8 if row%2 else 0); cy=row*8+8
            r=np.hypot(x+.5-cx,(y+.5-cy)); up=(y+.5<=cy)&(r<=8.2)
            m[up]=0; m[up&(r>6.9)]=1; m[up&(r>3.4)&(r<=4.8)]=2; m[up&(r<=1.6)]=2
    return m,[A(0x0E4674),A(0x86D8EE)]
def wire():
    n=32
    def f(d,P,s):
        for y0,ph in((8,0),(24,8)):
            for sg in(1,-1):
                p=[P(x,y0+sg*1.7*np.sin((x+ph)*2*np.pi/16)) for x in np.arange(0,n+.5,.5)]; d.line(p,fill=255,width=int(1.15*s))
            for x in(4+ph%16,20+ph%16):
                for dx,dy in((3,3.6),(3,-3.6)): d.line([P(x-dx,y0-dy),P(x+dx,y0+dy)],fill=255,width=int(1.1*s))
    a=wrapdraw(n,f); m=zz(n); m[a>.42]=1; sh=shade(m); m[(m==0)&(sh==1)]=2; return m,[A(0xE0DACB),T(-.42)]
def armor():
    n=48; x,y=grid(n); h=np.sqrt(3); s=n/6; a=(x+.5)/s; b=(y+.5)/n*2*h*1.0
    def cell(ox,oy):
        u=(a-ox+1.5)%3-1.5; v=(b-oy+.5*h)%h-.5*h; return np.maximum(np.abs(v),np.abs(u)*h/2+np.abs(v)/2)/(h/2),v
    d0,v0=cell(0,0); d1,v1=cell(1.5,h/2); c=d0<d1; d=np.where(c,d0,d1); v=np.where(c,v0,v1)
    m=zz(n); m[(d>.72)&(v<0)]=2; m[(d>.72)&(v>=0)]=1; m[d>.9]=3; return m,[T(-.26),T(.26),T(-.56)]
def topo():
    n=64; v=wn(n,8,3.2); k=v*9; f=np.abs(k-np.round(k)); gx=np.hypot(*[np.roll(k,-1,i)-np.roll(k,1,i) for i in(0,1)])/2*Z
    m=zz(n); m[v>.58]=2; line=f<.52*np.maximum(gx,.02); m[line]=1; major=line&(np.round(k)%3==0); m[major]=3; return m,[A(0xA07C48),T(.34),A(0x6A4824)]
def circuit():
    n=48
    paths=[[(0,6),(14,6),(20,12),(20,26),(28,34),(48,34)],[(8,48),(8,30),(14,24)],[(48,18),(36,18),(30,12),(30,0)],[(30,48),(30,44),(38,36+6),(38,48)],[(0,18),(6,18),(10,14)],[(42,0),(42,8)],[(42,48),(42,42)],[(0,34),(3,34)],[(48,6),(48,6)],[(0,42),(0,42)]]
    def f(d,P,s):
        for p in paths: d.line([P(x+.5,y+.5) for x,y in p],fill=255,width=int(1.25*s))
    a=wrapdraw(n,f); x,y=grid(n); m=zz(n); m[a>.45]=1
    for cx,cy in((14,24),(10,14),(20,19),(30,12),(42,8),(38,42),(8,38)):
        r=np.hypot(x-cx,y-cy); m[r<3.3]=2; m[r<1.6]=0
    return m,[A(0x26A0D4),A(0x86ECFF)]
def tiger():
    n=64; x,y=grid(n); w=wn(n,4,4)*13+wn(n,9,9)*5; v=np.sin((y*1.0+w*1.7+3*np.sin(x*2*np.pi/64))*2*np.pi/16); g=wn(n,21,5); t=.35+.75*(g-.5)*1.6
    m=zz(n); m[v>t]=1; m[v>t+.34]=2; return m,[A(0x8A4410),A(0x1C120E)]
def stars():
    n=40; m=zz(n)
    for cx,cy,r in((10,10,8.4),(30,30,8.4),(30,10,3.6),(10,30,3.6)):
        f=lambda R,k=.42:wrapdraw(n,lambda d,P,s:d.polygon(star(P,cx,cy+.3,R,k),fill=255))
        m[f(r)>.5]=1
        if r>5: m[f(r*.6)>.5]=2
    return m,[A(0xB9C7EA),A(0xFFFFFF)]
def gold():
    n=48; x,y=grid(n); m=zz(n); c=24
    u=(x+y)%c; v=(x-y)%c; du=np.minimum(u,c-u); dv=np.minimum(v,c-v); m[(du<.6)|(dv<.6)]=2    # rombos finos
    m[(du+dv)<=2.4]=2
    def f(d,P,s):
        for cx,cy in((12,0),(0,12),(36,0),(24,12),(12,24),(0,36),(36,24),(24,36)):
            d.polygon(star(P,cx+.5,cy+.5,4.7,.3,-np.pi/2,4),fill=255)
    a=wrapdraw(n,f); m[a>.45]=2; sh=shade(m); m[(m==0)&(sh==2)]=1; return m,[T(-.45),A(0xEDC152)]
def lava():
    n=64; e,c=voronoi(n,6,5); e=e+wn(n,2,12)*1.6-.8; m=zz(n); r=np.random.default_rng(3).random(25)[c]; m[r>.6]=1; m[e<2.4]=2; m[e<1.0]=3; m[(e<.42)]=4; return m,[A(0x40292A),A(0x5E1A10),A(0xF0581C),A(0xFFC24A)]
def ice():
    n=64; e,c=voronoi(n,14,4); m=zz(n); r=np.random.default_rng(8).random(16)[c]; m[r>.5]=1; m[r>.8]=2; m[e<2.4]=3; m[e<.9]=4
    e2,_=voronoi(n,33,7); m[(e2<.7)&(m<3)&(wn(n,5,4)>.55)]=3; return m,[A(0x9AD2EA),A(0xBCE6F5),A(0xE2F8FF),A(0xFFFFFF)]
def storm():
    n=64; w=wn(n,12,3.4); m=zz(n); m[q(w,.45)]=1; m[q(w,.72)]=2
    def bolt(d,P,s,pts,w):
        d.line([P(*p) for p in pts],fill=255,width=int(w*s),joint="curve")
    b1=[(14,2),(18,11),(13,14),(20,26),(16,29),(23,41)]; b2=[(46,30),(42,40),(48,43),(43,55),(47,58),(42,69)]
    br=[[(20,26),(27,31),(26,36)],[(48,43),(55,48),(54,54)],[(13,14),(7,20)],[(43,55),(36,60)]]
    a=wrapdraw(n,lambda d,P,s:[bolt(d,P,s,b,1.7) for b in(b1,b2)]+[bolt(d,P,s,b,1.05) for b in br]); g=wrapdraw(n,lambda d,P,s:[bolt(d,P,s,b,4.6) for b in(b1,b2)])
    m[g>.4]=3; m[a>.4]=4; return m,[A(0x2E2A58),A(0x221E44),A(0x8478E0),A(0xF6F8FF)]
def galaxy():
    n=64; a,b=wn(n,51,3),wn(n,77,3.4); m=zz(n); m[q(a,.55)]=1; m[q(a,.8)]=2; m[q(b,.9)]=3
    r=np.random.default_rng(12)
    p=[r.integers(0,n,2) for _ in range(41)]; X,Y=grid(n)
    for i,(y,x) in enumerate(p):
        dx=np.abs(X-x); dy=np.abs(Y-y); dx=np.minimum(dx,n-dx); dy=np.minimum(dy,n-dy)
        m[(dx+dy<=1) if Z==1 and i>33 else (np.sqrt(dx)+np.sqrt(dy)<1.42) if i>33 else np.hypot(dx,dy)<.7]=4
    return m,[A(0x120A2C),A(0x43229A),A(0xC860FF),A(0xFFFFFF)]
def crown():
    n=48; m=zz(n)
    def cr(d,P,s,cx,cy,k):
        p=[(-9,5),(-10.5,-5),(-5,-.5),(0,-8),(5,-.5),(10.5,-5),(9,5)]; d.polygon([P(cx+x*k,cy+y*k) for x,y in p],fill=255); d.rectangle([P(cx-9*k,cy+6.4*k),P(cx+9*k,cy+8.4*k)],fill=255)
        for x,y in((-10.5,-7),(0,-10.2),(10.5,-7)): a=P(cx+x*k-1.5,cy+y*k-1.5); b=P(cx+x*k+1.5,cy+y*k+1.5); d.ellipse([a,b],fill=255)
    a=wrapdraw(n,lambda d,P,s:(cr(d,P,s,12,13,.82),cr(d,P,s,36,37,.82))); x,y=grid(n)
    v=np.minimum((x+y)%24,(-(x+y))%24); u=np.minimum((x-y)%24,(y-x)%24); m[(v>11.4)|(u>11.4)]=1
    m[a>.45]=2; sh=shade(m); m[(m<2)&(sh==2)]=3; return m,[A(0x2A2C36),A(0xEDC152),A(0x040507)]
# --- los que no se venden: el del pase VIP y los del club, uno cada mes (Data/Subscription.SKINS) -------------------
def gem(d,P,s,cx,cy,r,part):
    """un brillante de frente: part 0 entero, 1 facetas claras, 2 brillo"""
    p=lambda *q:[P(cx+a*r,cy+b*r) for a,b in q]
    if part==0: d.polygon(p((-.62,-.72),(.62,-.72),(1,-.22),(0,1),(-1,-.22)),fill=255)
    elif part==1:
        for q in(((-.62,-.72),(-.3,-.22),(-1,-.22)),((.62,-.72),(.3,-.22),(1,-.22)),((-.3,-.22),(.3,-.22),(0,1)),((-.3,-.22),(0,-.72),(.3,-.22))): d.polygon(p(*q),fill=255)
    else: d.polygon(p((-.3,-.22),(0,-.72),(.3,-.22)),fill=255); d.polygon(p((-.62,-.72),(-.3,-.22),(-.72,-.32)),fill=255)
def vip():
    n=48; x,y=grid(n); m=zz(n); c=24
    u=(x+y+1)%c; v=(x-y)%c; du=np.minimum(u,c-u); dv=np.minimum(v,c-v); m[(du<1.5)|(dv<1.5)]=1; m[(du<.62)|(dv<.62)]=2; m[(du+dv)<=2.8]=2
    f=lambda k:wrapdraw(n,lambda d,P,s:[gem(d,P,s,a+.5,b+.5,6.2,k) for a,b in((12,0),(0,12),(36,0),(24,12),(12,24),(0,36),(36,24),(24,36),(48,12),(48,36),(12,48),(36,48))][0])
    for k in range(3): m[f(k)>.5]=3+k
    return m,[T(-.42),A(0xF0C860),A(0x3FA9E8),A(0xA8E6FF),A(0xFFFFFF)]
def aurora():
    n=64; x,y=grid(n); m=zz(n); w=2*np.pi/n
    for i,(px,py) in enumerate(((7,5),(23,12),(41,3),(55,17),(12,34),(33,40),(50,33),(60,50),(20,58),(38,60),(3,48))):
        r=np.hypot(np.minimum(abs(x-px),n-abs(x-px)),np.minimum(abs(y-py),n-abs(y-py))); m[r<(1.1 if i%3==0 else .7)]=7
    for k,(y0,a,b,ph) in enumerate(((26,6,2.4,.4),(58,5,3,2.3))):
        e=y0+a*np.sin(x*w+ph)+b*np.sin(3*x*w+ph*2); t=(e-y)%n; h=15+5*np.sin(2*x*w+ph)+2.5*np.sin(7*x*w)
        m[t<h]=1+3*k; m[t<h*.58]=2+3*k; m[t<h*.2]=3+3*k
    return m,[A(0x14584E),A(0x23A67A),A(0x9CFFC4),A(0x3A2A74),A(0x7A4FD0),A(0xE3B4FF),A(0xF4FBFF)]
def fireworks():
    n=64; m=zz(n)
    for k,(cx,cy,R,rays) in enumerate(((19,20,17,16),(49,46,15,14),(50,12,8.5,10),(17,51,9,10))):
        a=2*np.pi*(np.arange(rays)+.25*k)/rays; q=lambda r,t:(cx+r*np.cos(t),cy+r*np.sin(t))
        ln=wrapdraw(n,lambda d,P,s:[d.line([P(*q(R*.24,t)),P(*q(R*(.8 if i%2 else .66),t))],fill=255,width=int((1.3 if R>10 else 1.05)*s)) for i,t in enumerate(a)])
        dt=wrapdraw(n,lambda d,P,s:[d.ellipse([P(*[v-z for v,z in zip(q(R*(1 if i%2 else .84),t),(e,e))]),P(*[v+e for v in q(R*(1 if i%2 else .84),t)])],fill=255) for i,t in enumerate(a) for e in((1.25 if R>10 else .95),)])
        c=(0,1,2,0)[k]; m[ln>.42]=1+c; m[dt>.42]=4
        m[wrapdraw(n,lambda d,P,s:d.ellipse([P(cx-1.6,cy-1.6),P(cx+1.6,cy+1.6)],fill=255))>.5]=4
    return m,[A(0xFFB83C),A(0xFF5C8E),A(0x4CC8FF),A(0xFFF6D8)]
def scales():
    n=32; x,y=grid(n); m=zz(n)
    for row in range(6,-4,-1):
        for col in range(-1,4):
            cx=col*16+(8 if row%2 else 0)+7.5; cy=row*8-.5; dx=np.abs(x-cx); dy=y-cy; h=17.5*(1-(np.minimum(dx/8.6,1))**2.4); ok=(dx<8.6)&(dy>=-1)&(dy<h)
            m[ok]=0; m[ok&(dy<h*.62)]=1; m[ok&(dx<4.6-dy*.22)&(dx>2.7-dy*.2)&(dy<h-4)]=2; m[ok&(dy>h-2.6)]=3; m[ok&(dy>h-1)]=4
    return m,[A(0xC4241C),A(0xE8553A),A(0xF6BE4C),A(0x3A0808)]
def jade():
    n=32; m=zz(n); q=((1,1),(14,1),(14,14),(4,14),(4,4),(11,4),(11,11),(7,11),(7,7.6))
    def f(d,P,s):
        for ox in(0,16):
            for oy in(0,16):
                fl=(ox+oy)%32!=0; d.line([P(ox+(15.6-a if fl else a+.4),oy+b+.4) for a,b in q],fill=255,width=int(1.45*s),joint="curve")
    a=wrapdraw(n,f); m[a>.45]=2; sh=shade(m); m[(m==0)&(sh==2)]=1; return m,[T(-.5),A(0x9DF0C4)]
def blossom():
    n=64; m=zz(n)
    def fl(d,P,s,cx,cy,r,rot,part):
        for i in range(5):
            t=rot+i*2*np.pi/5; c,sn=np.cos(t),np.sin(t); w=lambda u,v:P(cx+r*(u*c-v*sn),cy+r*(u*sn+v*c))
            if part==0: d.polygon([w(*p) for p in((.08,0),(.35,.3),(.68,.37),(.95,.22),(.84,0),(.95,-.22),(.68,-.37),(.35,-.3))],fill=255)
            elif part==1: d.line([w(.1,0),w(.5,0)],fill=255,width=int(r*.13*s))
        if part==2: d.ellipse([P(cx-r*.15,cy-r*.15),P(cx+r*.15,cy+r*.15)],fill=255)
    F=((17,17,13,.2),(47,42,14,.9),(48,10,8,.5),(14,48,8.5,1.1))
    def br(d,P,s): d.line([P(*p) for p in((-4,38),(10,33),(22,36),(34,28),(46,27),(60,38))],fill=255,width=int(1.7*s),joint="curve"); d.line([P(34,28),P(40,20),P(48,12)],fill=255,width=int(1.2*s)); d.line([P(10,33),P(15,22)],fill=255,width=int(1.2*s)); d.line([P(22,36),P(17,46)],fill=255,width=int(1.2*s))
    m[wrapdraw(n,br)>.45]=1
    m[wrapdraw(n,lambda d,P,s:[d.ellipse([P(a-1.7,b-1),P(a+1.7,b+1)],fill=255) for a,b in((31,54),(33,6),(3,60),(61,24),(28,60),(4,3))])>.45]=2
    for k in range(3): m[wrapdraw(n,lambda d,P,s:[fl(d,P,s,*f,k) for f in F])>.45]=(2,3,4)[k]
    return m,[A(0x1C2230),A(0xFFC2D8),A(0xE8608F),A(0xFFE9A0)]
def neon():
    n=48; x,y=grid(n); h=np.sqrt(3); s=n/6; a=(x+.5)/s; b=(y+.5)/n*2*h
    def cell(ox,oy):
        u=(a-ox+1.5)%3-1.5; v=(b-oy+.5*h)%h-.5*h; return np.maximum(np.abs(v),np.abs(u)*h/2+np.abs(v)/2)/(h/2),u,v
    d0,u0,v0=cell(0,0); d1,u1,v1=cell(1.5,h/2); c=d0<d1; d=np.where(c,d0,d1); u=np.where(c,u0,u1); v=np.where(c,v0,v1)
    t=np.arctan2(v,u)%(2*np.pi); f=(t//(2*np.pi/3)).astype(int); m=f+1      # tres caras: un cubo
    sp=np.min([np.where(np.cos(t-k)>0,np.abs(np.sin(t-k)),1)*np.hypot(u,v) for k in(0,2*np.pi/3,4*np.pi/3)],0)
    m[(sp<.12)|(d>.88)]=4; m[sp<.05]=5; m[d>.955]=6; return m,[A(0x1A1240),A(0x33206E),A(0x120C2C),A(0x5A2AA8),A(0xFF5CE0),A(0x54F0FF)]
LIST=[("march","Marching Lines","common",march),("trench","Trenches","common",trench),("mines","Minefield","common",mines),("bunker","Bunker","common",bunker),("grid","Radar Grid","common",grille),
("camo","Field Camo","rare",camo),("digital","Digital Camo","rare",digital),("sea","High Tide","rare",sea),("wire","Barbed Wire","rare",wire),("armor","Armor Plates","rare",armor),
("topo","War Map","epic",topo),("circuit","Command Network","epic",circuit),("tiger","Tiger","epic",tiger),("stars","Star Parade","epic",stars),
("gold","Golden Age","legendary",gold),("lava","Scorched Earth","legendary",lava),("ice","Frozen Front","legendary",ice),("storm","Thunderstorm","legendary",storm),
("galaxy","Galaxy","exclusive",galaxy),("crown","Black Crown","exclusive",crown),
("vip","Crown Jewels","exclusive",vip),("club_aurora","Northern Lights","exclusive",aurora),("club_fireworks","Fireworks","exclusive",fireworks),("club_scales","Dragon Scales","exclusive",scales),
("club_jade","Jade Labyrinth","exclusive",jade),("club_blossom","Cherry Blossom","exclusive",blossom),("club_neon","Hologram","exclusive",neon)]
STARS=dict(common=3000,rare=8000,epic=20000,legendary=60000)   # (lo exclusivo, solo con Robux: precios en Data/Products)
GROUND=dict(march=0x6E7D38,trench=0x7C5633,mines=0xCDAA6C,bunker=0x8C9296,grid=0x0E3C38,camo=0x5E7E3C,digital=0x9DABB2,sea=0x1C6FA8,wire=0x93492A,armor=0x4A6078,
topo=0xDCCB9E,circuit=0x0B2A40,tiger=0xE88E22,stars=0x1C2E6E,gold=0x701228,lava=0x2C1D1E,ice=0x74BCDE,storm=0x40397A,galaxy=0x1E1244,crown=0x14151B,
vip=0x34145E,club_aurora=0x0C1B36,club_fireworks=0x121A44,club_scales=0xA8231E,club_jade=0x0F5F48,club_blossom=0x4F7C93,club_neon=0x1A1240)
KEEP=.12
def tone(c,t): return c+(1-c)*t if t>=0 else c*(1+t)
def paint(m,layers,ground,col,al=228):
    H=lambda c:np.array([(c>>16)&255,(c>>8)&255,c&255])/255
    ter=np.array([0x34,0x3e,0x47])/255; c0=H(ground)*(1-KEEP)+np.array(col)/255*.84*KEEP; out=np.zeros(m.shape+(3,))
    cols=[(c0,al)]+[(H(l["accent"]),l["alpha"]) if "accent" in l else (tone(c0,l["tone"]),al) for l in layers]
    for k,(c,a) in enumerate(cols): out[m==k]=ter*(1-a/255)+c*(a/255)
    return out
# --- las hojas grandes (la tienda): cada fondo a 504 x 336, con los contornos suaves -----------------------------
BW,BH=504,336               # 96 x 64 casillas
LIFT=.06; ME=(.29,.52,.80)
def big(id,fn):
    """el trozo de 96 x 64 casillas y 2 puntos de mas por cada lado (el dibujo sigue: los trozos empalman)"""
    global Z
    Z=12; m,layers=fn(); z,Z=Z,1
    H=lambda c:np.array([(c>>16)&255,(c>>8)&255,c&255])/255
    l=np.dot(ME,[.299,.587,.114]); me=(l+(np.array(ME)-l)*.95)*.84; ter=np.array([0x34,0x3e,0x47])/255; al=228/255
    g=H(GROUND[id])*(1-KEEP)+me*KEEP; up=lambda c:c+(1-c)*LIFT
    pal=np.array([ter+(up(g)-ter)*al]+[ter+(H(l["accent"])-ter)*l["alpha"]/255 if "accent" in l else ter+(up(tone(g,l["tone"]))-ter)*al for l in layers])
    h,w=m.shape; c=z; who=np.tile(np.roll(m,(c,c),(0,1)),(66*z//h+1,98*z//w+1))[:66*z,:98*z]
    im=Image.fromarray((pal[who]*255+.5).clip(0,255).astype(np.uint8)); e=2*96*z/BW
    return im.resize((BW+4,BH+4),Image.HAMMING,(c-e,c-e,c+96*z+e,c+64*z+e)),(w//z,h//z)
def sheets():
    ids=[x for x in open(here+"/paises/land_ids.txt").read().split()] if os.path.exists(here+"/paises/land_ids.txt") else []
    rows=[]
    for n in range(0,len(LIST),6):
        im=Image.new("RGB",(1024,1024))
        for i,(id,_,_,fn) in enumerate(LIST[n:n+6]):
            x,y=(i%2)*(BW+4)+2,(i//2)*(BH+4)+2; b,(pw,ph)=big(id,fn); im.paste(b,(x-2,y-2)); rows.append("\t\tland_%s = { %d, %d, %d, %d, %d },"%(id,n//6+1,x,y,pw,ph))
        im.save(here+"/paises/land%d.png"%(n//6+1)); print("hoja",n//6+1)
    open(here+"/../src/shared/Assets/LandsBig.luau","w",encoding="utf-8",newline="\n").write('''--!strict
-- Los fondos de territorio en grande, para la tienda: 96 x 64 casillas cada uno, como se ven en el pais del jugador
-- de los dibujos (UI/ItemArt).
-- rects: la hoja, su esquina y cada cuantas casillas se repite el dibujo (a lo ancho y a lo alto). HECHO POR arte/territorios.py --hojas; las hojas, en arte/paises/land*.png.
return {
	atlases = { %s },
	w = %d,
	h = %d,
	rects = {
%s
	} :: { [string]: { number } },
}
'''%(", ".join('"rbxassetid://%s"'%i for i in ids),BW,BH,"\n".join(rows)))
if __name__=="__main__" and "--hojas" in sys.argv: sheets(); sys.exit()
if __name__=="__main__":
    COL=[(196,62,58),(70,140,210),(214,170,50),(92,170,90),(150,90,200)]; z=3; cw,ch=250,190
    sheet=Image.new("RGB",(cw*5,(ch+18)*((len(LIST)+4)//5)),(12,18,26)); dr=ImageDraw.Draw(sheet); out=[]
    for i,(id,name,rar,fn) in enumerate(LIST):
        m,layers=fn(); g=GROUND[id]
        fixed=np.isin(m,[k+1 for k,l in enumerate(layers) if "accent" in l]).mean(); print(f"{id:8} {m.shape} color fijo {fixed:.0%}")
        W,H=cw//z+1,ch//z+1; big=np.tile(m,(H//m.shape[0]+2,W//m.shape[1]+2))[:H,:W]; img=np.zeros((H,W,3))
        for k,c in enumerate(COL[:3]):
            p=paint(big,layers,g,COL[(k+i)%5]); a,b=k*W//3,(k+1)*W//3; img[:,a:b]=p[:,a:b]
        im=Image.fromarray((img*255).clip(0,255).astype(np.uint8)).resize((W*z,H*z),0).crop((0,0,cw-6,ch-6)); X,Y=(i%5)*cw,(i//5)*(ch+18); sheet.paste(im,(X+3,Y+18)); dr.text((X+5,Y+3),f"{name} ({rar})",fill=(230,230,230))
        ls=", ".join(("{ accent = 0x%06X, alpha = %d }"%(l["accent"],l["alpha"])) if "accent" in l else "{ tone = %g }"%l["tone"] for l in layers)
        price=("stars = %d,\n\t\t"%STARS[rar] if rar in STARS else "")+('vip = true' if id=="vip" else 'club = true' if id.startswith("club_") else 'product = "land_%s"'%id)
        rows="\n".join('\t\t\t"%s",'%"".join("." if v==0 else str(v) for v in row) for row in m)
        out.append('\t{\n\t\tid = "land_%s",\n\t\tname = "%s",\n\t\trarity = "%s",\n\t\t%s,\n%s\t\tlayers = { %s },\n\t\tmask = {\n%s\n\t\t},\n\t},'%(id,name,rar,price,"\t\tground = 0x%06X,\n"%g,ls,rows))
    sheet.save(here+"/territorios.png")
    head='''--!strict
-- Los fondos de territorio de la tienda: dibujos que se repiten sobre la tierra de quien los lleva, una
-- letra por casilla. HECHO POR arte/territorios.py: los dibujos se cambian allí; los precios, en su STARS.
--   '.'      el suelo: `ground`, con un poco del color del jugador (Cosmetics.KEEP)
-- Los de `vip` (el pase VIP) y `club` (uno cada mes: Data/Subscription.SKINS) no se venden: se dan (Catalog.shown).
--   '1'..    `layers`: un tono del suelo (`tone`, + claro, - oscuro) o un color fijo (`accent`)
-- El país se reconoce por su frontera, que sigue siendo del color del jugador.
return {
'''
    open(here+"/../src/shared/Data/Lands.luau","w",encoding="utf-8",newline="\n").write(head+"\n".join(out)+"\n} :: { any }\n")
