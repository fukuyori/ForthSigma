import json,sys,statistics,math
d=json.load(open(sys.argv[1]));base=sys.argv[2] if len(sys.argv)>2 else 'base'
for config in ['baseline','native']:
 keys=[k for k in d if k.startswith(config+'/')]
 if not keys:continue
 variants=[l.rsplit('-',1)[0] for l in d[keys[0]]]
 print(f'\n## {config}  (instructions G, ratio vs {base}; cycles ratio)')
 print('| item | '+' | '.join(variants)+' | '+' | '.join(v+' cyc' for v in variants if v!=base)+' |')
 geo={v:[] for v in variants}
 for k in keys:
  med={}
  for l,s in d[k].items():
   v=l.rsplit('-',1)[0];s=s[1:]
   med[v]=(statistics.median(x['instructions:u'] for x in s),statistics.median(x['cycles:u'] for x in s))
  b=med[base];cells=[f'{b[0]/1e9:.4f}']+[f'{med[v][0]/b[0]:.4f}' for v in variants if v!=base]
  cyc=[f'{med[v][1]/b[1]:.3f}' for v in variants if v!=base]
  for v in variants:
   if v!=base:geo[v].append(med[v][1]/b[1])
  print(f'| {k.split("/")[1]} | '+' | '.join(cells)+' | '+' | '.join(cyc)+' |')
 print('cycles geomean: '+', '.join(f'{v} {math.exp(sum(map(math.log,x))/len(x)):.4f}' for v,x in geo.items() if x))
