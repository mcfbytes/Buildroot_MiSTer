# Generates the DE25 card's /media/fat/wallpapers/*.png (1920x1080, seeded, so reproducible): python3 make.py
# Original art for this project; GPL-3.0 like the rest of the repo.
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
W,H=1920,1080
rng=np.random.default_rng(25)
import os
OUT=os.path.dirname(os.path.abspath(__file__))+'/'

# 5x7 pixel font for small captions
F={'D':["1110","1001","1001","1001","1001","1001","1110"],'E':["1111","1000","1000","1110","1000","1000","1111"],
'2':["0110","1001","0001","0010","0100","1000","1111"],'5':["1111","1000","1110","0001","0001","1001","0110"],
'-':["0000","0000","0000","1111","0000","0000","0000"],'N':["1001","1101","1101","1011","1011","1001","1001"],
'A':["0110","1001","1001","1111","1001","1001","1001"],'O':["0110","1001","1001","1001","1001","1001","0110"],
'M':["10001","11011","10101","10101","10001","10001","10001"],'i':["0","1","0","1","1","1","1"],
'S':["0111","1000","1000","0110","0001","0001","1110"],'T':["11111","00100","00100","00100","00100","00100","00100"],
'e':["0000","0000","0110","1001","1111","1000","0111"],'r':["0000","0000","1011","1100","1000","1000","1000"],
'n':["0000","0000","1110","1001","1001","1001","1001"],'a':["0000","0000","0110","0001","0111","1001","0111"],
'o':["0000","0000","0110","1001","1001","1001","0110"],' ':["00","00","00","00","00","00","00"]}
def text(img,s,x,y,px,col,align='left'):
    d=ImageDraw.Draw(img); w=sum((len(F[c][0])+1)*px for c in s)-px
    if align=='right': x-=w
    if align=='center': x-=w//2
    for c in s:
        g=F[c]
        for j,row in enumerate(g):
            for i,b in enumerate(row):
                if b=='1': d.rectangle([x+i*px,y+j*px,x+(i+1)*px-1,y+(j+1)*px-1],fill=col)
        x+=(len(g[0])+1)*px
def vignette(a,s=0.55):
    yy,xx=np.mgrid[0:H,0:W]; r=np.sqrt(((xx-W/2)/(W/2))**2+((yy-H/2)/(H/2))**2)
    return a*np.clip(1-s*r**2,0,1)[...,None]

# 1. Sunset grid (synthwave)
yy,xx=np.mgrid[0:H,0:W].astype(float)
hz=int(H*0.62)
t=np.clip(yy/hz,0,1)[...,None]
sky=(1-t)*np.array([12,6,40])+t*np.array([120,30,110])
a=sky.copy()
# sun with bands
cx,cy,R=W/2,hz-40,250
d=np.sqrt((xx-cx)**2+(yy-cy)**2)
sunc=np.clip((yy-(cy-R))/(2*R),0,1)[...,None]
sun=(1-sunc)*np.array([255,220,90])+sunc*np.array([255,70,140])
rel=yy-(cy-R*0.15)
gap=(rel>0)&((rel%26)<(3+rel/22))
m=(d<R)&~gap&(yy<hz)
a[m]=sun[m]
glow=np.exp(-np.clip(d-R,0,None)/90)[...,None]*(yy<hz)[...,None]
a=a+glow*np.array([90,20,60])
# stars
for _ in range(500):
    x,y=rng.integers(0,W),rng.integers(0,hz-300); b=rng.integers(80,255)
    a[y,x]=[b,b,b]
# floor + grid
fl=yy>=hz
a[fl]=np.array([10,4,25])
z=(yy-hz+1)/(H-hz)
for k in range(1,40):
    p=hz+(H-hz)*(k/40)**2.2
    m=fl&(np.abs(yy-p)<1+ (p-hz)/260)
    a[m]=np.array([255,60,200])*(0.35+0.65*((p-hz)/(H-hz)))
for k in range(-26,27):
    m=fl&(np.abs(xx-(cx+k*(yy-hz+6)*1.55))<1.0+(yy-hz)/300)
    a[m]=np.array([80,220,255])*np.clip(0.3+z[m][...,None]*0.9,0,1)
a[np.abs(yy-hz)<2]=[255,120,230]
a=vignette(a,0.35)
im=Image.fromarray(np.clip(a,0,255).astype(np.uint8)); text(im,"MiSTer DE25-Nano",W-48,H-60,4,(255,170,230),'right')
im.save(OUT+'de25-sunset-grid.png',optimize=True)

# 2. Silicon: FPGA fabric with routed traces
a=np.zeros((H,W,3))+np.array([6,14,18])
im=Image.fromarray(a.astype(np.uint8)); d=ImageDraw.Draw(im)
P=48
for gx in range(0,W,P):
    for gy in range(0,H,P):
        e=abs((gx+P/2)-W/2)/(W/2); f=abs((gy+P/2)-H/2)/(H/2)
        c=int(16+22*max(e,f))
        d.rectangle([gx+10,gy+10,gx+P-10,gy+P-10],outline=(c,c+16,c+14),width=1)
