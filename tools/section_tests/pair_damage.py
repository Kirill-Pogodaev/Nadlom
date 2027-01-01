"""python3 pair_damage.py GODOT OLD NEW LABEL. Reuse cut_tests in temp dirs."""
from pathlib import Path
from tempfile import TemporaryDirectory
import sys,subprocess as sp,statistics,csv
from pair import paired
here=Path(__file__).resolve().parent
engine,old,new,tag=sys.argv[1:5]
tests=Path(new)/'tools/cut_tests'
def lab_for(source,lab):
 src=Path(source).resolve()
 for f in src.iterdir():
  if f.name not in ('.git','ship.gd','hold.gd'):(lab/f.name).symlink_to(f)
 s=(src/'ship.gd').read_text()
 for key,name in [('top','release_islands'),('port','refresh_portals')]:
  ident='func '+name+'():'
  assert ident in s
  s=s.replace(ident,f'var {key}_us=0\n'+ident+f'\n\tvar t=Time.get_ticks_usec()\n\t_{name}()\n\t{key}_us+=Time.get_ticks_usec()-t\n\nfunc _{name}():')
 (lab/'ship.gd').write_text(s)
 s=(src/'hold.gd').read_text().replace('func _apply_completed():','var wait_us=0\nfunc _apply_completed():\n\tvar _mark=Time.get_ticks_usec()').replace('WorkerThreadPool.wait_for_task_completion(task_id)','WorkerThreadPool.wait_for_task_completion(task_id)\n\twait_us+=Time.get_ticks_usec()-_mark',1)
 (lab/'hold.gd').write_text(s)
def calc(paths,dest):
 data=[list(csv.DictReader(p.open())) for p in paths]
 assert len(data[0])==len(data[1])
 for a,b in zip(*data):
  assert all(a[k]==b[k] for k in ['i','hash','water','panels','cut','loose','holes','changed','scan']), (a['i'],a['hash'],b['hash'])
 def metrics(samples):
  vals=sorted(float(x)/1000 for x in samples)
  return [round(v,4) for v in (statistics.mean(vals),statistics.median(vals),vals[(len(vals)*95+99)//100-1],vals[-1])]
 with dest.open('w') as f:
  w=csv.writer(f)
  w.writerow(['timer','events','old_mean','old_median','old_p95','old_max','new_mean','new_median','new_p95','new_max'])
  for k in ['topology_us','total_damage_us','ports_us','step_us','dispatch_us','end_us','burst_us','wait_us']:
   r=[k,len(data[0]),*[m for rows in data for m in metrics([x[k] for x in rows])]]
   w.writerow(r)
   if k in ['topology_us','total_damage_us','burst_us','wait_us']:print(*r,flush=True)
with TemporaryDirectory() as work:
 base=Path(work)
 labs=[base/'before',base/'after']
 for src,lab in zip([old,new],labs):
  lab.mkdir()
  lab_for(src,lab)
 s=(tests/'bench.gd').read_text()
 s=s.replace('for i in n:\n','for i in n:\n\t\tsync_block(str(wet)+"-"+str(i))\n').replace('file.close()','file.close()\n\tsync_block("exit-"+str(wet))').replace('print("clean "','print("DONE "')
 s=s.replace('wall_us,scan_us,','').replace('s.wall_us,s.scan_us,','').replace('\t\ts.wall_us=0\n','').replace('\t\ts.scan_us=0\n','')
 sync=(here/'pair.gd').read_text().split('func run():')[0].split('func sync_block(label):')[-1]
 s+='\nfunc sync_block(label):'+sync
 script=base/'events.gd'
 script.write_text(s)
 for n in ('0','40000'):
  print('Water',n,flush=True)
  name=tag+'_'+n+'_'
  paths=[here/(name+str(i)+'.csv') for i in (0,1)]
  args=[[engine,'--headless','--fixed-fps','60','--path',str(labs[i]),'-s',str(script),'--',str(paths[i]),n] for i in (0,1)]
  paired(name,args)
  calc(paths,here/(name+'summary.csv'))
