"""python3 obstacles.py GODOT OLD NEW. Only temporary files are patched."""
import subprocess,sys,tempfile
from pathlib import Path
godot,old,new=sys.argv[1:4]
src=Path(new).resolve()
source=(Path(old)/'ship.gd').read_text()
body=source[source.index('func resolve_obstacles('):source.index('# Real longitudinal hull-girder bending: integrates')].replace('func resolve_obstacles(', 'func reference_obstacles(')
with tempfile.TemporaryDirectory() as work:
 lab=Path(work)
 for f in src.iterdir():
  if f.name not in ('.git','ship.gd'): (lab/f.name).symlink_to(f)
 (lab/'ship.gd').write_text((src/'ship.gd').read_text()+'\n'+body)
 subprocess.run([godot,'--headless','--fixed-fps','60','--path',work,'-s',str(Path(__file__).resolve().with_suffix('.gd'))],check=True,timeout=140)