glowl=Image.new('RGB',(W,H)); g=ImageDraw.Draw(glowl)
cols=[(0,220,190),(255,170,40),(80,160,255)]
for n in range(70):
    side=rng.integers(0,4)
    x=int(rng.integers(0,W//P))*P+P//2; y=int(rng.integers(0,H//P))*P+P//2
    if side==0: x=P//2
    if side==1: x=W-P//2
    col=cols[n%3] if rng.random()<0.8 else cols[0]
    pts=[(x,y)]
    for s in range(rng.integers(6,16)):
        if rng.random()<0.5: x+=int(rng.integers(-6,7))*P
        else: y+=int(rng.integers(-4,5))*P
        x=min(max(x,P//2),W-P//2); y=min(max(y,P//2),H-P//2)
        # keep traces out of the centre box
        if abs(x-W/2)<560 and abs(y-H/2)<330: break
        pts.append((x,y))
    if len(pts)>2:
        g.line(pts,fill=col,width=3,joint='curve')
        for p in (pts[0],pts[-1]): g.ellipse([p[0]-6,p[1]-6,p[0]+6,p[1]+6],fill=col)
blur=glowl.filter(ImageFilter.GaussianBlur(9))
a=np.array(im,float)+np.array(blur,float)*1.3+np.array(glowl,float)*0.9
a=vignette(a,0.5)
im=Image.fromarray(np.clip(a,0,255).astype(np.uint8))
text(im,"DE25-Nano",W-48,H-60,4,(0,200,170),'right')
im.save(OUT+'de25-silicon.png',optimize=True)

# 3. Pixel night: dithered sky, pixel moon, city skyline
S=4; w,h=W//S,H//S
yy,xx=np.mgrid[0:h,0:w].astype(float)
t=yy/h
bay=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16
pal=np.array([[8,10,30],[18,22,60],[40,36,96],[86,52,120],[150,70,120]])
v=np.clip(t*1.15,0,0.999)*(len(pal)-1)
idx=np.floor(v+ (bay[yy.astype(int)%4,xx.astype(int)%4]-0.5)*0.9).clip(0,len(pal)-1).astype(int)
a=pal[idx].astype(float)
for _ in range(260):
    x,y=rng.integers(0,w),rng.integers(0,int(h*0.55)); a[y,x]=[220,220,255] if rng.random()<0.8 else [255,220,150]
mx,my,mr=int(w*0.80),int(h*0.20),26
mm=(xx-mx)**2+(yy-my)**2<mr**2
a[mm]=[240,232,200]
cr=((xx-mx+8)**2+(yy-my-6)**2<36)|((xx-mx-9)**2+(yy-my+9)**2<16)|((xx-mx-2)**2+(yy-my-14)**2<9)
a[mm&cr]=[205,196,170]
base=int(h*0.86); x=0
while x<w:
    bw=int(rng.integers(10,28)); bh=int(rng.integers(18,70))
    if abs(x+bw/2-w/2)<110: bh=int(bh*0.45)
    top=base-bh
    a[top:h,x:x+bw]=[10,8,22]
    for wy in range(top+4,base-3,5):
        for wx in range(x+3,x+bw-3,4):
            if rng.random()<0.28: a[wy:wy+2,wx:wx+2]=[255,200,90] if rng.random()<0.8 else [120,220,255]
    x+=bw+int(rng.integers(0,4))
a[base:h]=[10,8,22]
im=Image.fromarray(np.clip(a,0,255).astype(np.uint8)).resize((W,H),Image.NEAREST)
text(im,"MiSTer DE25-Nano",W//2,H-56,4,(120,110,170),'center')
im.save(OUT+'de25-pixel-night.png',optimize=True)

# 4. Phosphor: soft aurora bands, CRT scanlines, faint giant "25"
yy,xx=np.mgrid[0:H,0:W].astype(float)
a=np.zeros((H,W,3))+np.array([6,8,14])
for k,(col,amp,ph,yc) in enumerate([((0,200,150),90,0.0,0.30),((90,90,255),70,1.7,0.55),((255,90,160),60,3.1,0.78)]):
    c=H*yc+amp*np.sin(xx/W*2*np.pi*1.3+ph)+30*np.sin(xx/W*2*np.pi*3.7+ph*2)
    band=np.exp(-((yy-c)/(70+20*k))**2)
    a+=band[...,None]*np.array(col)*0.55
a*=(1-0.35*((yy%4)<2))[...,None]
a=vignette(a,0.6)
im=Image.fromarray(np.clip(a,0,255).astype(np.uint8))
text(im,"MiSTer DE25-Nano",48,H-60,4,(90,200,170))
im.save(OUT+'de25-phosphor.png',optimize=True)
