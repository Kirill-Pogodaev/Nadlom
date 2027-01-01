"""Metrics only: compare unmodified screenshots, with no registration or cropping."""
from pathlib import Path
import numpy as np
from PIL import Image
import csv,sys
root=Path(__file__).parent
before,after=(root/x for x in sys.argv[1:3])
def read(d):
 return {r['scene']:r for r in csv.DictReader((d/'snap.csv').open())}
aa=read(before);bb=read(after)
with (after/'diff.csv').open('w') as f:
 w=csv.writer(f)
 w.writerow('scene,calls0,calls1,prim0,prim1,mae_rgb,p99_channel,pixels_gt_5_pct,pixels_gt_24_pct,max_diff'.split(','))
 for label,r in bb.items():
  if label not in aa or not (after/(label+'.png')).exists():continue
  old=aa[label]
  assert old['pose']==r['pose']
  a,b=[np.asarray(Image.open(d/(label+'.png')),dtype=np.int16)[:,:,:3] for d in (before,after)]
  diff=np.abs(a-b)
  per=diff.max(2)
  row=[label,old['calls'],r['calls'],old['primitives'],r['primitives'],round(diff.mean(),5),np.quantile(diff,.99),round((per>5).mean()*100,4),round((per>24).mean()*100,4),per.max()]
  print(*row);w.writerow(row)
