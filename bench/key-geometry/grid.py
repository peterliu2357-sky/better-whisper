"""grid.py make <name> | draw <out.png> <name>...  A tap every 6 points over the letters; the map of what each typed."""
import sys
from taps import *
from sheet import png
P=[[x,y] for y in range(419,593,6) for x in range(2,466,6)]
def colour(c):
    i='qaz wsx edc rfv tgb yhn ujm ik ol p'.replace(' ','').find(c) if c else -1
    if c=='del': return (90,90,90)
    if c==' ': return (200,200,200)
    if i<0 or len(c)!=1: return (255,255,255)
    import colorsys; r=colorsys.hsv_to_rgb((i*0.381966)%1,.45,.95); return tuple(int(v*255) for v in r)
if __name__=='__main__':
    if sys.argv[1]=='make': write(sys.argv[2],P,[233,507])
    else:
        from compare import load
        k=2; _,S=load('op-sys-letters',0); maps=[]
        for name in sys.argv[3:]:
            got,worst,full,n=read(name); print(name,f'{full}/{n} batches complete, worst placing {worst:.2f}'); G={tuple(p):(g[0].lower() if g else '') for p,g in got}; maps.append(G)
        from drawn import Picture
        shot=Picture(O+'op-sys-letters.png')
        H=174*k; gap=16; canvas=[bytearray(b'\xff'*(466*k*3)) for _ in range(len(maps)*(H+gap))]
        for m,G in enumerate(maps):
            for r in range(H):
                row=canvas[m*(H+gap)+r]; y=416+r/k
                for c in range(466*k):
                    x=c/k; p=(2+6*min(77,int(x/6)),419+6*min(28,int((y-416)/6))); col=colour(G.get(p,''))
                    # the drawn keys' outlines
                    for n,(a,b,w,h) in S.items():
                        if b+1.3<=y<=b+45.7 and a+2<=x<=a+w-4 and (y-(b+1.3)<.6 or (b+45.7)-y<.6 or x-(a+2)<.6 or (a+w-4)-x<.6): col=(30,30,30)
                    # and their letters, from the screenshot
                    if sum(shot[int(x*3),int(y*3)])<330: col=(20,20,20)
                    row[3*c:3*c+3]=bytes(col)
        png(sys.argv[2],466*k,len(canvas),canvas)
