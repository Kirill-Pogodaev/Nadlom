"""Last 240 ticks (12 x 20, AB / BA). All timings in milliseconds."""
from pathlib import Path
import math,csv,statistics,sys
mean=statistics.mean
root=Path(__file__).resolve().parent
def read(n):
 return [{k:float(v) for k,v in row.items()} for row in csv.DictReader(open(root/n))]
def p95(items):return sorted(items)[math.ceil(len(items)*.95)-1]
for wet in [0,1]:
 prefix=(sys.argv[1] if len(sys.argv)>1 else 'pair')+f'{wet}_'
 b=read(prefix+'blocks.csv')
 for v in [0,1]:
  rows=read(prefix+str(v)+'.csv')
  assert len(rows)==[600,480][wet]
  a=rows[-240:]
  r=a[-1]
  ticks=[int(t['tick']) for t in a]
  assert ticks[-1]-ticks[0]==239
  print('wet',wet,'ver',v+7, ' '.join('%s=%.3f'%(k,mean(x[k] for x in a)/1000) for k in ['wall','phys','game','ship','draw','flow','deck','join']),'p95phys=%.3f p95wall=%.3f'%tuple(p95([x[k]/1000 for x in a]) for k in ['phys','wall']))
  print('  ',' '.join('%s=%.3f'%(k,sum(x[k] for x in b if x['version']==v)/240) for k in ['thread_ms','wait_ms','process_ms']), ' '.join(k+'='+str(int(r[k])) for k in ['water','n','active','held','sleep','releases','panels']))
  if wet:print('   joined',sum(1 for x in rows if x['step']), 'worker %.2fms'%mean(x['step']/1000 for x in a if x['step']))
 for k in ['thread_ms','process_ms']:
  costs={(x['version'],x['block']):x[k] for x in b}
  print('  ',k,sum(costs[1,i]<costs[0,i] for i in range(12)),'of 12 faster')
