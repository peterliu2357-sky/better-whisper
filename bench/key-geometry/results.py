import json,sys
R=[{c['name']:c for c in json.load(open(f'build/out/par-{k}-results.json'))} for k in sys.argv[1:]]
for n in R[0]:
    if n.startswith('accents'): continue
    print(n); 
    for i,s in enumerate(R[0][n]['steps']): print('   ',s['step'].ljust(30),' | '.join(repr(r[n]['steps'][i]['text'][-38:])+(f" ({len(r[n]['steps'][i]['text'])})" if len(r[n]['steps'][i]['text'])>38 else '') if n in r and i<len(r[n]['steps']) else '...' for r in R))
