"""Interleave A/B under one host load. python3 pair.py GODOT OLD NEW LABEL [MAP ...]"""
from pathlib import Path
import subprocess as sp,statistics,sys,csv,os,signal
def alarm(*args):raise TimeoutError("Missing game process checkpoint")
signal.signal(signal.SIGALRM,alarm)
here=Path(__file__).resolve().parent
ps=[]
logs=[]
def until(p):
 signal.alarm(210)
 while True:
  msg=p.stdout.readline()
  if not msg: raise RuntimeError('Process ended before checkpoint')
  i=ps.index(p)
  logs[i].write(msg);logs[i].flush()
  if 'SCRIPT ERROR:' in msg or 'Unexpected game state' in msg:raise RuntimeError('Game: '+str(msg))
  if msg.startswith(('BLOCK ','DONE ')):
   signal.alarm(0)
   return msg.split()[1] if msg.startswith('BLOCK ') else 'done'
def cost(p):
 path=Path(f'/proc/{p.pid}')
 try:
  now,delay,*rest=map(int,(path/'schedstat').read_text().split())
  times=(path/'stat').read_text().rsplit(')',1)[1].split()
  proc=(int(times[11])+int(times[12]))/os.sysconf('SC_CLK_TCK')
  return now/1000000,delay/1000000,proc*1000
 except OSError:return 0,0,0
def paired(tag,commands):
 ps.clear();logs.clear()
 resolved=lambda i: here/(tag+str(i))
 try:
  states=[]
  for i,project in enumerate(commands):
   logs.append(resolved(i).with_suffix('.log').open('w'))
   p=sp.Popen(project,stdin=sp.PIPE,stdout=sp.PIPE,stderr=sp.STDOUT,text=True,bufsize=1)
   ps.append(p)
   states.append(until(p))
  with (here/(tag+'blocks.csv')).open('w') as f:
   w=csv.writer(f);w.writerow(['map','block','version','thread_ms','wait_ms','process_ms'])
   while states[0]!='done':
    assert states[0]==states[1],states
    label=states[0]
    name,num=label.split('-')
    timed=name.isdigit()
    if not timed:print(label,flush=True)
    for i in ([0,1] if (not timed or int(num)%2==0) else [1,0]):
     p=ps[i]
     start=cost(p)
     p.stdin.write('1\n');p.stdin.flush()
     states[i]=until(p)
     end=cost(p)
     if timed:w.writerow([name,num,i,*[round(b-a,5) for a,b in zip(start,end)]])
    f.flush()
  for p in ps:assert p.wait(timeout=12)==0
 finally:
  for p in ps:
   if p.poll() is None:p.terminate()
  for file in logs:file.close()

if __name__=="__main__":
 engine,old,new,tag,*maps=sys.argv[1:]
 if not maps:maps="3 6 0 1 2 4 5 7 8 9".split()
 blocks,frames=12,47
 resolved=lambda i: here/(tag+str(i))
 paired(tag,[[engine,'--headless','--fixed-fps','60','--path',project,'-s',str(here/'pair.gd'),'--',str(resolved(i)),str(blocks),str(frames),*maps] for i,project in enumerate([old,new])])
