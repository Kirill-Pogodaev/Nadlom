"""Generate idle tables. Arguments are the relative file prefixes for maps.gd runs."""
from pathlib import Path
import sys,csv,statistics
root=Path(__file__).parent
def read(n):return list(csv.DictReader((root/(n+'.csv')).open()))
maps=['Дом в лесу','Город','ЧАЭС','Корабль','Карьер','Лесоруб','Доставка в шторм','Шахта','Война','Гонка по бездорожью']
def fmt(x):return round(x,4)
def stats(a):
 def values(k):return [float(r[k])for r in a]
 mean=lambda k:statistics.mean(values(k))
 wall=sorted(values('frame_us'))
 rank=lambda k:wall[(len(wall)*k+99)//100-1]
 return [len(a),*[fmt(x/1000)for x in [statistics.mean(wall),statistics.median(wall),rank(95),rank(99)]],*[fmt(mean(k)/1000)for k in ['physics_us','main_us','ship_us']],*[fmt(mean(k)) for k in ['calls','primitives','objects','cpu_vp_ms','gpu_vp_ms','active','pairs','collapses']],fmt(mean('static')/1048576)]
def rows(src,n):return [r for r in src if int(r['map'])==n]
if __name__=='__main__':
 tags=sys.argv[1:] or ['vk4','vk5']
 seqs=[read(t)for t in tags]
 with (root/'render_summary.csv').open('w')as f:
  w=csv.writer(f)
  w.writerow('map,version,frames,mean_ms,p50_ms,p95_ms,p99_ms,physics_ms,main_ms,ship_ms,calls,primitives,objects,viewport_cpu_ms,viewport_gpu_ms,active,pairs,collapses,static_mib,states_differ'.split(','))
  for n,m in enumerate(maps):
   a,b=[rows(r,n)for r in seqs]
   if not a or not b:continue
   assert len(a)==len(b)
   mismatch=sum(any(x[k]!=y[k]for k in 'map i player hull particles debris panels steps'.split()) for x,y in zip(a,b))
   res=[stats(x)for x in [a,b]]
   for i,vals in enumerate(res):w.writerow([n,i,*vals,mismatch])
   print(n,m,*(f'{x[1]:.1f}/{x[3]:.1f} {x[8]:.0f}/{x[9]:.0f} {x[-1]:.1f}'for x in res),'diff',mismatch)
