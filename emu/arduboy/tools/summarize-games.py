"""Summarize recorded runner output only; never opens ROMs or emulates AVR."""
from pathlib import Path
from collections import Counter
import json,re,sys
folder=Path(sys.argv[1])
def fields(line):
 return dict(re.findall(r'(\w+)=([^ ]+)',line))
records=[]
if folder.is_file():
 for line in folder.read_text(encoding='utf-8-sig').splitlines():
  if line.startswith('RESULT '):records.append(fields(line))
else:
 for p in sorted(folder.glob('*-status.json')):
  item=json.loads(p.read_text(encoding='utf-8-sig'))
  for line in item['results']:records.append(fields(line))
counts=Counter((r.get('code'),r.get('address') if r.get('code')!='0' else '-') for r in records)
print('| code | address | count |')
print('| --- | --- | ---: |')
for (code,address),n in sorted(counts.items()):
 address=f'{int(address):04X}' if address!='-' else '-'
 print(f'| {code} | {address} | {n} |')
print(f'recorded_results={len(records)}')
