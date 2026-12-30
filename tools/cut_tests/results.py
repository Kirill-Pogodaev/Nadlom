from pathlib import Path
import math,csv,statistics
root=Path(__file__).parent
for w in [0,40000]:
 def read(v):
  return list(csv.DictReader((root/f'bench{v}_{w}.csv').open()))
 a,b=read(9),read(10)
 assert len(a)==len(b)==(60 if w==0 else 16)
 print('water',w,len(a),'samples',sum(1 for x,y in zip(a,b) if x['hash']==y['hash']),'matching','first changed',[x['i'] for x,y in zip(a,b) if x['hash']!=y['hash']][:3])
 for k in ['topology_us','total_damage_us','ports_us','step_us','dispatch_us','end_us','burst_us','wall_us','scan_us','wait_us','direct']:
  def times(rows):
   return sorted((float(r[k]) if k!='direct' else float(r['total_damage_us'])+float(r['ports_us']))/1000 for r in rows)
  print(k, *[tuple(round(x,3)for x in [statistics.mean(t),t[math.ceil(.95*len(t))-1],t[-1]])for t in [times(a),times(b)]])
