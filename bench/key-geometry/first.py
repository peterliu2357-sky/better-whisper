"""first.py make|show <name>  How long after a field gets the cursor does the keyboard take its first key?
Taps on g go on all the time, one each 40 ms, while the field is left and entered again.
Play with hid/play.sh <name> <keyboard> BENCH_REFOCUS=2 BENCH_IDLE=9."""
import sys,json
from cases import X
O='build/out/'
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make':
        # The finger that is down when the keyboard comes up belongs to nobody, so each is short.
        json.dump([dict(w=466,h=678,touches=[dict(pts=[[*X['g'],i*.04]],up=i*.04+.02) for i in range(1000)])],open(O+name+'-touches.json','w'))
    else:
        log=[json.loads(l) for l in open(O+name+'.log')]; f=[e['t'] for e in log if e['kind']=='focus']; r=[]
        for a,b in zip(f,f[1:]+[1e18]):
            k=[e['t'] for e in log if a<e['t']<b and e['kind']=='insert']
            if k: r.append((round((k[0]-a)*1000),round(1000*max([y-x for x,y in zip(k,k[1:]) if y<k[0]+.8] or [0]))))
        print(name,'first key after ms, longest gap after it:',*r)
