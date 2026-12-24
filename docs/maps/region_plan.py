import math,random,glob
import numpy as np
from PIL import Image,ImageDraw,ImageFont
W,H=3600,4300;K=.6   # studs, px per stud (drawn at 2x)
im=Image.new('RGB',(int(W*K),int(H*K)),(146,184,116));d=ImageDraw.Draw(im);occ=Image.new('L',(W//4,H//4),0);o=ImageDraw.Draw(occ);rn=random.Random(4)
f0=[f for f in glob.glob('/usr/share/fonts/**/*.ttf',recursive=True) if 'DejaVuSans-Bold.ttf' in f][0];F=lambda s:ImageFont.truetype(f0,int(s))
def spl(P,closed=False,n=20):
    P=[np.array(p,float) for p in P];Q=[P[-1]]+P+[P[0],P[1]] if closed else [2*P[0]-P[1]]+P+[2*P[-1]-P[-2]];out=[]
    for i in range(1,len(Q)-2):
        a,b,c,e=Q[i-1:i+3]
        for k in range(n):
            t=k/n;out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-e)*t*t+(3*b-a-3*c+e)*t**3))
    if not closed:out.append(P[-1])
    return out
px=lambda L:[(float(p[0])*K,float(p[1])*K) for p in L]
def line(L,w,c):
    q=px(L);r=w*K/2;d.line(q,fill=c,width=max(1,int(w*K)))
    for p in q:d.ellipse([p[0]-r,p[1]-r,p[0]+r,p[1]+r],fill=c)
def block(L,w):o.line([(p[0]/4,p[1]/4) for p in L],fill=255,width=int(w/4)+1)
def area(P,c,b=False,closed=True):
    q=spl(P,True) if closed else P;d.polygon(px(q),fill=c)
    if b:o.polygon([(p[0]/4,p[1]/4) for p in q],fill=255)
def blob(x,y,rx,ry,c,b=False,s=0):area([(x+rx*math.cos(t/12*6.283)*(1+.13*math.sin(t*2.1+s)),y+ry*math.sin(t/12*6.283)*(1+.12*math.cos(t*1.7+s))) for t in range(12)],c,b)
def free(x,y,r):
    if not(r+20<x<W-r-20 and r+20<y<H-r-20):return False
    return occ.crop((int((x-r)/4),int((y-r)/4),int((x+r)/4)+1,int((y+r)/4)+1)).getbbox() is None
def rect(x,y,w,h,a,c,b=True):
    ca,sa=math.cos(a),math.sin(a);q=[(x+ca*u*w/2-sa*v*h/2,y+sa*u*w/2+ca*v*h/2) for u,v in((-1,-1),(1,-1),(1,1),(-1,1))]
    d.polygon(px([(p[0]+5,p[1]+7) for p in q]),fill=(70,78,66));d.polygon(px(q),fill=c)
    if b:o.polygon([(p[0]/4,p[1]/4) for p in q],fill=255)
# fields and woods in between
for i in range(46):
    x,y=rn.uniform(100,W-100),rn.uniform(250,H-200);rect(x,y,rn.uniform(150,300),rn.uniform(110,220),rn.uniform(-.5,.5),rn.choice([(196,196,112),(172,190,104),(210,190,120),(158,182,98)]),False)
# city grounds
blob(770,900,640,590,(140,194,114),s=1);blob(2830,940,640,600,(152,188,120),s=2);blob(760,2900,640,600,(150,152,114),s=3);blob(2700,3050,690,640,(206,198,182),s=4)
def hills(L,c0,c1):
    for x,y,r in L:
        for i in range(4):blob(x,y,r*(1-i/4.5),r*.8*(1-i/4.5),tuple(int(a+(b-a)*i/3) for a,b in zip(c0,c1)),s=x)
