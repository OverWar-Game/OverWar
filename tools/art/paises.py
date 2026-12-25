"""Las banderas de los paises en grande, para la vista previa de la tienda (en pequeno siguen en Assets/Flags).
Los dibujos son los SVG de Wikimedia de la base (assets/flags, dominio publico), pintados con Edge sin ventana a
doble tamano y bajados: 12 por hoja de 1024 x 1024, cada bandera hasta 334 x 250. Escribe arte/paises/NN.png y,
con los ids de las hojas subidas (arte/paises/ids.txt, uno por linea), src/shared/Assets/FlagsBig.luau."""
import os,re,sys,subprocess,tempfile,pathlib
import numpy as np
from PIL import Image
here=os.path.dirname(os.path.abspath(__file__)); SVG=os.path.join(here,"../../Prueba RoWorld/roworld-main/roworld-main/assets/flags")
OUT=here+"/paises"; os.makedirs(OUT,exist_ok=True)
EDGE="C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
CW,CH,FW,FH,COLS,ROWS=340,255,334,250,3,4; PER=COLS*ROWS
codes=re.findall(r'code = "([^"]+)"',open(here+"/../src/shared/Assets/Flags.luau",encoding="utf-8").read())
rects={}
def sheet(n,part):
    html="<body style='margin:0;background:transparent'>"
    for k,c in enumerate(part):
        u=pathlib.Path(os.path.abspath(os.path.join(SVG,c+".svg"))).as_uri()
        html+=f"<img src='{u}' style='position:absolute;left:{k%COLS*CW+3}px;top:{k//COLS*CH+2}px;width:{FW}px;height:{FH}px;object-fit:contain'>"
    with tempfile.TemporaryDirectory() as t:
        h=os.path.join(t,"a.html"); p=os.path.join(t,"a.png"); open(h,"w",encoding="utf-8").write(html)
        subprocess.run([EDGE,"--headless=new","--disable-gpu","--hide-scrollbars","--force-device-scale-factor=2","--default-background-color=00000000","--window-size=1024,1024","--user-data-dir="+os.path.join(t,"u"),"--allow-file-access-from-files","--screenshot="+p,pathlib.Path(h).as_uri()],check=True,capture_output=True,timeout=120)
        im=Image.open(p).convert("RGBA"); im.load()
    # (con alfa premultiplicado: los bordes no se oscurecen al bajar)
    a=np.asarray(im,np.float32)/255; a[...,:3]*=a[...,3:]; H,W=a.shape[0]//2,a.shape[1]//2; a=a[:H*2,:W*2].reshape(H,2,W,2,4).mean((1,3))
    al=a[...,3]; rgb=a[...,:3]/np.maximum(al,1e-4)[...,None]
    for k,c in enumerate(part):
        x0,y0=k%COLS*CW,k//COLS*CH; cell=al[y0:y0+CH,x0:x0+CW]>.5; ys,xs=np.where(cell); assert len(xs)>2000,(c,len(xs))
        x,y,w,h=x0+int(xs.min()),y0+int(ys.min()),int(xs.max()-xs.min()+1),int(ys.max()-ys.min()+1); rects[c]=(n,x,y,w,h)
        if c!="np":   # el borde, opaco y repetido un pixel hacia fuera: no asoma nada al ampliar
            al[y:y+h,x:x+w]=1; 
            for s in(1,2):
                for A,B in(((slice(y-s,y-s+1),slice(x,x+w)),(slice(y,y+1),slice(x,x+w))),((slice(y+h-1+s,y+h+s),slice(x,x+w)),(slice(y+h-1,y+h),slice(x,x+w)))):
                    if A[0].start>=0: rgb[A]=rgb[B]; al[A]=1
            for s in(1,2):
                if x-s>=0: rgb[max(y-2,0):y+h+2,x-s]=rgb[max(y-2,0):y+h+2,x]; al[max(y-2,0):y+h+2,x-s]=1
                rgb[max(y-2,0):y+h+2,x+w-1+s]=rgb[max(y-2,0):y+h+2,x+w-1]; al[max(y-2,0):y+h+2,x+w-1+s]=1
    out=(np.dstack([rgb,al])*255+.5).clip(0,255).astype(np.uint8); Image.fromarray(out,"RGBA").save(f"{OUT}/{n:02d}.png",optimize=True)
parts=[codes[i:i+PER] for i in range(0,len(codes),PER)]
for i,p in enumerate(parts): sheet(i+1,p); print(i+1,len(p),flush=True)
ids=[l.strip() for l in open(OUT+"/ids.txt")] if os.path.exists(OUT+"/ids.txt") else ["0"]*len(parts)
with open(here+"/../src/shared/Assets/FlagsBig.luau","w",encoding="utf-8",newline="\n") as f:
    f.write("--!strict\n-- Las banderas en grande (HECHO POR arte/paises.py y arte/banderas.py): hojas de 1024 x 1024 y, por bandera,\n-- { hoja, x, y, ancho, alto }. Las usa client/UI/FlagArt en la vista previa; en pequeño, Assets/Flags.\nreturn {\n\tatlases = {\n"+"".join(f'\t\t"rbxassetid://{i}",\n' for i in ids)+"\t},\n\trects = {\n"+"".join('\t\t["%s"] = { %d, %d, %d, %d, %d },\n'%((c,)+rects[c]) for c in codes)+"\t} :: { [string]: { number } },\n}\n")
print("ok",len(codes),sum(os.path.getsize(f"{OUT}/{i+1:02d}.png") for i in range(len(parts)))//1024,"KB")
