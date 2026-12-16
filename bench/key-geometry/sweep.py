"""sweep.py make|show <name>  Lines of taps across the keys of the outer screen held upright, one point apart."""
import sys
from taps import *
ROWS={'row1':451,'row2':507,'row3':563}; COLS={'q':27,'t':210,'p':440,'a':49,'g':233,'l':417,'z':95,'b':279,'m':371}
def lines():
    L=[(n,0,[[x+.5,y] for x in range(0,466)]) for n,y in ROWS.items()]
    L+=[('column '+n,1,[[x,y+.5] for y in range(416,598 if n not in 'l' else 590)]) for n,x in COLS.items()]
    return L
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make': write(name,[p for _,_,l in lines() for p in l],[233,507])
    else:
        got,worst,full,n=read(name); i=0
        print(f'{name}: {len(got)} taps, {full} of {n} batches complete, worst placing {worst:.2f}, silent {sum(not g for _,g in got)}')
        for n,axis,l in lines():
            part=got[i:i+len(l)]; i+=len(l)
            print(n,' '.join(f'{a or "-"} {at:.0f} {b or "-"} /' for at,a,b in flips(part,axis)))