hills([(360,680,240),(760,480,200),(1180,760,220),(420,1200,220),(1750,560,260)],(126,180,102),(90,146,80));hills([(2600,760,300),(3150,560,240)],(142,176,110),(190,182,134))
# sea
area([(1560,4500),(1640,4080),(2000,3900),(2400,3800),(2800,3830),(3150,3640),(3420,3300),(3500,3000),(3800,2850),(3900,4600)],(240,220,162));area([(1640,4500),(1720,4170),(2040,3985),(2420,3880),(2830,3905),(3220,3710),(3490,3360),(3590,3060),(3900,2950),(3900,4600)],(66,160,208),True)
# river
riv=spl([(2060,-60),(2000,200),(2150,460),(2080,760),(2300,1000),(2280,1260),(2020,1420),(1700,1360),(1500,1560),(1640,1820),(1500,2060),(1160,2100),(1010,2290),(1140,2540),(1090,2800),(1210,3030),(1460,3040),(1600,2780),(1840,2700),(2060,2860),(2300,2900),(2500,3120),(2480,3420),(2560,3700),(2560,3960)])
line(riv,150,(220,208,166));line(riv,112,(88,166,214));block(riv,190)
# lake, parks
area([(680,960),(820,930),(900,1010),(880,1110),(740,1150),(650,1060)],(104,178,90));blob(775,1040,85,70,(92,176,222),True);blob(2560,1330,130,110,(108,176,92),True,3);blob(330,3060,150,170,(126,150,92),True,2);rect(2900,2900,190,130,0,(112,176,96))
# main roads
ring=spl([(330,190),(1000,130),(1700,200),(2400,150),(3100,190),(3440,600),(3400,1300),(3440,2000),(3330,2480),(3010,2300),(2600,2420),(2250,2380),(1900,2420),(1500,2520),(1340,2950),(1180,3500),(700,3640),(220,3480),(120,2700),(200,2000),(120,1300),(130,600)],True)
hub=(1870,1650);A=[]
def main(*P):
    L=spl(P);A.append(L);block(L,60);return L
block(ring,80)
main((760,880),(1000,1180),(1220,1480),(1560,1700),hub);main(hub,(2150,1560),(2460,1480),(2700,1240),(2830,980))
main(hub,(1700,1950),(1330,2250),(1060,2430),(850,2720));main(hub,(2060,1960),(2300,2220),(2520,2560),(2700,2900))
main((760,880),(500,1000),(260,1100),(130,1200));main((760,880),(740,560),(820,300),(760,150));main((2830,980),(3100,1000),(3410,1120));main((2830,980),(2820,620),(2740,360),(2760,160))
main((850,2720),(560,2700),(300,2640),(120,2700));main((850,2720),(760,3060),(800,3380),(820,3630));main((2700,2900),(2300,3060),(1900,3180),(1560,3260),(1240,3330))
# local streets
loc=[]
def st(*P,w=20):
    L=spl(P);loc.append((L,w));block(L,w+8)
