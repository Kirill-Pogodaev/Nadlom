"""python3 pair_render.py GODOT OLD NEW LABEL"""
import csv,sys,statistics
from pathlib import Path
from pair import paired
here=Path(__file__).resolve().parent
engine,old,new,name=sys.argv[1:5]
if engine!='-':
 cmds=[[engine,'--display-driver','x11','--audio-driver','Dummy','--rendering-method','mobile','--rendering-driver','vulkan','--disable-vsync','--resolution','960x540','--fixed-fps','60','--path',src,'-s',str(here/'pair_render.gd'),'--',str(here/(name+str(i))),'8','8'] for i,src in enumerate([old,new])]
 paired(name,cmds)
seqs=[list(csv.DictReader((here/(name+str(i)+'.csv')).open()))for i in range(2)]
assert len(seqs[0])==len(seqs[1])==64
for a,b in zip(*seqs):
 assert all(a[k]==b[k] for k in 'map block i view hull particles debris panels steps chunks'.split()),(a,b)
mean=statistics.mean
fmt=lambda x:round(x,4)
with (here/(name+'summary.csv')).open('w') as f:
 w=csv.writer(f)
 w.writerow('version,block,frames,mean_ms,p50_ms,p95_ms,physics_ms,ship_ms,calls,primitives,viewport_cpu_ms,viewport_gpu_ms'.split(','))
 for n in range(9):
  for i,rows in enumerate(seqs):
   block=[r for r in rows if n==8 or r['block']==str(n)]
   if n==8:note='all'
   else:note=n
   vals=lambda k:[float(r[k])for r in block]
   v=sorted(vals('frame_us'))
   r=[i,note,len(block)]+[fmt(x/1000)for x in [mean(v),statistics.median(v),v[(len(v)*95+99)//100-1],mean(vals('physics_us')),mean(vals('ship_us'))]]+[fmt(mean(vals(k)))for k in ['calls','primitives','view_cpu_ms','view_gpu_ms']]
   w.writerow(r)
   if n==8:print(*r)
