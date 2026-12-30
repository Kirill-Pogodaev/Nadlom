extends RefCounted
# In-memory timing for the pause menu. Only the main thread touches this ring.
# No logging, filesystem access, communication, or HUD work in the live game.
const SIZE=1024
const WINDOW=10000000
var time=PackedInt64Array()
var duration=PackedInt32Array()
var solve=PackedInt32Array()
var workers_used=PackedFloat32Array()
var pairs=PackedInt32Array()
var first=0
var stopped=0
var total=0
var max_workers:int
var target:int

func _init(rate:int):
	target=rate
	time.resize(SIZE)
	duration.resize(SIZE)
	solve.resize(SIZE)
	workers_used.resize(SIZE)
	pairs.resize(SIZE)

func launch(workers:int):
	if first==0:
		first=Time.get_ticks_usec()
		max_workers=workers

func record(usec:int,physics_usec:int,workers:float,pair_usec:int):
	if first==0 or stopped!=0:return
	var i=total%SIZE
	time[i]=Time.get_ticks_usec()
	duration[i]=usec
	solve[i]=physics_usec
	workers_used[i]=workers
	pairs[i]=pair_usec
	total+=1

func freeze():
	if not stopped:stopped=Time.get_ticks_usec()

func summary()->Array:
	if not first or not stopped:return []
	var start=maxi(first,stopped-WINDOW)
	var rates:Array[int]=[]
	var full=0
	var phys=0
	var width=0.
	var work=0
	var measured=0
	for k in mini(total,SIZE):
		var i=(total-1-k)%SIZE
		if time[i]<start:break
		rates.append(duration[i])
		full+=duration[i]
		phys+=solve[i]
		if workers_used[i]>=1. and pairs[i]>=0:
			width+=workers_used[i]
			work+=pairs[i]
			measured+=1
		if k==SIZE-1:start=time[i]
	var seconds=maxf((stopped-start)/1000000.,.000001)
	var n=rates.size()
	var lines=["%.1f из %d Гц   •   %d шагов за %.1f с"%[n/seconds,target,n,seconds]]
	if n:
		rates.sort()
		var p95=rates[ceili(.95*n)-1]
		lines.append("Шаг   %.1f мс в среднем   •   p95 %.1f мс"%[full/(1000.*n),p95/1000.])
		lines.append("Физика   %.1f мс   •   Поверхность   %.1f мс"%[phys/(1000.*n),(full-phys)/(1000.*n)])
		if measured:
			lines.append("Пары   %.1f мс   •   Потоков в среднем   %.1f"%[work/(1000.*measured),width/measured])
	else:
		lines.append("За это время ни один шаг не применён")
	return lines