def tr(ox,oy,s,L):return [(ox+x*s,oy+y*s) for x,y in L]
for P in([(230,470),(180,380),(230,300),(160,220),(60,240)],[(330,400),(340,300),(430,260),(440,180),(560,170),(600,260),(500,380)],[(690,400),(760,440),(760,560),(840,640),(960,620)],[(230,470),(290,560),(250,660),(130,700),(90,800),(180,880)],[(840,640),(800,760),(690,800),(520,790),(400,820),(300,790),(250,660)],[(230,470),(330,400),(500,380),(690,400),(800,330),(860,200)]):st(*tr(230,340,1.1,P))
for P in([(330,430),(360,330),(300,240),(380,180),(520,200),(560,300),(520,470)],[(560,300),(680,280),(720,200),(840,190),(900,280),(860,380),(700,430)],[(520,470),(560,560),(520,640),(620,690),(760,660),(800,560),(700,430)],[(40,470),(330,430),(520,470),(700,430),(960,470)],[(150,940),(330,900),(480,850),(600,790)]):st(*tr(130,2500,.93,P))
for P in([(360,560),(250,590),(170,540),(260,500),(330,440),(200,430),(90,470),(60,380),(190,350),(320,350),(350,270),(220,250),(110,260),(100,170),(230,150)],[(470,480),(440,390),(500,320),(430,250),(500,170),(600,190)],[(720,440),(760,560),(860,620),(1000,600)],[(860,420),(870,520),(860,620),(880,780)],[(360,560),(470,480),(590,440),(720,440),(860,420)],[(760,560),(750,700),(780,820),(880,780)]):st(*tr(2380,420,1.0,P))
for i in range(6):st((2330+i*165,2560+i*6),(2345+i*165,3060),(2360+i*165,3560-i*22))
for i in range(6):st((2220,2620+i*160),(2700,2600+i*160),(3230,2560+i*150))
st((1130,3560),(1420,3800),(1760,3860),(2100,3790),(2450,3690),(2820,3720),(3120,3530),(3330,3200),(3400,2900),w=28)
for L,w in loc:line(L,w+8,(224,221,212))
for L,w in loc:line(L,w,(96,98,106))
for L in A:line(L,48,(240,232,206))
line(ring,62,(236,240,248))
for L in A:line(L,34,(190,62,58))
line(ring,46,(70,120,190))
for i in range(0,len(ring)-2,4):d.line(px([ring[i],ring[i+1]]),fill=(255,255,255),width=2)
d.ellipse([(hub[0]-60)*K,(hub[1]-60)*K,(hub[0]+60)*K,(hub[1]+60)*K],fill=(190,62,58),outline=(240,232,206),width=5);d.ellipse([(hub[0]-28)*K,(hub[1]-28)*K,(hub[0]+28)*K,(hub[1]+28)*K],fill=(120,176,98));o.ellipse([(hub[0]-90)/4,(hub[1]-90)/4,(hub[0]+90)/4,(hub[1]+90)/4],fill=255)
# buildings
def fill(cx,cy,R,n,cols,sz,tower=False):
    for _ in range(n*14):
        if n<=0:return
        a=rn.uniform(0,6.283);r=R*math.sqrt(rn.random());x,y=cx+r*math.cos(a),cy+r*math.sin(a);w,h=rn.uniform(*sz),rn.uniform(sz[0]*.8,sz[1]*.85)
        if free(x,y,max(w,h)/2+(2 if tower else 6)):
            c=rn.choice(cols);rect(x,y,w,h,rn.choice([0,.1,-.1,.5]) if not tower else 0,c)
            if tower:d.rectangle([(x-w*.3)*K,(y-h*.3)*K,(x+w*.3)*K,(y+h*.3)*K],fill=tuple(min(255,int(v*1.35)) for v in c))
            n-=1
rect(1030,1290,150,80,0,(238,214,168));rect(3110,3000,160,110,0,(232,110,170));rect(3080,1360,130,80,0,(240,224,186));rect(560,3560-20,150,70,-.1,(142,92,78))
fill(2720,3060,600,260,[(70,64,120),(54,84,146),(104,60,140),(44,110,150),(120,70,120)],(44,66),True);fill(3130,1000,240,26,[(120,130,160),(190,170,120),(96,116,150)],(50,72),True)
fill(770,900,560,150,[(236,226,200),(206,120,104),(150,180,206),(236,206,150)],(34,46));fill(760,2900,560,170,[(196,120,96),(150,170,150),(180,150,190),(200,170,130)],(32,44));fill(2700,900,480,70,[(240,232,214),(226,206,170),(214,180,170)],(48,64))
n=620
while n>0:
    x,y=rn.uniform(20,W-20),rn.uniform(20,H-20);r=rn.uniform(12,24)
    if free(x,y,r):d.ellipse([(x-r+4)*K,(y-r+6)*K,(x+r+4)*K,(y+r+6)*K],fill=(66,100,62));d.ellipse([(x-r)*K,(y-r)*K,(x+r)*K,(y+r)*K],fill=rn.choice([(84,142,80),(98,156,88),(72,128,74)]))
    n-=1
