"""One diagnostic, independent of production. Does not write into the source tree."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess as sp,sys
folder=Path(__file__).resolve().parent
src=Path(sys.argv[1]).resolve()
with TemporaryDirectory(prefix="vessel-probe-") as tmp:
 lab=Path(tmp)
 for entry in src.iterdir():
  if entry.name not in ('.git','ship.gd'): (lab/entry.name).symlink_to(entry)
 s=(src/'ship.gd').read_text()
 def sub(a,b):
  global s
  assert s.count(a)==1,a
  s=s.replace(a,b)
 sub('func step(dt):','''var probe_mode=0
var probe_n=0
var probe_us=[0,0,0,0,0]
func step(dt):
	var t0=Time.get_ticks_usec()''')
 sub('\t\t# Pure Archimedes','''		var t1=Time.get_ticks_usec()
		# Pure Archimedes''')
 sub('\t\tvar sub_frac=clampf(sub_vol','''		var t2=Time.get_ticks_usec()
		var sub_frac=clampf(sub_vol''')
 sub('\t\tresolve_obstacles(s,cog_w,total_mass,inertia)','''		var t3=Time.get_ticks_usec()
		resolve_obstacles(s,cog_w,total_mass,inertia)
		var t4=Time.get_ticks_usec()
		probe_us[0]=t1-t0
		probe_us[1]=t2-t1
		probe_us[2]=t3-t2
		probe_us[3]=t4-t3''')
 sub('''	# Keep hull transform and legacy readouts synced.
	hull.position=pos
	hull.basis=orient.scaled(SCALE)''','''	var t5=Time.get_ticks_usec()
	if probe_mode==0:
		hull.position=pos
		hull.basis=orient.scaled(SCALE)
	elif probe_mode==1:
		hull.transform=Transform3D(orient.scaled(SCALE),pos)
	probe_us[4]=Time.get_ticks_usec()-t5''')
 (lab/'ship.gd').write_text(s)
 r=sp.run(['timeout','135',sys.argv[2] if len(sys.argv)>2 else 'godot','--headless','--fixed-fps','60','--path',str(lab),'-s',str(folder/'probe.gd'),'--',str(folder/'probe.csv')])
 sys.exit(r.returncode)
