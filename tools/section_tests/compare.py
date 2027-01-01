from pathlib import Path
import csv,sys,statistics
root=Path(__file__).parent
def read(n):return list(csv.DictReader((root/n).open()))
a,b=map(read,sys.argv[1:3])
print(len(a),len(b))
fail=[]
for x,y in zip(a,b):
 if any(x[k]!=y[k] for k in ('map','i','event','before','after','props','scraps','ladders','state')):
  fail.append((x['map'],x['i'],x['state'],y['state']))
print('mismatches:',len(fail),fail[:8])
for stage in '01245':
 vals=lambda rows,key:[float(r[key]) for r in rows if r['map']==stage]
 summary=lambda seq:[round(x,3) for x in (statistics.mean(seq),sorted(seq)[(95*len(seq)+99)//100-1],max(seq))]
 print(stage,'events',len(vals(a,'i')),'mean/p95/max before after (ms)',*[summary([v/1000 for v in vals(rows,'support_us')]) for rows in (a,b)],'checked',*[round(statistics.mean(vals(rows,'checked'))) for rows in (a,b)])
assert not fail and len(a)==len(b)
