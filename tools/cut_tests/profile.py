"""Usage: python3 profile.py PROJECT_DIR OUTPUT_DIR LABEL [GODOT]"""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess as sp
import sys

aud=Path(__file__).resolve().parent
src=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
v=sys.argv[3]
godot=sys.argv[4] if len(sys.argv)>4 else "godot"
assert v.isdecimal() and (src/'.godot/extension_list.cfg').is_file(), "Import the project first"
out.mkdir(exist_ok=True,parents=True)
tmp=TemporaryDirectory(prefix="nadlom-cut-")
lab=Path(tmp.name)
for f in src.iterdir():
 if f.name not in ['hold.gd','ship.gd','.git']: (lab/f.name).symlink_to(f)
s=(src/'ship.gd').read_text().replace('func release_islands():','''var top_us=0
var port_us=0
var wall_us=0
var scan_us=0
func release_islands():
	var _time=Time.get_ticks_usec()
	_islands()
	top_us+=Time.get_ticks_usec()-_time

func _islands():''').replace('func refresh_portals():','''func refresh_portals():
	var _time=Time.get_ticks_usec()
	_ports()
	port_us+=Time.get_ticks_usec()-_time

func _ports():
	var _mark=Time.get_ticks_usec()''').replace('\tvar raw:PackedVector3Array=', '''	wall_us=Time.get_ticks_usec()-_mark
	_mark=Time.get_ticks_usec()
	var raw:PackedVector3Array=''').replace('\tportals.clear()', '''	scan_us=Time.get_ticks_usec()-_mark
	portals.clear()''')
(lab/'ship.gd').write_text(s)
s=(src/'hold.gd').read_text().replace('func _apply_completed():','var wait_us=0\nfunc _apply_completed():\n	var _mark=Time.get_ticks_usec()').replace('WorkerThreadPool.wait_for_task_completion(task_id)','WorkerThreadPool.wait_for_task_completion(task_id)\n	wait_us+=Time.get_ticks_usec()-_mark',1)
(lab/'hold.gd').write_text(s)
for w in ('0','40000'):
 p=out/('bench'+v+'_'+w)
 with p.with_suffix('.log').open('w') as f:
  r=sp.run(['timeout','120',godot,'--headless','--fixed-fps','60','--path',str(lab),'-s',str(aud/'bench.gd'),'--',str(p.with_suffix('.csv')),w],stdout=f,stderr=sp.STDOUT)
 t=p.with_suffix('.log').read_text()
 print(t[:700],flush=True)
 if r.returncode or 'SCRIPT ERROR' in t:sys.exit(1)
tmp.cleanup()
