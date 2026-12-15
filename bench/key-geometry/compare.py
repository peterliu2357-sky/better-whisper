"""compare.py <config>...  Differences between the two keyboards' keys, in points, our frame moved to the screen's coordinates."""
import json,sys
O='build/out/'
NAMES={'ampersand':'&','Return':'return','Delete':'delete','more':'layer-x','layer-numbers':'layer-x','layer-letters':'layer-x','layer-symbols':'shift'}
def load(n,ours):
    d=json.load(open(O+n+'.json')); r={}
    for k in d['keys']:
        i=k['id'] or k['label']
        if ours and not i.startswith('key-'): continue
        i=i[4:] if ours else i
        if k['w']>0 and k['h']>0: r[NAMES.get(i,i).lower()]=[k[q] for q in 'xywh']
    return d,r
def compare(c,layer):
    a,S=load(f'{c}-sys-{layer}',0); b,U=load(f'{c}-our-{layer}',1)
    # The app's frame is not always turned with the screen.
    if c.endswith('l') and a['screen'][0]<a['screen'][1]: a['screen'].reverse()
    # Ours are given from the corner of our own window. The middle of the keyboard is the middle of the screen; rows are matched at the first.
    f=list(U)[0]; mid=(min(v[0] for v in U.values())+max(v[0]+v[2] for v in U.values()))/2
    dx=a['screen'][0]/2-mid; dy=S[list(S)[0]][1]-U[f][1]
    return a,b,S,{n:[v[0]+dx,v[1]+dy,v[2],v[3]] for n,v in U.items()},(dx,dy)
if __name__=='__main__':
    for c in sys.argv[1:]:
        for layer in ('letters','numbers','symbols'):
            a,b,S,U,o=compare(c,layer)
            print(f"== {c} {layer} screen {a['screen']} system {[round(v,1) for v in a['keyboard']]} ours {[round(v,1) for v in b['keyboard']]} moved {[round(v,1) for v in o]}")
            for n in S:
                s=S[n]; fmt=lambda v:' '.join(f'{q:6.1f}' for q in v)
                print(f"  {n:15} {fmt(s)} |",f"{fmt(U[n])} | {fmt([U[n][i]-s[i] for i in range(4)])}" if n in U else 'not on ours')
            print('  only ours:',[n for n in U if n not in S])
