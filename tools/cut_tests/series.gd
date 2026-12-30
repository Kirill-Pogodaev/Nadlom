extends SceneTree
# Real-time physics and game callbacks. Apply fixed local cuts on the moving
# hull over 360 simulation ticks. Count actual process_frame intervals.
var g
var s
var tick=0
var active=false
var shots=0
var taken=0
var previous=0
var records=[]
var baseline=[]
func _initialize():call_deferred("run")
func on_tick():
	if not active:return
	if tick<360 and tick%6==0:
		var i=tick/6
		var point=s.hull.to_global(Vector3(-9.+(i%10)*2.+[-.6,.27,.68][i/20],1.28 if i%20<10 else .6,5.095))
		s.damage(point,.18,Vector3.FORWARD,false)
		shots+=1
	tick+=1
func run():
	seed(627)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.fluid_quality=1
	g.fluid_threads=8
	g.fluid_hz=30
	g.fluid_particle_limit=320
	g.start(3)
	s=g.ship
	physics_frame.connect(on_tick)
	for j in 60:await physics_frame
	seed(314)
	await process_frame
	previous=Time.get_ticks_usec()
	active=true
	while tick<480:
		await process_frame
		var now=Time.get_ticks_usec()
		var row=[tick,now-previous,shots-taken,s.panels.size(),g.scraps.size(),s.hold.count]
		if taken<60:records.append(row)
		else:baseline.append(row)
		taken=shots
		previous=now
	active=false
	var f=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	f.store_line("tick,frame_us,events,panels,fragments,particles")
	for phase in [records,baseline]:
		for row in phase:f.store_csv_line(PackedStringArray(row))
		var frames=phase.map(func(r):return r[1])
		frames.sort()
		print("SERIES ",phase.size()," mean ",frames.reduce(func(a,b):return a+b)*.001/frames.size()," p95 ",frames[ceili(.95*frames.size())-1]*.001," over33 ",frames.filter(func(t):return t>33333).size()," last ",phase[-1])
	f.close()
	g.debris_meter.freeze(g.scraps,g.fluid)
	print("DIAG ",g.debris_meter.lines[-1]," cuts ",g.fracture.stats)
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(0 if shots==60 else 1)
