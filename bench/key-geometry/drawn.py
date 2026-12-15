"""drawn.py <config>...  Where the keys are drawn, read from the screenshots, in points: both keyboards and the difference."""
import sys
import os,struct,subprocess,tempfile
from compare import compare
O='build/out/'
class Picture:
    """A screenshot, read by way of the Mac's own converter."""
    def __init__(self,png,turn=0):
        t=tempfile.mktemp('.bmp'); subprocess.run(['sips','-s','format','bmp',png,'--out',t],capture_output=True,check=True)
        d=self.d=open(t,'rb').read(); os.remove(t)
        self.off,=struct.unpack_from('<I',d,10); self.width,h=struct.unpack_from('<ii',d,18); self.bpp=struct.unpack_from('<H',d,28)[0]//8
        self.height=abs(h); self.flip=h>0; self.row=(self.width*self.bpp+3)//4*4; self.turn=turn; self.w0,self.h0=self.width,self.height
    def __getitem__(self,xy):
        x,y=xy
        if self.turn: x,y=self.w0-1-x,self.h0-1-y
        y=self.h0-1-y if self.flip else y; o=self.off+y*self.row+x*self.bpp; return self.d[o+2],self.d[o+1],self.d[o]
def segments(px,w,x0,x1,get,bg):
    """Runs that are not background; background narrower than 2 points is part of a letter."""
    runs=[];start=None;last=None
    for x in range(x0,x1):
        c=get(x); b=all(abs(c[i]-bg[i])<=6 for i in range(3))
        if not b:
            if start is None: start=x
            elif x-last>w: runs.append((start,last+1)); start=x
            last=x
    if start is not None: runs.append((start,last+1))
    return runs
def faces(png,frames,screen):
    return max((found(png,frames,screen,t) for t in (0,1)),key=len)   # the inner screen's are saved upside down
def found(png,frames,screen,turn):
    im=p=Picture(png,turn); k=im.width/screen[0]; out={}
    for n,(x,y,w,h) in frames.items():
        # Background: the corner of the cell, between four keys.
        cy=int((y+h*0.5)*k); cx=int((x+w/2)*k)
        bg=p[min(im.width-1,max(0,int((x+w/2)*k))),min(im.height-1,int((y+h-1.5)*k))]
        x0=max(0,int((x-4)*k)); x1=min(im.width,int((x+w+4)*k))
        # At three heights, so that a letter's own lines do not cut the key short.
        hs=[s for r in (.3,.45,.62) for s in segments(p,2*k,x0,x1,lambda q:p[q,int((y+h*r)*k)],bg) if s[0]<=cx<=s[1]]
        hs=sorted(hs,key=lambda s:s[0]-s[1])
        y0=max(0,int((y-8)*k)); y1=min(im.height,int((y+h+4)*k)); ex=int((x+w*0.22)*k)
        vs=[s for s in segments(p,2*k,y0,y1,lambda q:p[ex,q],bg) if s[0]<=cy<=s[1]]
        if hs and vs: out[n]=(hs[0][0]/k,vs[0][0]/k,(hs[0][1]-hs[0][0])/k,(vs[0][1]-vs[0][0])/k)
    return out
if __name__=='__main__':
    for c in sys.argv[1:]:
        for layer in ('letters','numbers'):
            a,b,S,U,o=compare(c,layer)
            s=faces(f'{O}{c}-sys-{layer}.png',S,a['screen']); u=faces(f'{O}{c}-our-{layer}.png',U,a['screen'])
            print('==',c,layer,'drawn: system x y w h | ours | difference')
            for n in S:
                if n in s and n in u:
                    print(f'  {n:15}',' '.join(f'{v:6.1f}' for v in s[n]),'|',' '.join(f'{v:6.1f}' for v in u[n]),'|',' '.join(f'{u[n][i]-s[n][i]:+5.1f}' for i in range(4)))
                elif n in s: print(f'  {n:15}',' '.join(f'{v:6.1f}' for v in s[n]),'| -')