# bridges where roads meet the river
R=np.array(riv)
for L in A+[ring]+[q[0] for q in loc]:
    hit=None
    for i in range(1,len(L)-1):
        q=np.hypot(*(R-L[i]).T).min()
        if q<46 and (hit is None or i-hit>8):
            a=L[i+1]-L[i-1];rect(L[i][0],L[i][1],176,70 if any(L is z for z in A+[ring]) else 38,math.atan2(a[1],a[0]),(214,204,184),False);hit=i
# signs
def pin(x,y,c,t):
    r=46;X,Y=x*K,y*K;q=r*K;d.ellipse([X-q,Y-q,X+q,Y+q],fill=c,outline=(255,255,255),width=5);d.text((X,Y),t,font=F(34),fill='white',anchor='mm')
gas=[(1990,1770),(1230,1370),(3340,2160),(1390,2380),(1080,120+80)]
plots=[(1420,1270),(2230,1700),(2360,2150),(250,1750),(1750,2330),(3290,1650)]
wash=[(1700,1480),(1530,2210),(2620,2300),(230,2250)]
for p in gas:pin(*p,(232,120,30),'G')
for p in plots:pin(*p,(60,150,70),'P')
for p in wash:pin(*p,(40,130,220),'W')
def lab(x,y,t,s=46,c=(28,30,38)):
    f=F(s);w=d.textlength(t,font=f);X,Y=x*K,y*K;d.rounded_rectangle([X-w/2-18,Y-s*.78,X+w/2+18,Y+s*.78],14,fill=c);d.text((X,Y),t,font=f,fill='white',anchor='mm')
lab(770,760,'2  Maple Heights');lab(2830,1140-20,'4  Goldcrest');lab(760,2960,'1  Rustwood');lab(2700,3240,'3  Neon Bay')
for x,y,t in((3110,2985,'Mall'),(1030,1290,'Mall'),(3110,1370,'Mall'),(2560,1330,'Park'),(330,3060,'Park'),(775,1040,'Lake'),(560,3540,'Factory'),(2620,4060,'Beach'),(1880,1395,'River')):
    f=F(28);w=d.textlength(t,font=f);d.rounded_rectangle([x*K-w/2-10,y*K-22,x*K+w/2+10,y*K+22],9,fill='white');d.text((x*K,y*K),t,font=f,fill=(30,30,36),anchor='mm')
hd=300;out=Image.new('RGB',(im.width,im.height+hd),(28,30,38));out.paste(im,(0,hd));e=ImageDraw.Draw(out)
e.text((36,58),'One connected region',font=F(66),fill='white',anchor='lm')
def leg(x,y,c,t,s):
    e.ellipse([x,y-22,x+44,y+22],fill=c,outline='white',width=3);e.text((x+22,y),s,font=F(24),fill='white',anchor='mm');e.text((x+58,y),t,font=F(32),fill='white',anchor='lm')
e.line([(40,140),(110,140)],fill=(70,120,190),width=22);e.text((126,140),'Ring road',font=F(32),fill='white',anchor='lm');e.line([(460,140),(530,140)],fill=(190,62,58),width=18);e.text((546,140),'Main roads',font=F(32),fill='white',anchor='lm');e.line([(920,140),(990,140)],fill=(150,152,160),width=12);e.text((1006,140),'Streets',font=F(32),fill='white',anchor='lm')
leg(40,200,(232,120,30),'Gas station','G');leg(460,200,(60,150,70),'Plot for sale','P');leg(920,200,(40,130,220),'Old car wash for sale','W')
e.text((40,258),'City to city: under a minute by van, about 3 minutes on foot',font=F(32),fill=(190,196,210),anchor='lm')
out=out.resize((out.width//2,out.height//2),Image.LANCZOS);out.save('/tmp/region.png');out.save('/mnt/user-data/outputs/connected_region_plan.png');print(out.size)
def ln(L):return sum(math.hypot(*(b-a)) for a,b in zip(L,L[1:]))
print([round(ln(L)) for L in A],round(ln(ring)))
