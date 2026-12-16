"""borders.py make|show <op|ol|ip|il> <name>  Where one row of keys ends and the next begins, in the four ways of holding the phone."""
import sys
from taps import *
from statistics import median
# Middle of each gap between rows; columns that cross letters and the system's space bar; a key that surely types (G).
AT={'op':((476.5,532.5,588.5),(167,210,233,279,320),(233,504)),'ol':((323.8,366.2,408.2),(250,290,339,392,444),(339,345)),
    'ip':((705.7,765.7,825.4),(225,285,334,398,463),(334,736)),'il':((500.4,552.4,604.1),(330,395,475,554,640),(475,526))}
def lines(c):
    gaps,cols,_=AT[c]; return [(x,i,g,[[x,round(g)-13+d+.5] for d in range(26)]) for x in cols for i,g in enumerate(gaps)]
if __name__=='__main__':
    cmd,c,name=sys.argv[1:4]
    # Touches are given as if the phone were upright; the open screen counts the other way round (found by trying).
    turned={'op':lambda p:list(p),'ol':lambda p:[466-p[1],p[0]],'il':lambda p:[p[1],951-p[0]],'ip':lambda p:[669-p[0],951-p[1]]}[c]
    if cmd=='make': write(name,[turned(p) for *_,l in lines(c) for p in l],turned(AT[c][2]))
    else:
        got,worst,full,n=read(name); i=0; found={0:[],1:[],2:[]}
        print(f'{name}: {len(got)} taps, {full} of {n} batches complete, worst placing {worst:.2f}')
        for x,b,g,l in lines(c):
            part=[(p,t) for p,(_,t) in zip(l,got[i:i+len(l)])]; i+=len(l); f=flips(part,1)
            print(f'  x {x} border {b+1}',' '.join(f'{p or "-"} {at-g:+.1f} {q or "-"} /' for at,p,q in f))
            if len(f)==1: found[b].append(f[0][0]-g)
        print('  from the middle of the gap:',{f'rows {b+1}/{b+2}':(round(median(v),1),min(v).__round__(1),max(v).__round__(1),len(v)) for b,v in found.items() if v})
