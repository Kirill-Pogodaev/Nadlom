from pathlib import Path
import csv,statistics,sys
root=Path(__file__).parent
def read(n):return list(csv.DictReader((root/(sys.argv[1]+str(n)+'.csv')).open()))
a,b=read(0),read(1)
cpu=read('blocks')
def q(v,n):
 return sorted(v)[(len(v)*n+99)//100-1]
fmt=lambda x:round(x,4)
def calc(seq,k,level):return [float(r[k])/1000 for r in seq if r['map']==str(level)]
def blocks(v,level,key='thread_ms'):return [float(r[key])/50.0 for r in cpu if r['version']==str(v) and r['map']==str(level)]
with (root/(sys.argv[1]+'summary.csv')).open('w') as f:
 w=csv.writer(f)
 w.writerow('map,version,frames,mean_ms,p50_ms,p95_ms,p99_ms,physics_ms,main_ms,vessel_ms,thread_cpu_ms,thread_wait_ms,process_cpu_ms,blocks_improved,pose_mismatches'.split(','))
 for n in range(10):
  if not calc(a,'frame_us',n) or not calc(b,'frame_us',n):continue
  bad=sum(any(x[k]!=y[k] for k in ('i','block','map','view','hull','steps','debris','particles','panels')) for x,y in zip(a,b) if x['map']==str(n))
  wins=sum(x>y for x,y in zip(blocks(0,n),blocks(1,n)))
  for v,rows in enumerate([a,b]):
   wall=calc(rows,'frame_us',n)
   row=[n,v,len(wall)]+[fmt(x)for x in [statistics.mean(wall),q(wall,50),q(wall,95),q(wall,99)]+[statistics.mean(calc(rows,k,n)) for k in ['physics_us','main_us','ship_us']]+[statistics.mean(blocks(v,n,k)) for k in ['thread_ms','wait_ms','process_ms']]]+[wins,bad]
   print(*row)
   w.writerow(row)
